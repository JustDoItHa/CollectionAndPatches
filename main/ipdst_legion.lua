----
--- 《棱镜》(workshop-1392778117) 适配层
---
--- 【为什么单独一个文件】与 main/ipdst_medal.lua 的边界相同：这里只读棱镜
--- 实体上的字段/组件，再翻成本面板的行；不把第三方机制塞进本模组的通用采集器。
--- 棱镜不在场或配置关闭时整份适配不注册回调。
---
--- 【全部走 IPDST_API】本文件注册一个实体行回调与一个客户端行回调，不直接调用
--- ipdst_entityinfo 的内部 add，也不接管能力勋章等其他适配。各份内容模组适配共享
--- 同一份分组、颜色、排序、错误隔离与应答契约，同时启用时只是依次追加各自的行。
---
--- 【加载顺序】棱镜 priority = -345，本模组 = -100，所以棱镜在本模组之后加载。
--- modmain 等到 SimPostInit，通过它明确提供给其他模组的
--- TUNING.mod_legion_enabled 握手位确认后才载入本文件；这里不 require 它的
--- 私有脚本，只调用已经挂到实体上的函数。
---
--- 【两端的分工，与棱镜自己保持一致】棱镜把 mouseinfo 明确分了端：fn_getdata
--- 在服务端取数、fn_dealdata 只在客户端把数据翻成本地化文本。本文件照此划线——
--- 那批文本走客户端回调(只读它已同步到本端的 mouseinfo_l)，其余私有组件读数
--- 走服务端实体回调，复用现有的 IPDST_PANEL 应答。两条路都不新增网络通道。
--- 通用 weapon/armor/fueled/planar 等仍由 ipdst_entityinfo 负责，避免重复行。
----

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime, PrefabName = U.FmtNumber, U.FmtTime, U.PrefabName
local TaskRemaining = U.TaskRemaining

local API = GLOBAL.IPDST_API
if API == nil then return end

--配置在本文件 modimport 前已经写入 TUNING.IPDST。关闭时直接不注册 provider，
--比让每次实体请求/客户端轮询都进来再判断更轻，也保证不会触发棱镜的 RPC。
local panelcfg = GLOBAL.TUNING ~= nil and GLOBAL.TUNING.IPDST or nil
if type(panelcfg) == "table" and panelcfg.legioninfo == false then
    DIAG.Notice(_L"棱镜适配", _L"已由模组配置关闭；未注册实体与客户端回调")
    return
end

--与 MedalOn 一样每次采集现查，不缓存跨世界状态。这个字段在棱镜原码中的注释
--就是“方便别的mod做判定”，比按工坊目录名查询 KnownModIndex 稳定。
local function LegionOn()
    return GLOBAL.TUNING.mod_legion_enabled == true
end

--本函数现在跑在客户端(见下面的 mouseinfo 说明)，那边 target.components 是空的，
--所以判据必须落在标签与 replica 上。components 分支保留着，纯粹是为了这个
--函数万一被服务端一侧复用时结果一致，不是给客户端用的。
local function DetailGroup(target)
    local c = target.components or {}
    local r = target.replica or {}
    --客户端没有 components，子圭·育(siving_turn)只能靠它的 genetrans 标签认
    --(siving_related.lua:832)，否则它的行会整体落到 world 组。
    if c.perennialcrop ~= nil or c.perennialcrop2 ~= nil or c.genetrans ~= nil
        or target:HasTag("crop2_legion") or target:HasTag("plant")
        or target:HasTag("genetrans") then
        return "farm", "farm"
    end
    --"_equippable" 是 equippable replica 自己挂的标签，两端都在
    if c.equippable ~= nil or r.equippable ~= nil or target:HasTag("_equippable") then
        return "gear", "resource"
    end
    return "world", "resource"
end

