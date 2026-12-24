-- 合并自《信息面板DST (Info Panel DST)》v2.8.2（workshop-3781473418）
-- 原始代码结构保持不变：main/ipdst_*.lua、scripts/ipdst_*.lua、
-- scripts/widgets/ipdst_panel.lua、images/ipdst_panel.*
if GLOBAL.KnownModIndex ~= nil
    and (GLOBAL.KnownModIndex:IsModEnabledAny("workshop-3781473418")
        or GLOBAL.KnownModIndex:IsModEnabledAny("InfoPanelDST")) then
    print("[信息面板DST] 检测到同时启用了独立的 Info Panel DST 模组，已停止加载内置版本以避免冲突")
    return
end

----
--- 信息面板DST (Info Panel DST)
---
--- 数据自采、自成一体：
---   · 实体行  main/ipdst_entityinfo.lua —— 服务端采集 + RPC/JSON
---   · 客户端行 scripts/ipdst_supplement.lua —— replica/标签/配方表
---   · 世界行  main/ipdst_worldinfo.lua —— 悬停时钟时请求
---   显示层：无黑边中文(CHATFONT)、DYC度量系统、九宫格花纹边框、光标避让定位。
---
--- 与【附魔-强化】(workshop-3096210166)的关系(v1.4.0 定案)：
---   只是可选的加料。"覆盖"选项开着且它确实在场时，本面板接管它的显示，
---   并把它独有的词条/强化/宝石/套装/等级/归属并进来；除此之外的每一行
---   都由本模组自己算，理由与逐条依据见 scripts/widgets/ipdst_panel.lua 的
---   SUPERSEDED 注释。没装它、或关掉覆盖，看到的常规信息完全一致。
----

--统一错误上报。放在最前：后面 modimport 进来的几个文件直接取
--GLOBAL.IPDST_DIAG(本模块加载时会 rawset 上去)，不必各自再 require 一次。
local DIAG = GLOBAL.require("ipdst_diag")

--语言层。【必须排在所有 modimport 之前】被 modimport 进来的文件里，有一批
--文案表(TIMER_NAMES/BUFF_NAMES/FUELTYPE_NAMES…)是在**文件加载那一刻**就用
--_L"…" 求好值填进去的。语言要是等到之后再定，这些表就已经按中文定型了，
--后面再切也改不回来。所以这一句必须在 ipdst_diag 之后、第一个 modimport 之前。
--详细取舍见 scripts/ipdst_i18n.lua 的文件头。
GLOBAL.require("ipdst_i18n").Init(GLOBAL.LOC)

local function C(key, default)
    local v = GetModConfigData(key)
    if v == nil then return default end
    return v
end

--数值型配置的取数器。
--【为什么不能直接用 C】配置值不一定真是数字。专用服务器的 modoverrides.lua 是
--手写的，管理员把 ipdst_linespacing 写成 "0.74"(带引号)完全可能，而 DST 全程
--不做类型校验：modindex.lua:467 `config_option.saved = override` 原样存，
--再经 networking.lua 同步给每个客户端、modutil.lua:40-42 原样回传。
--字符串流到下游有两种下场：参与算术会被 Lua 自动转数(侥幸没事)，参与**比较**
--则直接抛 "attempt to compare string with number"。面板的行距、换行、延迟、
--刷新间隔全都是先比较后使用，一抛就是整块界面对所有人失效。
--所以在配置进 TUNING 的这唯一入口就地夹住，下游(style/widget)不必各判各的。
local function N(key, default)
    local v = GetModConfigData(key)
    if type(v) == "number" and v == v then return v end   --v ~= v 挡 nan
    return default
end

-- 主 modmain 已建立 Assets 表，这里追加资源，避免覆盖其他模块的资源定义。
table.insert(Assets, Asset("ATLAS", "images/ipdst_panel.xml"))
table.insert(Assets, Asset("IMAGE", "images/ipdst_panel.tex"))
table.insert(Assets, Asset("ATLAS", "images/ipdst_panel_simple.xml"))
table.insert(Assets, Asset("IMAGE", "images/ipdst_panel_simple.tex"))