--与能力勋章的自由文本入口使用同一条排版规则：只有短前缀进入前缀列；
--长标题或完整句子保持为无前缀正文，避免把面板的值列整体推得过窄。
local PREFIX_MAX = 6

local function EmitText(target, value, add)
    if type(value) ~= "string" or value == "" then return end
    -- 棱镜的消化物清单会在第三方物品确实没有注册名称时写入这个引擎哨兵。
    -- 此处没有对应 prefab 可供反查，只把错误字样诚实地本地化，不伪造名称。
    --gsub 即使一次都没匹配也会重建整个结果字符串；这条路每 0.2 秒跑一次。
    --先用 plain find 探一下，不匹配就连拷贝都省了。
    if value:find("MISSING NAME", 1, true) then
        value = value:gsub("MISSING NAME", _L"未命名物品")
    end
    local group, sem = DetailGroup(target)
    for line in string.gmatch(value .. "\n", "([^\r\n]*)[\r\n]+") do
        line = U.Trim(line)
        if line ~= "" then
            local prefix, text = U.SplitInfoPrefix(line)
            if prefix ~= nil and text ~= nil and U.DisplayWidth(prefix) <= PREFIX_MAX then
                add(U.Trim(prefix), U.Trim(text), sem, group)
            else
                add("", line, sem, group)
            end
        end
    end
end

----------------------------------------------------------------
-- mouseinfo 文本：只在客户端产出
--
-- 【为什么不能放服务端】棱镜把这套东西明确分了端：fn_getdata
-- 在服务端取数(datafix_legion.lua:3301)，fn_dealdata 只在客户端的 RPC handler
-- 里把原始数据翻成文本(datafix_legion.lua:3233)。它同时带 strings_chinese 与
-- strings_english，用哪一份取决于执行端的 locale——所以在服务端调 fn_dealdata，
-- 专用服务器的 locale 与玩家不一致时，这批文本会整体出成服务器的语言，
-- 而且静默无提示。旧实现还顺带把它的取数频率放大了一个量级(见下)。
--
-- 客户端手里材料是齐的：InitMouseInfo 在 prefab 的公共段调用，位置在
-- `if not TheWorld.ismastersim then return inst end` 之前，所以 mouseinfo_l
-- 连同 fn_dealdata / limitedtime 在客户端本来就存在；.dd 是棱镜的 RPC 送来的
-- 原始数据，.str 是它已经渲染好的成品。优先用成品，没有就拿 .dd 现渲染一份。
----------------------------------------------------------------

--棱镜自己的取数预算：客户端间隔 CONFIGS_LEGION.MOUSEINFO(默认1秒)、每个对象
--另有 limitedtime、同一目标累计 21 次封顶(datafix_legion.lua:3340-3347)。
--旧实现把这三条一起换成了面板的 0.3 秒实体节流。当前棱镜 7.6.5 有 23 个
--注册点，其中 14 个另设 limitedtime；这里统一尊重每个实体实际携带的值。
--计数按"当前正看着的那个对象"累计并在换对象时归零，与棱镜 LogMouseTarget
--里 `if dd.ent ~= target then dd.count = 0 end` 的语义一致。按实体永久累计
--会比它更严：同一个物体看够 21 次之后就再也不刷新了。
local NUDGE_MAX = 21
local nudge_target, nudge_count = nil, 0
local nudge_last = nil      --本端上次发请求的时刻，对应它的 ThePlayer.mouseinfo_l_time

local function MouseInfoPeriod()
    local cfg = GLOBAL.rawget(GLOBAL, "CONFIGS_LEGION")
    local v = type(cfg) == "table" and cfg.MOUSEINFO or nil
    return type(v) == "number" and v or 0
end

--棱镜的取数由它自己的两个钩子驱动(itemtile.GetDescriptionString 管物品栏、
--playercontroller.GetLeftMouseAction 管世界实体)，但整块受另一个开关
--CONFIGS_LEGION.MOUSEINFOCLIENT 控制：开启时只消费它已经取好的数据；关闭时
--才在节流允许下补发它自己的 GetMouseInfo，不新建通道也不改它的 handler。
local function NudgeMouseInfo(target, info)
    local period = MouseInfoPeriod()
    if period <= 0 then return end          --玩家把这项功能整个关了，照办
    local cfg = GLOBAL.rawget(GLOBAL, "CONFIGS_LEGION")
    if type(cfg) == "table" and cfg.MOUSEINFOCLIENT == true then
        return --棱镜自己的悬停取数正在工作，只消费它已经同步好的 .str/.dd
    end
    if nudge_count >= NUDGE_MAX then return end
    local now = U.GetTime()
    if nudge_last ~= nil and now - nudge_last < period then return end
    local limit = type(info.limitedtime) == "number" and info.limitedtime or 0
    if type(info.lasttime) == "number"
        and now - info.lasttime < math.max(period, limit) then return end
    --照 ipdst_panel 的惯例逐层查 MOD_RPC：GetModRPC 在命名空间不存在时
    --会索引 nil 报错(networkclientrpc.lua:1968)
    local ns = GLOBAL.MOD_RPC ~= nil and GLOBAL.MOD_RPC["LegionMsg"] or nil
    local rpc = ns ~= nil and ns["GetMouseInfo"] or nil
    if rpc == nil then return end
    nudge_count, info.lasttime, nudge_last = nudge_count + 1, now, now
    SendModRPCToServer(rpc, target)
end

local function EmitMouseInfo(target, add)
    local info = target.mouseinfo_l
    if type(info) ~= "table" then return false end
    --原生显示关闭时按节流催一次，否则只消费棱镜原生调度已经同步的数据。
    NudgeMouseInfo(target, info)
    --成品优先，它就是棱镜在本端渲染的那一份，语言与它自己的界面完全一致
    local text = (type(info.str) == "string" and info.str ~= "") and info.str or nil
    if text == nil and type(info.fn_dealdata) == "function" and info.dd ~= nil then
        local ok, value = GLOBAL.pcall(info.fn_dealdata, target, info.dd)
        text = (ok and type(value) == "string" and value ~= "") and value or nil
    end
    if text == nil then return false end
    EmitText(target, text, add)
    return true
end

--legion_namedetail 有两种形态：plants_legion/moonlight_legion 那批直接挂纯字符串，
--而走 mouseinfo 的实体挂的是 pas.NameDetailFn，它 `return inst.mouseinfo_l.str`。
--.str 只在客户端的 RPC handler 里被写入，所以这个回退路径也必须待在客户端；
--放在服务端时对后一批实体恒为 nil，等于白写。
local function EmitStaticDetail(target, add)
    local detail = target.legion_namedetail
    if detail == nil then return end
    if type(detail) == "function" then
        local ok, value = GLOBAL.pcall(detail, target)
        detail = ok and value or nil
    end
    EmitText(target, detail, add)
end

local function EmitFeather(target, player, add)
    if target.prefab ~= "siving_feather_real"
        and target.prefab ~= "siving_feather_fake" then return end
    local cfg = GLOBAL.rawget(GLOBAL, "CONFIGS_LEGION") or {}
    local maxthrows = type(cfg.SIVFEATHROWEDNUM) == "number" and cfg.SIVFEATHROWEDNUM or 5
    --耗血：真羽 = 配置 SIVFEAHEALTHCOST(默认 1.5)，绒羽 = 真羽的一半
    --(euip_hand_legion.lua:1770-1771，施法时按 _isreal 二选一，:1877-1881)。
    --以前绒羽写死 3、还去读一个并不存在的 target.fea_hpcost，报成了真实值的四倍。
    local base = type(cfg.SIVFEAHEALTHCOST) == "number" and cfg.SIVFEAHEALTHCOST or 1.5
    local hp = target.prefab == "siving_feather_real" and base or base / 2
    --棱镜施法时会按使用者当前的御血减耗再结算，面板同样展示当前值。
    local reducer = player ~= nil and player.siv_blood_l_reducer_v or nil
    if type(reducer) == "number" and reducer > 0 then
        hp = reducer >= 1 and 0 or hp * (1 - reducer)
    end
    --技能名照它自己的字符串表：STRINGS 里 FEATHERTHROW = "羽刃分掷"(strings_chinese.lua:6389)
    add(_L"羽刃分掷:", string.format(_L"最多%d枚 每枚耗血%s", maxthrows, FmtNumber(hp)),
        "magic", "gear", { order = 20 })