--字号：档位键 → 实际像素。
--【为什么 v2.1.16 起存的是 "m" 这种键、不再直接存像素数】DST 存的是选项的
--data 值本身，加载时只按选项**名**回填、不校验值还在不在表里
--(modindex.lua:755-765)。所以每次调整档位的像素值，都得把旧数字映射到新数字，
--否则已经设过字号的人继续吃旧值、新用户吃新值，两边不一样。
--而这张映射表按数字查——只要某个新值恰好等于另一档的旧值，就没法分辨这个
--数字是"老版本的大"还是"新版本的中"。本次整体下移一档后正好会撞上
--(新的中=17=旧的小，新的大=20=旧的中)，再用数字当键就废了。
--存档位键就没有这个问题：键不随像素值变，以后再怎么调都不用加映射。
--v2.1.17：六档各加 1 像素(13/15/17/20/23/26 → 14/16/18/21/24/27)。
--改这一行就够了，不必再动 FONTSIZE_LEGACY——那张表是"旧的像素数字→档位键"，
--跟每档现在值多少无关。这正是上一版把 data 换成档位键换来的好处。
local FONTSIZE_PX = { xs = 14, s = 16, m = 18, l = 21, xl = 24, xxl = 27 }
--旧版本存下来的像素数字 → 它当时所属的档位。两代旧值合起来无一重复：
--  v2.1.13 及之前  14 17 20 23 27 32
--  v2.1.14~2.1.15  14 17 19 22 25 29   (14/17 两代相同，含义也相同)
local FONTSIZE_LEGACY = {
    [14] = "xs", [17] = "s",
    [20] = "m",  [23] = "l",  [27] = "xl", [32] = "xxl",   --v2.1.13 及之前
    [19] = "m",  [22] = "l",  [25] = "xl", [29] = "xxl",   --v2.1.14~2.1.15
}
local function FontSize()
    local v = C("ipdst_fontsize", "m")
    if type(v) == "number" then v = FONTSIZE_LEGACY[v] end
    return FONTSIZE_PX[v] or FONTSIZE_PX.m
end

----------------------------------------------------------------
-- 内容预设 → 分组开关
-- 对应 DYC 的 Panel Content(Detailed/Concise) 与
-- 附魔模组的“面板只显示词条信息”，合并为一个预设项。
----------------------------------------------------------------
--内容预设 → 分组开关。分组名与 ipdst_style.GroupVisible 查的键完全一致，
--服务端行/客户端补充行/附魔行三条来源共用这一张表。
local PRESETS = {
    --详细：除调试外全开
    --cooldown(Boss技能冷却)两档都关：只在「自定义」里由玩家自己打开，理由见 modinfo
    detailed = { desc=true,  life=true, combat=true, food=true, gear=true,
                 produce=true, loot=true, farm=true, container=true, trade=true,
                 world=true, enchant=true, craft=true,
                 char=true, tags=true, code=true, debug=false, cooldown=false },
    --精简：只留悬停时最常看的几类，其余收起来(描述保留，用户定案 v1.3.0)
    --【loot 在精简档也保留】"采一下给什么"是悬停一丛浆果/一块矿最先要问的事，
    --与血量、伤害同级，不是可有可无的补充。
    concise  = { desc=true,  life=true, combat=true, food=true, gear=true,
                 produce=true, loot=true, farm=false, container=false, trade=false,
                 world=false, enchant=true, craft=false,
                 char=true, tags=false, code=false, debug=false, cooldown=false },
}

local content = C("ipdst_content", "detailed")
local show
if content == "custom" then
    show = {}
    for group, default in pairs(PRESETS.detailed) do
        show[group] = C("ipdst_g_" .. group, default)
    end
else
    local p = PRESETS[content] or PRESETS.detailed
    show = {}
    for k, v in pairs(p) do show[k] = v end
end
--"可制作"条数上限：基础材料(木头/绳子/金块)反查出来动辄几十条，会把面板撑宽
show.craftuse_max = N("ipdst_craftuse_max", 6)