end

--判据用 time_start 而不是"组件在不在"：StartCharge/StopCharge 成对维护它，
--棱镜自己的 LongUpdate 里就写着「time_start 代表充能中」。只看组件在场会给
--已经 StopCharge 的电池也报一行"自动充能"，说的是它并没有在做的事。
--task 只用来算下一跳：OnEntitySleep 会取消 task 但不停充能，所以休眠的建筑
--仍然是充能中，只是这一刻算不出下次时间。
local function EmitBattery(c, add)
    local battery = c.batterylegion
    if battery == nil or c.fueled == nil then return end
    if type(battery.time_start) ~= "number" then return end
    local period = type(battery.charge_period) == "number" and battery.charge_period or 120
    local value = type(battery.charge_value) == "number" and battery.charge_value or 2.5
    local text = string.format(_L"每%s +%s能量", FmtTime(period), FmtNumber(value))
    local left = TaskRemaining(battery.task)
    if left ~= nil and left > 0 then text = text .. _L" (下次" .. FmtTime(left) .. ")" end
    add(_L"自动充能:", text, "resource", "gear")
end

local function EmitShield(c, add)
    local shield = c.shieldlegion
    if shield == nil then return end
    local window = type(shield.delta) == "number" and shield.delta or nil
    local text = window ~= nil and (FmtNumber(window) .. _L"秒判定") or _L"可盾反"
    if type(shield.time_charge) == "number" and shield.time_charge > 0 then
        text = text .. _L" 冷却" .. FmtTime(shield.time_charge)
    end
    if type(shield.time_change) == "number" and shield.time_change > 0 then
        text = text .. _L" 换盾" .. FmtTime(shield.time_change)
    end
    if type(shield.armormult_success) == "number"
        and math.abs(shield.armormult_success - 1) > 0.005 then
        text = text .. string.format(_L" 成功时耐久损耗%.0f%%", shield.armormult_success * 100)
    end
    add(_L"盾反:", text, "defense", "combat")
end

local function EmitProblemSkin(c, add)
    local skin = c.skinedlegion ~= nil and c.skinedlegion.problemskin or nil
    if skin == nil then return end
    local name = GLOBAL.STRINGS.SKIN_NAMES ~= nil and GLOBAL.STRINGS.SKIN_NAMES[skin] or nil
    add(_L"皮肤失效:", name or tostring(skin), "warn", "world")
end

local function EmitScabbard(c, add)
    local scabbard = c.swordscabbard
    local record = scabbard ~= nil and scabbard.sworddata or nil
    if type(record) == "table" and record.prefab ~= nil then
        add(_L"剑鞘内:", PrefabName(record.prefab), "resource", "gear")
    end
    local care = scabbard ~= nil and scabbard.time or nil
    if type(care) == "table" then
        local elapsed = type(care.now) == "number" and care.now or 0
        if type(care.start) == "number" then
            elapsed = elapsed + math.max(0, U.GetTime() - care.start)
        end
        add(_L"剑鞘养护:", _L"已" .. FmtTime(elapsed), "resource", "gear")
    end
    if c.emptyscabbardlegion ~= nil then
        add("", _L"剑鞘空，可收纳适配武器", "resource", "gear")
    end
end