--配置 → 全局 TUNING.IPDST，供 game-env 下的 widget/style 读取
GLOBAL.TUNING.IPDST = {
    version     = "2.8.2",
    --样式
    font        = C("ipdst_font", "number"),
    fontsize    = FontSize(),
    opacity     = N("ipdst_opacity", 0.8),
    border      = C("ipdst_border", "fine"),
    linespacing = N("ipdst_linespacing", 0.74),
    margin      = N("ipdst_margin", 0.24),
    maxwchars   = N("ipdst_maxwidth", 26),
    maxlines    = N("ipdst_maxlines", 8),
    palette     = C("ipdst_palette", "default"),
    --位置与行为
    mode      = C("ipdst_mode", "follow"),
    hpos      = C("ipdst_hpos", "auto"),
    vpos      = C("ipdst_vpos", "auto"),
    corner    = C("ipdst_corner", "tl"),
    gap       = C("ipdst_gap", "mid"),
    delay     = N("ipdst_delay", 0),
    refresh   = N("ipdst_refresh", 1),
    textshadow = C("ipdst_textshadow", true),
    takeover  = C("ipdst_takeover", true),
    legioninfo = C("ipdst_legion_info", true),
    hunttrail = C("ipdst_hunt_trail", true),
    --显示内容
    --精简预设下图标一并关掉(用户定案)；其余档按开关走
    --运行期开关(快捷键改的就是它)。写进这张表而不是另起一个全局：
    --style 与 widget 本来就只认 TUNING.IPDST，多一个全局多一处要同步。
    off         = false,
    itemicon    = (content ~= "concise") and C("ipdst_itemicon", true) or false,
    actions     = C("ipdst_actions", true),
    debuglog    = C("ipdst_debuglog", false),
    show        = show,
}

----------------------------------------------------------------
-- 对外接口 GLOBAL.IPDST_API：其他模组可为本面板注册自定义信息行。
-- 一个适配只注册一份带稳定 id 的描述；实体/世界/客户端回调与内容登记
-- 共用同一生命周期。用法见随模组附带的《API说明.md》。
----------------------------------------------------------------
local API = {
    version = 3,
    _providers = {},
    _entity = {},       --{ id, fn(target, player, add), guard }
    _world  = {},       --{ id, fn(world, add), guard }
    _client = {},       --{ id, fn(target, add), guard }
    _buff_names = {},
    _buff_owners = {},
    _spice_descs = {},
    _spice_owners = {},
    --可用的语义色键：随用户的配色档(默认/护眼)整体切换
    COLORS = { "neutral", "life", "attack", "resource",
               "farm", "defense", "magic", "food", "warn" },
    --可用的分组键：对应模组配置里的「分组开关」，决定这一行受哪个开关管。
    --传本表以外的名字 → 该行永远显示(不给第三方悄悄失踪的机会)
    GROUPS = { "desc", "life", "combat", "food", "gear", "produce", "loot", "farm",
               "container", "trade", "world", "enchant", "craft",
               "char", "tags", "code", "debug" },
}
GLOBAL.IPDST_API = API

local PROVIDER_FIELDS = { "entity", "world", "client" }
local PROVIDER_LABELS = {
    entity = "外部实体行:", world = "外部世界行:", client = "外部客户端行:",
}
local PROVIDER_BREAKER_LIMIT = 5
local SPEC_FIELDS = {
    id = true, entity = true, world = true, client = true,
    buff_names = true, spice_descs = true,
}

local function ValidateEntries(entries, owners, field)
    if entries == nil then return true end
    if type(entries) ~= "table" then return false, field .. " 必须是表" end
    for key, value in pairs(entries) do
        if type(key) ~= "string" or key == "" then
            return false, field .. " 的键必须是非空字符串"
        end
        if type(value) ~= "string" and type(value) ~= "function" then
            return false, field .. "[" .. key .. "] 必须是字符串或函数"
        end
        if owners[key] ~= nil then
            return false, field .. "[" .. key .. "] 已由 " .. owners[key] .. " 注册"
        end
    end
    return true
end

local function AddEntries(entries, values, owners, id)
    if entries == nil then return nil end
    local saved = {}
    for key, value in pairs(entries) do
        saved[key] = value
        values[key], owners[key] = value, id
    end
    return saved
end

local function RemoveProvider(bucket, id)
    for i = #bucket, 1, -1 do
        if bucket[i].id == id then table.remove(bucket, i) end
    end
end

--DST 的模组沙箱不保证暴露 Lua 全局 next；用 pairs 检查非空，保证只登记
--buff_names / spice_descs 的第三方提供者也能安全注册。
local function HasEntries(value)
    if type(value) ~= "table" then return false end
    for _ in pairs(value) do return true end
    return false
end

--spec = {
--  id = "workshop-1234567890:feature",             --必填、全局唯一
--  entity = fn(target, player, add), world = fn(world, add), client = fn(target, add),
--  buff_names = { buff_prefab = "显示名"或函数 },
--  spice_descs = { SPICE_KEY = "效果说明"或函数 },
--}
function API.Register(spec)
    if type(spec) ~= "table" then return false, "注册参数必须是表" end
    for field in pairs(spec) do
        if SPEC_FIELDS[field] ~= true then return false, "未知字段: " .. tostring(field) end
    end
    local id = spec.id
    if type(id) ~= "string" or id == "" or #id > 128
        or string.match(id, "^[%w_.:%-]+$") == nil then
        return false, "id 必须是 1~128 位的字母、数字、_ . : -"
    end
    if API._providers[id] ~= nil then return false, "id 已注册: " .. id end

    local has_content = false
    for _, field in ipairs(PROVIDER_FIELDS) do
        local fn = spec[field]
        if fn ~= nil and type(fn) ~= "function" then
            return false, field .. " 必须是函数"
        end
        has_content = has_content or fn ~= nil
    end
    local ok, err = ValidateEntries(spec.buff_names, API._buff_owners, "buff_names")
    if not ok then return false, err end
    ok, err = ValidateEntries(spec.spice_descs, API._spice_owners, "spice_descs")
    if not ok then return false, err end
    has_content = has_content or HasEntries(spec.buff_names) or HasEntries(spec.spice_descs)
    if not has_content then return false, "至少提供一种回调或内容登记" end

    local record = { id = id }
    API._providers[id] = record
    for _, field in ipairs(PROVIDER_FIELDS) do
        local fn = spec[field]
        if fn ~= nil then
            local diag = PROVIDER_LABELS[field] .. id
            table.insert(API["_" .. field], {
                id = id,
                fn = fn,
                diag = diag,
                --每个回调各自熔断：目标模组更新导致某份适配持续报错时，
                --连续五次后只停掉这一条回调，不再每个刷新周期生成 traceback；
                --其他适配、核心采集和同一适配的其他端回调都不受影响。
                guard = DIAG.MakeBreaker(diag, PROVIDER_BREAKER_LIMIT),
            })
        end
    end
    record.buff_names = AddEntries(spec.buff_names, API._buff_names, API._buff_owners, id)
    record.spice_descs = AddEntries(spec.spice_descs, API._spice_descs, API._spice_owners, id)
    return true
end

function API.Unregister(id)
    local record = type(id) == "string" and API._providers[id] or nil
    if record == nil then return false end
    RemoveProvider(API._entity, id)
    RemoveProvider(API._world, id)
    RemoveProvider(API._client, id)
    for key in pairs(record.buff_names or {}) do
        if API._buff_owners[key] == id then
            API._buff_names[key], API._buff_owners[key] = nil, nil
        end
    end
    for key in pairs(record.spice_descs or {}) do
        if API._spice_owners[key] == id then
            API._spice_descs[key], API._spice_owners[key] = nil, nil
        end
    end
    API._providers[id] = nil
    return true
end