local function EmitPlantable(c, add)
    local plantable = c.plantablelegion
    if plantable == nil then return end
    local plants = {}
    if plantable.plant ~= nil then table.insert(plants, PrefabName(plantable.plant)) end
    if plantable.plant2 ~= nil and plantable.plant2 ~= plantable.plant then
        table.insert(plants, PrefabName(plantable.plant2))
    end
    if #plants > 0 then
        add(_L"可种植:", table.concat(plants, " / "), "farm", "farm")
    end
end

local function EmitUpgradeKit(c, add)
    local kit = c.upgradekit
    if kit == nil or type(kit.data) ~= "table" then return end
    local parts = {}
    for prefab, data in pairs(kit.data) do
        if type(data) == "table" and data.prefabresult ~= nil then
            table.insert(parts, PrefabName(prefab) .. "→" .. PrefabName(data.prefabresult))
        end
    end
    table.sort(parts)
    if #parts > 0 then add(_L"可升级:", table.concat(parts, " "), "resource", "craft") end
end

--【分母 4 的出处】棱镜 prefabs/moonlight_legion.lua:943 `pas.count_rf_max = 4`，
--它自己算百分比也是 `_count / pas.count_rf_max`(同文件 952/1106)，且 SetCount 会
--`math.clamp(value, 0, pas.count_rf_max)`，所以 4 是真实上限、不是我们猜的。
--【为什么只能写死】pas 是那个文件里的 `local pas = {}`(第5行)，没挂到任何全局或
--组件上，运行时取不到——这是唯一能做的。若棱镜将来改了这个常数，这里要跟着改。
local function EmitRefractedMoonlight(target, c, add)
    if c.z_refractedmoonlight == nil then return end
    if type(target._count) == "number" then
        --两个状态名都取自模组自己的表(strings_chinese.lua:6640 NAMEDETAIL_L.WORLDSWORD_WAXED
        --= {"反抗热涌","月耀涌动","普通"}，代码按 _revolt_l 取第 2/3 项)
        local state = target._revolt_l and _L"月耀涌动" or _L"普通"
        add(_L"月能:", string.format("%s/4 (%s)", FmtNumber(target._count), state),
            "magic", "gear", { order = 20 })
    end
end

--客户端行：mouseinfo 与名称细节。两者都只依赖棱镜已经同步到本端的
--mouseinfo_l / legion_namedetail，不读服务端组件，也不过本面板的网络通道。
local function ClientInfo(target, add)
    --HasTag 守卫与其余几份适配一致：DetailGroup 要用标签分组，
    --拿不到 HasTag 的东西不该走进来。
    if target == nil or target.HasTag == nil then return end
    --棱镜原生 LogMouseTarget 会在任何悬停对象变化时重置 21 次预算，不要求
    --新对象也带 mouseinfo_l。放在 EmitMouseInfo 外层才能与它完全一致。
    if nudge_target ~= target then nudge_target, nudge_count = target, 0 end
    if not EmitMouseInfo(target, add) then EmitStaticDetail(target, add) end
end

----------------------------------------------------------------
-- 棱镜那两个同名开关的实际状态，注册时打进日志。
--
-- 【为什么要打】两个开关都叫「鼠标悬停展示特殊信息」，都不在本模组的设置里，
-- 而它们决定的是完全不同的事。玩家关错一个，现象都是"棱镜的信息不显示"，
-- 光看面板分不出是哪一种，也分不出是不是本模组的 bug。
--
--   · CONFIGS_LEGION.MOUSEINFO —— 棱镜模组配置页里的那一项，服务器设置，
--     选项含"关闭该功能"(0)。它管的是**数据的产生**：tools_legion.lua 的
--     InitMouseInfo 开头就按它早退，为 0 时那 23 个 prefab 上的 mouseinfo_l
--     与 legion_namedetail 两端都不会被创建。此时谁也变不出数据来，本适配的
--     透传通道无米下锅，而且这项由服务器定，客户端改不了。
--
--   · CONFIGS_LEGION.MOUSEINFOCLIENT —— 游戏内「审视自我 → 棱镜客户端设置」
--     里的复选框(postinit_legion.lua 把这个按钮挂在 playerinfopopupscreen 上)，
--     客户端设置。它只管棱镜自己取数与显示。勾着时本适配直接消费它取好的
--     成品，最快；取消勾选则退到 NudgeMouseInfo 自行补发请求，要多等一个来回。
--
-- 【建议保持两个都开】棱镜自己那行字不会和面板打架：它只有两个出口——
-- GetDisplayName 追加(本模组 GetTargetName 对带棱镜详情的实体只取首行)、
-- 以及原版 hoverer 那行文字(面板显示时被 modmain 压成透明)。所以开着它
-- 既不会重复，还省掉本适配自己催取数的那一跳。
----------------------------------------------------------------
local function NoticeSwitches()
    local cfg = GLOBAL.rawget(GLOBAL, "CONFIGS_LEGION")
    local period = type(cfg) == "table" and cfg.MOUSEINFO or nil
    if type(period) ~= "number" or period <= 0 then
        DIAG.Notice(_L"棱镜适配", _L"棱镜的世界设置「鼠标悬停展示特殊信息」为关闭，"
            .. _L"其专属信息在服务端与客户端都不存在(子圭装备、异种、打窝饵、"
            .. _L"子圭·育、利川/益矩/崇溟 等)；该项由服务器决定，客户端改不了")
        return
    end
    --下面这项是客户端设置，专服上取到的值没有意义
    if GLOBAL.TheNet:IsDedicated() then return end
    if cfg.MOUSEINFOCLIENT == true then
        DIAG.Notice(_L"棱镜适配", string.format(
            _L"棱镜自身的悬停取数已开启(间隔%s秒)，本适配直接消费其成品",
            tostring(period)))
    else
        DIAG.Notice(_L"棱镜适配", _L"棱镜客户端设置里的「鼠标悬停展示特殊信息」未勾选，"
            .. _L"本适配将自行按它的节流补发取数请求，首次出字会慢一个来回；"
            .. _L"在 审视自我 → 棱镜客户端设置 里勾上即可去掉这一跳")
    end
end

--注册失败(id 重复、字段类型不对)时必须让日志说实话，见 ipdst_medal.lua 的说明
local function RegisterAdapter()
    if not LegionOn() then return end

    local ok, err = API.Register({
        id = "ipdst:legion",
        client = ClientInfo,
        entity = function(target, player, add)
    --性能礼仪与能力勋章适配一致：任意实体都会进入回调，第三方模组不在场时
    --只付出一次 TUNING 读取；不访问组件，也不创建缓存。
    if target == nil then return end
    local c = target.components or {}

    if target:HasTag("fireproof_legion") then
        --附加属性说明：保留"特性:"前缀作强调，但次序沉到本组末尾(70 = 主文件 ORD.NOTE)
        add(_L"特性:", _L"防火", "defense", "world", { order = 70 })
    end

    EmitFeather(target, player, add)
    EmitBattery(c, add)
    EmitShield(c, add)
    EmitProblemSkin(c, add)
    EmitScabbard(c, add)
    EmitPlantable(c, add)
    EmitUpgradeKit(c, add)
    EmitRefractedMoonlight(target, c, add)

    local mode = c.modelegion
    if target.mouseinfo_l == nil and mode ~= nil and type(mode.now) == "number"
        and type(mode.max) == "number" and mode.max > 1 then
        add(_L"模式:", string.format("%d/%d", mode.now, mode.max), "magic", "gear")
    end
        end,
    })

    if ok then
        DIAG.Notice(_L"棱镜适配", _L"检测到棱镜，已按需注册")
        DIAG.Guard(_L"棱镜适配:开关自检", NoticeSwitches)
    else
        DIAG.Report(_L"棱镜适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