--UI 仅存在于带图形界面的端(主机玩家/客户端)。专用服务器不加载
if not GLOBAL.TheNet:IsDedicated() then

    ----------------------------------------------------------------
    -- 1. 挂载我们的面板到 HUD (controls 像素空间)
    ----------------------------------------------------------------
    AddClassPostConstruct("widgets/controls", function(controls)
        local IPDSTPanel = require("widgets/ipdst_panel")
        controls.ipdst_panel = controls:AddChild(IPDSTPanel(controls.owner))
    end)

    ----------------------------------------------------------------
    -- 2. 接管：移除附魔模组挂在原版 hoverer 下的面板
    --    本模组 priority=-100 保证加载在附魔模组之后，
    --    因此这个 postconstruct 必然在它挂载 hh_hoverer 之后执行。
    --    只杀其 UI；其 modmain 层的 RPC 数据接收 handler 不受影响。
    ----------------------------------------------------------------
    AddClassPostConstruct("widgets/hoverer", function(hoverer)
        if GLOBAL.TUNING.IPDST.takeover and hoverer.hh_hoverer ~= nil then
            hoverer.hh_hoverer:Kill()
            hoverer.hh_hoverer = nil
        end

        ------------------------------------------------------------
        -- 原版悬停文字的压制
        --
        -- 【v1.9.8 重做，之前的做法是个 bug】
        -- 老实现是每帧无条件 `text:Hide()`。它基于一个错误的前提：把
        -- hoverer 那行文字当成"原版的东西"，于是压掉它就只影响原版。
        -- 实际上那一个 Text widget 是整个游戏的**公共显示位**，至少三类
        -- 内容都从这里出去：
        --
        --   1. controls:GetTooltip() —— 任何 widget 调 SetTooltip() 设的提示。
        --      模组自己的界面按钮走的就是这条(《能力勋章》buff 面板的开关按钮
        --      即是，medal_buff_panel.lua:19/29)。本面板对这类内容一无所知，
        --      压掉纯属误伤。
        --   2. playercontroller:GetHoverTextOverride()
        --   3. 左键动作 + 目标显示名 —— 只有这一条与本面板重复(名字在标题里)。
        --
        -- 除了内容来源，Hide() 这个动作本身的副作用也比看上去大：别的模组
        -- 在这条链路上挂了功能，Hide 等于替它们宣布"鼠标离开了"。两个实例：
        --   ·《能力勋章》包了 text.Hide，在里面撤掉"范围圈"特效
        --     (medal_hook.lua:5361-5370)；我们每帧 Hide，它每帧撤，范围圈
        --     永远不出现。
        --   ·《Insight》的 OnUpdate 里写着
        --     `if not self.text.shown then self.insightText:SetString(nil) end`
        --     (uichanges/hoverer.lua:241-243)——我们把 text 藏了，它自己那
        --     整块信息面板会被一起清空。
        --
        -- 所以判据换成一句话：**只有本面板自己正显示着的时候才压**。
        -- 面板显示 ⟺ 悬停的是世界实体或物品栏物品 ⟺ 正好是第 3 类内容、
        -- 也正好是唯一重复的那一类。悬停模组界面、制作栏、地图图标时面板
        -- 不显示，我们一个字都不碰。
        -- 失败方向也因此变安全了：任何意外都只会让"面板和原版文字同时出现"
        -- (多一个重复名字)，而不会变成静默吞掉别人的信息。
        --
        -- 手段用 UpdateAlpha 而不是 Hide/SetColour：
        --   · UpdateAlpha 只改 self.colour[4] 再推给引擎(text.lua:79-82)，
        --     保留原版每帧算出来的 RGB(玩家名颜色、潮湿色)，不分配新表；
        --   · shown 保持为真 → 上面两个模组的判定与时序完全不受影响。
        -- 原版每帧会在 SetString 之前重设一次整个颜色(hoverer.lua:120-124)，
        -- 所以压制必须每帧执行一次；这与原版自身的开销同量级。
        --
        -- 【每帧开销】判定只有一次表字段读取加一次布尔判断。面板引用**懒解析
        -- 一次即缓存**，绝不每帧去走 owner.HUD.controls.ipdst_panel 那三级索引
        -- ——hoverer 是在 controls 构造函数内部建的(controls.lua:280)，比我们
        -- 挂 ipdst_panel 的 controls postconstruct 更早，所以这里当场取不到，
        -- 只能推迟到运行时首次解析。面板没显示时整段不执行，零开销。
        ------------------------------------------------------------
        --【边界】这是挂在原版 hoverer 每帧回调上的一段外来代码。
        --原版那部分出错不归我们管(照常抛)，但我们自己这几行绝不能
        --成为崩溃源——单独套 Guard，坏了就是"这一帧没压住文字"。
        local hide_breaker = DIAG.MakeBreaker("原版悬停文字压制", 30)

        --压制状态。只在"显示↔不显示"翻转的那一帧动手还原，常态不进这段。
        local dimmed = false

        --【悬停动作关掉时不压】原版那行文字的内容是"动作 + 名字"；面板接管了
        --动作显示才有资格压它。用户把 ipdst_actions 关掉后面板不再显示动作，
        --再压原版就是两边都看不到动作提示——那不是"去重"，是把信息吞了。
        --此时让原版文字照常显示，面板只多一个重复的名字，无害。
        local hide_actions_off = not GLOBAL.TUNING.IPDST.actions

        --【《深埋之下》宝藏袋的彩虹字】它悬停宝藏袋/宝藏保险箱时(rainbowtext.lua)
        --把原版 text 藏起来，另在 hoverer 下挂一个彩虹字 Text，内容原样抄 text——
        --我们只压 text/secondarytext，压不到它，于是面板与那行彩虹字同时出现
        --(玩家反馈的"重复 UI")。只针对它处理，不做通用判断。
        --识别：它的 RainbowText 类是对方模组环境里的局部，取不到，只能认实例上的
        --特征——有 SetRainbow 方法、带布尔字段 rainbow(rainbowtext.lua:19-38)。
        --【用 Hide 不用 UpdateAlpha】彩虹字自己每帧 SetColour(r,g,b,1) 重设不透明度，
        --与我们谁先谁后不定，改透明度会闪。我们只藏、从不 Show；面板一收起就不再
        --动它，对方下一帧照常显示。
        --【必须跑在它之后】《深埋之下》priority=-9999999 比我们(-100)后加载，
        --它对 OnUpdate 的包装在我们外层：每帧是 原版→我们→它，它在我们之后才 Show
        --彩虹字。所以这一步不能放在我们这层，而是在运行起来后的第一帧，把当时
        --最外层的 OnUpdate 再包一层(见 InstallOuter)，同一帧内对方先显、我们后藏，
        --画面上不出现。没开《深埋之下》(没有它的 BWBAPI 全局)就不装。
        local function HideBeneathRainbow(w)
            local children = w.children
            if type(children) ~= "table" then return end
            for child in pairs(children) do
                if child ~= w.text and child ~= w.secondarytext and child.shown
                    and type(child.SetRainbow) == "function" and type(child.rainbow) == "boolean"
                    and type(child.Hide) == "function" then
                    child:Hide()
                end
            end
        end

        local function DimVanilla(w)
            if hide_actions_off then return end
            --面板引用：首次解析后缓存，之后每帧就是一次字段读取
            local panel = w.ipdst_panel
            if panel == nil then
                local hud = w.owner ~= nil and w.owner.HUD or nil
                local controls = hud ~= nil and hud.controls or nil
                panel = controls ~= nil and controls.ipdst_panel or nil
                if panel == nil then
                    return      --面板还没挂上(开局头几帧)：什么都不做
                end
                w.ipdst_panel = panel
            end

            if panel.shown then
                --UpdateAlpha 会写 self.colour[4]，colour 为 nil 时会抛错。
                --Text 构造时一定会初始化它，这里只是不给意外留口子。
                if w.text ~= nil and w.text.shown and w.text.colour ~= nil then
                    w.text:UpdateAlpha(0)
                end
                if w.secondarytext ~= nil and w.secondarytext.shown
                    and w.secondarytext.colour ~= nil then
                    w.secondarytext:UpdateAlpha(0)
                end
                dimmed = true
            elseif dimmed then
                --还原。原版下一帧本来也会重设颜色，但它只在真正调
                --SetString 的那些帧才设(hoverer.lua:114-127 有一帧的跳过分支)，
                --不显式还原的话会残留一帧透明字——正是老版本"文字粘住"那类
                --现象的成因，不留这个口子。
                if w.text ~= nil and w.text.colour ~= nil then
                    w.text:UpdateAlpha(1)
                end
                if w.secondarytext ~= nil and w.secondarytext.colour ~= nil then
                    w.secondarytext:UpdateAlpha(1)
                end
                dimmed = false
            end
        end

        --彩虹字的压制要在《深埋之下》的包装之后执行(理由见 HideBeneathRainbow 上方)。
        --运行起来后的第一帧才装：那时所有模组的 postconstruct 都已跑完，
        --w.OnUpdate 就是最外层。只装一次；没开《深埋之下》就什么都不装。
        local standin_breaker = DIAG.MakeBreaker("深埋之下彩虹字压制", 30)
        local outer_installed = false
        local function OuterStep(w)
            local panel = w.ipdst_panel
            if panel ~= nil and panel.shown then
                HideBeneathRainbow(w)
            end
        end
        local function InstallOuter(w)
            if outer_installed or hide_actions_off then return end
            outer_installed = true
            if type(GLOBAL.rawget(GLOBAL, "BWBAPI")) ~= "table" then return end
            local chain = w.OnUpdate
            if type(chain) ~= "function" then return end
            w.OnUpdate = function(self, ...)
                chain(self, ...)
                standin_breaker(OuterStep, self)
            end
        end

        local oldOnUpdate = hoverer.OnUpdate
        hoverer.OnUpdate = function(w, ...)
            oldOnUpdate(w, ...)
            hide_breaker(DimVanilla, w)
            if not outer_installed then hide_breaker(InstallOuter, w) end
        end
    end)

end

--启动横幅：无条件打一行。
--【为什么不再只在诊断模式下打】崩溃诊断类模组是按日志归因的，
--日志里必须先有"本模组存在且版本是多少"这条锚点，否则出问题时
--没人(也没工具)能确认现场装的是哪一版。一行开销可以忽略。
DIAG.Notice("启动", "已加载")

--世界信息：服务端采集 + RPC/JSON 应答(悬停时钟时请求)
modimport("main/ipdst_worldinfo")
--实体信息：面板上除附魔词条外的每一行都出自这里
modimport("main/ipdst_entityinfo")
--狩猎辅助足迹：调查时一次性连接下一处线索；不常驻扫描、不修改原版狩猎状态
if GLOBAL.TUNING.IPDST.hunttrail then
    modimport("main/ipdst_hunttrail")
end
--内容模组适配统一放在核心采集器之后：它们只经 IPDST_API 追加自己负责的行，
--共享现有 IPDST_PANEL 实体应答，不互调、不另建 RPC。
--
--除女武神历史钩子必须在 prefab 创建前登记之外，显示适配不再无条件 modimport：
--等所有模组 modmain 执行完毕，按对方明确的握手位检测，只有启用的模组才解析
--对应文件、创建闭包并注册 provider。未启用适配连一次悬停外的常驻函数都没有；
--单份适配顶层加载失败也由 Guard 隔离，不会拖垮核心面板和其他适配。
DIAG.Guard("适配加载:能力勋章历史", modimport, "main/ipdst_medal_history")

local function HasTableGlobal(name)
    return type(GLOBAL.rawget(GLOBAL, name)) == "table"
end

local ADAPTERS = {
    {
        label = "能力勋章", path = "main/ipdst_medal",
        enabled = function() return GLOBAL.TUNING.FUNCTIONAL_MEDAL_IS_OPEN == true end,
    },
    {
        label = "棱镜", path = "main/ipdst_legion",
        enabled = function()
            local panelcfg = GLOBAL.TUNING.IPDST
            return (type(panelcfg) ~= "table" or panelcfg.legioninfo ~= false)
                and GLOBAL.TUNING.mod_legion_enabled == true
        end,
    },
    {
        label = "永不妥协", path = "main/ipdst_uncompromising",
        enabled = function()
            local dstu = GLOBAL.TUNING.DSTU
            return type(dstu) == "table" and type(dstu.MODROOT) == "string"
                and dstu.MODROOT ~= ""
        end,
    },
    {
        label = "IA Core共享", path = "main/ipdst_islandadventures",
        --IA_CONFIG 是 IA Core 自己的握手位：只装核心、普通世界开船的装法也要适配
        enabled = function()
            return HasTableGlobal("IA_SW_CONFIG") or HasTableGlobal("PL_CONFIG")
                or HasTableGlobal("IA_CONFIG")
        end,
    },
    {
        label = "云霄国度", path = "main/ipdst_abovetheclouds",
        enabled = function() return HasTableGlobal("PL_CONFIG") end,
    },
    {
        label = "樱花林", path = "main/ipdst_cherryforest",
        enabled = function() return type(GLOBAL.TUNING.CHERRYFOREST_DIFFICULTY) == "number" end,
    },
    {
        label = "田园物语", path = "main/ipdst_storyoffarm",
        enabled = function()
            local names = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.NAMES or nil
            return type(GLOBAL.TUNING.JT_HEARTWATERINGCAN_USES) == "number"
                and type(names) == "table" and names.JT_SELLBOX ~= nil
        end,
    },
    {
        label = "深埋之下", path = "main/ipdst_beneath",
        enabled = function() return HasTableGlobal("BWBAPI") end,
    },
    {
        --登仙的加载器在它 modmain 的明文段里执行
        --  local e=_G or GLOBAL; ... e.daxsg_tn=e.tonumber
        --这是那层加密外壳里少数几个稳定可见的标志。它 priority = -10，
        --比本模组(-100)先加载，所以 AddSimPostInit 时这个全局一定已经在了。
        label = "登仙", path = "main/ipdst_dengxian",
        enabled = function() return GLOBAL.rawget(GLOBAL, "daxsg_tn") ~= nil end,
    },
    {
        --Dehydrated 的 constants.lua 无条件把 WATERTYPE 挂到 _G，tuning.lua 把
        --HYDRATION_* 整批并进 TUNING。两者一起判：单看 WATERTYPE 这个名字太
        --通用，配上它自己的字面量与一个 HYDRATION 键才不会跟别的模组撞车。
        --【注意】不要拿 TUNING.IS_ENABLE_THIRST 当握手位——那是"口渴玩法开不开"
        --的配置，关掉时模组仍在，水位/酿造/制盐那些照样该显示。
        label = "Dehydrated", path = "main/ipdst_dehydrated",
        enabled = function()
            local watertype = GLOBAL.rawget(GLOBAL, "WATERTYPE")
            return type(watertype) == "table" and watertype.CLEAN == "water_clean"
                and type(GLOBAL.TUNING.HYDRATION_SMALLTINY) == "number"
        end,
    },
}

----------------------------------------------------------------
-- 面板开关快捷键。
--
-- 【只在有输入的那一端注册】TheInput 在专用服务器上也存在，但那边没有
-- 按键事件，注册了也永远不触发；判 TheNet:GetIsServer() 会把主机玩家
-- (既是服务端又是客户端)一起挡掉，所以只判 TheInput 本身。
-- 【按键名转键码】配置存的是 "KEY_F6" 这种名字，键码是游戏环境的全局
-- (constants.lua 的 KEY_* 表)，模组沙盒里要走 GLOBAL 取；取不到就不注册，
-- 绝不拿 nil 去调 AddKeyDownHandler。
-- 【开关只改一个布尔】真正的停请求在 ipdst_panel 的 DoUpdate 里：
-- 关掉时它直接 Clear 并返回，连 RPC 都不发。
----------------------------------------------------------------
--【读本机设置】第二个参数 true = 取客户端自己的配置(modutil.lua:34-55：先取
--_CLIENT 文件里存的值，没有再退回本机普通配置，再退回默认)。不带它读到的是
--服务器下发的值，玩家自己设的键永远不生效。见 modinfo 里 ipdst_togglekey 的说明。
local togglekey = GetModConfigData("ipdst_togglekey", true)
if togglekey == nil then togglekey = false end
if type(togglekey) == "string" and GLOBAL.TheInput ~= nil
    and GLOBAL.TheInput.AddKeyDownHandler ~= nil then
    local code = GLOBAL.rawget(GLOBAL, togglekey)
    if type(code) == "number" then
        GLOBAL.TheInput:AddKeyDownHandler(code, function()
            --正在打字时不抢键。判据是 TheFrontEnd.textProcessorWidget
            --(frontend.lua:1176-1190)：聊天框(chatinputscreen.lua:258)、
            --控制台(consolescreen.lua:301)、写字牌(writeablewidget.lua:128)
            --进入编辑时都会置上它，退出编辑与 PopScreen 会清掉。
            --【够不着的】改键界面不走 TextEdit(optionsscreen.lua:987 直接调
            --TheInputProxy:MapControl)，那边按 F 键仍会翻转本开关——不过那时
            --面板本来也不在世界里，无害，不值得为它再加一层界面判定。
            local tfe = GLOBAL.TheFrontEnd
            if tfe ~= nil and tfe.textProcessorWidget ~= nil then return end
            --【为什么要判类型】events.lua:42-49 派发按键回调时是裸调、没有
            --pcall，这里抛一次异常就会顺着原版输入链路冒上去。TUNING.IPDST
            --是本模组自己建的表，正常一定在，判一下只是不给别的模组留口子。
            local cfg = GLOBAL.TUNING.IPDST
            if type(cfg) == "table" then
                cfg.off = not cfg.off
            end
        end)
    end
end

AddSimPostInit(function()
    for _, adapter in ipairs(ADAPTERS) do
        local ok, enabled = DIAG.Guard("适配检测:" .. adapter.label, adapter.enabled)
        if ok and enabled == true then
            DIAG.Guard("适配加载:" .. adapter.label, modimport, adapter.path)
        end
    end

end)
