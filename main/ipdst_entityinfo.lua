----
--- 实体动态信息 —— 服务端采集 + RPC/JSON（与世界信息同架构）
---
--- 定位(v1.4.0 起)：本模组唯一的实体数据来源，不再区分"附魔在不在"。
--- 面板上除【附魔-强化】独有的词条/强化/等级/归属之外的每一行都出自这里，
--- 装不装它、覆盖开不开，看到的数值完全一致。选择性吸收 Insight 的信息面
--- (Insight 有210个描述器，全量吸收会让模组笨重)。Collect 内部分节：
---   0. 基础信息 —— 血量/饥饿/漏水与船体损耗/装备/坐骑/容器/主人(含忠诚)/移速(含来源拆解)
---   1. 常规数值 —— 伤害(含持武器)/伤害倍率/骑乘伤害/受伤/武器/弹药/护甲/鞍具/耐久/食用/
---      食物标签/火烤/工具/堆叠/距离腐烂(含陈腐)/包裹/绝缘/治疗/价值
---   2. 状态与产出 —— 淘气值(自己的计数/击杀这只值多少)/食性/烹饪/鱼群/收获/燃料/防水/
---      理智/理智光环/热源冷源/
---      帅气值/体温/潮湿/睡眠/增益/燃烧/作业次数与作业产物/晾晒/生长阶段/成熟/升级/
---      巢穴/驯服/保鲜/堆肥/陷阱/重量/随从数量/暗影等级/特质/随身携带/刷毛
---   2b. 人物专属(分组 char) —— 年龄/护盾/伤害倍率(见 combat)/力量值(带体格)/
---      灵感/变身值(伍迪,带剩余时间)/怪物肉/战斗回复/胡须/开花/羁绊等级/
---      宠物/可用技能点/战歌/灵魂/健身房/哑铃/传送锚点/
---      电量与电路槽与已装电路效果
---      注：伤害倍率与受伤减免归 combat(墙/克劳斯/变身态都用同一套字段)，
---      猪人变身值与小鱼人卡路里归 life(它们是普通生物不是玩家角色)
---   3. 战斗数值 —— 位面伤防(并入普通行)/阵营加成抗性/套装/充能/冷却/格挡/爆炸
---   4. 农业 —— 土壤肥力水分/肥效/作物压力/枯萎/老农田庄稼/孵化/笼中/研制/复活绑定
---   5. 新版本内容(build 739495) —— 好感度/建造材料/地热喷发/温泉
--- 全部字段逐一在 DST 官方源码核实后才写入；新增项按此分节追加。
---
--- 【行文规矩】参考 Insight 的是"该显示哪些信息"，不是它的排版。
---   1. 术语用游戏里的官方中文（理智/位面/暗影/开花/灵感/帅气值…），
---      玩家在游戏其他地方看到的是哪个词，面板就用哪个词。
---   2. 句式是本模组自己的，统一「前缀: 值」，不写整句话。
---      Insight 里那种无前缀的完整句（"治疗 2 个格子内的玩家"、"3 天前刷过"）
---      一律改成有前缀的短行，扫一眼就能对齐着读。
---   3. 单位统一：距离一律「格」（官方内部用的是墙体单位，1 格 = TILE_SCALE，
---      见 FmtTiles）；速率一律「/分」；时长一律走 FmtTime。
---   4. 实际值在前，推导过程放括号（见 FmtActual）。
---
--- 【Lua5.1 陷阱】Lua5.1 在函数常量表超过 255 项之后，会把 (x or 字面量) 这种
--- "带默认值的表达式直接当算术操作数"的写法编错——常量索引超出 RK 编码范围，
--- 而 or 的跳转补丁把寄存器冲掉了，结果恒为 0。DST 跑的就是 Lua5.1，
--- 这不是测试环境的问题。
--- 采集逻辑拆成分节函数之前，Collect 一个函数就有 1098 个常量，整段都在雷区里；
--- 拆完之后最大的一节是 223 个（luac5.1 实测，t_rk.py 每次都重新量），
--- 暂时都在线下。但余量只有三十来个常量，往任何一节里加东西都可能重新越线，
--- 所以规矩不变：凡是要参与 + - * / 的默认值，一律先落到局部变量，
--- 或者把整段搬到文件级的小函数里。
--- t_rk.py 会用 luac5.1 逐函数量真实常量数与 upvalue 数、并扫出违规写法，
--- 改完必须跑一遍。
----

--文案的语言层(scripts/ipdst_i18n.lua)。源码里的中文字面量一律套 _L"…"：
--简中直接原样返回(cur == nil 那一路，不查表)，英文/其它语言查译表，
--查不到也原样返回中文——永远不会显示成空白。
local _L = GLOBAL.require("ipdst_i18n").T

--统一错误上报(scripts/ipdst_diag.lua)。mod 环境下经 GLOBAL.require 取，
--与游戏环境那几个文件用的是同一个实例，限流计数因此是全模组共享的
local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")

--实体自带 ipdst_describe 的熔断器(见 Collect 末尾)。这条路径没有注册环节，
--也就没有"按提供方分别隔离"的条件，只能整条共用一个：连续出错到上限就整条停掉。
--真要稳妥的适配请走 IPDST_API.Register，那边是每个回调各自熔断。
local DESCRIBE_BREAKER = DIAG.MakeBreaker(_L"实体自述(ipdst_describe)", 20)
--一个实体最多允许自述几行，防止第三方无意间刷屏把面板顶满
local DESCRIBE_MAX_ROWS = 8
local U = GLOBAL.require("ipdst_util")
local FmtTime, PrefabName, TaskRemaining = U.FmtTime, U.PrefabName, U.TaskRemaining

local UPDATE_COOLDOWN = 0.3
--内容没变时最长多久无论如何重发一次(秒)。必须小于客户端按 GUID 的备份缓存
--TTL(ipdst_panel 的 ENT_CACHE_TTL = 8)，否则那份缓存过期、本条又不发，
--面板会空一小会儿。见下面"内容没变就不发包"那段。
local RESEND_MAX = 5
--服务端指纹的槽数。与客户端 _ipdst_ent_cache 的 CACHE_MAX 对齐：
--客户端能记住 8 个目标，服务端就得能记住 8 个，否则悬停在重叠实体间
--跳变时两边错位，指纹全程失效。
local SIG_SLOTS = 8

--玩家身上出现过的无名计时器 id(见通用计时器兜底)。只用于"每个 id 报一次"
--的日志去重；键是有限的 timer 名字集合，不会无限增长。
local logged_player_timers = {}
--采集距离上限。单位是世界坐标(墙体单位)，50 换算成地皮是 12.5 格——
--悬停本就限于屏幕内，远拉镜头时屏幕对角大约就是这个量级；
--早期设成 34(=8.5格)会静默拒绝屏幕边缘的目标(v0.22.2 放宽)。
--注意别把这个 50 当成"50 格"，那是四倍。
local MAX_DISTANCE_SQ = 50 * 50

--growable 的 data.name 是内部逻辑键，不会经过 STRINGS 本地化。相同的 short/
--normal/tall 在树、农作物和动物上含义并不相同，因此按实体类别翻译；未知类别和
--未知键仍原样保留，不替没有中文来源的第三方机制擅自命名。
local TREE_STAGE_NAMES = {
    empty = _L"空置", seed = _L"种子", sprout = _L"树苗", sapling = _L"树苗",
    tiny = _L"幼苗", short = _L"幼小", normal = _L"普通", tall = _L"高大", old = _L"老化",
}
local FARM_CROP_STAGE_NAMES = {
    seed = _L"种子", sprout = _L"萌芽", small = _L"小", med = _L"中",
    medium = _L"中", full = _L"已长成", oversized = _L"巨型",
    shiny = _L"巨型", rotten = _L"腐烂", rotting = _L"腐烂",
    oversized_rotten = _L"巨型腐烂", shiny_rotting = _L"巨型腐烂",
}
local WEED_STAGE_NAMES = {
    small = _L"小", med = _L"中", medium = _L"中",
    full = _L"已长成", bolting = _L"抽苔",
}
local MUSSEL_STAGE_NAMES = {
    underwater = _L"水下待插桩", empty = _L"空置", small = _L"少量",
    medium = _L"中量", large = _L"大量",
}
--云霄国度 grass_tall.lua 的 growable 阶段原样写成 short/tall；它只有 plant/
--grass_tall 标签而没有 tree 标签，不能借用上面的树木分支。
local TALL_GRASS_STAGE_NAMES = { short = _L"矮草", tall = _L"高草" }
local PLANT_SIZE_STAGE_NAMES = {
    tiny = _L"微小", short = _L"幼小", normal = _L"普通", tall = _L"高大",
}
--《田园物语-花卉篇》的运行时登记字符串正常情况下会由下方函数优先读取；
--这里仅是专属后备值，避免专服未加载 UI 字符串时重新漏出内部英文键。
local STORY_FARM_STAGE_NAMES = {
    seed = _L"种子", sprout = _L"萌芽", small = _L"小",
    med = _L"中", medium = _L"中",
    full = _L"盛开", bloom = _L"盛开",
    oversized = _L"巨型", shiny = _L"异色",
    rotten = _L"腐烂", rotting = _L"腐烂",
    oversized_rotten = _L"巨型腐烂", shiny_rotting = _L"异色腐烂",
    regrow = _L"再生",
}
local ANIMAL_STAGE_NAMES = {
    baby = _L"幼崽", toddler = _L"幼年", teen = _L"少年", grown = _L"成年",
}
local BIRD_STAGE_NAMES = { small = _L"雏鸟", tall = _L"青年", adult = _L"成年" }
local DEN_STAGE_NAMES = {
    small = _L"小型", med = _L"中型", medium = _L"中型", large = _L"大型", queen = _L"女王阶段",
}
local WHALE_STAGE_NAMES = {
    bloat1 = _L"轻度膨胀", bloat2 = _L"中度膨胀", bloat3 = _L"高度膨胀", explode = _L"爆裂",
}
local BANANA_BUSH_STAGE_NAMES = {
    empty = _L"空株", small = _L"幼小", normal = _L"生长中", tall = _L"成熟",
}
local CHERRY_STATUE_STAGE_NAMES = {
    empty = _L"空置", regrow = _L"恢复中", full = _L"已充能",
}
local LEGION_LEVEL_STAGE_NAMES = {
    lvl0 = _L"0级", lvl1 = _L"1级", lvl2 = _L"2级",
    lvl3 = _L"3级", lvl4 = _L"4级", lvl5 = _L"5级",
}
local FARM_REGISTRY_INDEX = { seed = 1, sprout = 2, small = 3, med = 4 }

--原版农作物登记表已经把阶段显示名放在
--STRINGS.UI.PLANTREGISTRY.PLANT_GROWTH_STAGES；第三方农作物也可以往同一张
--表登记自己的本地化键。《田园物语-花卉篇》正是这样提供“盛开/异色/异色腐烂”。
--优先沿用这套运行时字符串，既尊重当前语言，也让后续新增阶段自然生效。
local function RegisteredPlantStageName(target, name)
    local def = type(target.weed_def) == "table" and target.weed_def
        or type(target.plant_def) == "table" and target.plant_def or nil
    local registry = def ~= nil and def.plantregistryinfo or nil
    if type(registry) ~= "table" then return nil end

    local stageinfo
    if type(target.weed_def) == "table" then
        local growable = target.components ~= nil and target.components.growable or nil
        local stage = growable ~= nil and growable.stage or nil
        stageinfo = type(stage) == "number" and registry[stage] or nil
    elseif name == "full" or name == "rotten" then
        local first, last
        for _, info in ipairs(registry) do
            if type(info) == "table"
                and ((name == "full" and info.fullgrown == true)
                    or (name == "rotten" and info.is_rotten == true)) then
                first = first or info
                last = info
            end
        end
        stageinfo = target.is_oversized == true and last or first
    else
        local index = FARM_REGISTRY_INDEX[name]
        stageinfo = index ~= nil and registry[index] or nil
    end

    local key = type(stageinfo) == "table" and stageinfo.text or nil
    if type(key) ~= "string" or key == "" then return nil end
    local strings = GLOBAL.STRINGS
    local ui = type(strings) == "table" and strings.UI or nil
    local plantregistry = type(ui) == "table" and ui.PLANTREGISTRY or nil
    local stages = type(plantregistry) == "table" and plantregistry.PLANT_GROWTH_STAGES or nil
    local localized = type(stages) == "table" and stages[string.upper(key)] or nil
    return type(localized) == "string" and localized ~= "" and localized or nil
end

local function LocalGrowableStageName(target, name)
    name = tostring(name)
    local prefab = target.prefab
    local registered = RegisteredPlantStageName(target, name)
    if registered ~= nil then return registered end
    if type(prefab) == "string" and string.sub(prefab, 1, 14) == "farm_plant_jt_" then
        return STORY_FARM_STAGE_NAMES[name] or name
    end
    if target:HasTag("weed") or (type(prefab) == "string"
        and string.sub(prefab, 1, 5) == "weed_") then
        return WEED_STAGE_NAMES[name] or name
    end
    if target:HasTag("farm_plant") or target:HasTag("farmplantstress") then
        return FARM_CROP_STAGE_NAMES[name] or name
    end
    if target.prefab == "grass_tall" or target:HasTag("grass_tall") then
        return TALL_GRASS_STAGE_NAMES[name] or name
    end
    if target:HasTag("mussel_farm") then return MUSSEL_STAGE_NAMES[name] or name end
    if prefab == "bananabush" then return BANANA_BUSH_STAGE_NAMES[name] or name end
    if prefab == "babybeefalo" or prefab == "babyox" or prefab == "doydoybaby" then
        return ANIMAL_STAGE_NAMES[name] or name
    end
    if prefab == "smallbird" then return BIRD_STAGE_NAMES[name] or name end
    if prefab == "spiderden" or prefab == "pollenmiteden" then
        return DEN_STAGE_NAMES[name] or name
    end
    if prefab == "whale_carcass_blue" or prefab == "whale_carcass_white" then
        return WHALE_STAGE_NAMES[name] or name
    end
    if prefab == "cherry_foreststatue" then
        return CHERRY_STATUE_STAGE_NAMES[name] or name
    end
    if prefab == "pot_whitewood" or prefab == "siving_derivant" then
        return LEGION_LEVEL_STAGE_NAMES[name] or name
    end
    if target:HasTag("tree") or target:HasTag("winter_tree") then
        return TREE_STAGE_NAMES[name] or name
    end
    if target:HasTag("plant") then return PLANT_SIZE_STAGE_NAMES[name] or name end
    return name
end

--原生农作物的七种压力源(farm_plants.lua)。显示时固定顺序，避免 pairs 导致
--同一株作物的文字来回跳；第三方作物用 AddStressCategory 注册的新类别则排在后面。
--压力检测函数必须以 apply=false 调用：特别是养分检测，这会走 farming_manager 的
--只读检查分支，不消耗土地养分。逐项 pcall，某个模组的自定义检测报错也不会拖垮面板。
local FARM_STRESS_ORDER = {
    "nutrients", "moisture", "killjoys", "family",
    "overcrowding", "season", "happiness", "light",
}
local FARM_STRESS_LABELS = {
    nutrients = _L"养分不足",
    moisture = _L"缺水",
    killjoys = _L"需要除草",
    family = _L"缺少同类",
    overcrowding = _L"种植过密",
    season = _L"季节不适",
    happiness = _L"未照料",
    light = _L"强光",
}

local function FarmStressLabel(name)
    if FARM_STRESS_LABELS[name] ~= nil then return FARM_STRESS_LABELS[name] end
    --《深埋之下》给 Insight 兼容使用同一前缀登记新压力源译名。按约定动态
    --读取，后续测试版若再加类别且继续登记翻译，面板无需追加硬编码分支。
    local strings = GLOBAL.STRINGS
    local bwb = type(strings) == "table" and strings.BWB_Insight or nil
    local localized = type(bwb) == "table"
        and bwb["FARMPLANTSTRESS_CATEGORY_" .. string.upper(tostring(name))] or nil
    return type(localized) == "string" and localized ~= ""
        and localized or tostring(name):gsub("_", " ")
end

local function FarmStressInfo(component, target)
    local stored = type(component.stressors) == "table" and component.stressors or {}
    local tests = type(component.stressors_testfns) == "table" and component.stressors_testfns or {}
    local sources, seen, extra = {}, {}, {}

    local function Test(name)
        if seen[name] or (tests[name] == nil and stored[name] == nil) then return end
        seen[name] = true

        local stressed
        if type(tests[name]) == "function" then
            local ok, value = GLOBAL.pcall(tests[name], component.inst or target, stored[name], false)
            stressed = ok and value == true
        else
            --兼容只公开当前状态、未公开检测函数的第三方组件。
            stressed = stored[name] == true
        end
        if stressed then
            table.insert(sources, FarmStressLabel(name))
        end
    end

    for _, name in ipairs(FARM_STRESS_ORDER) do Test(name) end
    for name in pairs(tests) do
        if not seen[name] then table.insert(extra, name) end
    end
    for name in pairs(stored) do
        if not seen[name] and tests[name] == nil then table.insert(extra, name) end
    end
    table.sort(extra, function(a, b) return tostring(a) < tostring(b) end)
    for _, name in ipairs(extra) do Test(name) end

    --stress_points 是各生长检查点累计的压力，成熟时的最终等级也直接由它计算。
    --这里只做同样的纯计算，不调用 CalcFinalStressState，避免改写组件缓存。
    local points = type(component.stress_points) == "number" and component.stress_points or 0
    local level = points <= 1 and _L"无"
        or points <= 6 and _L"低"
        or points <= 11 and _L"中"
        or _L"高"
    local level_text = string.format(_L"%s（累计%d点）", level, points)
    return level_text, #sources > 0 and table.concat(sources, _L"、") or _L"无",
        #sources, level ~= _L"无"
end

--放在 Collect 外：该函数的常量不能继续挤动 Collect 已超过 RK 索引范围的
--常量表。水壶的 finiteuses 是水量，其余物品仍是耐久。
local function FiniteUsesLabel(target, components)
    return target.HasTag ~= nil and target:HasTag("wateringcan")
        and components.fillable ~= nil and components.wateryprotection ~= nil
        and _L"水量:" or _L"耐久:"
end

--函数是不是模组文件里定义的。游戏自带脚本的 source 是 scripts/...，
--模组的是 ../mods/<模组目录>/...；取不到来源(C 函数等)按游戏自带算。
--(耐久次数与下面 QuietDescription 共用，所以放在文件前部)
local function IsModFn(fn)
    local ok, info = GLOBAL.pcall(GLOBAL.debug.getinfo, fn, "S")
    local src = ok and type(info) == "table" and info.source or nil
    return type(src) == "string" and string.find(src, "mods/", 1, true) ~= nil
end

--耐久数值：保留两位小数(四舍五入)，末尾的 0 去掉。金斧头砍一下是 99.75，
--旧写法 %.0f 取整成 100，砍好几下数字才跳一次。
local function FmtUses(v)
    return (string.format("%.2f", v):gsub("%.?0+$", ""))
end

--耐久按动作的剩余次数，耐久下面单独一行"使用次数: 砍400次 攻击400次"
--(finiteuses.lua:101-114 OnUsedAsItem / weapon.lua:111-119)。
--金质工具总耐久与普通的一样，只是每次扣 1/GOLDENTOOLFACTOR(axe.lua:153)，
--"100/100"看着像能砍 100 次，实际 400 次。每次正好扣 1 也照样显示：耐久与
--次数是两个量，一对照就能看出每次扣多少。
--【哪些算得准(不加"约")】原版扣耐久只有这两条路，参数全是当前真值：
--  · 作业(bufferedaction.lua:30 → EntityScript:OnUsedAsItem → 各组件的 OnUsedAsItem)：
--    consumption[动作] x 查看者 efficientuser:GetMultiplier(动作)
--  · 攻击：attackwear x attackwearmultipliers:Get() x efficientuser(ATTACK)；
--    ignorecombatdurabilityloss 为真时攻击不扣(法杖类)，不出攻击次数
--【哪些算不准(数字前加"约")】
--  只认直接动到"扣多少"的写法：
--  · 作业：有 modifyuseconsumption(使用时现算，排箫/桨等)；实体上除 finiteuses
--    外还有别的组件带 OnUsedAsItem(同一下可能再扣，如 fumaroletool)；
--    finiteuses 的 Use / OnUsedAsItem 被模组改写过
--  · 攻击：finiteuses 的 Use 被模组改写过，或武器的 onattack 回调是模组定义的(可能额外扣)
--  · 两者：efficientuser:GetMultiplier 被模组改写过
--  【不算】Weapon:OnAttack、EntityScript:OnUsedAsItem 这类外层入口被包了一层：
--  常见写法是加完自己的效果再调原函数，扣多少不变(深埋之下给所有武器的
--  OnAttack 加樱花蜂毒就是这样)。把它们也算进来，装了这类模组所有武器都带"约"。
--  REMOVELUNARBUILDUP / TERRAFORM_REMOVE 是 SetConsumption 随 MINE / TERRAFORM
--  自动带上的(finiteuses.lua:29-33)，不单列。
local USE_ACTION_NAMES = {
    CHOP = "砍", MINE = "开采", DIG = "挖", HAMMER = "敲", TERRAFORM = "叉地皮",
    TILL = "耕地", NET = "捕捉", ROW = "划船",
}
local USE_ACTION_SKIP = { REMOVELUNARBUILDUP = true, TERRAFORM_REMOVE = true }

local function UseActionName(action)
    local id = type(action) == "table" and action.id or nil
    if type(id) ~= "string" or USE_ACTION_SKIP[id] then return nil end
    if USE_ACTION_NAMES[id] ~= nil then return _L(USE_ACTION_NAMES[id]) end
    local s = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.ACTIONS ~= nil
        and GLOBAL.STRINGS.ACTIONS[id] or nil
    if type(s) == "table" then s = s.GENERIC end
    return type(s) == "string" and s ~= "" and s or nil
end

--实体上除 finiteuses 之外，还有没有别的组件会在作业时被调 OnUsedAsItem
local function OtherUsedAsItem(c, fu)
    for _, comp in pairs(c) do
        if comp ~= fu and type(comp) == "table" and type(comp.OnUsedAsItem) == "function" then
            return true
        end
    end
    return false
end

local function FiniteUsesCounts(target, c, player)
    local fu = c.finiteuses
    local current = fu.current
    if current <= 0 then return nil end
    local eff = player ~= nil and player.components ~= nil
        and player.components.efficientuser or nil
    local eff_by_mod = eff ~= nil and IsModFn(eff.GetMultiplier)
    local function EffMult(action)
        if eff == nil or eff.GetMultiplier == nil then return 1 end
        local ok, m = GLOBAL.pcall(eff.GetMultiplier, eff, action)
        return ok and type(m) == "number" and m or 1
    end
    local use_by_mod = IsModFn(fu.Use) or eff_by_mod
    local parts = {}
    local function put(name, per, approx)
        if name == nil or type(per) ~= "number" or per <= 0 or per ~= per then return end
        local n = math.ceil(current / per - 1e-6)
        table.insert(parts, string.format(approx and _L"%s约%d次" or _L"%s%d次", name, n))
    end
    if type(fu.consumption) == "table" then
        local work_approx = use_by_mod or fu.modifyuseconsumption ~= nil
            or IsModFn(fu.OnUsedAsItem) or OtherUsedAsItem(c, fu)
        local acts = {}
        for action, per in pairs(fu.consumption) do
            local name = UseActionName(action)
            if name ~= nil and type(per) == "number" then
                table.insert(acts, { name = name, per = per * EffMult(action) })
            end
        end
        --pairs 顺序不定，按名字排，免得每次刷新顺序跳
        table.sort(acts, function(a, b) return a.name < b.name end)
        for _, a in ipairs(acts) do put(a.name, a.per, work_approx) end
    end
    local w = c.weapon
    if w ~= nil and fu.ignorecombatdurabilityloss ~= true then
        local wear = type(w.attackwear) == "number" and w.attackwear or 1
        local list = w.attackwearmultipliers
        if list ~= nil and list.Get ~= nil then
            local ok, m = GLOBAL.pcall(list.Get, list)
            if ok and type(m) == "number" then wear = wear * m end
        end
        local atk = GLOBAL.ACTIONS ~= nil and GLOBAL.ACTIONS.ATTACK or nil
        if atk ~= nil then wear = wear * EffMult(atk) end
        put(_L"攻击", wear, use_by_mod or (w.onattack ~= nil and IsModFn(w.onattack)))
    end
    if #parts == 0 then return nil end
    return table.concat(parts, " ")
end

--耐久行的值："99.75/100"、"99.5/100"、"25/25"：最多两位小数(四舍五入)，
--末尾的 0 和多余的小数点去掉。
local function FiniteUsesText(c)
    return FmtUses(c.finiteuses.current) .. "/" .. FmtUses(c.finiteuses.total)
end

--次数行的值；算不出(没有扣耐久的动作/已用尽/出错)返回 nil
local function FiniteUsesCountText(target, c, player)
    local ok, s = GLOBAL.pcall(FiniteUsesCounts, target, c, player)
    return ok and s or nil
end

--官方内部的距离单位是"墙体单位"，一格 = TILE_SCALE(constants.lua:17，值为4)。
--面板一律换算成格再显示，别把内部单位直接摆给玩家看。
local function FmtTiles(units)
    local tile = GLOBAL.TILE_SCALE or 4
    local v = units / tile
    --整格就不写小数，省得"3.0格"这种读起来发涩
    if math.abs(v - math.floor(v + 0.5)) < 0.005 then
        return string.format(_L"%d格", math.floor(v + 0.5))
    end
    --【括号不能省】gsub 返回 (结果, 替换次数)两个值，不套括号就会把次数一起
    --返回出去；一旦 FmtTiles 被当成某个函数的最后一个实参，那个 1 就会顶到
    --下一个形参上(比如 add 的颜色位)。现在的调用点都不是末位实参，但这是
    --下次加行时踩得到的坑。
    return (string.format(_L"%.2f格", v):gsub(_L"0+格$", _L"格"))
end


--cooking.ingredients 缓存(食物标签行用)。require 结果本就是常驻表，
--缓存引用即可，不必每次采集都 pcall(require) 一遍
local cooking_ing = nil
local kramped_players = nil   --kramped._activeplayers 的缓存(见淘气值块)
local kramped_src = nil       --缓存对应的 GetDebugString(换了就重提)
local function CookingIngredients()
    if cooking_ing == nil then
        local ok, cooking = GLOBAL.pcall(GLOBAL.require, "cooking")
        cooking_ing = (ok and type(cooking) == "table"
            and type(cooking.ingredients) == "table") and cooking.ingredients or {}
    end
    return cooking_ing
end

--配方定义反查：prefab → cooking.recipes 里的配方表(含 oneat_desc/温度等)。
--cooking.recipes 按锅分组(cookpot/portablecookpot/…+模组自定义锅)，
--这里拍平成一张 prefab 索引，建一次缓存。全程 pcall：cooking 表被
--第三方改坏时退化为"查不到"，不能拖垮采集。
local food_recipe_index = nil
local function FoodRecipeDef(prefab)
    if food_recipe_index == nil then
        food_recipe_index = {}
        local ok = GLOBAL.pcall(function()
            local cooking = GLOBAL.require("cooking")
            if type(cooking) == "table" and type(cooking.recipes) == "table" then
                for _, pot in pairs(cooking.recipes) do
                    if type(pot) == "table" then
                        for name, def in pairs(pot) do
                            if type(def) == "table" and food_recipe_index[name] == nil then
                                food_recipe_index[name] = def
                            end
                        end
                    end
                end
            end
        end)
        if not ok then food_recipe_index = {} end
    end
    return prefab ~= nil and food_recipe_index[tostring(prefab)] or nil
end

--食物 buff → 量化效果。键是配方定义 prefabs 列表里声明的 buff 预制体名
--(preparedfoods.lua 每个带效果的料理都列了自己的 buff 依赖)，数值全部
--现取 TUNING、来源逐条核实——官方改平衡自动跟上：
--  healthregenbuff        果冻豆(healthregenbuff.lua:5/14/28)
--  sweettea_buff          舒缓茶(forgetmelots.lua:134/143/157)
--  buff_sleepresistance   蘑菇蛋糕(foodbuffs.lua:224, SLEEPRESISTBUFF_TIME)
--  buff_sleepimmunity     蘑菇蛋糕入睡瞬间的短免疫(SLEEPIMMUNEBUFF_TIME)
--  buff_electricattack    伏特羊乳酪(foodbuffs.lua:223; 电击倍率
--                         combat.lua:1181-1184 = MULT + WET_MULT x 目标潮湿度)
--  buff_moistureimmunity  冰冻香蕉汽水(BUFF_MOISTUREIMMUNITY_DURATION)
--  wormlight_light_greater 荧光浆果慕斯(wormlight.lua:26 GREATER=4倍时长)
--  buff_attack / buff_playerabsorption / buff_workeffectiveness
--                         三种调料的 buff(与调味行同一套数值)
local function BuffEffectDesc(buffname)
    local T = GLOBAL.TUNING
    if buffname == "healthregenbuff" then
        local v = T.JELLYBEAN_TICK_VALUE or 2
        local r = T.JELLYBEAN_TICK_RATE or 2
        local d = T.JELLYBEAN_DURATION or 120
        return string.format(_L"每%d秒+%d血 持续%s(共%.0f血)", r, v, FmtTime(d), v * d / r)
    elseif buffname == "sweettea_buff" then
        local v = T.SWEETTEA_SANITY_DELTA or 1
        local r = T.SWEETTEA_TICK_RATE or 2
        local d = T.SWEETTEA_DURATION or 60
        return string.format(_L"每%d秒+%d理智 持续%s(共%.0f理智)", r, v, FmtTime(d), v * d / r)
    elseif buffname == "buff_sleepresistance" then
        return _L"抗睡眠 持续" .. FmtTime(T.SLEEPRESISTBUFF_TIME or 480)
    elseif buffname == "buff_sleepimmunity" then
        return _L"免疫睡眠 持续" .. FmtTime(T.SLEEPIMMUNEBUFF_TIME or 30)
    elseif buffname == "buff_electricattack" then
        local m = T.ELECTRIC_DAMAGE_MULT or 1.5
        local w = T.ELECTRIC_WET_DAMAGE_MULT or 1
        return string.format(_L"攻击附电x%.1f(潮湿目标至x%.1f) 持续%s",
            --tuning.lua:4613 = day_time = 30x10 = 300，不是 total_day_time(480)
            m, m + w, FmtTime(T.BUFF_ELECTRICATTACK_DURATION or 300))
    elseif buffname == "buff_moistureimmunity" then
        --tuning.lua:4612 = day_time = 300
        return _L"免疫潮湿 持续" .. FmtTime(T.BUFF_MOISTUREIMMUNITY_DURATION or 300)
    elseif buffname == "wormlight_light_greater" then
        return _L"身体发光 持续" .. FmtTime((T.WORMLIGHT_DURATION or 240) * 4)
    elseif buffname == "buff_attack" then
        local m = type(T.BUFF_ATTACK_MULTIPLIER) == "number" and T.BUFF_ATTACK_MULTIPLIER or 1.2
        return string.format(_L"攻击+%.0f%%(%s)", (m - 1) * 100, FmtTime(T.BUFF_ATTACK_DURATION or 240))
    elseif buffname == "buff_playerabsorption" then
        local m = type(T.BUFF_PLAYERABSORPTION_MODIFIER) == "number" and T.BUFF_PLAYERABSORPTION_MODIFIER or 1 / 3
        return string.format(_L"受伤-%.0f%%(%s)", m * 100, FmtTime(T.BUFF_PLAYERABSORPTION_DURATION or 240))
    elseif buffname == "buff_workeffectiveness" then
        local m = type(T.BUFF_WORKEFFECTIVENESS_MODIFIER) == "number" and T.BUFF_WORKEFFECTIVENESS_MODIFIER or 2
        --foodbuffs.lua:33-35 只加 CHOP/MINE/HAMMER，不含 DIG；用词与 TOOL_NAMES 一致
        return string.format(_L"砍/开采/敲效率x%.0f(%s)", m, FmtTime(T.BUFF_WORKEFFECTIVENESS_DURATION or 240))
    end
    return nil
end

--战歌效果文案。数值全部现取 TUNING，术语用官方中文（阵营/理智光环/灵感），
--但句式是本模组自己的短句，不跟 Insight 那种整句描述
--(它写"武器持续时间增加 25%"，我们写"武器耐久消耗-25%"——面板要能一眼扫完)。
--放在文件级而不是写进 Collect：Collect 的常量表已有六百多项，Lua5.1 在常量表
--超过 255 项后会把 (x or 字面量) 这类算术操作数编错(见文件头那段 RK 说明，测试在 t_rk.py)，
--这里每个默认值都要参与减法/乘法，独立成函数最省心，也让 Collect 瘦一点。
local function BattleSongDesc(key)
    local T = GLOBAL.TUNING
    if key == "battlesong_durability" then
        --attackwearmultipliers 乘的是每次攻击的磨损(battlesongdefs.lua:3)
        local m = T.BATTLESONG_DURABILITY_MOD or 0.75
        return string.format(_L"武器耐久消耗-%.0f%%", (1 - m) * 100)
    elseif key == "battlesong_healthgain" then
        return string.format(_L"攻击回血+%.1f (薇格弗德+%.1f)",
            T.BATTLESONG_HEALTHGAIN_DELTA or 1, T.BATTLESONG_HEALTHGAIN_DELTA_SINGER or 0.5)
    elseif key == "battlesong_sanitygain" then
        return string.format(_L"攻击回理智+%.1f", T.BATTLESONG_SANITYGAIN_DELTA or 1)
    elseif key == "battlesong_sanityaura" then
        local m = T.BATTLESONG_NEG_SANITY_AURA_MOD or 0.5
        return string.format(_L"负理智光环-%.0f%%", (1 - m) * 100)
    elseif key == "battlesong_fireresistance" then
        local m = T.BATTLESONG_FIRE_RESIST_MOD or 0
        return string.format(_L"火焰伤害-%.0f%%", (1 - m) * 100)
    elseif key == "battlesong_lunaraligned" then
        local r = T.BATTLESONG_LUNARALIGNED_LUNAR_RESIST or 0.9
        local b = T.BATTLESONG_LUNARALIGNED_VS_SHADOW_BONUS or 1.05
        return string.format(_L"受月亮阵营伤害-%.0f%% 对暗影阵营伤害+%.0f%%",
            (1 - r) * 100, (b - 1) * 100)
    elseif key == "battlesong_shadowaligned" then
        local r = T.BATTLESONG_SHADOWALIGNED_SHADOW_RESIST or 0.9
        local b = T.BATTLESONG_SHADOWALIGNED_VS_LUNAR_BONUS or 1.05
        return string.format(_L"受暗影阵营伤害-%.0f%% 对月亮阵营伤害+%.0f%%",
            (1 - r) * 100, (b - 1) * 100)
    elseif key == "battlesong_instant_taunt" then
        return _L"嘲讽范围内敌人"
    elseif key == "battlesong_instant_panic" then
        return _L"周围敌人恐慌" .. FmtTime(T.BATTLESONG_PANIC_TIME or 6)
    elseif key == "battlesong_instant_revive" then
        return string.format(_L"复活周围%d名盟友", T.BATTLESONG_INSTANT_REVIVE_NUM_PLAYERS or 2)
    end
    return nil
end

--月光玻璃刀/斧的磨损由 OnAttack 按目标动态改写，weapon.attackwear 只保留
--上一次攻击的结果，不能作为静态物品属性直接读。这里按官方 prefab 规则并从
--TUNING 取实时数值；放在 Collect 外也避免继续扩张其 Lua 5.1 常量表。
local function ConditionalWeaponWearDesc(prefab, damagetype)
    if damagetype ~= "shadowsubmissive" then return nil end
    local normal, shadow = nil, nil
    if prefab == "glasscutter" then
        local t = GLOBAL.TUNING.GLASSCUTTER
        normal = 1
        shadow = type(t) == "table" and t.SHADOW_WEAR or nil
    elseif prefab == "moonglassaxe" then
        local t = GLOBAL.TUNING.MOONGLASSAXE
        normal = type(t) == "table" and t.ATTACKWEAR or nil
        shadow = type(t) == "table" and t.SHADOW_WEAR or nil
    end
    if type(normal) ~= "number" or normal <= 0 or type(shadow) ~= "number"
        or shadow < 0 or math.abs(shadow - normal) <= 0.005 then return nil end
    return string.format(_L"耐久消耗%+.0f%%", (shadow / normal - 1) * 100)
end

--WX-78 电路模块的效果文案。
--
--【为什么只能手写这张表】upgrademodule 组件身上只有 slots / type / activated /
--target 四个字段，效果全藏在 activatefn/deactivatefn 两个闭包里，组件上没有任何
--"这块芯片加多少血"的可读字段。试过三条绕开硬编码的路，都不成立：
--  ① 官方配方描述 STRINGS.RECIPE_DESC.WX78MODULE_* 确实有正经中文，但那是风味
--     文案("让你的机械身躯更加健壮")，一个数都没有，违反"能量化就量化";
--  ② 反射 activatefn 的字节码常量表，把它碰的 TUNING 键抠出来——数值能自动拿到，
--     但拿不到含义与单位；而且 activate 会调公共 helper，键会串味(蜂后电路会
--     连带抠出理智电路的键)，只能用来点名单，不能用来出文案;
--  ③ 装到傀儡身上量差值——在正式服上改世界状态，不可接受。
--所以表是手写的，但只手写"这块芯片说什么"，数值一律现取 TUNING——官方调平衡
--我们自动跟上。至于表会不会过期：/tmp/test_wxmodule.lua 直接去解官方的
--wx78_moduledefs.lua，逐个模块比对这张表，Klei 新加模块时测试会红着点名。
--运行期遇到表外的模块也不会出事：槽位/类型两行照常出，只是没有效果那行。
local function WXModuleDesc(name)
    local T = GLOBAL.TUNING
    if name == "maxhealth" then
        return string.format(_L"最大生命+%d", T.WX78_MAXHEALTH_BOOST or 40)
    elseif name == "maxhealth2" then
        local m = T.WX78_MAXHEALTH2_MULT or 2.5
        local base = T.WX78_MAXHEALTH_BOOST or 40
        return string.format(_L"最大生命+%d", base * m)
    elseif name == "maxsanity1" then
        return string.format(_L"最大理智+%d", T.WX78_MAXSANITY1_BOOST or 40)
    elseif name == "maxsanity" then
        --兜底不能写 0：取不到时会静默显示"理智+0.0/分"。真值见 tuning.lua:6590
        --WX78_MAXSANITY_DAPPERNESS = 100/(day_time*10) = 100/3000
        local d = T.WX78_MAXSANITY_DAPPERNESS or (100 / 3000)
        return string.format(_L"最大理智+%d 理智%+.1f/分",
            T.WX78_MAXSANITY_BOOST or 100, d * 60)
    elseif name == "maxhunger1" then
        return string.format(_L"最大饥饿+%d", T.WX78_MAXHUNGER1_BOOST or 40)
    elseif name == "maxhunger" then
        local slow = T.WX78_MAXHUNGER_SLOWPERCENT or 0.8
        return string.format(_L"最大饥饿+%d 饥饿速度-%.0f%%",
            T.WX78_MAXHUNGER_BOOST or 100, (1 - slow) * 100)
    elseif name == "movespeed" or name == "movespeed2" then
        --递减加成表，第 n 块速度电路给第 n 档(wx78_moduledefs.lua movespeed_updaterunspeed)
        local t = T.WX78_MOVESPEED_CHIPBOOSTS
        if type(t) == "table" and #t > 1 then
            local parts = {}
            for i = 2, #t do table.insert(parts, string.format("%+.0f%%", t[i] * 100)) end
            return _L"移速(按装几块递减) " .. table.concat(parts, "/")
        end
        return _L"移速提升"
    elseif name == "heat" then
        --官方 update_temperature_temps 对 mintemp 与 maxtemp 同时加同一个量，
        --不是只抬最低体温；而且是按装了几块线性叠加
        return string.format(_L"体温上下限+%d°/块", T.WX78_MINTEMPCHANGEPERMODULE or 20)
    elseif name == "cold" then
        return string.format(_L"体温上下限-%d°/块", T.WX78_MINTEMPCHANGEPERMODULE or 20)
    elseif name == "nightvision" then
        return _L"夜视"
    elseif name == "taser" then
        --wx78_moduledefs.lua:655-659：反伤 = WX78_TASERDAMAGE x (ELECTRIC_DAMAGE_MULT +
        --ELECTRIC_WET_DAMAGE_MULT x 攻击者潮湿度)，干燥 x1.5、湿透 x2.5；电免疫者 x1。
        local base = T.WX78_TASERDAMAGE or 20
        local m = T.ELECTRIC_DAMAGE_MULT or 1.5
        local w = T.ELECTRIC_WET_DAMAGE_MULT or 1
        return string.format(_L"受击反伤%.0f(潮湿攻击者至%.0f，电击)", base * m, base * (m + w))
    elseif name == "light" or name == "light2" then
        --【别换算成格】这个数进的是引擎的 Light:SetRadius，不是墙体单位，
        --而且多块叠加后还要开 0.8 次方(wx78_moduledefs.lua light_change)，
        --不是线性相加。原样报每块的贡献并注明会递减。
        return string.format(_L"照明每块+%.2f(多块叠加递减)",
            T.WX78_LIGHT_RADIUS_PER_MODULE or 1.25)
    elseif name == "music" then
        --tuning.lua:6619-6620 = 100/(day_time*4.5) = 100/1350。
        --【v2.2.0】按装了几块线性叠加：wx78_moduledefs.lua:927-933 光环 =
        --WX78_MUSIC_SANITYAURA x 块数、范围 = 块数 x WX78_MUSIC_RANGE(:1037-1040
        --写进 max_distsq)；自身回复 dapperness 也是每块加一次(:1017)。
        --原来写死单块的数，装两块以上时范围/光环都报小了。
        local d = T.WX78_MUSIC_SANITYAURA or T.WX78_MUSIC_DAPPERNESS or (100 / 1350)
        return string.format(_L"理智光环每块%+.1f/分 范围每块%s 自身理智每块%+.1f/分",
            d * 60, FmtTiles(T.WX78_MUSIC_RANGE or 12),
            (T.WX78_MUSIC_DAPPERNESS or (100 / 1350)) * 60)
    elseif name == "bee" then
        --每 tick 回多少血是 WX78_BEE_HEALTHPERTICK，按装了几块线性叠加
        --bee_activate 里还调了 maxsanity_activate(wx78_moduledefs.lua bee 段)，
        --所以它同时带最大理智与理智回复，不能只报回血
        local hp = T.WX78_BEE_HEALTHPERTICK or 5
        local tp = T.WX78_BEE_TICKPERIOD or 30
        local d = T.WX78_MAXSANITY_DAPPERNESS or (100 / 3000)
        return string.format(_L"每%s回血+%.0f 最大理智+%d 理智%+.1f/分",
            FmtTime(tp), hp, T.WX78_MAXSANITY_BOOST or 100, d * 60)
    elseif name == "radar" then
        --【别换算成格】这个数进的是 AddCameraExtraDistance，单位是摄像机距离，
        --跟地皮格不是一回事，原样报。
        return string.format(_L"视野+%d", T.WX78_RADAR_EXTRA_VIEW_DIST or 5)
    elseif name == "spin" then
        return _L"旋转攻击"
    elseif name == "screech" then
        return _L"尖啸(惊吓周围生物)"
    elseif name == "stacksize" then
        return _L"物品堆叠上限提升"
    elseif name == "digestion" then
        return _L"进食效率提升"
    elseif name == "shielding" then
        --这块是"进入格挡姿态"的主动技(ACTIONS.TOGGLEWXSHIELDING)，
        --跟 wx78_shield 那条护盾池毫无关系，别都叫"护盾"；
        --用词与格挡武器那行统一
        return _L"格挡姿态"
    elseif name == "chess" then
        return _L"对发条生物加成"
    end
    return nil
end

--悬停者自己的攻击修正(武器行用)。官方结算链 combat.lua:846-921：
--  实际伤害 = 武器伤害 x 角色系数(damagemultiplier：女武神1.25/温蒂0.75)
--             x 外部倍率(externaldamagemultipliers：壮汉体格/辣椒buff/骑牛等)
--             + 固定加成(damagebonus，不吃倍率)
--对目标类的修正(阵营克制/位面/玩家减伤/PVP)依赖具体打谁，不并进这里——
--阵营加成本就单独成行，位面走位面行。
local function PlayerAttackMods(player)
    local pc = player ~= nil and player.components or nil
    local combat = pc ~= nil and pc.combat or nil
    if combat == nil then return 1, 0 end
    local mult = type(combat.damagemultiplier) == "number" and combat.damagemultiplier or 1
    if combat.externaldamagemultipliers ~= nil
        and combat.externaldamagemultipliers.Get ~= nil then
        local ok, m = GLOBAL.pcall(combat.externaldamagemultipliers.Get,
            combat.externaldamagemultipliers)
        if ok and type(m) == "number" then mult = mult * m end
    end
    local flat = type(combat.damagebonus) == "number" and combat.damagebonus or 0
    return mult, flat
end

--自定义伤害系数(combat.lua:919 的 customdamagemultfn，官方结算链里实打实乘着)。
--旺达的年龄倍率就在这儿：老年普通武器 x0.5、暗影武器 x1.75(wanda.lua:271-284)，
--只看自己的 age_state 与武器标签，跟打谁无关，所以能静态算。
--温蒂/威洛那类要读 target 的，传 nil 会在函数里抛错——pcall 兜住，取不到就当 1，
--宁可少乘也不要报个假数。
local function CustomDamageMult(player, weapon)
    local pc = player ~= nil and player.components or nil
    local combat = pc ~= nil and pc.combat or nil
    if combat == nil or combat.customdamagemultfn == nil then return 1 end
    --【骑乘时官方这一层是 1】combat.lua:919 把 mount 作第 5 个实参传进去，旺达的
    --年龄倍率在 mount ~= nil 时直接 return 1(wanda.lua:271-284)。我们不传 mount，
    --不自己判的话骑牛时还会乘上 x0.5 / x1.75。
    if pc.rider ~= nil and pc.rider.IsRiding ~= nil then
        local okr, riding = GLOBAL.pcall(pc.rider.IsRiding, pc.rider)
        if okr and riding then return 1 end
    end
    local ok, m = GLOBAL.pcall(combat.customdamagemultfn, player, nil, weapon)
    if ok and type(m) == "number" and m == m and m > 0 then return m end
    return 1
end


--"实际值 (基础值、当前倍率、固定加成)" 的统一写法：倍率/加成都为中性时只写一个数。
--实际值在前——玩家想知道的是"我用它能打多少"，推导过程放括号里备查。
--不要拼成 "26+-2.5" 或写成 "±2.5"：后者很像随机伤害区间，实际这里是
--悬停者 combat.damagebonus 的确定值。显式标注来源，保留当前状态伤害的语义。
local function FmtActual(actual, base, mult, flat, fmt)
    fmt = fmt or "%.1f"
    if math.abs(actual - base) <= 0.05 then
        return string.format(fmt, base)
    end
    local why = _L"基础" .. string.format(fmt, base)
    if math.abs(mult - 1) > 0.005 then
        why = why .. _L" 当前倍率x"
            .. (string.format("%.2f", mult):gsub("%.?0+$", ""))
    end
    if flat ~= 0 then
        --固定加成可能有小数（例如 -2.5），不能用 %.0f 抹掉精度。
        local f = string.format("%.2f", flat):gsub("%.?0+$", "")
        why = why .. _L" 固定加成" .. (flat > 0 and "+" or "") .. f
    end
    return string.format(fmt, actual) .. " (" .. why .. ")"
end

--组内次序档位(小在上)。只给"需要偏离默认"的行标注，其余走 NORMAL。
--生存状态组的排法：核心三围 → 环境 → 光环 → 移动/状态 → 归属关系 → 罕看。
local ORD = {
    VITAL   = 10,   --血量/饥饿/理智：悬停玩家第一眼要看的三个
    ENV     = 20,   --体温/潮湿
    AURA    = 25,   --理智光环(影响悬停者自己)
    MOVE    = 30,   --移速/睡眠等瞬时状态
    BOND    = 40,   --主人/驯服/友善度这类归属关系
    NORMAL  = 50,   --默认
    NOTE    = 70,   --附加属性说明：套装加成、可扩容/可加装/可充能这类"它还能被怎么改造"
                    --的能力说明。不是当前状态，读者不会先找它，排在本组常规行之后
    RARE    = 90,   --淘气值这类偶尔才查的
}

--移速外部倍率的来源键(locomotor.lua:480-512 SetExternalSpeedMultiplier(source, key, m)
--的 key)。官方各处 prefab/组件里用到的键在此译名；不认识的键退回来源实体的名字。
local SPEED_SOURCE_NAMES = {
    sandstorm = _L"沙尘暴", moonstorm = _L"月熠风暴", grogginess = _L"眩晕", carefulwalking = _L"小心行走",
    rooted = _L"定身", miasma = _L"瘴气", gelblob = _L"凝胶", honey_ammo_afflicted = _L"蜂蜜弹",
    slingshotammo_slow = _L"减速弹", wereform_speed_bonus = _L"变身", trap_vines_debuff = _L"藤蔓陷阱",
    shadow_trap = _L"暗影陷阱", electriczig = _L"电击", channelcaster = _L"引导施法", run_start = _L"起步",
    transparency = _L"隐身", wortox_soulecho_buff = _L"灵魂回响", spawning = _L"出生", backwards_locomote = _L"倒退",
}

--Collect 每 0.3 秒/玩家跑一次，常量表全部放文件级，不在函数体内反复分配

--燃料类型名严格取自 Insight fuel.types(scripts/language/chinese.lua:711-727)，
--USAGE/MAGIC/ONEMANBAND 在官方语义里是"用坏"而非"烧掉"，Insight 译作"耐久度"，
--这里统一成"耐久"：finiteuses 那条行也叫「耐久:」，同一个概念不能两种叫法
--【v1.9.8 补齐】官方 FUELTYPE 一共十项(constants.lua:1869-1881)，这里原来
--漏了 WORMLIGHT 与 LIGHTER 两项，漏掉的会在面板上原样吐出英文 id。
--两者都属于"用坏"而非"烧掉"，与 USAGE 同归"耐久"：
--  WORMLIGHT 荧光果那类发光道具的消耗；LIGHTER 薇洛打火机的燃料。
--【世界设置计时器】开了"世界设置"(现在的存档默认都开)的世界里，巢穴再生、
--猪屋重生、发光花再生这些不再走组件自己的 task：worldsettingsutil.lua 把组件的
--useexternaltimer 置真，把计时挪进 worldsettingstimer 里一个具名计时器，组件上的
--timetonextregen / nextspawntime / targettime 从此不再更新——只读组件字段的话，
--在真实存档里这些倒计时一个都出不来(本轮第一稿就是这个错)。
--返回 剩余秒数, 是否暂停；计时器不存在或未启动返回 nil。暂停有两种来源：
--巢满了(StartTimer 时 paused)与世界设置把该项关掉(enabled=false → IsPaused 恒真)，
--两种都不该报倒计时。
local WORLD_TIMER = {
    CHILDSPAWNER_REGEN = "ChildSpawner_RegenPeriod",
    SPAWNER_DELAY      = "Spawner_SpawnDelay",
    PICKABLE_REGEN     = "Pickable_RegenTime",
}
local function WorldTimerLeft(target, name)
    local wst = target.components ~= nil and target.components.worldsettingstimer or nil
    if wst == nil or wst.GetTimeLeft == nil then return nil end
    local okl, left = GLOBAL.pcall(wst.GetTimeLeft, wst, name)
    if not okl or type(left) ~= "number" then return nil end
    local okp, paused = GLOBAL.pcall(wst.IsPaused, wst, name)
    return left, (okp and paused) and true or false
end

--修理材料(constants.lua MATERIALS)没有官方显示名——它只是个标签后缀
--(repairable_wood)。这里把每种材料映射到"最典型的那件修理物"的 prefab，显示名
--走 PrefabName 取官方本地化，不自己起中文。查不到的材料(模组新增)不报材料名，
--只报"可修理/需修理"，绝不把 id 原样吐到面板上。
--【代表物挑"最原始的那件"，不是加工过的】这一行显示成"（X类材料）"，说的是
--"它跟 X 属于同一类"。挑加工品当代表会读反：树枝的材料是 MATERIALS.WOOD，
--写成"（木板类材料）"像是在说树枝算木板；写成"（木头类材料）"就顺了。
--石头同理——原来拿石砖当代表，现在用石头本身，于是悬停石头时这句直接省掉
--(代表物就是自己，见 RepairMaterialName)，悬停石砖才写"（石头类材料）"。
local REPAIR_MATERIAL_PREFAB = {
    wood = "log", stone = "rocks", hay = "cutgrass", thulecite = "thulecite",
    gears = "gears", moonrock = "moonrocknugget", ice = "ice", carrot = "carrot",
    kelp = "kelp", shell = "slurtle_shellpieces", nightmare = "nightmarefuel",
    dreadstone = "dreadstone", salt = "saltrock", fossil = "fossil_piece",
    --这三种原来漏了，害得残破雕塑(sculptures.lua:91)、月亮祭坛与月亮裂隙
    --(moon_altar.lua:255/265、moon_fissure.lua:202)、蚊子香膏(mosquitomusk.lua:36)
    --的"需修理"行只写"需修理"，最要紧的"拿什么修"整句没了。
    sculpture = "sculpture_knighthead",   --sculpture_pieces.lua:87/91
    vitae = "mosquitosack",               --mosquitosack.lua:39
}
--【moon_altar 故意不给代表物】这一种材料没有"随便哪块都行"的代表：四个目标各自
--用 checkmaterialfn 只认特定那一块——月亮裂隙要带 _socket_product 的
--(moon_fissure.lua:77-83，只有 glass/crown/icon 三块有，moon_altar_pieces.lua:229/233/236)，
--祭坛一阶段要 moon_altar_seed、二阶段才要 moon_altar_idol(moon_altar.lua:234-241)，
--星像仪要 moon_altar_ward(:243-249)。随便挑一块写进"需修理，可用X"必然误导，
--宁可只写"需修理"。
--【原版没有对应修理目标的材料】宝石带 repairer(gem.lua:65-67，进度+REPAIR_GEMS_WORK=1)，
--但全原版没有一处 repairable.repairmaterial = MATERIALS.GEM，repairable.lua:154 材料
--不匹配就直接退出——七种宝石身上那条"修理: 进度+1"是永远用不上的噪音，不出。
--代价是：内容模组若新加了吃宝石的 repairable，这一行也会跟着被吞。
local REPAIR_MATERIAL_NO_TARGET = { gem = true }
--能睡的时段(sleepingbag.lua:41 sleep_phase，取值是世界的 phase 名)。
--认不出来的(模组自定义时段)不报，绝不把 id 原样写到面板上。
local SLEEP_PHASE_NAMES = { day = _L"白天", dusk = _L"黄昏", night = _L"夜间" }

--selfprefab 传了的话，代表物就是悬停的这件东西本身时不再报——
--悬停石砖写"（石砖类材料）"是废话，悬停石头才需要这句。
local function RepairMaterialName(mat, selfprefab)
    local p = type(mat) == "string" and REPAIR_MATERIAL_PREFAB[mat] or nil
    if p == nil then return nil end
    if selfprefab ~= nil and p == selfprefab then return nil end
    local name = PrefabName(p)
    --【自指要按显示名判，不能只比 prefab id】三块碎片
    --(sculpture_knighthead/bishophead/rooknose，sculpture_pieces.lua:91-93)在官方
    --本地化里是同一个名字"可疑的大理石"(strings.lua:2099/2101/2103)，只比 id 的话
    --另外两块会写出"（可疑的大理石类材料）"——它自己就是可疑的大理石。
    if selfprefab ~= nil and name == PrefabName(selfprefab) then return nil end
    return name
end

--【吸收率可能被别的模组接管】《永不妥协》的"食物效果随时间生效"(foodregen，默认开)
--把 eater 的血量/理智吸收率清零、改用自己的 oneat 管线按 duration 分次结算，原值另存
--在玩家身上的 modded_healthabsorption / modded_sanityabsorption
--(init_food/init_foodregen.lua:69-90)；老兵诅咒(veteranscurse.lua:82-94)与诅咒解除
--(:156)走同一套字段。只读 eater 的话每份食物都会写成"血量:0 精神:0"——错得恰好是
--玩家最想看的两项。判据严格：eater 上确实是 0，且玩家身上存着数值型原值，才用原值。
--沃姆伍德在原版就是 healthabsorption=0(wormwood.lua:799)，没装那个模组时存值为 nil，
--仍然报 0，不会被这条改错。
local ABS_SAVED = {
    healthabsorption = "modded_healthabsorption",
    hungerabsorption = "modded_hungerabsorption",
    sanityabsorption = "modded_sanityabsorption",
}

local FUELTYPE_NAMES = {
    BURNABLE = _L"燃料", CHEMICAL = _L"燃料", PIGTORCH = _L"燃料", CORK = _L"燃料",
    CAVE = _L"照明", NIGHTMARE = _L"噩梦燃料",
    USAGE = _L"耐久", MAGIC = _L"耐久", ONEMANBAND = _L"耐久",
    WORMLIGHT = _L"耐久", LIGHTER = _L"燃料",
}

--伤害类型标签的中文名。官方全集 = 所有传给
--damagetypebonus:AddBonus / damagetyperesist:AddResist 的标签，共 6 个；
--漏一个就会在面板上原样冒出英文 id(v1.9.5 之前就漏了三个，
--"对shadowsubmissive: +25%伤害" 是这么来的)。test_names.lua 会重新数一遍。
--译名取官方中文，出处逐条标在后面(chinese_s.po)：
local ALIGN_NAMES = {
    --"减少自身和盟友受到月亮攻击的伤害，增加对暗影阵营敌人的伤害"
    shadow_aligned    = _L"暗影阵营",
    --"盟友受到月亮阵营敌人的伤害减少10%"
    lunar_aligned     = _L"月亮阵营",
    --STRINGS 里对这一类的通称："这个暗影生物想挑战我"
    shadowcreature    = _L"暗影生物",
    --拱顶试炼之外唯一的来源是月光玻璃斧/玻璃切割器，官方 TUNING 名就叫
    --DAMAGE_VS_SHADOW_BONUS；标签本身挂在梦魇生物与暗影生物身上，
    --游戏没给这一类另起名字，所以与上面同名
    shadowsubmissive  = _L"暗影生物",
    --伍迪技能 WOODIE_HUMAN_TREEGUARD_1_DESC："对树精守卫造成更多的伤害"
    evergreens        = _L"树精守卫",
    --Insight 中文同款(chinese.lua:129 explosive = "爆炸")
    explosive         = _L"爆炸",
    --下面几个官方从没当伤害类型用过，留着是给第三方模组兜底，不算漏项
    allegiance_shadow = _L"暗影阵营", allegiance_lunar = _L"月亮阵营",
    brightmare = _L"光明梦魇",
    lunar_aligned_ally = _L"月亮盟友", shadow_aligned_ally = _L"暗影盟友",
}

--食物类型名对齐附魔 HH_FOOD_TYPE(hh_rpc.lua:10)与本模组客户端层
--【用官方图鉴的原词】以 chinese_s.po 里 STRINGS.SCRAPBOOK.FOODTYPE.* 为准，
--玩家在图鉴里看到的是哪个词，这里就写哪个词，不自己另起说法。
--唯一例外是 HORRIBLE：官方图鉴写"可怕"，单拎出来接在"食用:"后面读不成话，保留"噩梦"。
local FT_NAMES = {
    GENERIC = _L"通用", MEAT = _L"肉", VEGGIE = _L"素食",
    ELEMENTAL = _L"元素", GEARS = _L"齿轮", HORRIBLE = _L"噩梦",
    INSECT = _L"昆虫", SEEDS = _L"种子", BERRY = _L"浆果", RAW = _L"生的",
    BURNT = _L"烧焦", NITRE = _L"硝石", ROUGHAGE = _L"粗食",
    WOOD = _L"木质", GOODIES = _L"好东西", MONSTER = _L"怪物",
    --月亮碎片。官方给沃比/月亮生物用的一档，比上面那批加得晚；
    --《能力勋章》也在判它(medal_hook.lua:2348)。
    LUNAR_SHARDS = _L"月亮碎片",
    --官方 constants.lua 后续为洞穴百足虫新增的类型。
    --CORPSE 虽是预留常量且有图鉴文本，但目前官方尸体的 edible.foodtype
    --赋值仍被注释，不固定登记；未来启用时由下方图鉴本地化自动接住。
    MIASMA = _L"瘴气",
}

--未知食物类型优先采用官方图鉴本地化，最后才回退内部键。不能回退“通用”：
--那会把未来官方或内容模组的新类型悄悄显示成错误类型。
local function FoodTypeName(foodtype)
    local key = tostring(foodtype)
    if FT_NAMES[key] ~= nil then return FT_NAMES[key] end
    local scrapbook = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.SCRAPBOOK or nil
    local names = type(scrapbook) == "table" and scrapbook.FOODTYPE or nil
    local localized = type(names) == "table" and names[key] or nil
    return type(localized) == "string" and localized ~= "" and localized or key
end

--“带 edible 组件”不等于“玩家食物”。原版宝石就是 ELEMENTAL edible，
--hungervalue=5，但普通玩家的 FOODGROUP.OMNI 不含 ELEMENTAL；它只是复用
--edible 给非玩家吞食机制。普通食物仍按官方 OMNI 组判断，内容模组角色若额外
--扩展了 eater.caneat，则以当前角色的 CanEat 为补充，不硬编码新食物类型。
local function IsOmniFood(target)
    local group = GLOBAL.FOODGROUP ~= nil and GLOBAL.FOODGROUP.OMNI or nil
    local types = type(group) == "table" and group.types or nil
    if type(types) ~= "table" or target == nil or target.HasTag == nil then return false end
    for _, foodtype in ipairs(types) do
        if target:HasTag("edible_" .. tostring(foodtype)) then return true end
    end
    return false
end

local function IsPlayerFood(target, player)
    if IsOmniFood(target) then return true end
    local eater = player ~= nil and player.components ~= nil and player.components.eater or nil
    if eater ~= nil and eater.CanEat ~= nil then
        local ok, can = GLOBAL.pcall(eater.CanEat, eater, target)
        if ok and can == true then return true end
    end
    return false
end

--这东西此刻是"被当作物品处理"，还是"世界里一只活着的生物"？
--
--【为什么不能只看有没有 inventoryitem】原版有一批实体是活着在世界里飞/游/跑、
--被网住之后就变成那件物品——同一个 prefab，所以它们**本来就带** inventoryitem：
--蘑菇孢子、月蛾、果蝇、海鱼、龙虾、幼崽、中毒金丝雀都是。拿 inventoryitem 当
--判据对这一批完全不起作用(v2.1.2 之前的写法就是这个错)。
--
--真正的判据是"此刻的身份"：正被人拿着或存在容器里 → 当物品看；否则只要它能
--自己动(locomotor)，就是世界里的活物。用 locomotor 而不是 health，是因为船、
--墙、栅栏、南瓜灯也有 health 却不是生物，拿 health 判会把它们的燃料值一起误伤。
--
--物品级属性(燃料值、距离腐烂)只有在它真作为物品被处理时才有意义：一只在空中
--飘的孢子报"距离腐烂"、一条在水里游的鱼报"燃料值"，都是噪音。
local function IsLooseCreature(target, c)
    local inv = c.inventoryitem
    if inv ~= nil and inv.owner ~= nil then return false end   --正被拿着/存着 → 当物品看
    --能自己动 **且有 AI** → 活物。只看 locomotor 不够：鱼饵/炮弹/蚊子弹/水球/
    --催眠弹为了投掷飞行也挂 locomotor(chum/cannonballs/mosquitobomb/
    --waterprojectiles/sleepbomb.lua)，地上的一叠会被误判成活物、丢掉堆叠行——
    --v2.1.3 第一版就是这个错。它们都没有 brain；而真活物无一例外都有
    --(海鱼/龙虾/果蝇/月蛾/幼崽/孢子/月暴火花/兔子……包括那些没有 health 的)。
    --用 brainfn 而不是 brain：SetBrain 设的是 brainfn(entityscript.lua:1104)，
    --brain 只在实体活跃时存在、休眠时为 nil(同文件 1129)。
    if c.locomotor ~= nil and (target.brainfn ~= nil or target.brain ~= nil) then
        return true
    end
    --用网捕的一律算活物：萤火虫/月孢子既没有 locomotor 也没有 brain，靠这条。
    --原版全部 NET 目标只有九个(萤火虫/蜜蜂/蝴蝶/蚊子/荧光虫/月蛾/蘑菇孢子/
    --月孢子/月暴火花)，无一例外都是活物；木头浆果不会被网捕，不会误伤物品堆。
    --白天 disablework 只改 workable 标志、不动 action，所以昼夜都判得住。
    local w = c.workable
    if w == nil then return false end
    local act = w.action
    local id = type(act) == "table" and act.id or act
    return tostring(id) == "NET"
end

--取 TUNING 里的数值项。某些模组会把倍率写成字符串(如 TUNING.PERISH_FRIDGE_MULT
--= "0.5")，原版腐烂逻辑用乘法会隐式转数，但本面板要拿它做大小比较，
--字符串一路流到 `prate <= 0` 就是 attempt to compare string with number。
--能转成数字就转(与游戏实际生效值一致)，转不了回退默认值。
local function TuneNum(tuning, key, default)
    local v = tuning[key]
    if type(v) == "string" then v = tonumber(v) end
    if type(v) ~= "number" or v ~= v then return default end
    return v
end

--容器对指定物品的腐烂倍率。item=nil 表示只查看容器的一般保鲜能力；传入
--物品时则执行冰冻物、鸟笼牲畜和函数型 preserver 的实际判定。容器信息行与
--食物剩余时间共用这一处，避免两套标签链随官方更新后产生分叉。
local function ContainerPerishRate(container, item)
    if container == nil or container.HasTag == nil then return nil, nil end
    local tuning = GLOBAL.TUNING or {}
    local c = container.components or {}
    local rate, note = nil, nil
    if c.preserver ~= nil and c.preserver.GetPerishRateMultiplier ~= nil then
        local ok, value = GLOBAL.pcall(
            c.preserver.GetPerishRateMultiplier, c.preserver, item)
        if ok and type(value) == "number" then rate = value end
    elseif container:HasTag("fridge") then
        if item ~= nil and item:HasTag("frozen")
            and not (container:HasTag("nocool") or container:HasTag("lowcool")) then
            rate = TuneNum(tuning, "PERISH_COLD_FROZEN_MULT", 0)
        else
            rate = TuneNum(tuning, "PERISH_FRIDGE_MULT", .5)
            if item == nil and not (container:HasTag("nocool")
                or container:HasTag("lowcool")) then
                note = _L"冰冻物不腐"
            end
        end
    elseif container:HasTag("foodpreserver") then
        rate = TuneNum(tuning, "PERISH_FOOD_PRESERVER_MULT", .75)
    elseif container:HasTag("cage")
        and (item == nil or item:HasTag("small_livestock")) then
        rate = TuneNum(tuning, "PERISH_CAGE_MULT", .25)
        if item == nil then note = _L"限小型牲畜" end
    end
    if container:HasTag("spoiler") then
        local ground = TuneNum(tuning, "PERISH_GROUND_MULT", 1.5)
        rate = (rate or 1) * ground
    end
    return rate, note
end

--perishable.perishremainingtime 是“剩余腐烂量”，不是现实秒数。官方 Update
--每次都按直接 owner、温度、潮湿和世界倍率计算消耗速率；除以当前速率才是
--玩家保持现状时真正还要多久腐烂。这里逐项复用官方判定顺序，并把 item
--传给函数型 preserver，保鲜背包、冰箱和内容模组容器都会自然生效。
local function CurrentPerishRate(target)
    local c = target.components or {}
    local perishable = c.perishable
    if perishable == nil then return 1 end

    local owner = c.inventoryitem ~= nil and c.inventoryitem.owner or nil
    if owner == nil and c.occupier ~= nil and c.occupier.GetOwner ~= nil then
        local ok, value = GLOBAL.pcall(c.occupier.GetOwner, c.occupier)
        if ok then owner = value end
    end

    local tuning = GLOBAL.TUNING or {}
    local modifier = 1
    if owner ~= nil then
        modifier = ContainerPerishRate(owner, target) or modifier
    else
        modifier = TuneNum(tuning, "PERISH_GROUND_MULT", 1.5)
    end

    local world = GLOBAL.TheWorld
    local temperature = world ~= nil and world.state ~= nil and world.state.temperature or 20
    local pocket = owner ~= nil and owner.HasTag ~= nil
        and owner:HasTag("pocketdimension_container")
    local positioned = owner or target
    local gettemperature = GLOBAL.rawget(GLOBAL, "GetTemperatureAtXZ")
    if not pocket and positioned ~= nil and positioned.GetPosition ~= nil
        and type(gettemperature) == "function" then
        local okp, pos = GLOBAL.pcall(positioned.GetPosition, positioned)
        if okp and pos ~= nil then
            local okt, value = GLOBAL.pcall(gettemperature, pos.x, pos.z)
            if okt and type(value) == "number" then temperature = value end
        end
    end

    if target.GetIsWet ~= nil and not perishable.ignorewentness then
        local okw, wet = GLOBAL.pcall(target.GetIsWet, target)
        if okw and wet == true then
            --【兜底值必须等于官方真值】原先这几个写成中性值(1/math.huge/0)，
            --字段一旦取不到就会静默算出一个错的腐烂速率，比不显示更糟。
            local wetmult = TuneNum(tuning, "PERISH_WET_MULT", 1.3)          --tuning.lua:2075
            modifier = modifier * wetmult
        end
    end
    if temperature < 0 then
        if target:HasTag("frozen") and not perishable.frozenfiremult then
            modifier = TuneNum(tuning, "PERISH_COLD_FROZEN_MULT", 0)
        else
            local winter = TuneNum(tuning, "PERISH_WINTER_MULT", .75)        --tuning.lua:2078
            modifier = modifier * winter
        end
    end
    if perishable.frozenfiremult then
        local frozenfire = TuneNum(tuning, "PERISH_FROZEN_FIRE_MULT", 30)    --tuning.lua:2069
        modifier = modifier * frozenfire
    end
    local overheat = TuneNum(tuning, "OVERHEAT_TEMP", 70)                  --tuning.lua:2291
    if temperature > overheat then
        local summer = TuneNum(tuning, "PERISH_SUMMER_MULT", 1.25)           --tuning.lua:2079
        modifier = modifier * summer
    end
    local localmult = type(perishable.localPerishMultiplyer) == "number"
        and perishable.localPerishMultiplyer or 1
    local globalmult = TuneNum(tuning, "PERISH_GLOBAL_MULT", 1)
    modifier = modifier * localmult * globalmult

    --地面酸雨还有一项与 perishtime 成正比的额外消耗；容器内不会走此分支。
    if owner == nil and world ~= nil and world.state ~= nil
        and world.state.isacidraining == true and c.rainimmunity == nil then
        local rainrate = world.state.precipitationrate
        if c.moisture ~= nil and c.moisture._GetMoistureRateAssumingRain ~= nil then
            local ok, value = GLOBAL.pcall(
                c.moisture._GetMoistureRateAssumingRain, c.moisture)
            if ok and type(value) == "number" then rainrate = value end
        end
        local perishtime = type(perishable.perishtime) == "number"
            and math.max(0, perishable.perishtime) or 0
        local acidmult = TuneNum(tuning, "ACIDRAIN_PERISHABLE_ROT_PERCENT", 0.007)  --tuning.lua:7736
        if type(rainrate) == "number" and rainrate > 0 then
            modifier = modifier + perishtime * rainrate * acidmult
        end
    end
    return modifier
end

--入锅配料属性名，取自 Insight edible_foodtype(chinese.lua:553-572)
local COOKTAG_NAMES = {
    meat = _L"肉度", monster = _L"怪物度", fish = _L"鱼度", veggie = _L"蔬菜度",
    fruit = _L"水果度", egg = _L"蛋度", sweetener = _L"甜味剂", frozen = _L"冰度",
    --decoration 叫"装饰度"不叫"装饰物"：这一行后面直接跟数字("装饰物2")，
    --读起来像一件东西而不是一个配料属性值；与肉度/蔬菜度/冰度同一构词。
    --蝴蝶翅膀 decoration=2 是原版锅谱数据(cooking.lua:131 AddIngredientValues)。
    --注意原版没有任何一道菜真的读这个属性——黄油松饼是按名字认蝴蝶翅膀的
    --(preparedfoods.lua:5 names.butterflywings)，它是给模组料理留的口子。
    --面板照实报，因为装了模组它就可能有用。
    fat = _L"脂肪度", dairy = _L"乳制品", decoration = _L"装饰度", magic = _L"魔法度",
    precook = _L"熟食", dried = _L"干货", inedible = _L"不可食用物", bug = _L"虫子",
    seed = _L"种子", antihistamine = _L"抗组胺剂",
}

--Craft Pot 风格的内容模组会用 FOODTAGDEFINITIONS 注册新锅谱标签及其已经
--本地化的名字。《深埋之下》也使用这套公开注册表。优先读注册值，未知标签
--仍退回内部键；这样它以后新增标签时无需再给面板补一张硬编码翻译表。
local function CookTagName(tag)
    local fixed = COOKTAG_NAMES[tag]
    if fixed ~= nil then return fixed end
    local defs = GLOBAL.rawget(GLOBAL, "FOODTAGDEFINITIONS")
    local data = type(defs) == "table" and defs[tag] or nil
    return type(data) == "table" and type(data.name) == "string"
        and data.name ~= "" and data.name or tag
end

--工具/作业动作名(官方 STRINGS.ACTIONS 中文，见 chinese_s.po 对应条目)。
--两张表共用同一份词：同一个动作在工具行叫"捕捉"、在作业行叫"作业"，
--是同概念两种叫法。WORK_NAMES 从 TOOL_NAMES 派生，只保留能当作业动作的那几个，
--这样以后补词只需要改一处。
local TOOL_NAMES = {
    CHOP = _L"砍", MINE = _L"开采", HAMMER = _L"敲", DIG = _L"挖",
    NET = _L"捕捉", UNSADDLE = _L"卸下", PLAY = _L"演奏",
    SCYTHE = _L"收割",   --暗影收割者唯一的工具动作(voidcloth_scythe.lua:306-307)
}
--有条件护甲的适用标签译名(armor.lua:62 SetTags；原版目前只有养蜂帽的 "bee")
local ARMOR_TAG_NAMES = { bee = _L"蜜蜂" }

--能出现在 workable.action 上的动作(NET 用于萤火虫/蜜蜂/孢子那类)
local WORK_NAMES = {
    CHOP = TOOL_NAMES.CHOP, MINE = TOOL_NAMES.MINE,
    HAMMER = TOOL_NAMES.HAMMER, DIG = TOOL_NAMES.DIG,
    NET = TOOL_NAMES.NET, SCYTHE = TOOL_NAMES.SCYTHE,
}

--【v1.9.8 通用兜底】上面两张表只覆盖官方那几个动作。模组随时会用
--AddAction 注册新的作业动作(《能力勋章》就加了 MEDALTRANSPLANT 移植、
--MEDALHAMMER 破坏)，查不到就会在面板上原样吐出英文 id。
--
--正确的兜底不是往表里补几个键——那样每来一个模组就要补一次，而且我们
--也没资格替别人的动作起中文名。每个 Action 对象自带一个 str 字段，
--那是它注册时给的、已经本地化好的动作名(原版 STRINGS.ACTIONS.XXX，
--模组则是它自己的语言文件)。退回去查它，等于一次性认识所有模组的动作。
--
--上面两张表因此降级为"覆盖表"而不是"白名单"：留着它是因为同一个动作在
--工具行叫"砍"、在作业行叫"作业"，比官方那句完整动作名("砍伐")更短、
--也更贴合本模组的行文规矩；表里没有的才走 str。
--
--act 可能是 Action 对象，也可能只是个 id 字符串(取决于调用点)，两种都认。
local function ActionName(act, tbl)
    local id = type(act) == "table" and act.id or act
    local n = tbl[tostring(id)]
    if n ~= nil then return n end
    --Action 对象直接带 str；只有 id 时去全局 ACTIONS 表里换回对象
    local a = type(act) == "table" and act
        or (type(GLOBAL.ACTIONS) == "table" and GLOBAL.ACTIONS[tostring(id)] or nil)
    local s = type(a) == "table" and a.str or nil
    if type(s) == "string" and s ~= "" then return s end
    return nil
end
local SPEW_NAMES = { spew_hot_air = _L"热气", spew_miasma = _L"瘴气" }

----------------------------------------------------------------
-- 通用计时器兜底。
--
-- 【为什么要有它】本面板的其余每一行都是"逐项照官方源码核实过才写"，
-- 好处是准，代价是**没核实过的东西一个字都不显示**——悬停一个只挂了
-- timer 组件的实体，常常整块面板只有名字。timer 是原版留的通用计时设施，
-- 把已经核实过名字的那些原样报出来，至少能答上"这东西还有多久"。
--
-- 【怎么排版】名字本身就是前缀："熄灭: 1分20秒"、"修复: 30秒"。
-- 查不到名字的，只出时间、不出前缀：一整行就是"1分20秒"。
--
-- 【v2.3.5 改】此前统一挂"计时器:"前缀、把名字挤进值列("计时器: 熄灭 1分20秒")。
-- 两处都不对：
--   · "计时器"是把实现细节(它来自 timer 组件)当成了标签。玩家要看的是
--     "什么还有多久"，不是"这是一个计时器"；面板其余每一行也都是拿事情本身
--     作前缀。名字既然已经翻成中文了，它就该待在前缀列。
--   · 查不到名字时原样摆 timer 的 id(hivegrowth、verdant_replant_cooldown)，
--     中文玩家看不懂，英文玩家一样看不懂——它不是英文单词，是代码里的变量名，
--     摆出来读着像面板坏了。但整条丢掉又等于把这个兜底功能废了(模组自造的
--     timer 必然查不到)。所以留时间、去名字：答得上"还有多久"，不说不懂的话。
-- 想让某条计时器带上名字，办法是把它补进 TIMER_NAMES，不是靠兜底。
--
-- 【为什么要挡掉一批】原版光是 StartTimer 就有一百多种名字，其中绝大多数
-- 是 AI 内部冷却(stalker.lua:383 snare_cd、各 boss 的 spin_cd/dropkick_cd…)
-- 与嘴碎计时(pigman 的 complain_time、speak_time)，报出来纯属噪音。
-- 规则：以 cd(含 _cd) / _cooldown 结尾的一律不报，另加一张明确的噪音名单。
-- 已经有专门行在讲的(喷发/世界设置计时器/裂隙阶段)也挡掉，免得同一件事
-- 说两遍。
----------------------------------------------------------------
--
-- 【名字是逐个读原版源码定的，不是按字面猜的】每一条后面都注了出处与"到点会
-- 发生什么"。判据只有一条：玩家会不会想知道"还有多久"。会，就给中文名；
-- 不会(内部状态机/音效调度/一次性初始化/"最近做过某事"的节流标记)，就挡掉。
-- 拿不准一律挡掉——少一行只是少一行，报一个玩家看不懂的英文单词才是坏。
----------------------------------------------------------------
local TIMER_NAMES = {
    hiveregen   = _L"蜂巢再生",       --beequeenhive.lua:218/229
    --【名字别写成"胡子领主"】rabbit.lua:150-168 到点走 BecomeRabbit /
    --BecomeWinterRabbit——计的是"这只胡子领主还能维持多久"，到点是**变回去**。
    --写成"胡子领主: 3分20秒"读起来成了"3分20秒后变成胡子领主"，正好说反。
    --同名计时器 bunnyman.lua:119、monkey.lua:338/361 也用。
    forcenightmare = _L"变回原样",
    grow        = _L"生长",           --planted_tree.lua:91、rock_avocado_fruit.lua:310
    respawndelay = _L"重生",          --waveyjones.lua:448
    --荧光花/萤火花的一亮一灭。turnoff 到点光灭、recharge 到点重新亮
    --(flower_cave.lua:163/177 与 :138/175，lightflier_flower 同构)
    turnoff     = _L"熄灭",
    recharge    = _L"重新亮起",
    --生长 / 再生 / 重生
    hivegrowth  = _L"蜂巢生成",       --beequeenhive.lua:329 第三阶段结束，长出蜂后巢
    growantler  = _L"长鹿角",         --deer.lua:121 无眼鹿重新长出鹿角
    growTail    = _L"尾巴重生",       --SGgrassgekko.lua:158 草壁虎长回尾巴，可再割
    cocoon_regrow_check = _L"藤茧重生",  --watertree_pillar.lua:273 周围重长海藤茧
    regrow_oceantreenut = _L"树果生长",  --watertree_pillar.lua:268 重长疙瘩树果
    hedgerespawn = _L"猎犬重生",      --statueharp_hedgespawner.lua:143 竖琴雕像再刷一批
    spread      = _L"蔓延",           --weed_plants.lua:338 杂草向周围扩散
    rock_ice_change = _L"形态变化",   --rock_ice.lua:299 迷你冰川按季节融化/长大
    --产出 / 加工
    HatchTimer  = _L"孵化",           --mooseegg.lua:57 麋鹿鹅蛋开始破壳
    CallMoose   = _L"麋鹿鹅到来",     --components/moosespawner.lua:85 筑巢地生成麋鹿鹅(官方 MOOSE1/2 = 麋鹿鹅)
    WantsToLayEgg = _L"产蛋",         --components/moosespawner.lua:59 麋鹿鹅去找巢下蛋
    composting  = _L"堆肥",           --compostingbin.lua:15 一轮堆肥完成
    drilling    = _L"耕地",           --farm_plow.lua:156 钻地结束翻出耕地
    refreshwares = _L"补货",          --wanderingtrader.lua:171 流浪商人刷新货物
    training    = _L"训练",           --gym.lua:103 一轮训练结束
    salty       = _L"积盐",           --polly_rogers.lua:170 波莉再积一层盐
    shed        = _L"掉落树枝",       --grassgator.lua:56 草鳄可再抖一次身
    --修复 / 恢复 / 冷却
    repair      = _L"修复",           --dustmothden.lua:70 巢修好 / eyeofterror_sinkhole.lua:54 地洞愈合
    nextrepair  = _L"修复",           --antlion_sinkhole.lua:55 坑洞修复一级
    overloaded  = _L"过载恢复",       --winona_battery_high.lua:786 过载解除，重新供电
    shardload   = _L"宝石充能",       --winona_battery_high.lua:783 电池宝石回满
    mooncharge  = _L"月石充能",       --moonbase.lua:425 满月充能结束，法杖升级
    --atrium_gate:401 与 terrarium:313 用的是 worldsettingstimer 不是 timer，
    --兜底读不到；这条实际只为模组自造的同名计时器留着。
    cooldown    = _L"冷却",
    offeringcooldown = _L"贡品冷却",  --perd.lua:87 冷却结束火鸡才再吐钱袋
    salad       = _L"沙拉冷却",       --hermitcrab.lua:323 冷却期内不收鲜花沙拉
    has_snack   = _L"零食冷却",       --carnival_crowkid.lua:24 可以再收一份零食
    salt        = _L"舔盐效果",       --saltlicker.lua:51 效果到期，重新去找盐块
    bathbombed  = _L"浴球失效",       --hermithotspring.lua:474 温泉恢复普通状态
    darktimer   = _L"黑暗消退",       --toadstool_cap.lua:171 菌盖黑暗状态结束
    right_of_passage = _L"通行许可",  --SGmonkeyqueen.lua:172 猴王给的宽限期，期间不袭船
    --消失 / 自毁 / 变质
    despawn     = _L"消失",           --daywalker.lua:966、rabbitkinghorn_chest.lua:60
    despawn_timer = _L"消失",         --pigelitefighter.lua:48
    lifespan    = _L"消失",           --gelblob.lua:756、oceanfish.lua:141
    obliviate   = _L"消失",           --shadowwaxwell.lua:104 暗影仆从存在时间到期
    trap_lifetime = _L"消失",         --alterguardian_phase3trap.lua:262
    dissolve    = _L"消散",           --nonslipgrit.lua:88 防滑砂水洼移除
    errode      = _L"腐蚀消失",       --cursed_monkey_token.lua:49 诅咒饰品寿命到期
    selfdestruct = _L"自毁",          --lavae.lua:80、stalker_minions.lua:96
    self_combustion = _L"自燃",       --miniboatlantern.lua:46 小船灯到点起火
    defusetime  = _L"起爆",           --moonstorm_glass.lua:95 充能月亮玻璃自爆
                                      --(不叫"爆炸"：那个词被伤害类型占着，见 ALIGN/伤害类型表)
    rotting     = _L"腐烂",           --plant_normal.lua:175 成熟作物在地里烂掉
    petal_decay = _L"花朵凋谢",       --gravestone.lua:138 装饰墓碑的花枯萎
    foodspoil   = _L"猎物饿死",       --trap.lua:20 陷阱里的小动物饿死
    --其它
    active_time = _L"进入待机",       --winona_catapult.lua:701 无目标后休眠省电
    boost       = _L"加速",           --winona_catapult.lua:703 技能加速到期
    summon_delay = _L"开始召唤",      --terrarium.lua:445 玻璃容器开始发射光束
    hideandseekover = _L"游戏结束",   --kitcoonden.lua:299 捉迷藏超时
    --stafflight.lua:177 黄水晶杖/蛋白石杖/余烬之星打出的星星，到点熄灭消失
    --(:170 带 inspectable，是玩家自己放的光源)。此前被 TIMER_SKIP 误杀。
    extinguish  = _L"熄灭",
    --terrarium.lua:238 → :448 SpawnEyeOfTerror。玩家激活玻璃容器后最想看的倒计时
    warning     = _L"召唤",
    --wormwood_fruitdragon.lua:50 / wormwood_carrat / wormwood_lightflier
    --到点宠物原地消失、甩出一颗果实
    finish_transformed_life = _L"结果实",
    --rock_ice_temperature.lua:14 按当地温度升降一级形态(长大或融化)，
    --与上面 rock_ice_change 是同一件事的新版实现，共用译名
    updatestage = _L"形态变化",
    --corpses.lua:17 尸体变成月能变异生物
    revive_timer = _L"变异",
    --corpses.lua:16 尸体处生成月灵
    spawn_gestalt = _L"月灵出现",
    --ancienttree_fruits.lua:21 远古树宝石果孵化(与麋鹿鹅蛋的 HatchTimer 是两个 id)
    hatch_timer = _L"孵化",
    --oceanwhirlportal.lua:253 漩涡传送门关闭
    closewhirlportal = _L"关闭",
}
--与已有行重复、或纯属内部噪音的，一律不进兜底
local TIMER_SKIP = {
    spew_hot_air = true, spew_miasma = true,          --"喷发:"行
    trynextstage = true,                              --裂隙阶段(世界面板)
    complain_time = true, speak_time = true,          --嘴碎
    decay = true, buffover = true, regenover = true,  --另有腐烂/增益行
    lifetime = true, remove = true, disperse = true, stagger = true,
    --各适配文件已有专门的行在讲同一个计时器，措辞比兜底准、还带实体判定。
    --那些模组没装时这些实体压根不存在，挡掉不会误伤原版内容。
    revive = true, close = true, respawn = true,      --深埋之下 ipdst_beneath:369/371/377
    verdant_replant_cooldown = true,                  --深埋之下 ipdst_beneath:373
    do_stageup = true,                                --樱花林 ipdst_cherryforest:384
    --extinguish 不在这里：原版 stafflight.lua:177 就在用(黄水晶杖/蛋白石杖/
    --余烬之星打出的星星，到点熄灭)，挡掉是误杀。田园物语那条同名计时器
    --由 ipdst_storyoffarm:211 自己的专门行处理，两边措辞一致，不会重复。
    --纯内部状态机/视觉调度，且都挂在玩家高频悬停的东西上，报出来只有噪音。
    --名字与出处逐个在原版 scripts/ 里 grep 过 StartTimer，不是猜的。
    facetime = true,            --mermbrain:92、mermguardbrain:207、cozy_bunnymanbrain:224 转身朝向
    spin = true,                --veggies:341 兔年旋转动画(所有蔬果都有)
    blink = true,               --winter_ornaments:74/236 闪烁
    acidvisualsupdate = true,   --mushtree:120/235 酸雨视觉刷新
    played_recently = true,     --abigailbrain:53、ghost:183 内部节流
    dominant = true,            --crittertraits:112/131 宠物特质
    reactiondelay = true, laughter = true,            --waveyjones:111/185/236
    getdistance = true,                               --shark / SGshark 内部测距
    lookforfish = true, fished_recently = true,       --oceanvine_cocoon、otter
    resetnap = true, resetallysummon = true,          --molebat:155/167
    cleannest_timer = true, rememberinitiallocation = true,  --molebat:176/322
    mimic_blocker = true, runaway_blocker = true,     --itemmimic_revealed、alterguardian_phase3
    initialize = true,          --lunarrift_portal / shadowrift_portal / fused_shadeling
    doupdate = true,            --boatrace_checkpoint_indicator
    do_glow = true, do_terraforming_fx = true, make_debris = true,
    finish_spawnin = true, pulse = true, start_charge = true, toot = true,
    wagstaff_movetime = true, expiretime = true,      --wagstaff_npc、moonstormmanager
    --【纯 AI/动画状态机】只出现在原版 stategraphs/ 或 brains/ 里的计时器，
    --一律是技能冷却、动作节拍、AI 决策节流，对玩家没有任何意义。
    --(唯一的例外 growTail 在上面的命名表里——它是草壁虎长回尾巴，玩家真的会等)
    DisarmCooldown = true, GroundPound = true, Yawn = true, beckon = true,
    bottledelay = true, calmtime = true, carrot_game_start = true, channel = true,
    channeltick = true, cheertimer = true, do_end_cast = true, endstun = true,
    facetarget = true, facetime_delay = true, finish_spawn = true, fishingtime = true,
    gem_shine = true, hermit_grannied = true, hit = true, idletimer = true,
    minleaptime = true, monkey_biz = true, multiwield = true, rammed = true,
    pillow_minigame_swing_delay = true, rowcooldown = true, sat_on_chair = true,
    satiated = true, shouldspincheck = true, soaked_in_hotspring = true, soaktime = true,
    splashdelay = true, stomptimer = true, targetboatdelay = true, trappedtimer = true,
    try_throw_buoy = true, wincheer = true, yotr_carrotgamecooldown = true,
    yotr_waitforplayertoeat = true,
    --【挂在真实 prefab 上，但仍然是内部流程】逐个读过源码：
    --音效调度 / 动画节拍 / 一次性初始化
    sound1 = true, sound2 = true, start_loop_sfx = true, turn_on_light = true,
    closeportal = true, start_pulse = true, finish_pulse = true, equipweapon = true,
    primehounds = true, gotospawn = true, docheckpointsetup = true, unpauseupdate = true,
    be_removed = true, localoffering = true, localoffering_pst = true,
    avenging_ghost_attack = true, startproximityscan = true,
    ANNOUNCE_WX_SCANNER_FOUND_NO_DATA = true, ANNOUNCE_WX_SCANNER_NEW_FOUND = true,
    --地形改造的内部流程(实体带 NOCLICK 或本身就是 FX，悬停不到)
    do_appear = true, do_earlyexit = true, do_finish = true, do_deterraform_cleanup = true,
    do_forcefinishterraforming = true, try_crystals = true, undo_terraforming = true,
    --惊慌 / 眩晕 / 仇恨切换 / 朝向节流
    panic = true, panicing = true, contest_panic = true, dangertime = true,
    shouldhide = true, stunned = true, taunt = true, targetswitched = true,
    dontfacetime = true, disengage = true, divetask = true, resettoss = true,
    ram_quake = true, investigating = true, justspawned = true, recently_spawned = true,
    teleport_home = true, sleeping_relocate = true, relocate_wagstaff = true,
    --"最近做过某事"的节流标记 / 内部计数器复位
    shardloaddelay = true, wobybuck = true, wagstaff_npc_blueprints = true,
    hideandseekwarning = true, try_evil_flower = true, resetcloud = true,
    --【常量拼出来的名字】原版有一批 timer 名写成 local X = "..." 再 StartTimer(X)，
    --按字面量 grep 扫不到，所以这张表以前整片漏掉。逐个回原版核过，全是内部流程：
    angry = true, stepping_delay = true,              --chest_mimic:256/413、itemmimic_revealed:165
    block_retargets = true,                           --abigail:542
    dump_loot_at_home = true,                         --otter:130
    picked_something_up_recently = true, ate_recently = true, steallootcooldown = true,  --otterbrain
    entitysleep_generate_loot = true, push_sleep_anim = true,  --otterden:264/297
    interaction_cooldown = true,                      --chest_mimicbrain:49
    brilliancecooldown = true,                        --birds_mutant_rift:59
    seedmiasma = true,                                --shadowrift_portal:427
    finishspawn = true,                               --wormwood_mutantproxy:72
    indicator_found = true,                           --boatrace_spectator_dragonling:135
    begin_delay = true, end_delay = true,             --carrot_spinner:91/92
    mitedebuff_timer = true,                          --meats:856
    stop_vined_debuff = true,                         --wormwood_vined_debuff:94
    wx78_shadow_fuel_debuff = true,                   --wx78_shadow_fuel_debuff:26
    not_hungry = true,                                --shadowthrall_centipede_brain:75
    erode_timer = true,                               --corpses:283 语义核不实，按"拿不准一律不报"
    --【WX78 与药水挂在玩家自己身上的】纯内部 tick，见下面玩家过滤那段的说明
    chargeregenupdate = true, moisturetrackingupdate = true, hungerdraintick = true,
    heatsteam_tick = true, pooptick = true,
    claw_regen_delay = true, wortox_panflute_playing = true,
    --世界管理器组件上的调度，玩家悬停不到管理器
    moonstorm_experiment_complete = true, endrift = true, spawndelay = true,
    flyoff = true, flotsamgenerator_sink = true,
    --挂在 debuff / FX 实体上，玩家点不到也悬停不到
    expire = true, explode = true, merm_heal = true,
    --蜂后巢的一次性初始化(世界生成、蜂后未被杀时直接长出巢)；
    --真正有意义的 hivegrowth 在命名表里
    firsthivegrowth = true, shorthivegrowth = true,
    --月石充能的前置延迟与 FX 分级，只有 mooncharge 有实际意义。
    --【mooncharge2/3 必须挡】moonbase.lua:407/408 里 mooncharge 与 mooncharge2 是
    --**同时**启动、时长不同；2 到点只把 FX 调到 2 级并起 3，3 只换 FX 和音乐，
    --都不是"法杖升级"。不挡的话剥尾数会让它们一起命中 mooncharge，满月月台上
    --出现两三行"月石充能: 不同时间"，玩家分不出哪个是真的。
    fullmoonstartdelay = true, moonchargepre = true,
    mooncharge2 = true, mooncharge3 = true,
    --【太泛的名字不认】shadow_pillar 的 "delay"/"warningtime" 这类通用词，
    --别的模组很可能拿同一个词干别的事；给它安一个中文名比显示英文更糟——
    --那是在替别人的代码瞎解释。
    --(warning 已移入命名表：全原版只有 terrarium.lua:238 一处，到点 :448
    -- SpawnEyeOfTerror，是玩家激活玻璃容器后最想看的倒计时，不算泛名。)
    delay = true, warningtime = true,
}
--一个实体最多报几条：多了会把面板顶宽，而且越靠后越像内部状态
local TIMER_MAX = 3

----------------------------------------------------------------
-- 技能冷却(以 cd / _cooldown 结尾的计时器)
--
-- 通用计时器兜底把这一类整体挡掉(它们是 AI 冷却，一条一行太吵)；这里把
-- 其中真正是 Boss 技能的那些收拢成一行："技能冷却: 扑头 5秒  召唤蝙蝠 12秒"。
-- 打 Boss 时最想知道的就是"那招还有多久能再放"。
--
-- 【名字怎么定的】全原版以 cd/_cooldown 结尾的计时器 83 个，逐个看了它在哪个
-- 状态里启动、时长取哪个 TUNING 常量(核对基准 759671)。招式名按动作直译，
-- 同一个 id 在几只怪身上意思一致时共用一个名字(summon_cd：天体英雄召唤月灵、
-- 兔王召唤兔人，都写"召唤")。
-- 【不收的】不是招式的一律不进表：受击音效节流 hitsound_cd、鱼人王喊饿
-- hungrytalk_*、垃圾堆掉落节流 loot_spawn_cd、海树施肥 enriched_cooldown、
-- 进食节流 eat/gobble_cooldown、普通攻击间隔 attack_cooldown(月亮寄生植物)、
-- 一两秒的动作节拍(jump_cooldown、regen_stun_cooldown、patch_boat_cooldown…)、
-- 仇恨牵引 leash_cd、兔王硬直后的通用冷却 ability_cd。表外的照旧不显示。
----------------------------------------------------------------
local COOLDOWN_NAMES = {
    --【只收 Boss 的招式】这一行只在带 epic 标签的目标上出现(见调用处)，所以表里
    --只留 epic 生物用得到的 id。普通怪专用的(无眼鹿施法、暴戾兔王飞踢、敌意虚影、
    --暗影傀儡、地热螨、沙拉蝾螈、鱿鱼、奇形鸟、伯尼…)不收——收了也永远不显示。
    --同一个 id 普通怪也在用的(石虾的 bouldercd、蝙蝠的 chompcd)无妨：
    --普通怪过不了 epic 那一关。
    --【怎么核的】每个 id 都看了：在哪个状态/函数里启动、哪一处用 TimerExists 拦着
    --哪个招式、时长取哪个 TUNING。招式放出一个有官方名字的东西时，直接用那个
    --官方名(chinese_s.po 的 STRINGS.NAMES)，不另起名。Boss 名也照官方。
    --岩石大师 rocky_boss
    --  bouldercd：rocky_bossbrain.lua:19 ShouldShield 拦的是"缩成石头躲起来"，
    --  进战斗时暂停(rocky_boss.lua:432)——不是投石
    bouldercd = _L"缩壳",
    dashcd = _L"冲撞",                    --SGrocky.lua:185 ChooseAttack
    --猎犬蝙蝠 bat_boss：chompcd 拦的是 chomp_attack(SGbat.lua:100/1055)，
    --CanHatTarget 判的是对方头上能不能被扑上去——扑到头上当帽子
    chompcd = _L"扑头",
    howlcd = _L"召唤蝙蝠",                --SGbat.lua:315 TrySummon 从蝙蝠洞放出蝙蝠
    --暗影憎恶 shrouden(SGshrouden.lua:14/77/70)
    opticblastcd = _L"光束", portalcd = _L"传送门攻击",
    teleportcd = _L"传送",                --teleport_loop：化成一滩黏液移动，invisible
    --远古织影者 stalker_atrium(stalkerbrain.lua:62-109，stalker.lua:556/890)
    snare_cd = _L"化石笼子",              --SpawnSnare → fossilspike「化石笼子」
    spikes_cd = _L"化石骨刺",             --SpawnSpikes → fossilspike2「化石骨刺」
    minions_cd = _L"召唤编织暗影",        --stalker_minion「编织暗影」
    channelers_cd = _L"召唤看不见的手",   --shadowchanneler「看不见的手」
    mindcontrol_cd = _L"精神控制",
    --恐怖之眼 eyeofterror / 蜂王 beequeen
    charge_cd = _L"冲锋",
    spawneyes_cd = _L"召唤窥视者",        --eyeofterror_mini「可疑窥视者」
    --beequeenbrain.lua:66 TryFocusTarget / eyeofterrorbrain.lua:60
    --TryFocusMiniEyesOnTarget：都是命令手下集中攻击同一个人
    focustarget_cd = _L"集火",
    spawnguards_cd = _L"召唤嗡嗡蜜蜂",    --beeguard「嗡嗡蜜蜂」
    --克劳斯 klaus：command_cd 是指挥两只宝石鹿施法(SGklaus.lua:84)
    chomp_cd = _L"撕咬", command_cd = _L"指挥宝石鹿",
    --天体英雄 alterguardian_phase1~3 / 天体后裔 alterguardian_phase4_lunarrift
    summon_cd = _L"召唤", summon_cooldown = _L"召唤",
    roll_cooldown = _L"翻滚",
    spike_cd = _L"月光玻璃尖刺",          --alterguardian_phase2spike「月光玻璃尖刺」
    spin_cd = _L"旋转",                   --天体英雄二阶段 / 远古戍卫塔
    traps_cd = _L"启迪陷阱",              --alterguardian_phase3trap「启迪陷阱」
    supernova_cd = _L"超新星",
    --附身座狼 warg(SGwarg.lua:15) / 晶体独眼巨鹿 deerclops(SGdeerclops.lua:311)
    flamethrower_cd = _L"喷火", laserbeam_cd = _L"激光",
    --龙蝇 dragonfly / 毒菌蟾蜍 toadstool
    groundpound_cd = _L"震地", pound_cd = _L"震地",
    mushroombomb_cd = _L"炸弹蘑菇",       --mushroombomb「炸弹蘑菇」
    mushroomsprout_cd = _L"孢子帽",       --mushroomsprout「孢子帽」(引导长出)
    sporebomb_cd = _L"孢子炸弹",
    --战争瓦器人 wagboss_robot(SGwagboss_robot.lua:415-446)
    hackdrones_cd = _L"骇入无人机",       --手下为零时才放，骇入场上的无人机当兵
    leap_cd = _L"跳跃",
    missiles_cd = _L"热追踪导弹",         --wagboss_missile「热追踪导弹」
    orbitalstrike_cd = _L"轨道打击", tantrum_cd = _L"暴走",
    leapattack_cooldown = _L"跳砸",       --远古守护者 minotaur
    --帝王蟹 crabking
    freeze_cooldown = _L"冰冻", spell_cooldown = _L"施法",
    seastacksummon_cooldown = _L"召唤海蚀柱",  --seastack「海蚀柱」
    --梦魇疯猪 / 拾荒疯猪 daywalker / daywalker2
    roar_cd = _L"咆哮", stalk_cd = _L"潜行追猎",
    --大霜鲨 sharkboi
    standing_dive_cd = _L"钻冰",          --standing_dive_jump_pre：原地钻进冰层
    torpedo_cd = _L"鱼雷冲刺",
    quickjump_cd = _L"快速跳跃",          --远古戍卫塔 vault_pillar_guard
    --【蚁狮 wall_cd 不在表里】它挂在 worldsettingstimer 上(antlion.lua:468)，
    --不是 timer，这一行读不到
}local COOLDOWN_MAX = 4
--同名 id 在某只怪身上不是招式的，按 prefab 单独排除。
--《深埋之下》巨型蠕虫的 spike_cd 是"尖刺被破坏后多久恢复"，不是地刺招式，
--而且 ipdst_beneath 的 EmitMegaWorm 已有"尖刺状态"专门行。
local COOLDOWN_SKIP = {
    worm_megaboss = { spike_cd = true },
}

--收拢成一行的值；没有正在冷却的招式就返回 nil。
--放在文件级：所在分节常量已多，见文件头 RK 说明。
local function CooldownRow(timer, prefab)
    if timer == nil or type(timer.timers) ~= "table" or timer.GetTimeLeft == nil then return nil end
    local skip = prefab ~= nil and COOLDOWN_SKIP[prefab] or nil
    local items = {}
    for name in pairs(timer.timers) do
        local skill = type(name) == "string" and COOLDOWN_NAMES[name] or nil
        if skill ~= nil and skip ~= nil and skip[name] then skill = nil end
        if skill ~= nil then
            local ok, left = GLOBAL.pcall(timer.GetTimeLeft, timer, name)
            if ok and type(left) == "number" and left == left and left > 0 then
                local okp, paused = false, false
                if timer.IsPaused ~= nil then okp, paused = GLOBAL.pcall(timer.IsPaused, timer, name) end
                table.insert(items, { skill = skill, id = name, left = left, paused = okp and paused == true })
            end
        end
    end
    if #items == 0 then return nil end
    --按招式名排，次序不随剩余时间跳
    table.sort(items, function(a, b)
        if a.skill ~= b.skill then return a.skill < b.skill end
        return a.id < b.id
    end)
    local parts = {}
    for i, it in ipairs(items) do
        if i > COOLDOWN_MAX then break end
        table.insert(parts, it.skill .. " " .. FmtTime(it.left) .. (it.paused and _L"(暂停)" or ""))
    end
    return table.concat(parts, "  ")
end



--增益名。全部取自 Insight debuffs 表(chinese.lua:423-500)，去掉颜色标签。
--表外的 prefab 走 STRINGS.NAMES，再不行就原样显示 prefab——不猜、不编。
local BUFF_NAMES = {
    buff_attack             = _L"攻击提升",
    buff_playerabsorption   = _L"伤害减免",
    buff_workeffectiveness  = _L"工作效率",
    buff_moistureimmunity   = _L"防潮",
    buff_electricattack     = _L"电击",
    buff_sleepresistance    = _L"睡眠抵抗",
    healingsalve_acidbuff   = _L"耐酸性",
    tillweedsalve_buff      = _L"生命回复",
    healthregenbuff         = _L"生命回复",
    sweettea_buff           = _L"理智回复",
    nightvision_buff        = _L"夜视",
    wintersfeastbuff        = _L"冬季盛宴加成",
    --万圣节药水：debuffs 表的键是 halloweenpotion_<名>_buff，但增益实体的
    --prefab 带大小档(halloweenpotion_buffs.lua:216/236-241)，我们读的是 prefab
    halloweenpotion_health_small_buff  = _L"生命回复",
    halloweenpotion_health_large_buff  = _L"生命回复",
    halloweenpotion_sanity_small_buff  = _L"理智回复",
    halloweenpotion_sanity_large_buff  = _L"理智回复",
    halloweenpotion_bravery_small_buff = _L"勇敢面对蝙蝠",
    halloweenpotion_bravery_large_buff = _L"勇敢面对蝙蝠",
}

--调料 → 它的 buff(去重用：调味行已量化过的 buff，食物效果行不再重报)
local SPICE_BUFF = {
    SPICE_GARLIC = "buff_playerabsorption",
    SPICE_SUGAR  = "buff_workeffectiveness",
    SPICE_CHILI  = "buff_attack",
}

--v1.4.0 起本文件不再有"附魔在不在"的分支：所有常规数值一律自采。
--理由见 modmain 顶部的说明——附魔那一侧的同名行存在可验证的缺陷
--(描述截断20字、武器范围凭空写1、伤害为0也照发、工具行 pairs 乱序、
-- 三条行的发送代码已被注释成死行)，同一信息不存在"它在场就让它出"的道理。
--面板侧对应地把这些键整体压掉(ipdst_panel 的 SUPERSEDED)，装不装它都零重复。
----------------------------------------------------------------
-- 装备的"特殊功能"
--
-- 【为什么要单开一段】面板其余的行都在回答"这件装备的数值是多少"，这一段回答
-- 另一个问题："它除了数值以外还会做什么"。原版有相当一批装备，招牌功能既不是
-- 组件也不是数值——蜂王冠把负理智光环反转、鳞甲完全免疫火焰、饥饿腰带降饥饿
-- ——而面板此前只显示护甲和防水，它们看上去跟普通头盔没区别。
--
-- 两条来源，先通用后专用，都汇到同一条「特性:」行(玩家不必知道这个区别)：
--   · 通用：能从组件或 pristine 标签判出来的。一条规则覆盖上百件装备，内容
--     模组新增的同类装备也自动适用，不需要有人来补表。
--   · 专用：功能写在 SetOnEquip 闭包里、物品实体上毫无痕迹的，只能按 prefab
--     认，表在 scripts/ipdst_equipspecial.lua(那份文件头有详细说明)。
--
-- 【标签表为什么是数组不是哈希表】pairs 的遍历次序在 Lua 里不确定，用哈希表
-- 会让同一件装备两帧之间行序乱跳(与通用计时器那段同一个坑)。
-- 【认不出的一律不写】未登记的 restrictedtag / resistance 标签直接跳过，不把
-- 英文标识符摆给玩家看——与计时器那段同一条规矩。
----------------------------------------------------------------
local TRAIT_TAGS = {
    --复活：amulet(护符)、meat_effigy(肉块雕像)、touchstone(触摸石) 共用
    { "resurrector",            _L"死亡时复活" },
    --molehat/nightvision_buff 一类；playervision.lua:43
    { "nightvision",            _L"夜视" },
    --deserthat/moonstorm_gogglesshat/lunarplanthat/pumpkinhat；playervision.lua:50
    { "goggles",                _L"沙尘暴、月亮风暴中视野不受遮挡" },
    --tree_rocks.lua:504-511 石化树落石会被弹开
    { "hardarmor",              _L"免疫石化树落石" },
    --SGwilson.lua:1950 被击退距离大幅减小
    { "heavyarmor",             _L"大幅抗击退" },
    --miasmadebuff.lua:5 瘴气持续掉血
    { "miasmaimmune",           _L"免疫瘴气" },
    { "acidrainimmune",         _L"免疫酸雨" },
    { "lunarhailprotection",    _L"免疫月亮冰雹" },
    --player_common_extensions.lua:896 被吓到的 -10 理智
    { "spook_protection",       _L"免疫惊吓掉理智" },
    --sleepingbaguser.lua:65/81 睡帐篷、铺盖时理智回复 x1.3(GOODSLEEP_SANITY)
    { "good_sleep_aid",         _L"睡觉理智回复x1.3" },
    --星体投影抽取理智时的保护
    { "gestaltprotection",      _L"防星体投影吸取理智" },
    --vault_runes.lua:7 / actions.lua:1214
    { "ancient_reader",         _L"可读远古金库符文" },
    --thurible 一类：主动吸引暗影生物
    { "shadowlure",             _L"吸引暗影生物" },
    --playercontroller.lua:44 屏幕上显示地皮网格
    { "turfhat",                _L"显示地皮网格" },
    --componentactions.lua:62 可检视作物
    { "plantinspector",         _L"可检视作物" },
    --playervision.lua:56 土壤养分可视化
    { "nutrientsvision",        _L"可查看土壤养分" },
    --farmplantstress.lua:108 作物会说出具体不满的原因
    { "detailedplanthappiness", _L"显示作物不满的原因" },
}

--equippable.restrictedtag → "谁能穿"。认不出的标签不出行。
local RESTRICTED_NAMES = {
    strongman              = _L"沃尔夫冈",
    plantkin               = _L"沃姆伍德",
    wathgrithrshielduser   = _L"薇格弗德",
    pocketwatchcaster      = _L"旺达",
    slingshot_sharpshooter = _L"沃尔特",
    nabbaguser             = _L"沃拓克斯",
    merm_npc               = _L"鱼人",
}
--反过来的一个：这个标签除薇格弗德外人人都有(wathgrithr.lua:136 把它去掉了)，
--所以它的含义是"唯独她不能戴"，不能套用"仅X可装备"的句式。
local RESTRICTED_EXCLUDE = { usesvegetarianequipment = _L"薇格弗德" }

--resistance 组件的 tags(resistance.lua:8 是 tag→tag 的表) → 中文伤害类别
local RESIST_NAMES = {
    _combat          = _L"战斗伤害",
    explosive        = _L"爆炸",
    quakedebris      = _L"地震落石",
    lunarhaildebris  = _L"月亮冰雹",
    caveindebris     = _L"洞穴塌方",
    trapdamage       = _L"陷阱",
    rock_tree        = _L"石化树落石",
}
local RESIST_ORDER = { "_combat", "explosive", "quakedebris", "lunarhaildebris",
                       "caveindebris", "trapdamage", "rock_tree" }

--按 prefab 认的那一批(见 scripts/ipdst_equipspecial.lua)
local EQUIP_SPECIAL = GLOBAL.require("ipdst_equipspecial")

----------------------------------------------------------------
-- 作业产物（lootdropper 掉落表）—— v2.7.0 新增
--
-- 【为什么读组件而不是列 prefab 表】掉落全部来自 lootdropper 的几个静态字段，
-- GenerateLoot(components/lootdropper.lua:186-249) 只是把它们按固定次序摊开再
-- 逐项掷骰。照同一个次序读字段、不掷骰，得到的就是"这东西会掉什么"的完整答案。
-- 原版与模组共用这一套组件，所以模组的矿石、可开采植物不需要逐个适配——实测
-- 254 个定义可开采实体的模组文件里，只有 2 个不在这条路上。
--
-- 【为什么不按"玩家手里拿的工具"来判定该显示什么】因为掉落根本不看工具：
-- GenerateLoot 只读组件字段加 GetLuckyUser() 的幸运值。按工具判定等于答另一个
-- 问题("你现在能不能采")，空手悬停反而什么都看不到；更要紧的是它会让行内容
-- 变成"悬停者背包状态"的函数，于是服务端那条"内容没变就不发包"的指纹
-- (见本文件 ent_req 里的说明)每换一次手就失效一次——静态目标从几乎不发包
-- 变成频繁重发，客户端按 GUID 的缓存也会拿旧行垫着。
--
-- 【也不必"按作业类型全部列出来"】workable.action 是单个 Action
-- (workable.lua:65-66 SetWorkAction 就一句 self.action = act)，任一时刻只有一个
-- 动作、一张表。看起来"既能砍又能挖"的那些(常青树/桦树/蘑菇树…共 12 个原版
-- 文件)是状态机：树是 CHOP，砍倒变树桩时组件被改成 DIG，掉落表同时换掉；
-- 岩树 tree_rocks 更是 CHOP → MINE → 再换一张。读当前组件拿到的本来就是
-- 当前状态那一张，连生长阶段都自动跟着走(evergreens.lua:254/278/300 按
-- short/normal/tall 换 SetLoot)。
--
-- 【lootsetupfn 跑在代理上，而且跑两遍】见下面「lootsetupfn 的代理执行」与
-- LootSources：它可能在里面掷骰(大理石灌木 marbleshrub 按幸运掷一次决定掉
-- 1 个还是 2 个)，所以按"随机全取最好 / 全取最差"各跑一遍，合成数量范围。
--
-- 【ifnotchanceloot 不报】它的语义是"一个概率项都没中时才掉"，并不进"数量 +
-- 概率"这个形状；原版只有蜗牛(slurtle.lua:211/250)用它，而蜗牛不可开采。
-- 宁可少说一项，也不要编一个读者理解不了的写法。
--
-- 【概率是基础值】GetChance(:173-184) 会对 chance < 1 的项套最后作业者的幸运值
-- (LuckFormulas.LootDropperChance)，chance >= 1 的保底项不受影响。面板上不标
-- "基础"二字：对绝大多数人是噪音，而幸运值本身在原版里也没有可见读数。
----------------------------------------------------------------
--允许出「产物:」行的作业动作。判据只有一条：**该动作的作业回调确实会调用
--lootdropper:DropLoot()**，掉落表才真的是这个动作的产物。逐个核过：
--  MINE   开采 —— rocks.lua:168-172 OnWork 里 DropLoot。43 个原版文件配了表。
--  CHOP   砍   —— 树砍倒后 DropLoot(evergreens.lua:160/515/518/556)，掉落由
--                 SetLoot 按生长阶段换，读到的就是当前这一档。
--  HAMMER 敲   —— 建筑大多不另配掉落表，返还走 droprecipeloot 查 AllRecipes
--                 再乘 HAMMER_LOOT_PERCENT(见下面 CollectLoot 里那一段)。
--                 原版 108 个"看不到掉落表"的可锤文件正是靠这条覆盖。
--
--【NET 绝不能进】捕捉的回调是把实体本身塞进背包(butterfly.lua:44-52
--worker.components.inventory:GiveItem(inst))，根本不碰掉落表。而蜜蜂这类既
--可捕捉、又带 lootdropper 的，那张表是**被打死**时的掉落——开了就会对着一只
--活蜜蜂写"捕捉给蜂刺"。这是本表唯一会让面板说假话的口子。
--【DIG 不进】挖掘产物普遍是 SpawnLootPrefab("dug_"..prefab) 直生
--(berrybush.lua:186)，掉落表是空的；树桩那一下同样是直生(evergreens.lua
--dig_up_stump 的 SpawnLootPrefab("log"))且 SetLoot({})。开了绝大多数场合不出行，
--而"有时候有有时候没有"比"从来没有"更让人以为是面板坏了。
--【模组自定义的作业动作不在表里】它们的 id 不是这三个，自然不出行。保守，
--但不会说错——我们无从知道对方的回调到底掉不掉这张表。
local WORK_LOOT_ACTIONS = { MINE = true, CHOP = true, HAMMER = true }

--一行最多列几种产物。既是版面考虑，也是协议考虑：单行过长时
--U.BatchEncodedRows 切不动它(按整行切)，整包可能撞上引擎那道约一千字节的
--硬限而被静默丢弃——表现是"后面几行莫名其妙不显示"。
local LOOT_MAX_KINDS = 12
--配方返还展开的层数上限。官方 GetRecipeLoot 无上限，这里防模组配方成环。
local RECIPE_LOOT_DEPTH = 3

--不进产物/掉落行的掉落物。
--【雕塑草图】每个 boss 都掉、且只掉一个，信息量约等于"这是个 boss"——而那一点
--面板的名字和「标签:」行早就说了；名字又长，一项就能把整行顶宽。何况原版给它们
--的命名并不齐整：变异版在 STRINGS.NAMES 里有条目，原版 boss 的反而没有
--(CHESSPIECE_BEARGER_SKETCH、CHESSPIECE_DEERCLOPS_SKETCH 都查不到)，照实显示会
--一半中文一半英文 id。整类跳过，两个问题一起解决。
local function LootSkip(prefab)
    return string.match(prefab, "^chesspiece_.+_sketch$") ~= nil
end

----------------------------------------------------------------
-- lootsetupfn 的代理执行
--
-- 【为什么最终还是跑它】月亮变异熊獾、变异巨鹿、变异座狼、疯猪这几只**构造时
-- 一张表都不设**(bearger.lua:828 只 SetLootSetupFn，表要到 :756 的 setupfn 里才
-- 设；daywalker 更是整只没有构造期的表)，不跑就永远是空行——而它们恰恰是最值得
-- 查掉落的一批。
--
-- 【怎么保证不动真组件】给它一张假的 lootdropper：
--   · 几张可变表先浅拷贝到代理身上——否则官方的 AddChanceLoot 会
--     table.insert 进**真**表(它的写法是 if not self.chanceloot then ... end，
--     经 __index 取到真表后就直接往里插)；
--   · 其余字段靠 __index 回落到真组件，setupfn 读什么都读得到；
--   · 官方那几个 Set/Add 方法即使我们没覆盖，经 __index 取到后也是以
--     self = 代理 调用的，写的是代理的字段；
--   · inst 指向真实体——必须如此，setupfn 要靠它判断状态(疯猪查
--     knownlocations、大理石灌木查 statedata)，给个假的只会让它报错或算错。
--
-- 【接受的风险】这是在悬停路径上执行别人写的闭包。原版那批我看过的都是只读
-- 查询，但第三方的担保不了：理论上它可以调 math.random 扰动服务端随机流，或者
-- 往 lootdropper.inst 上写东西(代理拦不住，那是真实体)。所以套 pcall + 独立
-- 熔断器，连续出错就停掉这一条路径，面板其余部分不受影响。真出问题时的表现是
-- "变异 boss 那一行没了"，不是面板坏掉。
----------------------------------------------------------------
--【整条路径共用一个熔断器】这里没有注册环节，也就没有"按提供方分别隔离"的
--条件，与实体自述(DESCRIBE_BREAKER)同一个处境，上限也取同一个 20。取小了不行：
--这条路径最快每秒跑三次，一个 setupfn 抛错的实体被盯上两秒就会把整条路径连同
--原版 boss 一起停掉。日志不会因为上限大而刷屏——DIAG.Report 本身按"子系统+
--错误首行"去重，同一个 bug 只详报一次。
local LOOT_SETUP_BREAKER = DIAG.MakeBreaker(_L"掉落表动态设置", 20)
--掉落相关的字段：代理只认自己这一份，绝不回落到真组件(理由见 __index 那段)。
--与 LootDropper 构造函数(:1-19)加 chanceloottable/droprecipeloot 的字段集对齐。
local LOOT_FIELDS = {
    loot = true, chanceloot = true, ifnotchanceloot = true,
    randomloot = true, randomhauntedloot = true,
    numrandomloot = true, chancerandomloot = true,
    totalrandomweight = true, totalhauntedrandomweight = true,
    chanceloottable = true, droprecipeloot = true, droppingchanceloot = true,
}

local function MakeLootProxy(ld)
    local p = { inst = ld.inst }
    --先把掉落字段整份搬到代理上：表做浅拷贝(否则官方 AddChanceLoot 的
    --`if not self.chanceloot then ... end` 会经 __index 拿到真表再 table.insert
    --进去)，标量直接抄。
    for key in pairs(LOOT_FIELDS) do
        local v = ld[key]
        if type(v) == "table" then
            local copy = {}
            for i = 1, #v do copy[i] = v[i] end
            p[key] = copy
        elseif v ~= nil then
            p[key] = v
        end
    end
    --【__index 为什么要挡住掉落字段】Lua 里给代理的字段赋 nil 不会"遮住"元表：
    --rawget 拿不到就照样回落到真组件。而官方 SetLoot(:30-35) 的语义正是
    --"设了 loot 就把 chanceloot/randomloot/numrandomloot 清掉"——daywalker 的
    --setupfn 第一句就是 SetLoot。不挡的话那几个清除动作全部失效，我们会把真
    --组件上本该作废的 chanceloot 当成还在生效的，读出一份实际不会掉的东西。
    --这是"报错"不是"少报"，比不跑 setupfn 更糟，所以必须挡。
    --非掉落字段(inst、各个方法、trappable…)照常回落，setupfn 读什么都读得到。
    return GLOBAL.setmetatable(p, {
        __index = function(_, key)
            if LOOT_FIELDS[key] then return nil end
            return ld[key]
        end,
    })
end

----------------------------------------------------------------
-- 设置函数里有随机：跑两遍取范围
--
-- 【问题】大理石灌木的 setupfn(marbleshrub.lua:40-53)里有一次 TryLuckRoll：
-- 中等大小掷中只掉 1 个大理石、不中掉大理石+大理石豌豆；长成的必掉 1 个大理石，
-- 另一个掷中是大理石、不中是豌豆。面板每个刷新周期都跑一遍，于是这一秒
-- "大理石x2"、下一秒"大理石x1 大理石豌豆x1"，行在闪。
-- 【做法】跑两遍，第一遍让 math.random 一律给最小值(0；带区间时给下界)，
-- 第二遍一律给最大值，两遍合起来每种产物取最少~最多："大理石x1~2 大理石豌豆x0~1"。
-- 结果是确定的(不闪)，也不再动服务端真实的随机流。TryLuckRoll(componentutil.lua)
-- 是调用时才取 math.random 的，替换管得到；把 math.random 缓存成局部变量的
-- 模组闭包管不到，那种仍按原样掷——与改之前一样，不会更差。
-- 【防死循环】"while math.random() < p do 再加一个 end"这种写法在恒给 0 时
-- 永远为真。前 64 次照给极值，之后翻到另一头，循环自然结束。
----------------------------------------------------------------
local FORCED_RANDOM_FLIP = 64

--在 math.random 恒给极值的情况下执行 setupfn；low=true 给最小值。
--无论成败都把 math.random 还回去。
local function RunSetupForced(fn, proxy, low)
    local m = GLOBAL.math
    local real = m.random
    local calls = 0
    m.random = function(a, b)
        calls = calls + 1
        local lo = low
        if calls > FORCED_RANDOM_FLIP then lo = not lo end
        if a == nil then return lo and 0 or 0.999999 end
        if b == nil then a, b = 1, a end
        return lo and a or b
    end
    local okc, ok = GLOBAL.pcall(LOOT_SETUP_BREAKER, fn, proxy)
    m.random = real
    return okc and ok
end

--掉落数据的来源。没有 lootsetupfn → 只有真组件一份；有 → 在两个代理上各跑
--一遍(随机取最小/最大)，返回两份供合并。跑不成的那份退回真组件(少报不错报)。
local function LootSources(ld)
    if type(ld.lootsetupfn) ~= "function" then return ld, nil end
    local lo, hi = MakeLootProxy(ld), MakeLootProxy(ld)
    local oklo = RunSetupForced(ld.lootsetupfn, lo, true)
    local okhi = RunSetupForced(ld.lootsetupfn, hi, false)
    if oklo and okhi then return lo, hi end
    if oklo then return lo, nil end
    if okhi then return hi, nil end
    return ld, nil
end

--两遍的聚合结果合成一份：每种产物的保底个数取 最少(n)~最多(nmax)，
--一遍里有、另一遍里没有的按 0 算。概率项两遍读的是同一批静态字段，取先出现的那份。
local function MergeLoot(a, b)
    local out, index = { truncated = a.truncated or b.truncated }, {}
    local function add(e)
        local m = index[e.prefab]
        if m == nil then
            m = { prefab = e.prefab, n = e.n, nmax = e.n, chances = e.chances, seen = 1 }
            index[e.prefab] = m
            out[#out + 1] = m
        else
            m.seen = m.seen + 1
            if e.n < m.n then m.n = e.n end
            if e.n > m.nmax then m.nmax = e.n end
            if #m.chances == 0 then m.chances = e.chances end
        end
    end
    for _, e in ipairs(a) do add(e) end
    for _, e in ipairs(b) do add(e) end
    --只在一遍里出现的：另一遍是 0 个
    for _, m in ipairs(out) do
        if m.seen < 2 then m.n = 0 end
        m.seen = nil
    end
    return out
end

--百分比。不足 1% 的(模组可能写 0.001)写 "<1%"，不写 "0%"——"0%" 读起来是
--"不可能掉"，那是假话。
--is_chance：掉落表里的概率项恒 < 1(>=1 的已算进保底)，四舍五入到 100% 会
--看着像必掉，压到 99%。权重占比不受这一条约束(单项池子确实就是 100%)。
local function Pct(x, is_chance)
    local p = math.floor(x * 100 + 0.5)
    if p < 1 then return "<1%" end
    if is_chance and p > 99 then p = 99 end
    return p .. "%"
end

--配方返还的递归展开。与 LootDropper:GetRecipeLoot(:134-161) 同算法：
--每份原料取 ceil(数量 x 折算率)，标了 deconstruct 的原料再按它自己的配方展开。
local function RecipeLoot(recipe, rate, put, depth)
    if type(recipe) ~= "table" or type(recipe.ingredients) ~= "table"
        or depth > RECIPE_LOOT_DEPTH then
        return
    end
    local recipes = GLOBAL.rawget(GLOBAL, "AllRecipes")
    for _, v in ipairs(recipe.ingredients) do
        local amount = type(v.amount) == "number" and v.amount or 0
        local amt = math.ceil(amount * rate)
        --【要夹上界】官方那份没有上界是因为它只在真正掉落时跑一次；这一份挂在
        --悬停路径上，模组配方里一个离谱的 amount 就能把它变成每秒一次的长循环。
        if amt > 64 then amt = 64 end
        for _ = 1, amt do
            if v.deconstruct == true and type(recipes) == "table" then
                RecipeLoot(recipes[v.type], rate, put, depth + 1)
            else
                put(v.type, nil)
            end
        end
    end
end

--按 prefab 聚合掉落表。次序 = GenerateLoot 摊开的次序，因此与实际掉落次序
--一致，而且不走 pairs——同一种矿每局显示完全一样。
--返回 { { prefab, n = 保底个数, chances = { 概率项... } }, ... }
local function CollectLoot(target, ld)
    local order, index = {}, {}
    local function put(prefab, chance)
        if type(prefab) ~= "string" or prefab == "" or LootSkip(prefab) then return end
        local e = index[prefab]
        if e == nil then
            --【超限要留痕】静默丢掉等于少报，而少报和"这东西不掉它"在面板上
            --长得一模一样。记个标记，由 LootText 收尾成省略号——与长值换行的
            --截断符是同一个，观感一致。
            if #order >= LOOT_MAX_KINDS then
                order.truncated = true
                return
            end
            e = { prefab = prefab, n = 0, chances = {} }
            index[prefab] = e
            order[#order + 1] = e
        end
        --chance 为 nil(固定掉落/配方返还)或 >= 1 都是保底；v ~= v 挡 nan
        if type(chance) ~= "number" or chance ~= chance or chance >= 1 then
            e.n = e.n + 1
        elseif chance > 0 then
            e.chances[#e.chances + 1] = chance
        end
    end

    --以下四段的先后与 GenerateLoot 一致
    if type(ld.chanceloot) == "table" then
        for _, v in ipairs(ld.chanceloot) do
            if type(v) == "table" then put(v.prefab, v.chance) end
        end
    end
    if type(ld.chanceloottable) == "string" then
        --SetSharedLootTable 把表存进游戏环境的全局 LootTables(lootdropper.lua:21-24)。
        --模组自己登记的共享表也在这同一张表里，所以不必认得对方是谁。
        local tables = GLOBAL.rawget(GLOBAL, "LootTables")
        local t = type(tables) == "table" and tables[ld.chanceloottable] or nil
        if type(t) == "table" then
            for _, entry in ipairs(t) do
                if type(entry) == "table" then put(entry[1], entry[2]) end
            end
        end
    end
    if type(ld.loot) == "table" then
        for _, prefab in ipairs(ld.loot) do put(prefab, nil) end
    end
    --拆解返还(:242-249)：prefab 在 AllRecipes 里就把原料按比例折回来。
    --【名字是官方起的，与动作无关】TUNING.HAMMER_LOOT_PERCENT 叫"锤"，但
    --GetRecipeLoot 对任何触发 DropLoot 的破坏都乘它，开采同样吃这一份。
    if ld.droprecipeloot ~= false and type(target.prefab) == "string" then
        local recipes = GLOBAL.rawget(GLOBAL, "AllRecipes")
        local recipe = type(recipes) == "table" and recipes[target.prefab] or nil
        if type(recipe) == "table" then
            local T = GLOBAL.TUNING
            local burnt = target.HasTag ~= nil and target:HasTag("burnt")
            local rate = burnt and T.BURNT_HAMMER_LOOT_PERCENT or T.HAMMER_LOOT_PERCENT
            --【必须判类型，不能只判 nil】这两个是公共 TUNING，任何模组都能覆写；
            --写成字符串的话下面 math.ceil(amount * rate) 会在"数字 x 非数字串"上
            --抛错，整节采集作废。与 modmain 的 N() 挡配置值是同一个道理。
            if type(rate) ~= "number" or rate ~= rate or rate < 0 then
                rate = burnt and 0.25 or 0.5
            end
            --有限使用次数的建筑按剩余比例返还(:139-141)
            local fu = target.components ~= nil and target.components.finiteuses or nil
            local pct = U.SafeCall(fu, "GetPercent")
            if type(pct) == "number" and pct >= 0 and pct <= 1 then rate = rate * pct end
            RecipeLoot(recipe, rate, put, 1)
        end
    end
    return order
end

--加权随机那一段(:99-112 PickRandomLoot + :193)。与定额掉落是两种东西：
--它是"从池子里抽 N 次"，每次按权重选一个，所以不能并进上面的按 prefab 聚合。
--【被附身时换池子】GetRandomLootTable(:87-90)在 hauntable.haunted 为真时改用
--randomhauntedloot。不照着换的话，面板会在实体被附身期间报另一套东西。
local function RandomLootText(target, ld)
    local pool, num = ld.randomloot, ld.numrandomloot
    local haunt = target.components ~= nil and target.components.hauntable or nil
    if haunt ~= nil and haunt.haunted == true and type(ld.randomhauntedloot) == "table" then
        pool = ld.randomhauntedloot
    end
    if type(pool) ~= "table" or type(num) ~= "number" or num < 1 then return nil end
    local total = 0
    for _, v in ipairs(pool) do
        if type(v) == "table" and type(v.weight) == "number" and v.weight > 0 then
            total = total + v.weight
        end
    end
    if total <= 0 then return nil end
    local parts = {}
    for _, v in ipairs(pool) do
        if type(v) == "table" and type(v.prefab) == "string" and v.prefab ~= ""
            and type(v.weight) == "number" and v.weight > 0
            and #parts < LOOT_MAX_KINDS then
            parts[#parts + 1] = PrefabName(v.prefab) .. Pct(v.weight / total)
        end
    end
    if #parts == 0 then return nil end
    local head = string.format(_L"随机%d个", num)
    --整段抽不抽还有一道概率(:193 chancerandomloot)
    local c = ld.chancerandomloot
    if type(c) == "number" and c > 0 and c < 1 then
        head = head .. "(" .. Pct(c, true) .. ")"
    end
    --方括号把这一段圈出来：它与旁边的定额项是两种东西，而圆括号已经被
    --"x1~2(25%)"占着了。
    return head .. " [" .. table.concat(parts, " ") .. "]"
end

--聚合结果 → 一行文本。四种形态见下，判据只看"有没有保底"和"有几个概率项"。
--每一项都必须带数字或百分号：这一行是并列清单，旁边站着 x3 / x1~2 的时候，
--一个光秃秃的名字读起来是"数量不详"，而不是"1 个"。
local function LootText(entries, randomtext)
    local parts = {}
    for _, e in ipairs(entries) do
        local k = #e.chances
        local name = PrefabName(e.prefab)
        --nmax：setupfn 里有随机时两遍合出来的上限(见 MergeLoot)；没有就等于 n
        local nmax = type(e.nmax) == "number" and e.nmax or e.n
        if nmax > e.n then
            --数量随机、几率在别人的闭包里拿不到：只写范围，不编百分比
            if k == 0 then
                parts[#parts + 1] = string.format("%sx%d~%d", name, e.n, nmax)
            else
                local ps = {}
                for i = 1, k do ps[i] = Pct(e.chances[i], true) end
                parts[#parts + 1] = string.format("%sx%d~%d(%s)",
                    name, e.n, nmax + k, table.concat(ps, "/"))
            end
        elseif k == 0 then
            if e.n > 0 then parts[#parts + 1] = name .. "x" .. e.n end
        elseif e.n == 0 and k == 1 then
            --0 或 1 个：百分号本身已经说明了数量，再写成 x0~1 只占宽度不给信息。
            --名字与百分号之间不留空格——项与项之间靠两个空格分隔，项内再留空格
            --会让"硝石 25%"看着像两项。
            parts[#parts + 1] = name .. Pct(e.chances[1], true)
        else
            local ps = {}
            for i = 1, k do ps[i] = Pct(e.chances[i], true) end
            parts[#parts + 1] = string.format("%sx%d~%d(%s)",
                name, e.n, e.n + k, table.concat(ps, "/"))
        end
    end
    if randomtext ~= nil then parts[#parts + 1] = randomtext end
    if entries.truncated == true and #parts > 0 then parts[#parts + 1] = "…" end
    return #parts > 0 and table.concat(parts, "  ") or nil
end

--掉落表 → 一行文本。作业产物行与 boss 掉落行共用这一条，两边格式必然一致。
local function LootRowText(target, ld)
    local src, src2 = LootSources(ld)
    local entries = CollectLoot(target, src)
    if src2 ~= nil then entries = MergeLoot(entries, CollectLoot(target, src2)) end
    return LootText(entries, RandomLootText(target, src))
end

--「产物:」行的正文(含动词)。动作不在白名单、或掉落表读不出东西时返回 nil。
local function WorkLootText(target, c, verb)
    local ld = c.lootdropper
    if ld == nil or c.workable == nil then return nil end
    --动作按 id 比，不按译名比：译名会随语言变，id 不会。
    local act = c.workable.action
    local id = type(act) == "table" and act.id or act
    if WORK_LOOT_ACTIONS[tostring(id)] ~= true then return nil end
    local text = LootRowText(target, ld)
    if text == nil then return nil end
    return (type(verb) == "string" and verb ~= "") and (verb .. " " .. text) or text
end

--「掉落:」行的正文(boss 击杀掉落)。
--【判据用原版自己的 epic 标签】引擎拿它决定放不放 boss 血条与史诗 BGM
--(combat/健康条那一路)，不是我们对"什么算 boss"的价值判断。这一条同时解掉了
--两个麻烦：普通生物数量太大、一律不出行；而玩家的随从与宠物(切斯特、阿比盖尔、
--猪人随从、影子仆从、投石器)统统不带这个标签，不必再写一套排除逻辑，也就不会
--出现"对着自己的切斯特写杀了给你什么"。
--【不写动词】它不与任何「作业:」行配对，也不是"你做某个动作的产出"，
--所以行名直接叫「掉落:」，值里不加"击杀"二字。
local function KillLootText(target, c)
    local ld = c.lootdropper
    if ld == nil or target.HasTag == nil or not target:HasTag("epic") then return nil end
    return LootRowText(target, ld)
end

--采集动作名。官方 STRINGS.ACTIONS.PICK 是一张分语境的表(GENERIC/HARVEST/
--RUMMAGE/SEARCH/UNSOCKET)，不是单个字符串，所以 ActionName 那条"退回 act.str"
--的兜底对它不成立——直接取 GENERIC 这一支(chinese_s.po 里是"采集")。
local function PickVerb()
    local S = GLOBAL.rawget(GLOBAL, "STRINGS")
    local a = type(S) == "table" and type(S.ACTIONS) == "table" and S.ACTIONS.PICK or nil
    local s = type(a) == "table" and a.GENERIC or nil
    return (type(s) == "string" and s ~= "") and s or _L"采集"
end

----------------------------------------------------------------
-- Collect 的分节
--
-- 【为什么要拆】拆之前 Collect 是一个 4105 行的函数：14777 条指令、1098 个常量、
-- 49 个 upvalue。三条都在逼近 Lua 5.1 的硬限：常量表过 255 之后
-- (x or 字面量) 不能直接当算术操作数（见文件头那段 RK 说明），upvalue 上限 60
-- 也只剩十一个名额，再往里加东西迟早撞墙。更要紧的是容错：整段是一个函数，
-- 任何一行抛异常都会让整个面板一行都出不来——哪怕出问题的只是某个冷门组件。
--
-- 【拆法】纯代码搬家：每一节的正文与拆之前逐字节相同（缩进都没动），形参名
-- 也沿用正文里本来就在用的 target/player/c/add/rows/visible。所以"有没有改变
-- 行为"不靠肉眼，靠 t_golden.py：拆前拆后对同一批合成目标跑 Collect，输出必须
-- 逐字节相同（连原本就会抛的地方都要在同一处抛）。
--
-- 【改这里要注意】
--   · 节内不许出现会退出 Collect 的 return —— 节是独立函数，return 只退出本节。
--     拆之前正文里唯一的顶层 return 就是末尾那句 return rows。
--   · 某个局部变量若要跨节使用，不能靠"上一节留下的值"——节之间没有共享作用域，
--     要么并进同一节，要么把它算成参数传下去。
--   · 节的先后就是产出先后。同组内的排序还受 ORD 影响，但同 ORD 时按产出序，
--     所以调换节的次序会改变面板的行序。
----------------------------------------------------------------
-- luacheck: push
-- 节函数签名统一，个别节用不到其中一两个参数，不是笔误
-- luacheck: ignore 212

--基础信息：血量/饥饿/漏水/装备/坐骑/容器/主人/移速
local function Sec_Vitals(target, player, c, add, rows, visible)
    ----------------------------------------------------------------
    -- 基础信息(血量/饥饿/容器/主人/移速)
    ----------------------------------------------------------------
    --血量。分母走 GetMaxWithPenalty()：复活/织影者留下的上限惩罚会把当前血量
    --钉在 maxhealth x (1-penalty) 之下(health.lua:524-526/567-574)，HUD 显示的也是
    --这个值；照抄 maxhealth 会写出"112/150"这种永远够不着的分母。有惩罚时括号
    --里给出原上限。
    if c.health ~= nil and type(c.health.currenthealth) == "number"
        and type(c.health.maxhealth) == "number" then
        local mx = c.health.maxhealth
        if c.health.GetMaxWithPenalty ~= nil then
            local okm, v = GLOBAL.pcall(c.health.GetMaxWithPenalty, c.health)
            if okm and type(v) == "number" then mx = v end
        end
        local s = string.format("%.0f/%.0f", c.health.currenthealth, mx)
        if mx < c.health.maxhealth - 0.5 then
            s = s .. string.format(_L"(上限%.0f)", c.health.maxhealth)
        end
        --【用官方的词根】烹饪书里食物三维的标签是生命值/饥饿/理智
        --(chinese_s.po STRINGS.UI.COOKBOOK.SORT_HEALTH/HUNGER/SANITY)；"血量"是
        --社区说法，官方中文里一次都没出现过。这里取"生命"而不是"生命值"，
        --为的是三个读数都两个字、在行里对得齐。
        add(_L"生命:", s, "life", "life", ORD.VITAL)
    end
    --饥饿
    if c.hunger ~= nil and type(c.hunger.current) == "number"
        and type(c.hunger.max) == "number" then
        add(_L"饥饿:", string.format("%.0f/%.0f", c.hunger.current, c.hunger.max), "life", "life", ORD.VITAL + 1)
    end
    --原版船的漏水与船体损耗(hullhealth.lua:68-94 UpdateHealth 每秒结算：小漏 -0.5、
    --中漏 -1.0 血/秒，leak_indicators 与 leak_indicators_dynamic 两张表都算；
    --:214-254 草筏 SetSelfDegrading(5) 每 5 秒 -1 血，海盗帽 boat_health_buffer
    --会把间隔乘倍)。岛屿冒险的船体另有适配层，不重复。
    if c.hullhealth ~= nil and c.health ~= nil then
        local small, med = 0, 0
        local function Count(list, default_state)
            if type(list) ~= "table" then return end
            for _, leak in pairs(list) do
                if leak ~= nil and leak.IsValid ~= nil and leak:IsValid() then
                    local st = leak.components ~= nil and leak.components.boatleak ~= nil
                        and leak.components.boatleak.current_state or default_state
                    if st == "small_leak" then small = small + 1
                    elseif st == "med_leak" then med = med + 1 end
                end
            end
        end
        Count(c.hullhealth.leak_indicators, nil)
        Count(c.hullhealth.leak_indicators_dynamic, "med_leak")
        if small + med > 0 then
            local parts = {}
            if small > 0 then table.insert(parts, _L"小漏x" .. small) end
            if med > 0 then table.insert(parts, _L"中漏x" .. med) end
            add(_L"漏水:", string.format(_L"%s (%s血/秒)", table.concat(parts, " "),
                U.FmtNumber(small * 0.5 + med * 1.0)), "warn", "life", ORD.VITAL + 1)
        end
        --实际扣血周期是 selfdegradingtime x GetDamageMult("degradedamage")
        --(hullhealth.lua:242-250)，船上有海盗帽时翻倍(BOAT_HEALTH_BUFFER_MULT)。
        local sd = c.hullhealth.selfdegradingtime
        if type(sd) == "number" and sd > 0 then
            local dm = 1
            if c.hullhealth.GetDamageMult ~= nil then
                local okd, v = GLOBAL.pcall(c.hullhealth.GetDamageMult, c.hullhealth, "degradedamage")
                if okd and type(v) == "number" and v > 0 then dm = v end
            end
            add(_L"船体损耗:", string.format(_L"每%s -1血", FmtTime(sd * dm)), "warn", "life", ORD.VITAL + 1)
        end
    end
    --悬停漏水点本身(boatleak.lua current_state：small_leak/med_leak 及 _plugged 变体；
    --临时堵上的会在 GetRemainingRepairedTime 之后重新裂开)。
    if c.boatleak ~= nil and type(c.boatleak.current_state) == "string" then
        local st = c.boatleak.current_state
        local base = (st:find("small_leak", 1, true) and _L"小漏(-0.5血/秒)")
            or (st:find("med_leak", 1, true) and _L"中漏(-1血/秒)") or nil
        if base ~= nil then
            --【不补"X后重新漏水"】SetPlugged 进入 *_plugged 前 SetState 会先把
            --_repaired_timeout_task 取消置空(boatleak.lua:135-150)，而那个任务只由
            --repaired_kelp 分支设(:251-257)，所以插堵态下 GetRemainingRepairedTime
            --恒为 nil，那半句永远不出现。
            if st:find("_plugged", 1, true) then
                base = base:gsub("%(.*%)", "") .. _L"已暂堵"
            end
            add(_L"漏水:", base, "warn", "life", ORD.VITAL)
        end
    end
    --身上装备(inventory.equipslots)：悬停玩家/带装备槽的生物时列出手/头/身上是什么。
    --这些在世界里本来就看得见，面板只是把名字写出来，不碰背包内容——别人的背包
    --不是悬停该看到的。顺序固定 hands/head/body，模组新增的槽位排在后面。
    if c.inventory ~= nil and type(c.inventory.equipslots) == "table" then
        local ES = GLOBAL.EQUIPSLOTS or {}
        local order = { ES.HANDS or "hands", ES.HEAD or "head", ES.BODY or "body" }
        local seen, names = {}, {}
        local function push(slot)
            local it = c.inventory.equipslots[slot]
            if it ~= nil and not seen[slot] and type(it.prefab) == "string" then
                seen[slot] = true
                table.insert(names, PrefabName(it.prefab))
            end
        end
        for _, slot in ipairs(order) do push(slot) end
        --其余槽位按名字排序再列，pairs 的顺序不稳定，会让这一行每帧换位
        local extra = {}
        for slot in pairs(c.inventory.equipslots) do
            if not seen[slot] then table.insert(extra, tostring(slot)) end
        end
        table.sort(extra)
        for _, slot in ipairs(extra) do push(slot) end
        if #names > 0 then
            add(_L"装备:", table.concat(names, " "), "resource", "gear")
        end
    end

    --骑乘中(rider.lua:239/243 IsRiding/GetMount)：坐骑的血量与驯化状态跟骑手
    --一起显示，不用先下牛再悬停。数值口径与悬停牛本身时相同(health 用带惩罚
    --上限，domesticatable 用 GetDomestication/GetObedience)。
    if c.rider ~= nil and c.rider.IsRiding ~= nil then
        local okr, riding = GLOBAL.pcall(c.rider.IsRiding, c.rider)
        local mount = okr and riding and c.rider.mount or nil
        if mount ~= nil and mount.components ~= nil then
            local mc = mount.components
            local parts = { PrefabName(mount.prefab) }
            if mc.health ~= nil and type(mc.health.currenthealth) == "number" then
                local mx = mc.health.maxhealth
                if mc.health.GetMaxWithPenalty ~= nil then
                    local okm, v = GLOBAL.pcall(mc.health.GetMaxWithPenalty, mc.health)
                    if okm and type(v) == "number" then mx = v end
                end
                if type(mx) == "number" then
                    table.insert(parts, string.format(_L"生命%.0f/%.0f", mc.health.currenthealth, mx))
                end
            end
            if mc.domesticatable ~= nil then
                local function DM(fn)
                    if mc.domesticatable[fn] == nil then return nil end
                    local ok, v = GLOBAL.pcall(mc.domesticatable[fn], mc.domesticatable)
                    return ok and type(v) == "number" and v or nil
                end
                local dom, ob = DM("GetDomestication"), DM("GetObedience")
                if dom ~= nil then table.insert(parts, string.format(_L"驯化%.0f%%", dom * 100)) end
                if ob ~= nil then table.insert(parts, string.format(_L"顺从%.0f%%", ob * 100)) end
            end
            add(_L"坐骑:", table.concat(parts, " "), "life", "life", ORD.BOND)
        end
    end

    --容器(暗影切斯特为口袋维度容器,经 container_proxy 取主容器)
    local cont = c.container
    if cont == nil and c.container_proxy ~= nil and c.container_proxy.GetMaster ~= nil then
        local ok, m = GLOBAL.pcall(c.container_proxy.GetMaster, c.container_proxy)
        if ok and m ~= nil and m.components ~= nil then
            cont = m.components.container
        end
    end
    if cont ~= nil and type(cont.numslots) == "number" and cont.numslots > 0 then
        local used = 0
        --内容预览：不打开也能知道箱子里装的是什么。按格序列前 4 种(同名合并计数)，
        --更多的只补"…"——具体清单打开就看得到，面板只负责"值不值得打开"。
        local PREVIEW_MAX = 4
        local names, counts, order = {}, {}, {}
        if type(cont.slots) == "table" then
            for i = 1, cont.numslots do
                local it = cont.slots[i]
                if it ~= nil then
                    used = used + 1
                    local p = it.prefab
                    if type(p) == "string" then
                        local n = (it.components ~= nil and it.components.stackable ~= nil
                            and type(it.components.stackable.stacksize) == "number")
                            and it.components.stackable.stacksize or 1
                        if counts[p] == nil then
                            counts[p] = 0
                            table.insert(order, p)
                        end
                        counts[p] = counts[p] + n
                    end
                end
            end
        end
        local preview = ""
        if #order > 0 then
            for i = 1, math.min(#order, PREVIEW_MAX) do
                local p = order[i]
                table.insert(names, PrefabName(p) .. (counts[p] > 1 and ("x" .. counts[p]) or ""))
            end
            preview = " (" .. table.concat(names, " ") .. (#order > PREVIEW_MAX and " …" or "") .. ")"
        end
        add(_L"容器:", string.format(_L"%d/%d格", used, cont.numslots) .. preview, "neutral", "container")
    end
    --主人(follower.leader) + 剩余忠诚时间
    --(follower.lua:353 GetLoyaltyPercent x maxfollowtime；措辞取自
    -- Insight leader="主人: %s" / loyalty_duration="忠诚持续时间: %s"，chinese.lua:689-690)
    --【必须走 GetLeader()】它返回 itemowner or leader(follower.lua)：
    --切斯特这类"跟着眼骨走"的伙伴，主人记在 itemowner 上，leader 可能是空的，
    --读裸字段会让主人那行整条消失。
    local f_leader = nil
    if c.follower ~= nil then
        if c.follower.GetLeader ~= nil then
            local okl, v = GLOBAL.pcall(c.follower.GetLeader, c.follower)
            if okl then f_leader = v end
        else
            f_leader = c.follower.leader
        end
    end
    if f_leader ~= nil then
        --玩家保留自己的昵称；普通实体则复用 EntityName 的运行时本地化与
        --MISSING NAME 兜底，避免主人一栏仍显示出生时缓存的英文名。
        local s = U.EntityName(f_leader)
        --【直接读 targettime，不走 GetLoyaltyPercent】原先是拿
        --GetLoyaltyPercent() x maxfollowtime 反推剩余秒数，有两个毛病：
        --  · 那是个方法，内容模组会整个换掉。樱花林就替换了它
        --    (1289779251/postinit/components/follower.lua:23-30)：主人带
        --    cherryfriend 标签且 targettime 为 nil(即**永久跟随**)时，它直接
        --    返回假的 0.9，为的是让猪还肯吃肉、不播饥饿动作。我们照抄就会给
        --    一个永久随从编出"还剩2天2分"的倒计时，而且永远不会走动。
        --  · 反推等于把除法再乘回去，凭空多一层精度损失。
        --targettime 是官方存剩余时间的裸字段(follower.lua:377/379)，减掉当前
        --时刻就是真实剩余；nil 表示压根没有计时(永久跟随)，那时整个括号不出。
        if type(c.follower.targettime) == "number"
            and type(c.follower.maxfollowtime) == "number" then
            local left = c.follower.targettime - GLOBAL.GetTime()
            if left > 0 then
                --剩余/上限一起给：喂一块肉能续到多少一目了然
                s = s .. _L" (忠诚" .. FmtTime(left)
                    .. "/" .. FmtTime(c.follower.maxfollowtime) .. ")"
            end
        end
        add(_L"主人:", s, "life", "life", ORD.BOND)
    end

    --随从数量(蜘蛛女王/猪王/自己带的猪人队)。
    --措辞取自 Insight followers(chinese.lua:889)"随从数量: %s"。
    --CountFollowers() 是官方接口(leader.lua:69)，followers 表里可能有失效项，别直接数。
    --【补齐】数量后面带上是谁(同名合并计数，最多列 3 种)：猪王身边站的是猪人
    --还是猪人守卫、玩家带的是猪人队还是兔人队，一眼可辨。
    --【按显示名分组，不按 prefab】起过名字的牛/猪各自成组("小黑"而不是"皮弗娄牛x2")，
    --没起名的仍按种类合并。名字走 U.EntityName(与"主人"那行同一套取名)。
    --【定序】followers 是个集合，pairs 的遍历顺序每次都可能不同；不排序的话
    --超过三种时"列出哪三种"会逐帧变动。按数量降序、同数量按名字排，稳定。
    if c.leader ~= nil and c.leader.CountFollowers ~= nil then
        local okf, n = GLOBAL.pcall(c.leader.CountFollowers, c.leader)
        if okf and type(n) == "number" and n > 0 then
            local counts, order = {}, {}
            if type(c.leader.followers) == "table" then
                for f in pairs(c.leader.followers) do
                    if type(f) == "table" and f.IsValid ~= nil and f:IsValid() and type(f.prefab) == "string" then
                        local key = U.EntityName(f)
                        if type(key) ~= "string" or key == "" then key = PrefabName(f.prefab) end
                        if counts[key] == nil then
                            counts[key] = 0
                            table.insert(order, key)
                        end
                        counts[key] = counts[key] + 1
                    end
                end
            end
            table.sort(order, function(x, y)
                if counts[x] ~= counts[y] then return counts[x] > counts[y] end
                return x < y
            end)
            local names = {}
            for i = 1, math.min(#order, 3) do
                local p = order[i]
                table.insert(names, p .. (counts[p] > 1 and ("x" .. counts[p]) or ""))
            end
            add(_L"随从数量:", string.format("%d", n)
                .. (#names > 0 and (" (" .. table.concat(names, " ") .. (#order > 3 and " …" or "") .. ")") or ""),
                "life", "life", ORD.BOND + 1)
        end
    end

    --灵魂羁绊等级(温蒂/阿比盖尔/阿比盖尔之花)。措辞取自 Insight
    --ghostlybond.abigail(chinese.lua:746)"等级: %s / %s" 与 levelup(chinese.lua:748)
    --" %s后升级"。bondlevel/maxbondlevel/bondleveltimer 见 ghostlybond.lua:23-28。
    --
    --【组件只挂在温蒂身上，但这条得在三个地方都看得见】ghostlybond 是玩家组件
    --(wendy.lua:386-394)。可是没人会为了看阿比盖尔还有多久升级，特地去悬停温蒂；
    --要看就是看阿比盖尔本人，或者手里那朵花。召唤物与召唤物品身上各有一条线索
    --能回溯到这个组件：
    --  · 召唤物：LinkToPlayer 存下的 inst._playerlink(abigail.lua:407)。再用
    --    ghostlybond.ghost == 自己 确认它确实是这条羁绊的那一只——沃比、小鬼魂
    --    同样带 _playerlink(wobybig.lua:695、smallghost.lua:119)，但主人的
    --    ghost 指的不是它们，这一步把它们排掉。
    --  · 召唤物品：summoningitem 组件(abigail_flower.lua:370，原版只有花这一处)，
    --    顺着容器往上找持有者(inventoryitem.lua:494 GetGrandOwner，背包里的也能
    --    找到)。掉在地上没有持有者时退回悬停者自己：花在地上显示的本来就是附近
    --    那个温蒂的等级(abigail_flower.lua:60-77)，而悬停的人就是那个"附近"。
    --【花的"阶段"就是羁绊等级，没有第二套】花的三档外观直接取自最近那个温蒂的
    --bondlevel(abigail_flower.lua:77-93)；tuning.lua:4795 那个 ABIGAIL_MAX_STAGE
    --全局无人引用，是条死配置，别被它带偏去找什么独立的阶段字段。
    local gb, gb_owner = c.ghostlybond, true
    if gb == nil then
        local link = target._playerlink
        local lgb = (link ~= nil and link.components ~= nil)
            and link.components.ghostlybond or nil
        if lgb ~= nil and lgb.ghost == target then gb, gb_owner = lgb, false end
    end
    if gb == nil and c.summoningitem ~= nil then
        local holder = nil
        if c.inventoryitem ~= nil and c.inventoryitem.GetGrandOwner ~= nil then
            local okg, o = GLOBAL.pcall(c.inventoryitem.GetGrandOwner, c.inventoryitem)
            if okg then holder = o end
        end
        if holder == nil then holder = player end
        local hgb = (holder ~= nil and holder.components ~= nil)
            and holder.components.ghostlybond or nil
        if hgb ~= nil then gb, gb_owner = hgb, false end
    end
    if gb ~= nil and type(gb.bondlevel) == "number"
        and type(gb.maxbondlevel) == "number" then
        local s = string.format("%d/%d", gb.bondlevel, gb.maxbondlevel)
        --【暂停时不报倒计时】温蒂变成鬼魂时官方 PauseBonding(wendy.lua:193)，
        --计时冻住，这时写"还有4分钟"是假的。官方自己在这里有个笔误：
        --PauseBonding/ResumeBonding 写的是 self.pause，SetBondLevel 查的却是
        --self.paused(ghostlybond.lua:100/119/126/136)——真正拦住 OnUpdate 的是
        --前者，所以判据取 pause。
        if gb.pause then
            s = s .. _L" (已暂停)"
        elseif type(gb.bondleveltimer) == "number"
            and type(gb.bondlevelmaxtime) == "number"
            and gb.bondlevelmaxtime > gb.bondleveltimer then
            --bondleveltimer 是已过时间，但它是按 externalbondtimemultipliers 的
            --速率累加的(ghostlybond.lua:105)，倍率不为 1 时真实剩余秒数要除回去。
            --原版唯一的倍率来源是摆了花的姐妹瓮，x4(wendy.lua:262)。
            local left = gb.bondlevelmaxtime - gb.bondleveltimer
            local m = 1
            local src = gb.externalbondtimemultipliers
            if src ~= nil and src.Get ~= nil then
                local okm, v = GLOBAL.pcall(src.Get, src)
                if okm and type(v) == "number" and v > 0 then m = v end
            end
            s = s .. " (" .. FmtTime(left / m) .. _L"后升级)"
        end
        --【只有悬停羁绊持有者本人时才带召唤物名字】在温蒂身上要写清"这条说的是
        --阿比盖尔"；而悬停阿比盖尔或她的花时，值里再写一遍"阿比盖尔"是废话。
        --ghost_prefab 是官方存的召唤物 prefab(ghostlybond.lua:147 Init)，
        --用它取名字，别写死"阿比盖尔"——模组可以换召唤物。
        local who = (gb_owner and type(gb.ghost_prefab) == "string")
            and PrefabName(gb.ghost_prefab) or nil
        --行名固定，召唤物名字进值里
        add(_L"羁绊等级:", (who ~= nil and (who .. " ") or "") .. s, "magic", "char", ORD.BOND + 1)
    end
    --移速。【别读裸字段】runspeed 只是基础值，官方的实际速度出口是
    --GetRunSpeed() = RunSpeed() x GetSpeedMultiplier()(locomotor.lua:589-595)，
    --手杖/大理石甲/冰帽的 walkspeedmult、鞍具、路面倍率、咖啡这类
    --externalspeedmultiplier 全折在 GetSpeedMultiplier 里(:178-204)，
    --骑乘时 RunSpeed() 还会改取坐骑的速度(:91-98)。服务端绑的正是 Server 版
    --(:265-278)，Collect 跑在服务端，直接调就行。
    --读裸字段的话，戴手杖、骑牛、走路面时这一行纹丝不动——而它是最常被看的一行。
    --单位同样按本文件的规矩换算：官方是墙体单位/秒，除以 TILE_SCALE 才是格。
    if c.locomotor ~= nil and type(c.locomotor.runspeed) == "number" then
        --【玩家的 runspeed 已经被改写过】playerspeedmult 直接覆写
        --locomotor.runspeed = 基准速度 x 各种倍率(playerspeedmult.lua
        --ApplyRunSpeed_Internal)，沃姆伍德开花的加速就在这里
        --(wormwood.lua:409-413 SetSpeedMult("wormwood_bloom_level", mult))。
        --所以拿 runspeed 当"基础值"会把这份加成藏起来——两个数一样，括号里
        --什么都不显示，玩家就看不出开花给了多少。真正的基准是
        --classified.psm_basespeed，取不到时退回 TUNING.WILSON_RUN_SPEED
        --(playerspeedmult.lua:89-90 官方自己的退回值)。
        --【骑乘时基准换成坐骑的】官方 ServerRunSpeed(locomotor.lua:91-98)在骑乘时
        --直接返回坐骑的 runspeed，骑手自己的那一份完全不参与。仍按骑手的 6 当基准，
        --骑标准牛(BEEFALO_RUN_SPEED.RIDER=8)会凭空多出一个"其他x1.33"。
        local base = c.locomotor.runspeed
        local mount_for_speed = nil
        if c.rider ~= nil and c.rider.IsRiding ~= nil then
            local okrs, riding = GLOBAL.pcall(c.rider.IsRiding, c.rider)
            mount_for_speed = (okrs and riding) and c.rider.mount or nil
        end
        local mlm = mount_for_speed ~= nil and mount_for_speed.components ~= nil
            and mount_for_speed.components.locomotor or nil
        if mlm ~= nil and type(mlm.runspeed) == "number" and mlm.runspeed > 0 then
            base = mlm.runspeed
        elseif c.playerspeedmult ~= nil then
            local psb = nil
            local cls = target.player_classified
            if cls ~= nil and cls.psm_basespeed ~= nil and cls.psm_basespeed.value ~= nil then
                local okb, v = GLOBAL.pcall(cls.psm_basespeed.value, cls.psm_basespeed)
                if okb and type(v) == "number" and v > 0 then psb = v end
            end
            if psb == nil and type(GLOBAL.TUNING.WILSON_RUN_SPEED) == "number" then
                psb = GLOBAL.TUNING.WILSON_RUN_SPEED
            end
            if psb ~= nil and psb > 0 then base = psb end
        end
        local actual = c.locomotor.runspeed
        if c.locomotor.GetRunSpeed ~= nil then
            local okr, v = GLOBAL.pcall(c.locomotor.GetRunSpeed, c.locomotor)
            if okr and type(v) == "number" and v == v and v > 0 then actual = v end
        end
        local tile = GLOBAL.TILE_SCALE or 4
        --实际值在前、基础值入括号(与武器行同一套写法)。单位跟在实际值后面，
        --别落到括号外头变成"1.88 (1.50x1.25)格/秒"
        local mult = base ~= 0 and (actual / base) or 1
        local s = string.format(_L"%.2f格/秒", actual / tile)
        local speed_rawlines = nil
        if math.abs(actual - base) > 0.005 then
            --倍率拆到来源(locomotor.lua:178-204 ServerGetSpeedMultiplier)：外部倍率表
            --(沙尘暴/眩晕/减速弹…按 key 译名)、鞍具或装备的 walkspeedmult(手杖 1.25)、
            --地面倍率(路面 1.3 / 蛛网 0.6，临时地面优先)。列完之后与总倍率对不上的
            --余量(角色自带 playerspeedmult、模组直接改 runspeed 的)合并写成"其他"。
            --【认不出名字的来源单独成行】模组自己的 key(setsuro_foodbuff_speed_up 之类)
            --查不到中文名时原样显示——这是唯一保证正确的写法。但它又长又是英文，
            --跟其他项挤在同一个括号里，"speed_upx1.2"分不清名字和倍率在哪断开。
            --所以这类项放进 rawlines，每项一行、代码加方括号、与倍率空一格，
            --接在移速行下面(值里用 \n 分段，WrapText 会让续行对齐到数值那一列)。
            --认得出的项仍留在首行括号里，项与项之间用逗号分隔。
            --倍率照样乘进 known，末尾"其他"的余量计算不受影响。
            local parts, rawlines, known = {}, {}, 1
            local lm = c.locomotor
            local function Push(name, m, raw)
                if type(m) == "number" and math.abs(m - 1) > 0.005 then
                    if raw then
                        table.insert(rawlines, "[" .. name .. "] x" .. U.FmtNumber(m))
                    else
                        table.insert(parts, string.format(_L"%sx%s", name, U.FmtNumber(m)))
                    end
                    known = known * m
                end
            end
            if type(lm._externalspeedmultipliers) == "table" then
                local srcrows = {}
                for src, params in pairs(lm._externalspeedmultipliers) do
                    if type(params) == "table" and type(params.multipliers) == "table" then
                        for key, m in pairs(params.multipliers) do
                            local name, raw = SPEED_SOURCE_NAMES[key], false
                            if name == nil then
                                if src ~= nil and src ~= target and type(src.prefab) == "string" then
                                    name = PrefabName(src.prefab)
                                else
                                    name, raw = tostring(key), true
                                end
                            end
                            table.insert(srcrows, { name = name, m = m, raw = raw })
                        end
                    end
                end
                table.sort(srcrows, function(x, y) return x.name < y.name end)
                for _, r in ipairs(srcrows) do Push(r.name, r.m, r.raw) end
            end
            --【不能用 select】模组环境只有 pairs/ipairs/print/math/table/type/
            --string/tostring/require/Class 这十个 Lua 全局(mods.lua:302-315)，
            --select 不在其中，调用即报错。取 pcall 的第二个返回值就用两个局部变量。
            local riding = false
            if c.rider ~= nil and c.rider.IsRiding ~= nil then
                local okr, v = GLOBAL.pcall(c.rider.IsRiding, c.rider)
                riding = okr and v == true
            end
            if riding then
                local sd = c.rider.saddle ~= nil and c.rider.saddle.components ~= nil
                    and c.rider.saddle.components.saddler or nil
                if sd ~= nil and sd.GetBonusSpeedMult ~= nil then
                    local oks, m = GLOBAL.pcall(sd.GetBonusSpeedMult, sd)
                    if oks then Push(PrefabName(c.rider.saddle.prefab), m) end
                end
            --【官方只在 isopen 时乘装备倍率】locomotor.lua:186；非玩家实体的
            --inventory.isopen 恒为 false(inventory.lua:35)，不判的话拿着装备的猪人
            --会多列一项，还会让末尾的"其他x"补出一个假倍率。
            elseif c.inventory ~= nil and c.inventory.isopen
                and type(c.inventory.equipslots) == "table" then
                --同上，模组环境没有 select
                local mighty = false
                if c.mightiness ~= nil and c.mightiness.GetState ~= nil then
                    local okm, st = GLOBAL.pcall(c.mightiness.GetState, c.mightiness)
                    mighty = okm and st == "mighty"
                end
                for _, it in pairs(c.inventory.equipslots) do
                    local eq = it.components ~= nil and it.components.equippable or nil
                    if eq ~= nil and eq.GetWalkSpeedMult ~= nil then
                        local oke, m = GLOBAL.pcall(eq.GetWalkSpeedMult, eq)
                        if oke and type(m) == "number" then
                            if mighty and m < 1 then m = 1 end
                            Push(PrefabName(it.prefab), m)
                        end
                    end
                end
            end
            local ground = nil
            if lm.TempGroundSpeedMultiplier ~= nil then
                local okg, g = GLOBAL.pcall(lm.TempGroundSpeedMultiplier, lm)
                if okg and type(g) == "number" then ground = g end
            end
            if ground == nil then ground = lm.groundspeedmultiplier end
            if type(ground) == "number" then Push(ground > 1 and _L"路面" or _L"地面", ground) end
            local rest = known ~= 0 and (mult / known) or 1
            if math.abs(rest - 1) > 0.005 then
                table.insert(parts, ((#parts > 0 or #rawlines > 0) and _L"其他x" or "x") .. U.FmtNumber(rest))
            end
            if #parts > 0 then
                s = s .. string.format(" (%.2f %s)", base / tile, table.concat(parts, _L"，"))
            else
                s = s .. string.format(" (%.2f)", base / tile)
            end
            if #rawlines > 0 then speed_rawlines = rawlines end
        end
        if type(c.locomotor.walkspeed) == "number"
            and c.locomotor.walkspeed ~= base then
            local wbase = c.locomotor.walkspeed
            local wact = wbase
            if c.locomotor.GetWalkSpeed ~= nil then
                local okw, v = GLOBAL.pcall(c.locomotor.GetWalkSpeed, c.locomotor)
                if okw and type(v) == "number" and v == v and v > 0 then wact = v end
            end
            s = s .. string.format(_L" 走%.2f", wact / tile)
        end
        --认不出名字的来源排在最后，每项一行(见上面 rawlines 的说明)
        if speed_rawlines ~= nil then
            s = s .. "\n" .. table.concat(speed_rawlines, "\n")
        end
        add(_L"移速:", s, "life", "life", ORD.MOVE)
    end
    --装备加速(equippable.walkspeedmult)。"移速"取自 Insight upgrademodule.movespeed
    --(chinese.lua:1430)"增加移速 %s"；Insight 另有 speed="移动速度"(chinese.lua:586)，
    --两种说法都在它自己的中文里，这里统一用短的那个。
    --【走 GetWalkSpeedMult()】它会补上 vigorbuff 的减速缓解与佩戴者自带的
    --inventory_EquippableWalkSpeedMultModifier(equippable.lua)，读裸字段会漏掉。
    local wsm = nil
    if c.equippable ~= nil then
        if c.equippable.GetWalkSpeedMult ~= nil then
            local okw, v = GLOBAL.pcall(c.equippable.GetWalkSpeedMult, c.equippable)
            if okw and type(v) == "number" then wsm = v end
        end
        if wsm == nil and type(c.equippable.walkspeedmult) == "number" then
            wsm = c.equippable.walkspeedmult
        end
    end
    if type(wsm) == "number" and wsm ~= 1 then
        --叫「移速加成」而不是「移速」：上面那条「移速:」是绝对速度(格/秒)，
        --这条是百分比增量，同一个词不能表示两种量
        add(_L"移速加成:", string.format("%+.0f%%", (wsm - 1) * 100), "life", "gear")
    end

end

--常规数值：伤害/武器/护甲/鞍具/耐久/修理/缝补/堵漏/睡眠
local function Sec_Gear(target, player, c, add, rows, visible)
    ----------------------------------------------------------------
    -- 常规数值(伤害/武器/护甲/耐久/食用/工具/堆叠/腐烂/绝缘/治疗/价值)
    -- 组件字段逐一在官方源码核实(见各行注释)。
    ----------------------------------------------------------------
    --伤害(生物自身；combat.lua:846-921 的结算链)。
    --【v1.5.3】原来把 damagemultiplier 单列成"系数:1.25"让读者自己乘——
    --现在直接给实际值，推导放括号。另外 NPC 打玩家还要乘
    --playerdamagepercent(:877，如熊獾对玩家只出75%伤害)，差值单列"对你"。
    if c.combat ~= nil and type(c.combat.defaultdamage) == "number"
        and c.combat.defaultdamage > 0 then
        local base = c.combat.defaultdamage
        --持武器的生物(拿矛的猪人、持三叉戟的鱼人守卫)：combat.lua:850-853 出手时
        --基础伤害换成武器的 GetDamage，范围也按 GetAttackRange(:989-995) 加上武器
        --射程。玩家不走这里(玩家看「武器:」行)。
        --【GetWeapon 对玩家也要问一次】combat.lua:828-838 骑乘时它并非一律返回 nil：
        --带 projectile 组件的(回旋镖 boomerang.lua:134、吹箭 blowdart.lua:93)与带
        --rangedweapon 标签的(弹弓/法杖/牙吹管)照样算数，此时 :864-867 走武器分支、
        --根本不会执行下面那段坐骑替换。所以先无条件问一次，拿它决定走不走坐骑分支；
        --至于要不要把武器伤害显示到本行，仍然只对非玩家(玩家另有"武器:"行)。
        local wpn = nil
        if c.combat.GetWeapon ~= nil then
            local okw, w = GLOBAL.pcall(c.combat.GetWeapon, c.combat)
            if okw and type(w) == "table" then wpn = w end
        end
        local held = nil
        if not target:HasTag("player") and wpn ~= nil then
            local w = wpn
            if w.components ~= nil and w.components.weapon ~= nil then
                local wd = w.components.weapon.damage
                --【v2.2.0】函数型伤害(weapon.lua:95 FunctionOrValue(damage, inst,
                --attacker, target))：鱼人工具 merm_tool.lua:40-46 就是函数——
                --鱼人守卫拿三叉戟取 max(自身 defaultdamage, non_merm_damage)。
                --原来只认 number，函数型被当成"空手"：丢"(持…)"、漏武器射程，
                --还会错误补出"对你"(持武器时 playermultiplier 强制 1)。
                if type(wd) == "function" then
                    local okd, v = GLOBAL.pcall(wd, w, target, nil)
                    wd = (okd and type(v) == "number" and v == v) and v or nil
                end
                if type(wd) == "number" then
                    held = w
                    base = wd
                end
            end
        end
        --【v2.2.0】骑乘中的玩家/生物(combat.lua:879-905)：空手时基础伤害、
        --damagemultiplier、externaldamagemultipliers、damagebonus 全换成坐骑的，
        --再把鞍具 saddler:GetBonusDamage() 加进基础伤害(saddler.lua:44-46)。
        --原来骑牛的玩家仍按自己的 UNARMED_DAMAGE=10 报，实际打出去的是牛的 34。
        local dsrc = c.combat   -- 倍率/加成取数来源(骑乘时换成坐骑的 combat)
        if wpn == nil and c.rider ~= nil and c.rider.IsRiding ~= nil then
            local okr, riding = GLOBAL.pcall(c.rider.IsRiding, c.rider)
            riding = okr and riding == true
            if riding then
                local mount = nil
                if c.rider.GetMount ~= nil then
                    local okm, m = GLOBAL.pcall(c.rider.GetMount, c.rider)
                    if okm and type(m) == "table" then mount = m end
                end
                if mount ~= nil and mount.components ~= nil and mount.components.combat ~= nil
                    and type(mount.components.combat.defaultdamage) == "number" then
                    dsrc = mount.components.combat
                    base = dsrc.defaultdamage
                else
                    --combat.lua:881-896：坐骑没有 combat 时 basedamage 留 nil，
                    --:913 的 (basedamage or 0) 把它折成 0，骑手自己的 defaultdamage
                    --一点都不算。原版坐骑都有 combat，这条只对模组坐骑生效。
                    base = 0
                end
                --【鞍具加成在 mount 判断之外】combat.lua:897-900 那一段与
                --"坐骑有没有 combat"无关，只要在骑就加。
                local saddle = nil
                if c.rider.GetSaddle ~= nil then
                    local oks, sd = GLOBAL.pcall(c.rider.GetSaddle, c.rider)
                    if oks and type(sd) == "table" then saddle = sd end
                end
                if saddle ~= nil and saddle.components ~= nil
                    and saddle.components.saddler ~= nil
                    and saddle.components.saddler.GetBonusDamage ~= nil then
                    local okb, bn = GLOBAL.pcall(saddle.components.saddler.GetBonusDamage,
                        saddle.components.saddler)
                    if okb and type(bn) == "number" and bn == bn then base = base + bn end
                end
            end
        end
        local mult = type(dsrc.damagemultiplier) == "number" and dsrc.damagemultiplier or 1
        if dsrc.externaldamagemultipliers ~= nil
            and dsrc.externaldamagemultipliers.Get ~= nil then
            local okm, m = GLOBAL.pcall(dsrc.externaldamagemultipliers.Get,
                dsrc.externaldamagemultipliers)
            if okm and type(m) == "number" then mult = mult * m end
        end
        --官方结算链还有两层没算(combat.lua:913-921)：customdamagemultfn 与
        --damagebonus。老年旺达空手的 x0.5 就在 customdamagemultfn 上，漏掉的话
        --她的拳头会写成 10(UNARMED_DAMAGE)而不是 5。
        mult = mult * CustomDamageMult(target, held)
        local flat = type(dsrc.damagebonus) == "number" and dsrc.damagebonus or 0
        local actual = base * mult + flat
        local str = FmtActual(actual, base, mult, flat, "%.0f")
        --【持武器时没有这一层】combat.lua:856/864-867：只要 weapon ~= nil，
        --playermultiplier 就被强制置 1("only works with NO WEAPON")。拿矛的猪人
        --对玩家不打折，报"对你"是假的。
        local pdp = held == nil and c.combat.playerdamagepercent or nil
        if type(pdp) == "number" and math.abs(pdp - 1) > 0.005 then
            str = str .. string.format(_L" 对你:%.0f", actual * pdp)
        end
        local rng = c.combat.attackrange
        if held ~= nil then
            str = str .. _L" (持" .. PrefabName(held.prefab) .. ")"
            if c.combat.GetAttackRange ~= nil then
                local okr, r = GLOBAL.pcall(c.combat.GetAttackRange, c.combat)
                if okr and type(r) == "number" then rng = r end
            end
        end
        if type(rng) == "number" and rng > 0 then
            --attackrange 是世界坐标里的距离，跟别处一样换算成格再显示
            str = str .. _L" 范围:" .. FmtTiles(rng)
        end
        --出手间隔(combat.lua:69 min_attack_period 默认 4，:121 SetAttackPeriod，
        --:129/133 冷却判定用的就是它)。伤害只说一下打多疼，配上间隔才知道有多凶——
        --蜘蛛 20 伤 2 秒一下，比 40 伤 6 秒一下更难缠。叫"间隔"不叫"攻速"：
        --这个字段是周期，越大越慢，写成"攻速4"会被读反。
        if type(c.combat.min_attack_period) == "number" and c.combat.min_attack_period > 0 then
            str = str .. _L" 间隔:" .. FmtTime(c.combat.min_attack_period)
        end
        add(_L"伤害:", str, "attack", "combat")
    end

    --武器(weapon.lua:13-14)
    --【范围是"加成"不是"绝对值"】combat.lua:992-994 —— 实际攻击距离 =
    --持有者的 combat.attackrange + weapon.attackrange，weapon.attackrange 为 nil
    --即"不加成"。所以只在有值时写成 "范围+N"，nil 时什么都不写。
    --(附魔在这里写的是 attackrange or "1"，nil 会被显示成"范围:1"——凭空多出1格。)
    --函数型伤害(weapon.lua:95 FunctionOrValue，如随黑暗值变化的暗影武器)
    --按"悬停者手持、无特定目标"求值；求不出退回不显示数值部分。
    local wpn_dmg = c.weapon ~= nil and c.weapon.damage or nil
    if type(wpn_dmg) == "function" then
        local okf, v = GLOBAL.pcall(wpn_dmg, target, player, nil)
        wpn_dmg = (okf and type(v) == "number") and v or nil
    end
    if type(wpn_dmg) == "number" and wpn_dmg > 0 then
        --【v1.5.3】乘上"悬停的这名玩家"的攻击修正：女武神看到的斧头是
        --42.5 (34x1.25)，温蒂是 25.5 (34x0.75)——实际值在前，推导备查。
        local pmult, pflat = PlayerAttackMods(player)
        pmult = pmult * CustomDamageMult(player, target)
        local s = FmtActual(wpn_dmg * pmult + pflat, wpn_dmg, pmult, pflat, "%.1f")
        if type(c.weapon.attackrange) == "number" and c.weapon.attackrange ~= 0 then
            --attackrange 与 combat.attackrange 同单位(combat.lua:988-993 直接相加)，
            --是墙体单位不是格；旁边的伤害行早就换算了，这里不换会差四倍
            s = s .. _L" 范围+" .. FmtTiles(c.weapon.attackrange)
        end
        add(_L"武器:", s, "attack", "combat")
    elseif c.weapon ~= nil and type(c.weapon.attackrange) == "number"
        and c.weapon.attackrange ~= 0 then
        --伤害为 0 但有射程的武器(弹弓 slingshot.lua:548-549 SetDamage(0) +
        --SetRange)：伤害在弹药上，射程却是弹弓自己的。上面那条走不到，
        --射程就整个消失了——单出一行。
        add(_L"武器:", _L"范围+" .. FmtTiles(c.weapon.attackrange), "attack", "combat")
    end

    --弹弓这类"伤害在弹药上"的武器：weapon:SetDamage(0)，实际伤害由装填的弹药
    --自己的 weapon 组件决定(slingshot.lua:384-385 从容器第 overrideammoslot 格取)，
    --所以上面那条「武器」对弹弓恒为 0，得把当前弹药的伤害单独报一条。
    if c.weapon ~= nil and type(c.weapon.damage) == "number" and c.weapon.damage <= 0
        and c.container ~= nil and c.container.GetItemInSlot ~= nil then
        local slot = type(target.overrideammoslot) == "number" and target.overrideammoslot or 1
        local _, ammo = GLOBAL.pcall(c.container.GetItemInSlot, c.container, slot)
        --【伤害在 ammo_def 上，不在 weapon 组件上】weapon 组件只加在飞出去的
        --投射物 prefab 上(slingshotammo.lua:1218-1219 的 proj_fn)；躺在弹弓
        --容器里的这颗走 inv_fn，只有 reloaditem/stackable，没有 weapon。
        --官方把配置表挂在实体上(slingshotammo.lua:1290 inst.ammo_def = ammo_def)，
        --伤害就在 ammo_def.damage。原来判 weapon 组件等于这行永远不出。
        local def = (type(ammo) == "table") and ammo.ammo_def or nil
        if type(def) == "table" and type(def.damage) == "number" and def.damage > 0 then
            local pmult, pflat = PlayerAttackMods(player)
            pmult = pmult * CustomDamageMult(player, ammo)
            local base = def.damage
            add(_L"弹药:", PrefabName(ammo.prefab) .. " "
                .. FmtActual(base * pmult + pflat, base, pmult, pflat, "%.1f"),
                "attack", "combat")
        end
    end

    --护甲(armor.lua:19-20/41)：吸收百分比 + 当前/上限耐久
    if c.armor ~= nil and type(c.armor.absorb_percent) == "number" then
        local s = string.format("%.0f%%", c.armor.absorb_percent * 100)
        if not c.armor.indestructible and type(c.armor.condition) == "number"
            and type(c.armor.maxcondition) == "number" then
            s = s .. string.format(" %.0f/%.0f", c.armor.condition, c.armor.maxcondition)
        end
        --【有条件护甲】armor:GetAbsorption 先过 CanResist(armor.lua:139-141)，
        --设了 tags 的只对匹配的攻击者生效——养蜂帽 80% 只挡蜜蜂(hats.lua:290-291)，
        --不加限定语会被当成通用减伤。
        --【标签要译名】armor.tags 存的是英文标签 id(hats.lua:293 SetTags({"bee"}))，
        --原样拼进去会在中文面板上写出"(仅对bee)"。遇到没登记的标签就整条限定语
        --不写——宁可少说一句，也不吐英文 id。
        if type(c.armor.tags) == "table" then
            local ts, unknown = {}, false
            for _, t in pairs(c.armor.tags) do
                local n = ARMOR_TAG_NAMES[tostring(t)]
                if n == nil then unknown = true break end
                table.insert(ts, n)
            end
            if #ts > 0 and not unknown then
                table.sort(ts)
                s = s .. _L" (仅对" .. table.concat(ts, "/") .. ")"
            end
        end
        add(_L"护甲:", s, "defense", "combat")
    end

    --鞍具(saddler.lua:45-55)：骑乘时给骑手的伤害加成(战鞍 +16)、移速倍率
    --(普通 x1.4 / 战鞍 x1.25 / 竞速 x1.55，locomotor.lua:180-185 骑乘时乘上)、
    --吸收(个别模组鞍具才设)。三项都是 0/1 的默认鞍不出行。
    if c.saddler ~= nil then
        local function SG(fn)
            if c.saddler[fn] == nil then return nil end
            local ok, v = GLOBAL.pcall(c.saddler[fn], c.saddler)
            return ok and type(v) == "number" and v or nil
        end
        local dmg, spd, abs = SG("GetBonusDamage"), SG("GetBonusSpeedMult"), SG("GetAbsorption")
        local parts = {}
        if dmg ~= nil and dmg ~= 0 then table.insert(parts, _L"伤害" .. (dmg > 0 and "+" or "") .. U.FmtNumber(dmg)) end
        if spd ~= nil and math.abs(spd - 1) > 0.005 then table.insert(parts, _L"移速x" .. U.FmtNumber(spd)) end
        if abs ~= nil and abs > 0 then table.insert(parts, string.format(_L"吸收%.0f%%", abs * 100)) end
        if #parts > 0 then
            add(_L"鞍具:", table.concat(parts, " "), "resource", "gear")
        end
    end

    --耐久/水量(finiteuses.lua:12-13)。官方水壶和田园物语冷暖水壶都把
    -- finiteuses.current 当作剩余水量；继续叫“耐久”会误导成工具磨损。
    if c.finiteuses ~= nil
        and not (target.HasTag ~= nil and target:HasTag("reputationdisplayer"))
        and type(c.finiteuses.current) == "number"
        and type(c.finiteuses.total) == "number" and c.finiteuses.total > 0 then
        local label = FiniteUsesLabel(target, c)
        add(label, FiniteUsesText(c), "resource", "gear")
        --水壶的是水量，不算次数
        if label == _L"耐久:" then
            add(_L"使用次数:", FiniteUsesCountText(target, c, player), "resource", "gear")
        end
    end

    --可修理(repairable.lua)：船/墙/护符/雕塑等。只在 NeedsRepairs()(低于 95%)时出行，
    --满血的船报"可修理"没有意义；材料名见 RepairMaterialName。挂在物品上的归 gear，
    --否则归 world。
    --【"镶嵌口"不叫需修理】repairable 在原版身兼两职：一是真的修(船/墙/护符，
    --NeedsRepairs 看 health/finiteuses/perishable，repairable.lua:95-104)，二是
    --"往上装零件"(雕塑/化石堆/月台/月亮祭坛，看 workable.workleft)。后者里月亮裂隙
    --是个特例：moon_fissure.lua:191-193 把 workable 设成 maxwork=1、workleft=0，
    --注释原话就是 "here for repairable" —— 它根本没有"进度"，只是借这个组件当一个
    --放祭坛碎片的镶嵌口，于是 NeedsRepairs 对**每一个裂隙永远为真**。照写"需修理"
    --等于告诉玩家满世界的裂隙都坏了。判据取"靠 workable 判定 且 maxwork<=1"——
    --真有进度的那几个(化石堆 fossil_mound.lua:195、月台 moonbase.lua:642、
    --祭坛 moon_altar.lua:613)maxwork 都远大于 1，不受影响。
    if c.repairable ~= nil and c.repairable.NeedsRepairs ~= nil then
        local okn, needs = GLOBAL.pcall(c.repairable.NeedsRepairs, c.repairable)
        if okn and needs then
            local socket = c.health == nil and c.finiteuses == nil and c.perishable == nil
                and c.workable ~= nil and type(c.workable.maxwork) == "number"
                and c.workable.maxwork <= 1
            local mat = RepairMaterialName(c.repairable.repairmaterial)
            local word = socket and _L"可镶嵌" or _L"需修理"
            add("", mat ~= nil and (word .. _L"，可用" .. mat) or word,
                socket and "resource" or "warn",
                c.inventoryitem ~= nil and "gear" or "world")
        end
    end

    --蓝图/钓具草图/WX 扫描仪(teacher.lua)。蓝图的名字本身已带配方名(blueprint.lua:25)，
    --再报"解锁: X"是重复；有信息量的是悬停者学没学过——builder:KnowsRecipe 接受配方名
    --(builder.lua:841-843)，学过的蓝图对这个人就是一张废纸。免费建造模式下 KnowsRecipe
    --对一切返回 true，此时这句也成立。第三个参数 ignore_tempbonus=true 与 Teacher:Teach
    --(teacher.lua:16)一致：站在科学机器旁边临时"会做"不算学会，蓝图照样能教。
    if c.teacher ~= nil and type(c.teacher.recipe) == "string" and player ~= nil
        and player.components ~= nil and player.components.builder ~= nil
        and player.components.builder.KnowsRecipe ~= nil then
        local okk, knows = GLOBAL.pcall(player.components.builder.KnowsRecipe,
            player.components.builder, c.teacher.recipe, true)
        if okk then
            add("", knows and _L"你已学会该配方" or _L"你尚未学会该配方",
                knows and "neutral" or "magic", "gear")
        end
    end

    --【修理效率翻倍的标签】戴上蟹壳帽会给佩戴者挂 expert_repairer
    --(《永不妥协》crab_hat.lua:20)，此后修理物的五个量与缝补量都按两倍结算
    --(它的 repairable/sewing 组件后置钩子)。与"可升级"那一行同一条原则：
    --按悬停这名玩家身上的标签算实际收益，不写死人物或模组名——别的模组挂同一个
    --标签也照样生效。没有这个标签时倍率恒为 1，原版行为不受影响。
    local repair_mult = (player ~= nil and player.HasTag ~= nil
        and player:HasTag("expert_repairer")) and 2 or 1

    --修理物(repairer.lua:37-42)：木板/石砖/铥矿/噩梦燃料这些能修什么、修多少。
    --四个量各自独立：healthrepairvalue(船/墙生命)、workrepairvalue(雕塑/月台的
    --作业进度)、perishrepairpercent(蚊子囊/冰对鲜度)、finiteusesrepairvalue
    --(噩梦燃料/盐对耐久)。是"它还能干什么"的附加说明，取 ORD.NOTE。
    --【多项之间是"或"，不是一次全给】repairable.lua:106-146 的 address_repair_amount
    --是四段 early-return，按**目标身上有哪个组件**择一：目标有 health 且这件道具有
    --血量量，就只走血量那一段(:107-115)；而且目标血满时(:109-111)整次修理直接 false，
    --连道具都不消耗，根本不会退而去修作业进度。铥矿碎片/齿轮/月岩这些同时设了
    --生命与进度(thulecite_pieces.lua:44-45、gears.lua:89-90、moonrocknugget.lua:44-45)，
    --用空格并排会被读成"修一次两样都涨"，所以拼接词用"或"。
    if c.repairer ~= nil and not REPAIR_MATERIAL_NO_TARGET[c.repairer.repairmaterial] then
        local rp = c.repairer
        local parts = {}
        --【数值一律走 U.FmtNumber，不许用 %.0f】原版这几个量大量是分数：铥矿碎片的
        --进度 1.5/6=0.25(tuning.lua:2105)会被 %.0f 写成"进度+0"(整行读起来像"这项没用")，
        --木头生命 50/4=12.5(:2109)写成 12，石头生命 50/3(:2096)写成 17。
        --【生命这一项里，定值与百分比是相加】repairable.lua:112-113 连着做两次 DoDelta：
        --先加 healthrepairvalue，再加 healthrepairpercent x 最大生命。原版没有哪件道具
        --同时设了两项，但模组会(《永不妥协》的 repairable 钩子就把这两个量一起翻倍)，
        --写成 elseif 的话第二项会被静默吞掉。
        local hv = type(rp.healthrepairvalue) == "number" and rp.healthrepairvalue or 0
        local hpct = type(rp.healthrepairpercent) == "number" and rp.healthrepairpercent or 0
        if hv > 0 or hpct > 0 then
            local t = _L"生命"
            if hv > 0 then t = t .. "+" .. U.FmtNumber(hv * repair_mult) end
            if hpct > 0 then t = t .. "+" .. U.FmtNumber(hpct * repair_mult * 100) .. "%" end
            table.insert(parts, t)
        end
        if type(rp.workrepairvalue) == "number" and rp.workrepairvalue > 0 then
            table.insert(parts, _L"进度+" .. U.FmtNumber(rp.workrepairvalue * repair_mult))
        end
        if type(rp.perishrepairpercent) == "number" and rp.perishrepairpercent > 0 then
            table.insert(parts, _L"鲜度+" .. U.FmtNumber(rp.perishrepairpercent * repair_mult * 100) .. "%")
        end
        if type(rp.finiteusesrepairvalue) == "number" and rp.finiteusesrepairvalue > 0 then
            table.insert(parts, _L"耐久+" .. U.FmtNumber(rp.finiteusesrepairvalue * repair_mult))
        end
        if #parts > 0 then
            --【括号里那句是"能用在哪类东西上"，不是给它自己归类】repairable.lua:154
            --只认材料相同(self.repairmaterial ~= repairer.repairmaterial 就退出)，
            --所以石头与石砖能修的是同一批东西。写成"（石砖类材料）"以免被读成
            --"这块石头属于石砖"。代表物就是它自己时不写(见 RepairMaterialName)。
            local mat = RepairMaterialName(rp.repairmaterial, target.prefab)
            add(_L"修理:", table.concat(parts, _L" 或 ") .. (mat ~= nil and (_L"（" .. mat .. _L"类材料）") or ""),
                "resource", "gear", ORD.NOTE)
        end
    end

    --缝纫包/缝纫胶带(sewing.lua:3/10)：repair_value 直接加到目标 fueled 上，衣物的
    --耐久就是以时间计的燃料(SEWINGKIT_REPAIR_VALUE = 5 天)，所以按时间报。
    --【只报绝对值，绝不折算成天数】repair_value 是直接喂给目标 fueled:DoDelta 的原始
    --耐久点数(sewing.lua:10)，与"耐久:"那一行的 "60% 2880/4800" 是同一把尺，玩家拿
    --两个数一比就知道一个缝纫包能补掉多大一段。
    --【为什么不能写"5天"】把点数当秒数换算成天，前提是目标的 fueled.rate == 1，
    --而这个前提不成立，且缝纫包本身根本不知道会被用在谁身上：
    --  · 伯尼 bernie_inactive.lua:287 rate = BERNIE_FUEL_RATE = 1/3，Klei 自己在
    --    tuning.lua:3739-3740 写明 "bernie lasts 15 days"——满桶 BERNIE_FUEL 就是
    --    total_day_time*15/3 = 2400，与缝纫包的 2400 一样大，所以一个缝纫包给伯尼
    --    补的是整整 15 天，不是 5 天。
    --  · 暖石 heatrock.lua:249-251 的桶是 0~100、按次数扣(:148)，压根不是时间。
    --原版能缝的东西里 rate 不为 1 的就有这些，折算出来的"天"只会误导。
    --(不能缝的已被 no_sewing 挡掉：手杖 walking_stick.lua:78、骑士杖
    -- yoth_knightstick.lua:83、两顶帽子 hats.lua:895/4707、冬季饰品 winter_ornaments.lua:214)
    if c.sewing ~= nil and type(c.sewing.repair_value) == "number" and c.sewing.repair_value > 0 then
        add(_L"缝补:", _L"耐久+" .. U.FmtNumber(c.sewing.repair_value * repair_mult),
            "resource", "gear", ORD.NOTE)
    end

    --堵漏(boatpatch.lua)：修补胶带/船体补丁/海带补丁/树木生长素能把船上的漏洞堵上。
    --componentactions.lua:1070-1073 —— 持有物带 boat_patch 标签、目标带 boat_leak
    --标签就出 REPAIR_LEAK。
    --【海带是临时的，别和别的补丁混为一谈】boatleak.lua:87-88 按 patch_type 选修补
    --状态，只有 "repaired_kelp" 那条分支调 SetRepairedTime(:251-257)，到点漏洞照旧
    --回来(小漏 BOAT_REPAIR_KELP_REPAIR_TIME_SMALL_LEAK=0.75天、中漏 ..._MED_LEAK=0.5天，
    --tuning.lua:8241-8242)；其余(无 patch_type 的船体补丁、tape 胶带、treegrowth
    --树木生长素)走 ChangeToRepaired(:96-121)，补完就不漏了。不认识的 patch_type
    --(模组新加的)两头都不能保证，只说能堵。
    --【一件东西两件事】boatleak.lua:69-77：补丁若同时带 repairer，会先给脚下这条船
    --修一次船体生命再堵漏——那一半的数在上面"修理:"行里。
    if c.boatpatch ~= nil then
        local pt = c.boatpatch.patch_type
        local s = nil
        if pt == "kelp" then
            local T = GLOBAL.TUNING
            local sml = T.BOAT_REPAIR_KELP_REPAIR_TIME_SMALL_LEAK
            local med = T.BOAT_REPAIR_KELP_REPAIR_TIME_MED_LEAK
            if type(sml) == "number" and type(med) == "number" then
                s = _L"临时（小漏" .. FmtTime(sml) .. _L"，中漏" .. FmtTime(med) .. _L"）"
            else
                s = _L"临时"
            end
        elseif pt == nil or pt == "tape" or pt == "treegrowth" then
            s = _L"永久"
        end
        --【未知类型不能说"能堵"】boatleak.lua:144-261 的 SetState 是一串 if/elseif，
        --**没有 else**：认不出的 repaired_xxx 一个分支都不进，boat_leak 标签不摘、
        --ChangeToRepaired 不跑；而 Repair(:62-94) 早在 :79-85 就把补丁消耗掉了。
        --也就是"补丁没了、漏还在"，所以只说类型不明，不许诺结果。
        add(_L"堵漏:", s or _L"可堵船体漏洞（类型未知）", "resource", "gear", ORD.NOTE)
    end

    --睡眠(sleepingbag.lua:21-41，结算在 sleepingbaguser.lua:79-108 的 SleepTick)：
    --帐篷/凉亭/便携帐篷/铺盖/蜘蛛巢，各家的回复量都不一样(帐篷生命x2、草铺盖
    --生命x0.5理智x2/3、蜘蛛巢生命与饥饿都x1.5)，是"这张床值不值得睡"的核心数。
    --【为什么用"每秒"而不是本模组统一的"每分"】SleepTick 每 tick_period 秒跑一次
    --(TUNING.SLEEP_TICK_PERIOD=1)，一觉也就一两分钟；换算成每分会写出"生命+120/分"
    --这种一眼看去像是笔误的数。与热源行的"烘干x%/秒"同一把尺。
    --【三项的门槛不同】饥饿无条件扣(:88-89)；理智只在没满时加(:93-95，而且用的是
    --带惩罚的百分比，启蒙状态下睡觉不回理智)；生命要求 healthsleep 且睡的人没在
    --挨饿(:97-99，饿着会被直接叫醒 :105-107)。
    --【倍率按悬停这名玩家算】sleepingbaguser.lua:9-11 定义、:83-85 取用的三个
    --bonus_mult(原版无人设置，恒为 1；模组会改)，外加头上的 good_sleep_aid 睡帽
    --(原版只有睡帽 hats.lua:1075-1076)——它只放大理智那一项(:81 判定、:85 相乘，
    --xTUNING.GOODSLEEP_SANITY=1.3，tuning.lua:6887)。
    if c.sleepingbag ~= nil then
        local sb = c.sleepingbag
        local tick = (type(sb.tick_period) == "number" and sb.tick_period > 0)
            and sb.tick_period or 1
        local hungermult, healthmult, sanitymult = 1, 1, 1
        local pc2 = player ~= nil and player.components or nil
        local sbu = pc2 ~= nil and pc2.sleepingbaguser or nil
        if sbu ~= nil then
            --判 NaN(x == x)与下面 GOODSLEEP_SANITY 同一道门：漏了的话 per 会是 NaN，
            --一路走到 FmtNumber 输出"生命+-nan/秒"
            local hb, ab, sbm = sbu.hunger_bonus_mult, sbu.health_bonus_mult, sbu.sanity_bonus_mult
            if type(hb) == "number" and hb == hb then hungermult = hb end
            if type(ab) == "number" and ab == ab then healthmult = ab end
            if type(sbm) == "number" and sbm == sbm then sanitymult = sbm end
        end
        if pc2 ~= nil and pc2.inventory ~= nil and pc2.inventory.GetEquippedItem ~= nil then
            local ES = GLOBAL.EQUIPSLOTS or {}
            local okh, head = GLOBAL.pcall(pc2.inventory.GetEquippedItem,
                pc2.inventory, ES.HEAD or "head")
            if okh and head ~= nil and head.HasTag ~= nil and head:HasTag("good_sleep_aid") then
                local g = GLOBAL.TUNING.GOODSLEEP_SANITY
                if type(g) == "number" and g == g then sanitymult = sanitymult * g end
            end
        end
        local parts = {}
        local function Rate(label, v, mult)
            if type(v) ~= "number" or v ~= v then return end
            local per = v * mult / tick
            if per > -0.005 and per < 0.005 then return end
            table.insert(parts, label .. (per > 0 and "+" or "-")
                .. U.FmtNumber(math.abs(per)) .. _L"/秒")
        end
        --healthsleep 要按真值判(sleepingbaguser.lua:97 就是 `and healthsleep and`)：
        --写成 ~= false 的话，被模组置成 nil 的床会照报回血，而原版此时一点都不回。
        if sb.healthsleep then Rate(_L"生命", sb.health_tick, healthmult) end
        Rate(_L"理智", sb.sanity_tick, sanitymult)
        Rate(_L"饥饿", sb.hunger_tick, hungermult)
        --【烘干已经是每秒了，别再除一次】各 prefab 写的是
        --max(0, -SLEEP_WETNESS_PER_TICK / SLEEP_TICK_PERIOD)(tent.lua:187 等)，
        --moisture.lua:345-347 睡着时直接把整条速率替换成 -dryingrate：
        --帐篷里连淋雨都不进水。湿度上限 100，这个数就是每秒掉几个百分点。
        if type(sb.dryingrate) == "number" and sb.dryingrate > 0 then
            table.insert(parts, _L"烘干" .. U.FmtNumber(sb.dryingrate) .. _L"%/秒")
        end
        --体温：只有皮毛铺盖把区间写成了字段(bedroll.lua:119-120，30~45°)，帐篷那种
        --把目标温度写死在自己的闭包里(tent.lua:129-133 SLEEP_TARGET_TEMP_TENT)，
        --组件上读不到，只能说它会管体温，不编一个数出来。
        local tmin = type(sb.sleep_temp_min) == "number" and sb.sleep_temp_min or nil
        local tmax = type(sb.sleep_temp_max) == "number" and sb.sleep_temp_max or nil
        if tmin ~= nil and tmax ~= nil then
            table.insert(parts, string.format(_L"体温保持%.0f~%.0f°", tmin, tmax))
        elseif tmin ~= nil then
            table.insert(parts, string.format(_L"体温不低于%.0f°", tmin))
        elseif tmax ~= nil then
            table.insert(parts, string.format(_L"体温不高于%.0f°", tmax))
        elseif sb.temperaturetickfn ~= nil then
            table.insert(parts, _L"会调节体温")
        end
        --能睡的时段(sleepingbag.lua:41 默认 night；凉亭 tent.lua:229 是 day)。
        --走到别的时段会被 sleepingbaguser.lua:32-38 的 WakeUpTest 叫醒。
        local ph = sb.sleep_phase
        local phname = SLEEP_PHASE_NAMES[ph] or (ph == nil and SLEEP_PHASE_NAMES.night or nil)
        if phname ~= nil then table.insert(parts, phname .. _L"可睡") end
        if #parts > 0 then
            add(_L"睡眠:", table.concat(parts, " "), "life",
                c.inventoryitem ~= nil and "gear" or "world", ORD.NOTE)
        end
    end
end

local function Sec_Trait(target, player, c, add, rows, visible)
    local traits = {}
    local function put(s)
        if type(s) == "string" and s ~= "" then table.insert(traits, s) end
    end

    local eq = c.equippable
    if eq ~= nil then
        --inventory.lua:759 IsInsulated / playerlightningtarget.lua:5：
        --穿着它就不会被雷劈。雨帽/眼球伞/气球帽/W.A.R.B.I.S. 都靠这一个字段。
        if eq.insulated == true then put(_L"免疫雷击") end

        --【只有这个角色能穿】与【唯独这个角色不能穿】是两句不同的话
        if type(eq.restrictedtag) == "string" then
            local who = RESTRICTED_NAMES[eq.restrictedtag]
            if who ~= nil then
                put(string.format(_L"仅%s可装备", who))
            else
                local nope = RESTRICTED_EXCLUDE[eq.restrictedtag]
                if nope ~= nil then put(string.format(_L"%s不能装备", nope)) end
            end
        end

        --冰帽/西瓜帽：戴着会持续把你淋湿，上限写在 maxequippedmoisture。
        --它旁边的"隔热"行只说降温，不说这个代价，不写就是误导。
        local mm = eq.maxequippedmoisture
        if type(mm) == "number" and mm > 0 then
            put(string.format(_L"持续淋湿 上限%.0f%%", mm))
        end

        --可以喂东西修的装备(恐怖盾牌、眼面具、洞穴花环)：靠 eater 组件认。
        if c.eater ~= nil then put(_L"可喂食修复") end
    end

    --【整段包一次 pcall，不是每个标签包一次】HasTag 对"有效实体 + 字符串参数"
    --不会抛错，18 个标签逐个 pcall 等于每个实体每次采集多 18 次 pcall。
    --这一整节本来就在 DIAG.Guard 里，再套一层只是防第三方把 HasTag 换掉。
    if target.HasTag ~= nil then
        GLOBAL.pcall(function()
            for i = 1, #TRAIT_TAGS do
                if target:HasTag(TRAIT_TAGS[i][1]) then put(TRAIT_TAGS[i][2]) end
            end
        end)
    end

    --桨(oar.lua:7-8)：推力与最高船速才是桨之间的真正差别，耐久反而是次要的。
    --邪天翁喙 0.8/5 对普通桨 0.3/2，面板此前一个数都没有。
    if c.oar ~= nil and type(c.oar.force) == "number"
        and type(c.oar.max_velocity) == "number" then
        put(string.format(_L"划船推力%s 船速上限%s",
            U.FmtNumber(c.oar.force), U.FmtNumber(c.oar.max_velocity)))
    end

    --落水不淹死(balloonvest 的 flotationdevice.lua)
    if c.flotationdevice ~= nil then put(_L"落水不淹死") end

    --挡雨罩(raindome.lua)：半径连队友一起罩
    if c.raindome ~= nil and c.raindome.GetActiveRadius ~= nil then
        local okr, r = GLOBAL.pcall(c.raindome.GetActiveRadius, c.raindome)
        if okr and type(r) == "number" and r > 0 then
            put(string.format(_L"挡雨罩 半径%s", FmtTiles(r)))
        else
            put(_L"可撑开挡雨罩")
        end
    end

    --反伤(damagereflect.lua:6 defaultdamage 默认 10；有 reflectdamagefn 时
    --真实值要带攻击者一起算，算不准就不给数)
    if c.damagereflect ~= nil then
        if c.damagereflect.reflectdamagefn == nil
            and type(c.damagereflect.defaultdamage) == "number" then
            put(string.format(_L"反伤%s", U.FmtNumber(c.damagereflect.defaultdamage)))
        else
            put(_L"受击反伤")
        end
    end

    --完全抵挡某几类伤害(resistance.lua)：骨头盔甲、硬木帽走的都是这条
    if c.resistance ~= nil and type(c.resistance.tags) == "table" then
        local kinds = {}
        for i = 1, #RESIST_ORDER do
            if c.resistance.tags[RESIST_ORDER[i]] ~= nil then
                table.insert(kinds, RESIST_NAMES[RESIST_ORDER[i]])
            end
        end
        if #kinds > 0 then
            put(string.format(_L"完全抵挡：%s", table.concat(kinds, _L"、")))
        end
    end

    --最后才是按 prefab 认的那一批：通用规则说不出来的才落到这里
    local special = EQUIP_SPECIAL[target.prefab]
    if type(special) == "table" then
        for i = 1, #special do put(special[i]) end
    end

    if #traits > 0 then
        --【只有第一条带前缀】多条特性是同一件事的并列说明，每条都挂一个
        --"特性:"会让前缀列重复三遍。与永不妥协/樱花林的多行块同一个排法。
        local group = c.inventoryitem ~= nil and "gear" or "world"
        for i = 1, #traits do
            add(i == 1 and _L"特性:" or "", traits[i], "resource", group, ORD.NOTE)
        end
    end
end

--吃腻提示(沃利的 foodmemory)："吃过N次(收益xM)，T后遗忘"；没在打折就返回 nil。
--memo 是调用方已经取到的 GetFoodMultiplier 结果，这里不重复取。
local function FoodMemoryNote(fm, prefab, memo)
    if type(memo) ~= "number" or memo >= 1 or fm == nil or type(fm.foods) ~= "table" then return nil end
    local okb, base = GLOBAL.pcall(fm.GetBaseFood, fm, prefab)
    local rec = fm.foods[okb and base or prefab]
    if type(rec) ~= "table" or type(rec.count) ~= "number" then return nil end
    local left = TaskRemaining(rec.task)
    if left == nil then return nil end
    return string.format(_L"吃过%d次(收益x%s)，%s后遗忘", rec.count, string.format("%.2g", memo), FmtTime(left))
end

----------------------------------------------------------------
-- 陆地钓鱼：多久咬钩(只在玩家正钓着悬停的这个池塘时显示)
--
-- 读的是真正的计时任务 fishtask 的剩余时间，不是估算。它由
-- components/fishingrod.lua 的 WaitForFish 排下：
--   nibbletime = minwaittime + (1 - 池里鱼的比例) x (maxwaittime - minwaittime)
-- 没有随机项(原版钓竿 SetWaitTimes(4, 40))；池里没鱼(fishleft=0)时
-- nibbletime 为 nil，永远不会咬钩。
-- 【用户定案：只要一行"N秒后上钩"】
--   · 等鱼：fishtask(DoNibble)的剩余秒数，向上取整
--   · 咬钩(玩家状态带 nibble 标签)或已上钩(hookedfish 有值)：0秒
--     (上钩后 fishtask 换成 DoLoseRod 的计时，不是上钩时间，不能拿来报)
--   · 池里没鱼："池塘中没有鱼"
--   · 刚抛竿、计时还没排上的一瞬间：不显示，免得误报 0 秒
----------------------------------------------------------------
local function FishingBiteText(target, player)
    local fishable = target.components ~= nil and target.components.fishable or nil
    if fishable == nil or fishable.frozen == true then return nil end
    local inv = player ~= nil and player.components ~= nil and player.components.inventory or nil
    if inv == nil or inv.GetEquippedItem == nil then return nil end
    local ES = GLOBAL.EQUIPSLOTS or {}
    local rod = inv:GetEquippedItem(ES.HANDS or "hands")
    local fr = rod ~= nil and rod.components ~= nil and rod.components.fishingrod or nil
    if fr == nil then return nil end
    local empty = type(fishable.fishleft) == "number" and fishable.fishleft <= 0

    if fr.target == target and fr.fisherman == player then
        local sg = player.sg
        if fr.hookedfish ~= nil
            or (sg ~= nil and sg.HasStateTag ~= nil and sg:HasStateTag("nibble")) then
            return string.format(_L"%d秒后上钩", 0)
        end
        if empty then return _L"池塘中没有鱼" end
        local left = TaskRemaining(fr.fishtask)
        if left ~= nil and left > 0 then
            return string.format(_L"%d秒后上钩", math.ceil(left))
        end
    end
    --没在钓这个池塘：不显示(用户定案：只在钓鱼的时候显示)
    return nil
end

--食用与食物：食用/调味/食物效果/温度/标签/火烤/晾晒/工具/堆叠/腐烂
local function Sec_Food(target, player, c, add, rows, visible)

    --食用(edible.lua GetHunger/GetSanity/GetHealth 已按吃的人算好角色加成；
    --再乘 eater 的三档吸收率与 foodmemory 递减——后两者 edible 自己不含，
    --必须在这里补，否则薇尔芭/沃尔特等吃同一份食物的实际收益会写错。
    --eater.lua:36-38 hungerabsorption/sanityabsorption/healthabsorption；
    --foodmemory.lua:53 GetFoodMultiplier)
    --【世界里的活物不报】食用/调味/食物效果/堆叠同属"物品级"信息：一条还在
    --水里游的鱼、一只在飞的月蛾，这些原则上要拿到手里才谈得上，写在面板上是
    --噪音。判据与燃料值/距离腐烂共用 IsLooseCreature。
    if c.edible ~= nil and not IsLooseCreature(target, c)
        and player ~= nil and IsPlayerFood(target, player) then
        local pc = player.components or {}
        local function EdVal(fn)
            if c.edible[fn] == nil then return nil end
            local ok, v = GLOBAL.pcall(c.edible[fn], c.edible, player)
            return ok and type(v) == "number" and v or nil
        end
        local hg, sn, hp = EdVal("GetHunger"), EdVal("GetSanity"), EdVal("GetHealth")
        if hg ~= nil or sn ~= nil or hp ~= nil then
            local memo = 1
            if pc.foodmemory ~= nil and pc.foodmemory.GetFoodMultiplier ~= nil then
                local okm, m = GLOBAL.pcall(pc.foodmemory.GetFoodMultiplier, pc.foodmemory, target.prefab)
                if okm and type(m) == "number" then memo = m end
            end
            --【吸收率可能被别的模组接管】见文件级 ABS_SAVED 表。
            local function Abs(field)
                local a = pc.eater ~= nil and pc.eater[field] or nil
                if a == 0 then
                    local saved = player[ABS_SAVED[field]]
                    if type(saved) == "number" then a = saved end
                end
                return (type(a) == "number" and a or 1) * memo
            end
            --【Lua5.1 陷阱】Collect 的常量表远超 255 项，此时 (x or 字面量) 直接
            --当算术操作数会被编译器算错(见文件头那段 RK 说明，测试在 t_rk.py)，
            --凡是要参与乘除的默认值一律先落到局部变量。
            local hg0 = hg or 0
            local sn0 = sn or 0
            local hp0 = hp or 0
            --【负面效果要看角色免不免】官方 eater.lua:243/265 的门槛是
            --  值 >= 0 或 DoFoodEffects(food) 为真，才结算；
            --DoFoodEffects(eater.lua:202-205)对"铁胃吃怪物肉""能吃生肉""本角色的
            --偏好食物"返回 false —— 韦伯两条都占(webber.lua:116-117)，
            --所以他吃怪物肉一点血一点理智都不掉。照原值显示等于把他最标志性的
            --机制写反了。
            local eff = true
            if pc.eater ~= nil and pc.eater.DoFoodEffects ~= nil then
                local oke, v = GLOBAL.pcall(pc.eater.DoFoodEffects, pc.eater, target)
                if oke then eff = v and true or false end
            end
            --【门槛判的是裸字段，不是 GetXxx 的结果】eater.lua:244/266 里的条件是
            --edible.healthvalue / sanityvalue 本身为负才免疫。伍迪的月怪物肉没设
            --healthvalue(默认 10)、sanityvalue(默认 0)，官方门槛必过，韦伯吃了照样
            --掉 -20 血；按 GetHealth/GetSanity 的返回值清零会写成"生命:0 理智:0"。
            if not eff then
                local hv, sv = c.edible.healthvalue, c.edible.sanityvalue
                if type(sv) == "number" and sv < 0 and sn0 < 0 then sn0 = 0 end
                if type(hv) == "number" and hv < 0 and hp0 < 0 then hp0 = 0 end
            end
            --三个读数的名字照烹饪书(SORT_HUNGER=饥饿 / SORT_SANITY=理智 /
            --SORT_HEALTH=生命值，取词根"生命"以求三个都两个字)；原先的
            --"饱食""精神""血量"官方都没有这个说法。
            add(_L"食用:", string.format(_L"%s 饥饿:%.0f 理智:%.0f 生命:%.0f",
                FoodTypeName(c.edible.foodtype),
                hg0 * Abs("hungerabsorption"),
                sn0 * Abs("sanityabsorption"),
                hp0 * Abs("healthabsorption")), "food", "food")
            --【吃腻】沃利的 foodmemory(foodmemory.lua)：每种料理单独记次数，
            --每吃一次重置 2 天倒计时(WARLY_SAME_OLD_COOLDOWN)，到点整条遗忘。
            --调味料理按原味算同一种(GetBaseFood)。上面"食用:"已乘过 memo，
            --这里只补"为什么打折、何时恢复"；没吃过不出这行。
            --文案拼装放在文件级的 FoodMemoryNote：本节常量已逼近 255(RK 雷区)。
            local note = FoodMemoryNote(pc.foodmemory, target.prefab, memo)
            if note ~= nil then add("", note, "food", "food") end
            --吃不下的东西(沃利只吃锅料理、小鱼人素食、女武神不吃菜)：
            --官方 Eat 第一句就是 PrefersToEat，不过就什么都不发生(eater.lua:334)，
            --上面那串数字全是空头支票，得说清楚
            --【只对"本来就是给玩家吃的东西"提示】树枝、草这类 foodtype 是
            --ROUGHAGE，本来就没有哪个角色吃得下(是牛羊的口粮)，逐个提示
            --"本角色吃不下"纯属噪音。有意义的是"别人能吃、偏偏你不能"：
            --沃利看生胡萝卜、小鱼人看肉、女武神看菜。
            --判据用官方的杂食食谱 FOODGROUP.OMNI(constants.lua:2045)——
            --它就是普通角色能吃的那几类。
            if IsOmniFood(target) and pc.eater ~= nil and pc.eater.PrefersToEat ~= nil then
                --【别写 == false】TestFood 只 return true 或什么都不返回
                --(eater.lua:320-334)，饮食不符走的是 nil 这条路——女武神看菜、
                --小鱼人看肉正是 nil。写死 == false 只能抓到沃利那一类。
                local okp, likes = GLOBAL.pcall(pc.eater.PrefersToEat, pc.eater, target)
                if okp and not likes then
                    add("", _L"本角色吃不下", "warn", "food")
                end
            end
        end
    end

    --调味效果(沃利的移动调料站；spicedfoods.lua)。四种调料的实际效果
    --逐一按官方源码核实，数值全部现取 TUNING，官方改平衡这里自动跟上：
    --  蒜粉   → buff_playerabsorption：受到的伤害减少
    --           (foodbuffs.lua:7 externalabsorbmodifiers x BUFF_PLAYERABSORPTION_MODIFIER=1/3)
    --  蜂蜜水晶→ buff_workeffectiveness：砍/开采/敲效率翻倍(foodbuffs.lua:32-34，不含铲挖)
    --           (foodbuffs.lua:33-35 workmultiplier x BUFF_WORKEFFECTIVENESS_MODIFIER=2)
    --  辣椒碎 → buff_attack：攻击提升
    --           (foodbuffs.lua:19 externaldamagemultipliers x BUFF_ATTACK_MULTIPLIER=1.2)
    --           另有常驻热食(+15°持续15秒，spicedfoods.lua:50-57)
    --  调味盐 → 无 buff；食物回血 +25%(tuning.lua:4605 SPICE_MULTIPLIERS.SPICE_SALT.HEALTH，
    --           edible.lua:138 在 GetHealth 里生效——上面"食用:"行的血量已含此加成)
    --三档 buff 时长同为 BUFF_*_DURATION = 半个白天(240秒)。
    --调料中文名取官方 STRINGS.NAMES(chinese_s.po: 蒜粉/蜂蜜水晶/辣椒碎/调味盐)。
    if c.edible ~= nil and not IsLooseCreature(target, c)
        and type(c.edible.spice) == "string" then
        local T = GLOBAL.TUNING
        local sp = c.edible.spice
        local sname = GLOBAL.STRINGS.NAMES[sp] or sp
        local eff = nil
        if sp == "SPICE_GARLIC" then
            local m = type(T.BUFF_PLAYERABSORPTION_MODIFIER) == "number"
                and T.BUFF_PLAYERABSORPTION_MODIFIER or 1 / 3
            eff = string.format(_L"受伤-%.0f%%(%s)", m * 100,
                FmtTime(T.BUFF_PLAYERABSORPTION_DURATION or 240))
        elseif sp == "SPICE_SUGAR" then
            local m = type(T.BUFF_WORKEFFECTIVENESS_MODIFIER) == "number"
                and T.BUFF_WORKEFFECTIVENESS_MODIFIER or 2
            eff = string.format(_L"砍/开采/敲效率x%.0f(%s)", m,   --foodbuffs.lua:32-34 只加 CHOP/MINE/HAMMER，不含 DIG
                FmtTime(T.BUFF_WORKEFFECTIVENESS_DURATION or 240))
        elseif sp == "SPICE_CHILI" then
            local m = type(T.BUFF_ATTACK_MULTIPLIER) == "number"
                and T.BUFF_ATTACK_MULTIPLIER or 1.2
            eff = string.format(_L"攻击+%.0f%%(%s)", (m - 1) * 100,
                FmtTime(T.BUFF_ATTACK_DURATION or 240))
        elseif sp == "SPICE_SALT" then
            local mt = type(T.SPICE_MULTIPLIERS) == "table"
                and T.SPICE_MULTIPLIERS.SPICE_SALT or nil
            local m = type(mt) == "table" and type(mt.HEALTH) == "number" and mt.HEALTH or 0.25
            eff = string.format(_L"食物回血+%.0f%%", m * 100)
        end
        --模组新增的调料：四种官方之外的名字走不到上面任何分支。
        --它们的效果藏在自己的 oneatenfn 闭包里，从外面读不出来，所以由
        --适配层经 IPDST_API.Register 的 spice_descs 登记(见 modmain 的说明)。
        --【登记过的与官方四种完全同构】同一行、同一种写法，不另起说明行——
        --对玩家来说"果冻粉"和"蒜粉"就是同一类东西，没有理由长得不一样。
        --登记表里没有的仍然只报名字，绝不编造效果。
        if eff == nil then
            local api = GLOBAL.IPDST_API
            local reg = api ~= nil and api._spice_descs or nil
            local d = type(reg) == "table" and reg[sp] or nil
            --值可以是函数：描述往往要读别的模组的 TUNING，而那些模组可能
            --比本模组晚加载，登记时算不出来，必须推迟到这一刻
            if type(d) == "function" then
                local okd, v = GLOBAL.pcall(d)
                d = (okd and type(v) == "string") and v or nil
            end
            if type(d) == "string" and d ~= "" then eff = d end
        end
        add(_L"调味:", eff ~= nil and (sname .. " " .. eff) or sname, "food", "food")
    end

    --食物效果(通用，官方与模组料理一视同仁)。两个来源：
    --  1) 配方定义的 oneat_desc —— 食谱书"副作用"一栏用的就是这个字段
    --     (cookbookpage_crockpot.lua:211)，官方已本地化(果冻豆"在一段时间内
    --     恢复生命值"、蘑菇蛋糕"驱赶睡意"、伏特羊奶"攻击造成电流伤害"…)。
    --     模组料理经 AddCookerRecipe 注册进同一张 cooking.recipes 表
    --     (cooking.lua:9-20)，声明了 oneat_desc 的模组料理免费获得此行。
    --  2) 实况温度字段 edible.temperaturedelta/temperatureduration ——
    --     热食/冷食(热龙馅饼/冰沙/辣椒调味等)。直接读组件而非配方定义，
    --     不在锅谱里的食物(冰、火把喂食等)与模组食物同样覆盖。
    --     措辞对齐 Insight edible_foodeffect.temperature "温度变化"(chinese.lua:574)。
    if c.edible ~= nil and not IsLooseCreature(target, c) then
        local def = FoodRecipeDef(target.prefab)
        if def ~= nil then
            --优先量化：配方声明的 buff 依赖逐个翻成具体数值
            --(舒缓茶→"每2秒+1理智 持续1分0秒(共30理智)"，而不是
            -- 食谱书那句"在一段时间内恢复理智值")。
            --调味自带的 buff 已在上面的调味行量化过，这里跳过防重报。
            local spice_buff = SPICE_BUFF[tostring(c.edible.spice)]
            local parts = {}
            if type(def.prefabs) == "table" then
                for _, bn in ipairs(def.prefabs) do
                    if bn ~= spice_buff then
                        local d = BuffEffectDesc(bn)
                        if d ~= nil then table.insert(parts, d) end
                    end
                end
            end
            if #parts > 0 then
                add(_L"食物效果:", table.concat(parts, " "), "food", "food")
            elseif type(def.oneat_desc) == "string" and def.oneat_desc ~= "" then
                --量化不了的(黑暗料理的属性对调、皮弗娄牛零食、以及只声明了
                --oneat_desc 的模组料理)退回食谱书原句——总好过什么都不显示
                add(_L"食物效果:", def.oneat_desc, "food", "food")
            end
        end
        local td = type(c.edible.temperaturedelta) == "number" and c.edible.temperaturedelta or 0
        local du = type(c.edible.temperatureduration) == "number" and c.edible.temperatureduration or 0
        --【热食会凉】edible.chill 是 0..1 的"已冷却比例"：热食(temperaturedelta>0)每个
        --腐烂 tick 都在积累(perishable.lua:141-147，环境低于 65° 就 +0.25)，吃下去
        --的实际是 temperaturedelta x (1-chill)，凉透(chill>=1)就一点温度都不给
        --(edible.lua:204-207)。照原值报会让一杯早就凉了的舒缓茶一直写着 +40°。
        --冷食与 nochill(辣椒调味)不受影响。
        if td > 0 and type(c.edible.chill) == "number" and c.edible.chill > 0 then
            td = c.edible.chill >= 1 and 0 or td * (1 - c.edible.chill)
        end
        if td ~= 0 and du ~= 0 then
            add(_L"温度变化:", string.format(_L"%+.0f° 持续%s", td, FmtTime(du)),
                td > 0 and "warn" or "defense", "food")
        elseif du ~= 0 and type(c.edible.temperaturedelta) == "number"
            and c.edible.temperaturedelta > 0 then
            add("", _L"已凉透，不再暖身", "neutral", "food")
        end
    end

    --食物标签(入锅配料属性)。数据在 cooking.ingredients[prefab].tags
    --(cooking.lua AddIngredientValues 只写进这张配方表，不会挂到实体上——
    -- 早先版本按实体标签取，除 frozen 等极少数外全都取不到值，已废弃)。
    --名称取自 Insight edible_foodtype(chinese.lua:553-572)。
    --是否登记在 cooking.ingredients 才是权威判据。树枝、骨片、噩梦燃料等
    --合法锅料没有 edible/cookable，拿组件预筛会漏掉它们及同类模组配料。
    local ing = type(target.prefab) == "string" and CookingIngredients()[target.prefab] or nil
    if type(ing) == "table" and type(ing.tags) == "table" then
        local keys = {}
        for k in pairs(ing.tags) do table.insert(keys, tostring(k)) end
        table.sort(keys)   --pairs 顺序不稳，排序保证行内次序固定
        local parts = {}
        for _, k in ipairs(keys) do
            local v = ing.tags[k]
            if type(v) == "number" and v ~= 0 then
                --标签值是可参与配方判断的实际份数；1 也必须明确显示。
                --例如胡萝卜=蔬菜度1、浆果=水果度0.5、蜂王浆=甜味剂3。
                table.insert(parts, CookTagName(k) .. string.format("%g", v))
            end
        end
        if #parts > 0 then
            add(_L"食物标签:", table.concat(parts, " "), "food", "food")
        end
    end

    --火烤产物(cookable.lua:3)
    --世界里的活物不报：鱼还在水里游时说"烤了变成熟鱼"没有意义，得先抓上来。
    --product 允许是函数(cookable.lua:22-26，参数 inst, cooker, chef)：兔子按
    --"谁在烤"决定出熟小肉还是熟怪物肉(rabbit.lua:275-276)，把悬停玩家当 chef 传。
    if c.cookable ~= nil and not IsLooseCreature(target, c) then
        local prod = c.cookable.product
        if type(prod) == "function" then
            local okp, v = GLOBAL.pcall(prod, target, nil, player)
            prod = okp and v or nil
        end
        if type(prod) == "string" and prod ~= "" then
            add(_L"火烤:", PrefabName(prod), "food", "food")
        end
    end

    --晾晒产物(dryable.lua:16/24 product/drytime)：肉/鱼/鳗鱼/叶子挂上晾肉架变成什么、
    --要多久。与火烤行并列，同为"这份食材还能怎么处理"；活物同样不报。
    if c.dryable ~= nil and not IsLooseCreature(target, c)
        and type(c.dryable.product) == "string" then
        local t = c.dryable.drytime
        add(_L"晾晒:", PrefabName(c.dryable.product)
            .. ((type(t) == "number" and t > 0) and (" " .. FmtTime(t)) or ""), "food", "food")
    end

    --工具(tool.lua:14 actions[ACTION]=效率；动作名取官方 STRINGS.ACTIONS)
    if c.tool ~= nil and type(c.tool.actions) == "table" then
        --悬停者的作业效率倍率(workable.lua:126 numworks x GetMultiplier(action)；
        --蜂蜜水晶buff x2、角色特性等都挂在 workmultiplier 上)。
        --实际效率在前，倍率不为1时括号里给推导。
        local wm = player ~= nil and player.components ~= nil
            and player.components.workmultiplier or nil
        local parts = {}
        for act, eff in pairs(c.tool.actions) do
            local n = ActionName(act, TOOL_NAMES)
            if n ~= nil and type(eff) == "number" then
                local m = 1
                if wm ~= nil and wm.GetMultiplier ~= nil then
                    local okw, v = GLOBAL.pcall(wm.GetMultiplier, wm, act)
                    if okw and type(v) == "number" then m = v end
                end
                table.insert(parts, n .. FmtActual(eff * m, eff, m, 0, "%.1f"))
            end
        end
        if #parts > 0 then
            table.sort(parts)   --pairs 顺序不稳，排序保证行内次序固定
            add(_L"工具:", table.concat(parts, " "), "resource", "gear")
        end
    end

    --堆叠(stackable.lua:26-28)
    if c.stackable ~= nil and not IsLooseCreature(target, c)
        and type(c.stackable.stacksize) == "number" then
        local mx = c.stackable.maxsize
        add(_L"堆叠:", string.format("%d/%s", c.stackable.stacksize,
            (type(mx) == "number" and mx ~= math.huge) and string.format("%d", mx) or _L"无上限"), "neutral", "container")
    end

    --距离腐烂：perishremainingtime 是内部剩余量，必须除以当前实际消耗速率。
    --因此同一食物放进冰箱/保鲜背包后会立即显示延长后的现实时间；拿出来、
    --变湿或进入极端温度也会按当前状态重新计算，不改组件本身。
    --【世界里的活物不报】腐烂只在它作为物品被处理时才有意义。地上的食物照常
    --显示(它确实在腐烂)，但空中飘的孢子、水里游的鱼这类活物不报——判据见
    --IsLooseCreature，不能用 inventoryitem，那批活物本来就带它。
    if c.perishable ~= nil and not IsLooseCreature(target, c)
        and type(c.perishable.perishremainingtime) == "number"
        and c.perishable.perishremainingtime > 0 then
        local remaining = c.perishable.perishremainingtime
        --总保质期(perishable.lua:133 perishremainingtime 的上界就是它)：只报
        --"还剩3分钟"看不出这是刚出锅的十天里过了大半，还是它本来就只有两天。
        --分母必须跟分子同口径——分子除过当前腐烂速率，分母也要除。
        local full = c.perishable.perishtime
        local function WithTotal(txt, rate)
            if type(full) ~= "number" or full <= 0 or full < remaining then return txt end
            local denom = (type(rate) == "number" and rate > 0) and (full / rate) or full
            return txt .. _L"/共" .. FmtTime(denom)
        end
        local text
        if c.perishable.updatetask == nil then
            text = WithTotal(FmtTime(remaining), nil) .. _L"（已暂停）"
        else
            local rate = CurrentPerishRate(target)
            if type(rate) ~= "number" or rate <= 0 then
                text = _L"当前环境下不会腐烂"
            else
                text = WithTotal(FmtTime(remaining / rate), rate)
            end
        end
        --新鲜度状态词(perishable.lua:156-166 按 fresh/stale/spoiled 标签)：不新鲜/变质
        --会按 edible.lua:79-132 的 stale_/spoiled_ 倍率削三维，只报倒计时看不出
        --这块肉已经开始打折。新鲜是默认态，不写。
        --【用官方的词】玩家在物品名前看到的就是这两个前缀：chinese_s.po 里
        --STRINGS.UI.HUD.STALE = "不新鲜的"、SPOILED = "变质的"。原先写的"已陈腐"
        --游戏里没有这个说法。
        if target:HasTag("spoiled") then
            text = text .. _L" 变质的"
        elseif target:HasTag("stale") then
            text = text .. _L" 不新鲜的"
        end
        add(_L"距离腐烂:", text, "food", "food")
    end

    --原版避雷针只有一份可用电量，chargeleft 的整数部分是还能维持多少次日结，
    --不是“三格电”。官方 CalcActualCharge 只取其中的小数电量部分；设备消耗
    --部分电量后也由同一字段表示。照该公式显示百分比，未充电时明确显示0%。
    if c.battery ~= nil and target.HasTag ~= nil and target:HasTag("lightningrod")
        and (target.prefab == "lightning_rod" or target.charged ~= nil
            or target.chargeleft ~= nil) then
        local charge = 0
        if target.charged == true and type(target.chargeleft) == "number"
            and target.chargeleft > 0 then
            charge = target.chargeleft - (math.ceil(target.chargeleft) - 1)
            charge = math.max(0, math.min(1, charge))
        end
        add(_L"电量:", string.format("%.0f%%", charge * 100),
            charge > 0 and "resource" or "neutral", "produce")
    end

    --包裹内容(unwrappable.lua:11 itemdata；每项 data 取自各组件的 OnSave)
    if c.unwrappable ~= nil and type(c.unwrappable.itemdata) == "table" then
        local parts = {}
        for _, v in ipairs(c.unwrappable.itemdata) do
            if type(v) == "table" and v.prefab ~= nil then
                local s = PrefabName(v.prefab)
                local d = type(v.data) == "table" and v.data or nil
                local n = d ~= nil and type(d.stackable) == "table" and d.stackable.stack or nil
                if type(n) == "number" and n > 1 then
                    s = s .. "x" .. string.format("%d", n)
                end
                table.insert(parts, s)
            end
        end
        if #parts > 0 then
            add(_L"包裹:", table.concat(parts, " "), "neutral", "trade")
        end
    end

    --保暖/隔热(insulator.lua:3-4；type 区分冬夏，标签名沿用附魔)
    if c.insulator ~= nil and type(c.insulator.insulation) == "number"
        and c.insulator.insulation ~= 0 then
        local summer = c.insulator.type == (GLOBAL.SEASONS ~= nil and GLOBAL.SEASONS.SUMMER)
        add(summer and _L"隔热:" or _L"保暖:",
            string.format("%.0f", c.insulator.insulation), "resource", "gear")
    end

    --治疗(healer.lua:3)。实际治疗量乘悬停者的 efficientuser HEAL 倍率(healer.lua:36，
    --沃尔特的急救技能 x1.5)，与食物/武器行"按这名玩家算实际收益"同一规矩。
    if c.healer ~= nil and type(c.healer.health) == "number" and c.healer.health > 0 then
        local m = 1
        local eu = player ~= nil and player.components ~= nil and player.components.efficientuser or nil
        if eu ~= nil and eu.GetMultiplier ~= nil and GLOBAL.ACTIONS ~= nil then
            local okm, v = GLOBAL.pcall(eu.GetMultiplier, eu, GLOBAL.ACTIONS.HEAL)
            if okm and type(v) == "number" and v > 0 then m = v end
        end
        add(_L"治疗:", "+" .. FmtActual(c.healer.health * m, c.healer.health, m, 0, "%.0f"), "life", "gear")
    end

    --价值(tradable：金块/岩石贡品)
    --世界里的活物不报：猪王给多少金子、进贡值多少，都得先把它当物品交出去。
    if c.tradable ~= nil and not IsLooseCreature(target, c) then
        local g = type(c.tradable.goldvalue) == "number" and c.tradable.goldvalue or 0
        local r = type(c.tradable.rocktribute) == "number" and c.tradable.rocktribute or 0
        if g > 0 or r > 0 then
            add(_L"价值:", string.format(_L"金%d 岩%d", g, r), "resource", "trade")
        end
    end

    --淘气值(坎普斯)。数据在世界组件 kramped 里，但 _activeplayers 是它的
    --私有 upvalue，官方只留了 GetDebugString 这个出口(kramped.lua:211-219)，
    --没有公开取数接口——从 GetDebugString 这个闭包上把 _activeplayers 提出来，
    --与本文件取土壤水分格点用的是同一套写法。全程 pcall，提不到就不显示。
    --注意区分：世界面板里那条"兔王 淘气x/y"是兔王自己的 naughtiness
    --(rabbitkingmanager)，与坎普斯无关，两者不是一回事。
    if target.HasTag ~= nil and target:HasTag("player")
        and GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.components ~= nil then
        local kr = GLOBAL.TheWorld.components.kramped
        if kr ~= nil and kr.GetDebugString ~= nil then
            --upvalue 是稳定表引用，提取一次缓存；键控在 GetDebugString 函数
            --本身上——组件实例没换缓存就有效，换了(理论上不会，但测试桩会)
            --自动重提。false = 对该函数提过且失败，不再重试。
            if kramped_players == nil or kramped_src ~= kr.GetDebugString then
                kramped_src = kr.GetDebugString
                local okk, players = GLOBAL.pcall(function()
                    local i = 1
                    while true do
                        local n, v = GLOBAL.debug.getupvalue(kr.GetDebugString, i)
                        if n == nil then return nil end
                        if n == "_activeplayers" then return v end
                        i = i + 1
                    end
                end)
                kramped_players = (okk and type(players) == "table") and players or false
            end
            local players = kramped_players
            if type(players) == "table" then
                local pd = players[target]
                if type(pd) == "table" and type(pd.actions) == "number" then
                    --【v1.5.0 修正】threshold 为 nil 不代表世界关了坎普斯——
                    --玩家加入时它就是 nil(kramped.lua:124)，第一次做坏事才掷骰
                    --赋值(:59-60)。世界开没开要看 TUNING.KRAMPUS_THRESHOLD == -1
                    --(:145 官方正是这么判的)。此前把"从没做过坏事"误报成
                    --"本世界不刷坎普斯"。
                    if type(pd.threshold) == "number" and pd.threshold > 0 then
                        add(_L"淘气值:", string.format("%d/%d", pd.actions, pd.threshold),
                            pd.actions * 2 >= pd.threshold and "warn" or "life", "life", ORD.RARE)
                    elseif GLOBAL.TUNING.KRAMPUS_THRESHOLD == -1 then
                        add(_L"淘气值:", string.format(_L"%d (本世界不刷坎普斯)", pd.actions),
                            "life", "life", ORD.RARE)
                    else
                        --阈值未掷骰(还没做过坏事)。官方是第一次做坏事时才
                        --threshold = KRAMPUS_THRESHOLD + random(VARIANCE)(kramped.lua:58-61)，
                        --也就是必定落在 [基准+1, 基准+方差] 这个区间里。
                        --与其摆个"?"让人以为读数坏了，不如把区间报出来。
                        local kt = GLOBAL.TUNING.KRAMPUS_THRESHOLD
                        local kv = GLOBAL.TUNING.KRAMPUS_THRESHOLD_VARIANCE
                        if type(kt) == "number" and type(kv) == "number" and kv > 0 then
                            add(_L"淘气值:", string.format("%d/%d~%d", pd.actions, kt + 1, kt + kv),
                                "life", "life", ORD.RARE)
                        else
                            add(_L"淘气值:", string.format("%d", pd.actions), "life", "life", ORD.RARE)
                        end
                    end
                end
            end
        end
    end

    --击杀这只生物给多少淘气值(constants.lua:2267 NAUGHTY_VALUE，kramped.lua:87-101
    --OnKilledOther 消费)。悬停的是生物本身而不是玩家。免计的两种情况照官方判：
    --变身态猪人、被暗影寄生过的(shadowthrall_parasite_hosted / was_shadowthrall_parasited)。
    --值允许是函数(FunctionOrValue(naughtiness, player, data))——模组可能这么写，
    --函数型只报"计入淘气"不报数。兔类另走 rabbitkingmanager.lua:447 的兔王激怒
    --(默认 1)，坎普斯关掉(KRAMPUS_THRESHOLD == -1，kramped.lua:127 不监听)时只剩
    --兔王这一份。
    if target ~= player and type(target.prefab) == "string" and c.health ~= nil then
        local NV = GLOBAL.NAUGHTY_VALUE
        local nv = type(NV) == "table" and NV[target.prefab] or nil
        local israbbit = target:HasTag("rabbit") or target:HasTag("manrabbit")
        if nv ~= nil or israbbit then
            local parasited = target:HasTag("shadowthrall_parasite_hosted")
                or target.was_shadowthrall_parasited == true
            local werepig = target.prefab == "pigman" and c.werebeast ~= nil
                and c.werebeast.IsInWereState ~= nil and c.werebeast:IsInWereState()
            local krampus_on = GLOBAL.TUNING.KRAMPUS_THRESHOLD ~= -1
            local s
            if parasited or werepig then
                --坎普斯关掉的世界里普通猪人本就不出行，被寄生/变身的那只也不该冒出
                --一条"击杀不计"。兔类另有兔王那一份，与坎普斯开关无关。
                s = (krampus_on or israbbit) and _L"击杀不计" or ""
            else
                local parts = {}
                if krampus_on and nv ~= nil then
                    table.insert(parts, type(nv) == "number" and string.format(_L"击杀+%d", nv) or _L"击杀计入")
                end
                if israbbit then
                    local rv = nv == nil and 1 or nv
                    table.insert(parts, type(rv) == "number"
                        and string.format(_L"兔王激怒+%d", rv) or _L"兔王激怒计入")
                end
                s = table.concat(parts, " ")
            end
            if s ~= "" then
                add(_L"淘气值:", s, "life", "life", ORD.RARE)
            end
        end
    end

    --生物食性(eater.lua:22-24 caneat/preferseating；prefab 里 SetDiet 设置：牛
    --VEGGIE+ROUGHAGE、鸟 SEEDS、蝙蝠 MEAT…)。条目可以是 FOODTYPE 字符串，也可以
    --是 FOODGROUP 表 {name, types}，展开方式同 eater.lua:208-227 GetEdibleTags。
    --OMNI 组整个就叫杂食，不逐项列。玩家自己不报(全是 OMNI，没信息)；
    --preferseating 与 caneat 不同时把偏好另说(少见，官方几乎都传同一份)。
    --strongstomach(eater.lua:131)：吃怪物肉不掉血理智，喂猪人/牛时要紧。
    if c.eater ~= nil and target ~= player and not target:HasTag("player") then
        local function DietNames(list)
            if type(list) ~= "table" then return nil end
            local names, seen = {}, {}
            for _, v in ipairs(list) do
                if type(v) == "table" then
                    if v.name == "OMNI" then
                        return _L"杂食"
                    end
                    for _, t in ipairs(v.types or {}) do
                        local n = FoodTypeName(t)
                        if not seen[n] then seen[n] = true; table.insert(names, n) end
                    end
                elseif v ~= nil then
                    local n = FoodTypeName(v)
                    if not seen[n] then seen[n] = true; table.insert(names, n) end
                end
            end
            return #names > 0 and table.concat(names, " ") or nil
        end
        local can = DietNames(c.eater.caneat)
        if can ~= nil then
            local pref = DietNames(c.eater.preferseating)
            local s = can
            if pref ~= nil and pref ~= can then s = s .. _L" (偏好" .. pref .. ")" end
            if c.eater.strongstomach == true then s = s .. _L" 怪物肉无害" end
            add(_L"食性:", s, "food", "life", ORD.NOTE)
        end
    end

    --烹饪锅(stewer.lua:102/110/114/118 —— 官方已有 IsDone/IsCooking/
    --GetTimeToCook/GetTimeToSpoil 四个公开方法，三态一次写全：
    --烹饪中(倒计时) / 已完成 / 已完成且开始变质(倒计时)。
    --措辞参考 Insight stewer.cooktime_remaining(chinese.lua:1352-1356))
    --【v2.1.2 通用化】原先只认原版 stewer 组件。现在按"像 stewer"来认：任何
    --组件只要有 product 字段 + IsCooking/GetTimeToCook 两个方法，就当锅处理——
    --原版锅、便携锅、以及其他内容模组自定义的同 API 锅都一网打尽。dryer、
    --madsciencelab 等也有 product，但没有这两个烹饪方法，不会误命中。
    --登仙丹炉(xd_stewer_fur)虽同 API，但它有自己的"炼制"措辞与产物命名，交给
    --登仙适配层单独出行，这里跳过 xd_ 前缀，避免同一口炉出两行。
    for cname, sc in pairs(c) do
        --【判据顺序】最能筛掉的放最前：绝大多数组件没有 product 字段，
        --一次哈希查就出局。string.sub 会切一个新字符串并做一次 intern，
        --放在最前等于对每个组件都白切一次(实测玩家 4.08µs → 2.22µs)。
        --条件之间纯谓词无副作用，换序后结果逐字节相同。
        if type(sc) == "table" and type(sc.product) == "string"
            and type(sc.IsCooking) == "function"
            and type(sc.GetTimeToCook) == "function"
            and type(cname) == "string" and string.sub(cname, 1, 3) ~= "xd_" then
            local function SW(fn)
                if type(sc[fn]) ~= "function" then return nil end
                local ok, v = GLOBAL.pcall(sc[fn], sc)
                return ok and v or nil
            end
            local pname = PrefabName(sc.product)
            if SW("IsCooking") then
                local t = SW("GetTimeToCook")
                add(_L"烹饪:", pname .. (type(t) == "number" and t > 0
                    and (" " .. FmtTime(t) .. _L"后完成") or _L" 即将完成"), "farm", "produce")
            elseif SW("IsDone") then
                local t = SW("IsSpoiling") and SW("GetTimeToSpoil") or nil
                add(_L"烹饪:", _L"已完成 " .. pname .. (type(t) == "number" and t > 0
                    and (" (" .. FmtTime(t) .. _L"后变质)") or ""), "farm", "produce")
            end
        end
    end

    --池塘鱼群
    if c.fishable ~= nil then
        local f = c.fishable
        if type(f.fishleft) == "number" and type(f.maxfish) == "number" and f.maxfish > 0 then
            local s = string.format("%d/%d", f.fishleft, f.maxfish)
            if f.fishleft < f.maxfish then
                local left = TaskRemaining(f.respawntask)
                if left ~= nil then
                    s = s .. string.format(_L" (%s后+1)", FmtTime(left))
                end
            end
            add(_L"鱼群:", s, "farm", "produce")
        end
        --多久咬钩(文件级 FishingBiteText 的说明)
        local okf, bite = GLOBAL.pcall(FishingBiteText, target, player)
        if okf and bite ~= nil then add(_L"钓鱼:", bite, "farm", "produce") end
        --饵力(《能力勋章》给 fishable 加的字段：往水里丢藤壶那类饵之后，
        --每钓上一条鱼会回补一条，饵力耗尽即失效，见其 medal_hook.lua:3834-3846)。
        --原版没有这个字段，读不到就整条跳过，不影响没装那个模组的人。
        if type(f.bait_force) == "number" and f.bait_force > 0 then
            add(_L"饵力:", string.format("%.0f", f.bait_force), "farm", "produce")   --第三方字段，不保证整数，用 %.0f 不依赖 %d 的截断行为
        end
    end

    --可收获建筑(蜂箱/咖啡灌木等)
    if c.harvestable ~= nil then
        local h = c.harvestable
        if type(h.produce) == "number" and type(h.maxproduce) == "number" and h.maxproduce > 0 then
            --产物名(harvestable.lua:21/69 product)：蘑菇农场按种下的蘑菇设
            --(mushroom_farm.lua:70)，蜂箱是蜂蜜、海芽是藤壶——不写名字的话
            --蘑菇农场看不出这次长的是哪种蘑菇。
            local s = string.format("%d/%d", h.produce, h.maxproduce)
            if type(h.product) == "string" and h.product ~= "" then
                s = PrefabName(h.product) .. " " .. s
            end
            if h.produce < h.maxproduce then
                local left = TaskRemaining(h.task)
                if left ~= nil then
                    s = s .. string.format(_L" (%s后+1)", FmtTime(left))
                end
            end
            --【v2.1.3】enabled 是官方的收获开关：CanBeHarvested() = enabled and
            --produce > 0(harvestable.lua:79-81)。海带植株被点燃或冰冻时会
            --Disable()、解冻才 Enable()(waterplant.lua)，蘑菇农场魔法催熟时也会
            --短暂禁用。只报数量不报这个位，等于告诉玩家"能收"，其实收不了。
            --存量本身仍是真的，所以保留数字、只加注当前状态。
            if h.enabled == false then s = s .. _L"（当前不可收获）" end
            add(_L"收获:", s, "farm", "produce")
        end
    end

end

--通用高频（上）：燃料/防水/绝缘/治疗/价值/淘气值/食性/烹饪/鱼群/收获
local function Sec_Common1(target, player, c, add, rows, visible)
    ----------------------------------------------------------------
    -- 批次1：通用高频信息(字段均已在DST源码核实)
    ----------------------------------------------------------------

    --【燃料相关统一说明】DST 里 fuel 与 fueled 的数值单位都是"秒"：
    --  · fuel.fuelvalue —— 本物品被当作燃料投喂时能补多少(tuning.lua:1669 起
    --    TINY/SMALL/MED/LARGE_FUEL 全部 = seg_time 的倍数，seg_time 是秒)。
    --  · fueled.currentfuel/maxfuel —— 该物品自身还剩多少(同为秒；
    --    fueled.lua:OnDoUpdate 按 rate 每秒扣减)。
    --  附魔的 hh_08_fueled 直接打印这两个裸数字("480/720")看不出单位，
    --  本模组统一改成时间+百分比，并按类型给出正确名称(下方 FUELTYPE_NAMES)。

    --燃料值(物品可作燃料: 草/木头/荧光果等; fuel.lua:12-13)
    --同腐烂：世界里活着的生物不报——果蝇在飞的时候报"燃料值"没有意义，
    --它得先被网住变成手里那件东西才谈得上烧。
    if c.fuel ~= nil and not IsLooseCreature(target, c)
        and type(c.fuel.fuelvalue) == "number" and c.fuel.fuelvalue > 0 then
        local ft = FUELTYPE_NAMES[tostring(c.fuel.fueltype)] or _L"燃料"
        --对齐 Insight fuel_verbose "<值> 秒的<类型>"(chinese.lua:709)，
        --只把裸秒数换成本模组统一的天/分/秒写法
        add(_L"燃料值:", FmtTime(c.fuel.fuelvalue) .. "(" .. ft .. ")", "resource", "gear")
    end

    --自身剩余燃料/耐久(fueled.lua)——接管附魔 hh_08_fueled 的显示
    if c.fueled ~= nil and type(c.fueled.maxfuel) == "number" and c.fueled.maxfuel > 0 then
        local tname = FUELTYPE_NAMES[tostring(c.fueled.fueltype)] or _L"燃料"
        local cur = type(c.fueled.currentfuel) == "number" and c.fueled.currentfuel or 0
        if cur < 0 then cur = 0 end
        local mx = c.fueled.maxfuel
        local pct = math.floor(cur / mx * 100 + 0.5)
        --rate 为每秒消耗速度，可被 rate_modifiers 缩放(fueled.lua:92)
        local rate = type(c.fueled.rate) == "number" and c.fueled.rate or 0
        if c.fueled.rate_modifiers ~= nil and c.fueled.rate_modifiers.Get ~= nil then
            local okr, rm = GLOBAL.pcall(c.fueled.rate_modifiers.Get, c.fueled.rate_modifiers)
            if okr and type(rm) == "number" then rate = rate * rm end
        end
        --版式对齐附魔的护甲行(hh_rpc.lua:262-271 → "80% 420.0/525.0")：
        --百分比在前、现值/上限在后，末尾再补本模组独有的剩余时间。
        local base = string.format("%d%% %.0f/%.0f", pct, cur, mx)
        --【v1.5.0 修正】rate 只是速率设定，真正扣燃料要 consuming 为真
        --(fueled.lua:326)。此前熄灭的提灯/放在箱子里的矿工帽也显示
        --"燃烧倒计时"，误导读者它正在消耗。
        if rate > 0 and c.fueled.consuming then
            --与 Insight fueled.time "…持续时间 (N%): 时间" 同源，压缩成单行
            add(tname .. ":", base .. " (" .. FmtTime(cur / rate) .. ")", "resource", "gear")
        elseif rate < 0 and cur < mx and c.fueled.consuming then
            --负速率=正在回充(如虚空伞)；措辞取自 Insight rechargeable.charged_in(chinese.lua:1153)
            add(tname .. ":", base .. " (" .. FmtTime((mx - cur) / -rate) .. _L"后充能)", "resource", "gear")
        elseif rate > 0 and cur > 0 then
            --熄灭的提灯/放在背包里的矿工帽：不在消耗，但"点亮后能用多久"仍是
            --读者想知道的，用"可用"区别于上面"正在烧"的倒计时。
            add(tname .. ":", base .. _L" (可用" .. FmtTime(cur / rate) .. ")", "resource", "gear")
        else
            add(tname .. ":", base, "resource", "gear")
        end
    end

    --防水率(waterproofer.lua:4)
    if c.waterproofer ~= nil and type(c.waterproofer.effectiveness) == "number"
        and c.waterproofer.effectiveness > 0 then
        add(_L"防水:", string.format("%.0f%%", c.waterproofer.effectiveness * 100), "resource", "gear")
    end

    --战歌效果(薇格弗德)。songdata 就是 battlesongdefs.song_defs 里那张表，
    --ITEM_NAME 是它的键(battlesongdefs.lua:299)；直接读键名比按表身份比对稳，
    --模组新加的歌也不会误判。文案与数值见文件级的 BattleSongDesc。
    if target.songdata ~= nil and type(target.songdata.ITEM_NAME) == "string" then
        local s = BattleSongDesc(target.songdata.ITEM_NAME)
        --【v1.8.1 修】这三行原来把语义写成 "combat"，那是分组名不是语义键，
        --IPDST.Sem 查不到会静默退回中性灰——面板上薇格弗德的战歌一直是灰的，
        --不报错也不崩。语义按调色板自己的分桶定义走：战歌属伤害、
        --灵感与冷却属"耐久/充能/冷却"那一桶。
        if s ~= nil then add(_L"战歌:", s, "attack", "char") end
        --瞬发战歌才有灵感消耗与冷却(battlesongdefs.lua:234-235)
        if type(target.songdata.DELTA) == "number" and target.songdata.DELTA > 0 then
            add(_L"灵感消耗:", string.format("%.0f", target.songdata.DELTA), "resource", "char")
        end
        if type(target.songdata.COOLDOWN) == "number" and target.songdata.COOLDOWN > 0 then
            add(_L"吟唱冷却:", FmtTime(target.songdata.COOLDOWN), "resource", "char")
        end
    end

    --灵魂(沃拓克斯)。"治疗"用官方中文；写法是本模组自己的两行短行，
    --不跟 Insight 那句"治疗 %s 个格子内的玩家"。
    --治疗量下限 WORTOX_SOULHEAL_MINIMUM_HEAL、上限 HEALING_MED(实际按同时被治疗的
    --人数递减，见 wortox.lua)；范围会被灵魂守护技能加长，所以按悬停者的技能树现算。
    if c.soul ~= nil and target.prefab == "wortox_soul" then
        local T = GLOBAL.TUNING
        add(_L"治疗:", string.format("%.0f - %.0f",
            T.WORTOX_SOULHEAL_MINIMUM_HEAL or 5, T.HEALING_MED or 20), "life", "char")
        --【范围加成在灵魂自己身上，不在悬停者身上】拾取时 ModifyStats 会按
        --持有者的技能树把 soul_heal_range_modifier 写到灵魂实体上
        --(wortox_soul.lua:242-256)，之后判定就只读它(:197 与
        --wortox_soul_common.lua:9)。读悬停者的技能树会两头错：威尔逊悬停一颗
        --带加成的灵魂会少报，点了技能的沃拓克斯悬停一颗还没人捡过的灵魂会多报。
        local rng = T.WORTOX_SOULHEAL_RANGE or 8
        if type(target.soul_heal_range_modifier) == "number" then
            rng = rng + target.soul_heal_range_modifier
        end
        add(_L"治疗范围:", FmtTiles(rng), "life", "char")
    end

    --健身房重量(沃尔夫冈)。措辞取自 Insight mightygym.weight(chinese.lua:959)"健身房重量: %s"。
    if c.mightygym ~= nil and type(c.mightygym.weight) == "number" and c.mightygym.weight > 0 then
        add(_L"健身房重量:", string.format("%d", c.mightygym.weight), "attack", "char")
    end

    --哑铃举铁效率(沃尔夫冈)。
    --
    --【v1.9.8 重写】原来只写一句"每次举起: 1.5/3.0/5.0"，三个数既没有单位、
    --也没说哪个数什么时候生效——恰好是最容易被误读的那种写法：常见的猜法是
    --"弱小时1.5、强壮时5.0"，而官方的实际排布正相反(石哑铃是 3.0/3.0/1.5，
    --越强壮效率越低)。现在直接把当前生效的那一档算出来放最前面。
    --
    --【官方结算链，逐条核实】
    --  · 一次举起 = 播完一遍 use_dumbbell_loop 动画(SGwilson.lua 的
    --    "use_dumbbell_loop"，animover 里调 dumbbelllifter:Lift())
    --  · Lift() → mightydumbbell:DoWorkout(doer)(dumbbelllifter.lua:31-40)
    --  · DoWorkout 里 mightiness:DoDelta(efficiency)，同时
    --    finiteuses:Use(self.consumption)(mightydumbbell.lua:88-101)
    --  · efficiency 由**举铁者当前的力量值**选档(mightydumbbell.lua:27-42)：
    --      current < TUNING.WIMPY_THRESHOLD (25)  → efficiency_wimpy
    --      current < TUNING.MIGHTY_THRESHOLD (75) → efficiency_normal
    --      否则                                    → efficiency_mighty
    --    注意选档看的是**力量值当前所处的区间**，不是别的；三个字段的赋值
    --    顺序是 SetEfficiency(wimpy, normal, mighty)(dumbbells.lua:617)。
    --
    --【为什么不写"/秒"】一次举起的时长等于那段循环动画的长度，而动画长度在
    --Lua 侧读不到(AnimState 没有"查某个动画多长"的接口，只能问正在播的实体)。
    --硬编一个秒数就是编数据，所以单位落在"每次"上——这是能核实的最小单位。
    if c.mightydumbbell ~= nil and type(c.mightydumbbell.efficiency_normal) == "number" then
        local T = GLOBAL.TUNING
        local n = c.mightydumbbell.efficiency_normal
        --另两档可能被模组改成非数字：逐个校验，别把 nil 喂给 string.format
        local w = c.mightydumbbell.efficiency_wimpy
        local m = c.mightydumbbell.efficiency_mighty
        if type(w) ~= "number" then w = n end
        if type(m) ~= "number" then m = n end

        --悬停者此刻会拿到哪一档。非沃尔夫冈(没有 mightiness 组件)时留空，
        --只列三档——不假设读者是谁。
        local cur, curname = nil, nil
        local mt = player ~= nil and player.components ~= nil
            and player.components.mightiness or nil
        if mt ~= nil and type(mt.current) == "number" then
            local wimpy_th = type(T.WIMPY_THRESHOLD) == "number" and T.WIMPY_THRESHOLD or 25
            local mighty_th = type(T.MIGHTY_THRESHOLD) == "number" and T.MIGHTY_THRESHOLD or 75
            if mt.current < wimpy_th then
                cur, curname = w, _L"弱小"
            elseif mt.current < mighty_th then
                cur, curname = n, _L"普通"
            else
                cur, curname = m, _L"强壮"
            end
        end

        --只报实际生效的那一档。取不到举铁者状态(悬停者不是沃尔夫冈)时
        --才退回列三档——那种情况下压根不存在"实际生效"这回事。
        local s
        if cur ~= nil then
            s = string.format(_L"+%.1f健身值/次 (%s状态)", cur, curname)
        elseif w == n and n == m then
            s = string.format(_L"+%.1f健身值/次", n)
        else
            s = string.format(_L"弱小+%.1f 普通+%.1f 强壮+%.1f 健身值/次", w, n, m)
        end
        --每次举起的耐久消耗(mightydumbbell.lua:79-81 SetConsumption；
        --DoWorkout 每次调 finiteuses:Use(consumption))。耐久总量在上面的
        --"耐久:"行里，两个数放一起才能算出"这根哑铃还能举几次"。
        if type(c.mightydumbbell.consumption) == "number" and c.mightydumbbell.consumption > 0 then
            s = s .. string.format(_L" 消耗%.1f耐久/次", c.mightydumbbell.consumption)
        end
        add(_L"举铁:", s, "attack", "char")
    end

    --装备的理智增减("帅气值")。官方结算 sanity.lua:510-523：
    --  逐件 GetDapperness(玩家, no_moisture_penalty) → x dapperness_mult
    --  → x TUNING.SANITY_DAPPERNESS → 整条速率最后再 x rate_modifier(:592)
    --GetDapperness 内部已处理鱼人反转 flipdapperonmerms、dapperfn 与潮湿惩罚
    --(equippable.lua:196-212)，所以不能直接读 .dapperness 字段。
    --措辞取自 Insight dapperness(chinese.lua:413)"理智: %s/分"。
    if c.equippable ~= nil and c.equippable.GetDapperness ~= nil and player ~= nil then
        local ps = player.components ~= nil and player.components.sanity or nil
        local d = nil
        if ps ~= nil and ps.get_equippable_dappernessfn ~= nil then
            local okf, v = GLOBAL.pcall(ps.get_equippable_dappernessfn, player, c.equippable)
            if okf and type(v) == "number" then d = v end
        end
        if d == nil then
            local okd, v = GLOBAL.pcall(c.equippable.GetDapperness, c.equippable, player,
                (ps ~= nil and ps.no_moisture_penalty) and true or false)
            if okd and type(v) == "number" then d = v end
        end
        if type(d) == "number" and d == d then
            local mult = (ps ~= nil and type(ps.dapperness_mult) == "number") and ps.dapperness_mult or 1
            local rate = (ps ~= nil and type(ps.rate_modifier) == "number") and ps.rate_modifier or 1
            local sd = GLOBAL.TUNING.SANITY_DAPPERNESS or 1
            local v = d * mult * sd * rate * 60
            if math.abs(v) >= 0.05 then
                --叫「理智速率」而不是「理智」：面板里「理智:」已经是理智池
                --(150/200)，同一个前缀不能一会儿是池一会儿是速率
                add(_L"理智速率:", string.format(_L"%+.1f/分", v), v < 0 and "warn" or "life", "gear")
            end
        end
    end

    --燃烧/阴燃倒计时。措辞取自 Insight burnable(chinese.lua:286-287)
    --"即将燃起: %s" / "剩余燃烧时间: %s"。
    --阴燃剩余时间是组件自己维护的秒数(burnable.lua:41/238)，
    --燃烧剩余要从 DoTaskInTime 的任务上取(burnable.lua:403)。
    if c.burnable ~= nil then
        local oks, smoldering = GLOBAL.pcall(c.burnable.IsSmoldering, c.burnable)
        local okb, burning = GLOBAL.pcall(c.burnable.IsBurning, c.burnable)
        if oks and smoldering and type(c.burnable.smoldertimeremaining) == "number" then
            add(_L"即将燃起:", FmtTime(c.burnable.smoldertimeremaining), "warn", "life", ORD.MOVE)
        elseif okb and burning and c.burnable.task ~= nil then
            local okt, left = GLOBAL.pcall(GLOBAL.GetTaskRemaining, c.burnable.task)
            if okt and type(left) == "number" and left > 0 then
                add(_L"剩余燃烧时间:", FmtTime(left), "warn", "life", ORD.MOVE)
            end
        end
        --火势蔓延(propagator.lua:14/29)：只在正在往外传热(spreading)时报，附带传播
        --半径。挂着 propagator 的东西太多(树/草/建筑几乎都有)，静态地报"可蔓延"
        --没有信息量；正在烧的篝火、着火的树才是要躲的。
        local pg = c.propagator
        if pg ~= nil and pg.spreading == true then
            --半径按本文件的规矩换算成格(官方是墙体单位，除以 TILE_SCALE)。
            --春季蔓延范围乘 SPRING_FIRE_RANGE_MOD(propagator.lua:51)，报的是实际值。
            local r = type(pg.propagaterange) == "number" and pg.propagaterange or nil
            if r ~= nil and GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.state ~= nil
                and GLOBAL.TheWorld.state.isspring
                and type(GLOBAL.TUNING.SPRING_FIRE_RANGE_MOD) == "number" then
                r = r * GLOBAL.TUNING.SPRING_FIRE_RANGE_MOD
            end
            local tile = GLOBAL.TILE_SCALE or 4
            add("", r ~= nil and string.format(_L"火势正在蔓延（半径%.1f格）", r / tile) or _L"火势正在蔓延",
                "warn", "life", ORD.MOVE)
        end
    end

    --重量(鱼/巨型作物的称重奖杯)。措辞取自 Insight weighable(chinese.lua:1489)"重量: %s (%s%%)"。
    --weight_percent 只有设过 min/max 的种类才有(weighable.lua:11)。
    --世界里的活物不报：鱼的重量是抓上来才定下/才称得出的，游着时报精确重量
    --既超前也不合理。
    if c.weighable ~= nil and not IsLooseCreature(target, c)
        and type(c.weighable.weight) == "number" then
        local p = c.weighable.weight_percent
        add(_L"重量:", string.format("%.2f", c.weighable.weight)
            .. ((type(p) == "number" and c.weighable.min_weight ~= nil and c.weighable.max_weight ~= nil)
                and string.format(" (%.0f%%)", p * 100) or ""),
            "resource", "trade")
    end

    --爆炸伤害/范围。措辞取自 Insight explosive(chinese.lua:592-593)。
    --默认值见 explosive.lua:5-6，范围单位是格。
    if c.explosive ~= nil then
        if type(c.explosive.explosivedamage) == "number" and c.explosive.explosivedamage > 0 then
            --整叠一起炸：totaldamage = explosivedamage x 堆叠数(explosive.lua:44-45/94)，
            --一叠 5 个火药是 1000 不是 200。报整叠总量，多于 1 个时注明单个。
            local n = (c.stackable ~= nil and type(c.stackable.stacksize) == "number") and c.stackable.stacksize or 1
            local total = c.explosive.explosivedamage * n
            add(_L"爆炸伤害:", string.format("%.0f", total)
                .. (n > 1 and string.format(_L"(%d个，每个%.0f)", n, c.explosive.explosivedamage) or ""),
                "attack", "combat")
        end
        --对建筑/可作业物的作业伤害(explosive.lua:7 buildingdamage 默认 10，:66 也乘堆叠)：
        --火药炸墙、炸石头走的是这个数，不是上面的爆炸伤害。
        if type(c.explosive.buildingdamage) == "number" and c.explosive.buildingdamage > 0 then
            local n = (c.stackable ~= nil and type(c.stackable.stacksize) == "number") and c.stackable.stacksize or 1
            add(_L"爆炸作业:", string.format(_L"%.0f次", c.explosive.buildingdamage * n)
                .. (n > 1 and string.format(_L"(每个%.0f)", c.explosive.buildingdamage) or ""),
                "attack", "combat")
        end
        if type(c.explosive.explosiverange) == "number" and c.explosive.explosiverange > 0 then
            --explosiverange 是直接喂给 FindEntities 的半径(explosive.lua:29)，
            --单位是墙体单位，必须除以 TILE_SCALE 才是格——直接标"格"会虚报四倍。
            --(Insight 是原样输出不带单位，我们换算后写明单位。)
            add(_L"爆炸范围:", FmtTiles(c.explosive.explosiverange), "attack", "combat")
        end
    end

    --WX-78 电路模块(悬停芯片本身)。槽位与电路类型直接读组件字段，任何模块
    --——包括别的模组新加的——都能显示；效果那行走 WXModuleDesc，认不出就只是
    --少一行，不影响前两行。
    --模块身份用官方的 netid 反查(wx78_moduledefs.GetModuleDefinitionFromNetID)，
    --不靠 prefab 名字做字符串匹配：netid 是官方给客户端用的稳定标识
    --(wx78_modules.lua:57 inst._netid)。
    if c.upgrademodule ~= nil then
        if type(c.upgrademodule.slots) == "number" and c.upgrademodule.slots > 0 then
            add(_L"槽位:", string.format("%d", c.upgrademodule.slots), "resource", "char")
        end
        --α/β/γ 是官方三条电路条的编号，游戏里就是这三个希腊字母，不必翻译
        local bars = GLOBAL.CIRCUIT_BARS_LOOKUP
        if type(bars) == "table" and c.upgrademodule.type ~= nil then
            local n = bars[c.upgrademodule.type]
            local GREEK = { ALPHA = "α", BETA = "β", GAMMA = "γ" }
            if n ~= nil then
                add(_L"电路类型:", GREEK[n] or tostring(n), "magic", "char")
            end
        end
        local okm, defs = GLOBAL.pcall(GLOBAL.require, "wx78_moduledefs")
        if okm and type(defs) == "table" and defs.GetModuleDefinitionFromNetID ~= nil then
            local okd, def = GLOBAL.pcall(defs.GetModuleDefinitionFromNetID, target._netid)
            if okd and type(def) == "table" and type(def.name) == "string" then
                local eff = WXModuleDesc(def.name)
                if eff ~= nil then add(_L"效果:", eff, "magic", "char") end
            end
        end
    end

    --WX-78 本人：三条电路条各自用了几槽。
    --【别用 GetChargeLevel 当分母】它返回的是当前电量 charge_level(会被冻住、
    --死亡清零)，容量是 GetMaxChargeLevel()(upgrademoduleowner.lua:361-367)。
    --官方判"还插不插得下"用的正是 max_charge - GetUsedSlotCount(该条) < 模块槽位
    --(wx78.lua:444-450)，而且是**每条电路条各算各的**，不能三条加起来。
    --电量。电路能不能跑看的是它：冻僵一次掉 2(wx78.lua:374-382)，死亡清零(:356-358)，
    --吃齿轮/被雷劈会涨。槽位容量是另一回事(见下)，两个数都要有。
    if c.upgrademoduleowner ~= nil and c.upgrademoduleowner.GetChargeLevel ~= nil
        and c.upgrademoduleowner.GetMaxChargeLevel ~= nil then
        local okc, cur = GLOBAL.pcall(c.upgrademoduleowner.GetChargeLevel, c.upgrademoduleowner)
        local okx, mx = GLOBAL.pcall(c.upgrademoduleowner.GetMaxChargeLevel, c.upgrademoduleowner)
        if okc and okx and type(cur) == "number" and type(mx) == "number" and mx > 0 then
            add(_L"电量:", string.format("%d/%d", cur, mx),
                cur <= 0 and "warn" or "magic", "char", ORD.VITAL + 5)
        end
    end

    if c.upgrademoduleowner ~= nil and c.upgrademoduleowner.GetMaxChargeLevel ~= nil
        and c.upgrademoduleowner.GetUsedSlotCount ~= nil then
        local okt, cap = GLOBAL.pcall(c.upgrademoduleowner.GetMaxChargeLevel,
            c.upgrademoduleowner)
        local bars = GLOBAL.CIRCUIT_BARS
        if okt and type(cap) == "number" and cap > 0 and type(bars) == "table" then
            --固定按 α/β/γ 顺序输出，pairs 的顺序不可控
            local ORDER = { { "α", bars.ALPHA }, { "β", bars.BETA }, { "γ", bars.GAMMA } }
            --一块都没插也照常显示 α0/6 β0/6 γ0/6：这是 WX 的核心资源条，
            --玩家想知道"还有几格空"，空着的时候恰恰最需要看见
            local parts = {}
            for _, e in ipairs(ORDER) do
                if e[2] ~= nil then
                    local oku, u = GLOBAL.pcall(c.upgrademoduleowner.GetUsedSlotCount,
                        c.upgrademoduleowner, e[2])
                    table.insert(parts, string.format("%s%d/%d", e[1],
                        (oku and type(u) == "number") and u or 0, cap))
                end
            end
            if #parts > 0 then
                add(_L"电路槽:", table.concat(parts, " "), "magic", "char", ORD.VITAL + 5)
            end
        end
    end

    --已装的电路各自在起什么作用。悬停 WX 本人时把每块芯片的效果列出来，
    --省得为了看一条加成还要去翻背包里的芯片。
    --GetAllModules 返回的是芯片实体(upgrademoduleowner.lua:143-151)，
    --身份同样走官方的 netid 反查，同名的合并计数。
    if c.upgrademoduleowner ~= nil and c.upgrademoduleowner.GetAllModules ~= nil then
        local oka, mods = GLOBAL.pcall(c.upgrademoduleowner.GetAllModules, c.upgrademoduleowner)
        if oka and type(mods) == "table" and #mods > 0 then
            local okm, defs = GLOBAL.pcall(GLOBAL.require, "wx78_moduledefs")
            if okm and type(defs) == "table" and defs.GetModuleDefinitionFromNetID ~= nil then
                local order, count = {}, {}
                for _, m in ipairs(mods) do
                    --【只列真正在跑的】GetAllModules 返回全部芯片，不分死活；
                    --电量不够时官方会 TryDeactivate(upgrademoduleowner.lua:181-190)，
                    --冻僵掉 2 电、死亡清零。列已失效的芯片等于报假加成。
                    local um = m.components ~= nil and m.components.upgrademodule or nil
                    local live = um == nil or um.activated ~= false
                    local okd, def = GLOBAL.pcall(defs.GetModuleDefinitionFromNetID, m._netid)
                    if live and okd and type(def) == "table" and type(def.name) == "string" then
                        if count[def.name] == nil then
                            count[def.name] = 0
                            table.insert(order, def.name)
                        end
                        count[def.name] = count[def.name] + 1
                    end
                end
                for _, name in ipairs(order) do
                    local eff = WXModuleDesc(name)
                    if eff ~= nil then
                        add(_L"电路:", count[name] > 1
                            and string.format("%s x%d", eff, count[name]) or eff,
                            "magic", "char", ORD.VITAL + 5)
                    end
                end
            end
        end
    end
end

--通用高频（下）：加装升级/理智/理智光环/伤害倍率/受伤
local function Sec_Common2(target, player, c, add, rows, visible)

    --upgradeable：代码里一个名字，游戏里六件不同的事。面板是描述，不是动作按钮，
    --所以按每种类型的真实语义起中文标签，道具名走 PrefabName 取官方本地化：
    --
    --  类型            道具                        谁能做              这行叫
    --  CHEST           弹性空间制造器              所有人              (无前缀)可扩容/已扩容
    --  MAST            甲板照明灯 / 避雷导线       所有人              (无前缀)可加装…/已加装…
    --  WATERPLANT      海芽插穗(在海蚀柱上种海芽)  所有人              (无前缀)可种植海芽
    --  GRAVESTONE      花瓣(分两阶段装饰)          仅温蒂(技能树)      装饰: x/y(分数，保留名称)
    --  SPEAR_LIGHTNING 能量静电 → 充能奔雷矛       仅薇格弗德(技能树)  (无前缀)可用能量静电充能
    --  SPIDER          蛛丝                        仅韦伯              喂丝进度: %(数字，保留名称)
    --
    --【放行】升级动作要求 doer 带 upgradetype.."_upgradeuser"(componentactions.lua
    --upgrader)。箱子/桅杆/海芽的标签所有玩家都有(player_common.lua:2466-2468)，
    --墓碑的只由温蒂技能树给(skilltree_wendy.lua:216)，长矛的只由薇格弗德技能树给，
    --蛛丝的只有韦伯有(webber.lua:42)。对做不了的人不报"可做"；已完成/已关闭的状态
    --是事实，对谁都报。这是原版自己的规则，不写死人物名，模组人物只要能做就自动带标签。
    --【机制】两类：按阶段推进(墓碑显式 numstages=2 并挂 onstageadvancefn；蜘蛛巢走
    --growable)——stage/numstages 是真实进度；按次数计数(其余)——只挂 onupgradefn，
    --在里面按 numupgrades 分支后把 upgradetype 置 nil 关闭，stage/numstages 一直停在
    --组件默认的 1/3、从没用过，绝不能报。numupgrades 是道具 upgradevalue 的加权和
    --(避雷导线=2、照明灯=1)，不是次数。
    --【归组与次序】这些行描述的是"它还能被怎么改造"，是附加说明，所以次序取
    --ORD.NOTE；但次序只在同组内比，组间先比 GROUP_RANK(ipdst_panel.lua)，写在
    --produce 组(rank 5)就会整体压在容器组(rank 7)前面——实测"可扩容"跑到"容器"
    --上面就是这么来的。所以各分支归到它改造的那样东西所在的组：箱子→container、
    --长矛→gear、蜘蛛巢喂丝→produce(跟生长阶段一起)，桅杆/海蚀柱/墓碑/模组的→world。
    --【禁用位】upgradetype 才是"还能不能做"的权威(默认 UPGRADETYPES.DEFAULT 非 nil)；
    --CanUpgrade() 会连带跑实体自己的 canupgradefn(长矛装备中不可充能)，开放态必须跑。
    if c.upgradeable ~= nil then
        local up = c.upgradeable
        local UT = GLOBAL.rawget(GLOBAL, "UPGRADETYPES") or {}
        local utype = up.upgradetype
        local closed = (utype == nil)
        local n = type(up.numupgrades) == "number" and up.numupgrades or 0
        local pct = nil
        if type(up.upgradesperstage) == "number" and up.upgradesperstage > 0 then
            pct = n / up.upgradesperstage * 100
        end
        local canuser = utype ~= nil and player ~= nil and player.HasTag ~= nil
            and player:HasTag(tostring(utype) .. "_upgradeuser")
        local can = nil
        if not closed and up.CanUpgrade ~= nil then
            local okc, v = GLOBAL.pcall(up.CanUpgrade, up)
            if okc then can = v and true or false end
        end

        if c.growable ~= nil then
            --蜘蛛巢：阶段与时间已由生长行报出(四阶段、每阶段带 time)。这里的
            --numupgrades 是韦伯的喂丝进度，跟时间无关，只对能喂的人显示、没喂不显示。
            if pct ~= nil and pct > 0 and canuser then
                add(utype == UT.SPIDER and _L"喂丝进度:" or _L"升级进度:",
                    string.format("%.0f%%", pct), "resource", "produce", ORD.NOTE)
            end
        elseif utype == UT.CHEST or (closed and target._chestupgrade_stacksize == true) then
            add("", (utype == UT.CHEST) and _L"可扩容" or _L"已扩容", "resource", "container", ORD.NOTE)
        elseif utype == UT.MAST or (closed and c.mast ~= nil) then
            --桅杆：mast.lua OnUpgrade 按 numupgrades==1 装灯、==2 装避雷导线，装完
            --置 nil。灯 upgradevalue=1、避雷导线=2，所以关闭后 n 能反推装了哪个。
            if closed then
                local what = (n == 1 and PrefabName("mastupgrade_lamp"))
                    or (n == 2 and PrefabName("mastupgrade_lightningrod")) or nil
                add("", what ~= nil and (_L"已加装" .. what)
                    or (n > 0 and _L"已加装" or _L"不可加装"), "resource", "world", ORD.NOTE)
            elseif canuser then
                add("", can == false and _L"当前不可加装"
                    or (_L"可加装" .. PrefabName("mastupgrade_lamp") .. "/"
                        .. PrefabName("mastupgrade_lightningrod")), "resource", "world", ORD.NOTE)
            end
        elseif utype == UT.WATERPLANT then
            --海蚀柱/礁石：用海芽插穗种下海芽，种完实体被移除，没有"已种"态。
            --这不是升级，就一句话——按 add 前的【行的两种形式】走无前缀。
            if canuser and can ~= false then
                add("", _L"可种植" .. PrefabName("waterplant_baby"), "resource", "world", ORD.NOTE)
            end
        elseif utype == UT.GRAVESTONE
            or (closed and up.onstageadvancefn ~= nil) then
            --墓碑：温蒂用花瓣装饰，分两阶段(numstages=2)，本阶段进度是真的。
            --只对温蒂显示——非温蒂看到"装饰 1/2"没有意义，标签由她的技能树给。
            if canuser and type(up.stage) == "number" and type(up.numstages) == "number" then
                local s = string.format("%d/%d", up.stage, up.numstages)
                if can == false then
                    s = s .. _L" 当前不可装饰"
                elseif pct ~= nil then
                    s = s .. string.format(" %.0f%%", pct)
                end
                add(_L"装饰:", s, "resource", "world", ORD.NOTE)
            end
        elseif utype == UT.SPEAR_LIGHTNING then
            --战斗长矛：薇格弗德用能量静电充能成充能奔雷矛(换 prefab，没有"已充能"态)。
            --装备中不可充能，是它自己的 canupgradefn。
            if canuser then
                add("", can == false and _L"装备中不可充能"
                    or (_L"可用" .. PrefabName("moonstorm_static") .. _L"充能"), "resource", "gear", ORD.NOTE)
            end
        elseif up.onstageadvancefn ~= nil then
            --其他按阶段推进的(模组)：报阶段与进度，按使用者放行。
            if canuser and type(up.stage) == "number" and type(up.numstages) == "number" then
                local s = string.format("%d/%d", up.stage, up.numstages)
                if can == false then s = s .. _L" 不可升级"
                elseif pct ~= nil then s = s .. string.format(_L" 升级完成 %.0f%%", pct) end
                add(_L"阶段:", s, "resource", "world", ORD.NOTE)
            end
        else
            --其他按次数计数的(模组)：只报状态，不编次数、不编分母。
            --关闭态只在确实做过(n>0)时才报"已升级"；什么都没做就关闭的(烧毁的桅杆、
            --未扩容就烧毁的箱子会落到这里)不出行——对一堆焦炭说"不可升级"没有信息量。
            if closed then
                if n > 0 then add("", _L"已升级", "resource", "world", ORD.NOTE) end
            elseif canuser then
                add("", can == false and _L"当前不可升级"
                    or ((n > 0) and _L"已升级（可继续）" or _L"可升级"), "resource", "world", ORD.NOTE)
            end
        end
    end

    --理智光环 —— "你站这儿实际吃到多少/贴到跟前最多多少"，不掺悬停者的状态。
    --措辞取自 Insight sanityaura.aura_value(chinese.lua:1222)"理智光环: %s/分"。
    --【为什么必须给两个数】光环的衰减是 **除以距离平方**(sanityaura.lua:30
    --math.max(1, distsq))，不是线性：离 1 格就只剩 1/16。只报基础值等于报了个
    --你几乎永远吃不到的数。所以分子给实效、分母给贴身上限，与热源行同一副版式。
    --【原来的 bug】只认 aurafn == nil 的常数光环，于是绝大多数带光环的生物
    --  (疯猪/暗影生物/发条骑士这类都用 aurafn 动态算)一行都不显示。
    --  GetBaseAura(observer)(sanityaura.lua:16)会替我们调 aurafn，且不含距离衰减。
    --【为什么要卡距离】aurafn 是各 prefab 自己写的闭包，官方不保证它没有副作用：
    --  bunnyman.lua:133-136 的 CalcSanityAura 在观察者疯了时会顺手把兔人变成
    --  胡子领主。官方唯一的调用点是 sanity:Recalc，搜索半径 SANITY_AURA_SEACH_RANGE
    --  (=20)，而且 sanity.lua:440-445 在无敌/复活保护/睡眠/传送/ignore 这五种状态下
    --  **整个 Recalc 都不跑**。所以取**实效**(GetAura)前这两道都要过——面板不该
    --  凭空制造出官方不会发生的状态。基础值(GetBaseAura)不卡：它决定的是"最大"
    --  那个数，整行出不出全看它，卡了整行就没了(见下面 v2.2.0 修正)。
    --【为什么常数光环的实效也要卡】GetAura 是内容模组的覆盖挂钩点(下面列了两个实例)，
    --  覆盖之后它就不再是"没有闭包可跑"的纯函数了，所以两条路一视同仁。
    --【哪些观察者侧的东西没并进来】官方在 GetAura 之后还有 neg_aura_absorb、
    --  GetAuraMultipliers、neg_aura_immune_sources、sanity_aura_immunities
    --  (sanity.lua:570-571)、全免与按 tag 豁免(sanity.lua:546、552-565)，以及最后
    --  对总速率的 rate_modifier(sanity.lua:598，
    --  威洛 x1.1)——这些是装备与角色自身的属性，一概不并。所以本行与"理智"那一行
    --  的速率对不上是正常的。但第三方模组覆盖 GetAura 时，它塞进去的观察者侧逻辑
    --  会一并计入(深埋之下就是按观察者的启蒙态与 debuff 打折)，这一点拦不住。
    if c.sanityaura ~= nil and c.sanityaura.GetBaseAura ~= nil and player ~= target then
        --【INLIMBO 必须挡掉】官方 SANITYRECALC_CANT_TAGS 含 INLIMBO
        --(sanity.lua:489/548)，背包、箱子、手里的东西根本不进 FindEntities，对谁
        --都恒为 0。而物品入包后 Transform 被挂到持有者身下，算出来的距离≈0，
        --GetAura 反而会返回**满额**——不挡的话，兜里揣着的虚空伞会报成"你正在
        --按这个速率掉理智"，而真值是 0。与热源行的 inbag 同一道门。
        local inlimbo = target.HasTag ~= nil and target:HasTag("INLIMBO")
        --官方取值前的两道门：搜索半径 + Recalc 的五个前置条件
        local dsq = nil
        if player ~= nil and player.GetDistanceSqToInst ~= nil then
            local okd, v = GLOBAL.pcall(player.GetDistanceSqToInst, player, target)
            if okd and type(v) == "number" and v == v then dsq = v end
        end
        local rngv = GLOBAL.TUNING.SANITY_AURA_SEACH_RANGE
        local rng = (type(rngv) == "number" and rngv == rngv) and rngv or 20
        local safe = not inlimbo and dsq ~= nil and dsq <= rng * rng
        if safe then
            --sanity.lua:440-445：这五种状态下官方一次 aurafn 都不会调
            local ps = player.components ~= nil and player.components.sanity or nil
            local ph = player.components ~= nil and player.components.health or nil
            if ph ~= nil and ph.IsInvincible ~= nil then
                local oki, inv = GLOBAL.pcall(ph.IsInvincible, ph)
                if oki and inv then safe = false end
            end
            if safe and player.HasTag ~= nil and player:HasTag("spawnprotection") then
                safe = false
            end
            if safe and player.sg ~= nil and player.sg.HasStateTag ~= nil then
                local oks, sl = GLOBAL.pcall(player.sg.HasStateTag, player.sg, "sleeping")
                if oks and sl then safe = false end
            end
            if safe and (player.is_teleporting
                or (ps ~= nil and ps.ignore and ps.redirect == nil)) then
                safe = false
            end
        end
        --【v2.2.0 修正：这一行永远要出，"最大"不看距离】上面的 safe 只管
        --"官方此刻会不会把它算进来"——它决定的是分子(实效)取不取，不是整行出不出。
        --原来把 GetBaseAura 也关在 safe 里，站在 5 格(=20 单位搜索半径)外悬停熊獾、
        --或开着上帝模式(health:IsInvincible)悬停任何生物，整行直接消失，玩家看到的
        --就是"理智光环没了"。
        --【但 GetBaseAura 也会跑 aurafn，官方条件之外调是有代价的】
        --sanityaura.lua:16-17 —— GetBaseAura 与 GetAura 跑的是同一个闭包，只是不除距离。
        --原版 28 个 aurafn 我逐个看过，只有兔人会**写状态**：bunnyman.lua:133-135 在
        --IsCrazyGuy(observer) 成立时调 SetObserverdBeardLord(:81-87)，把兔人标成胡子
        --领主——掉落表从兔腿换成胡子+怪物肉(:285-288)，5 秒后才清(:74-79)，而面板每秒
        --刷三次等于一直按住。判据 IsCrazyGuy(:61-64)只看观察者：疯狂模式且理智百分比
        --低于 BEARDLING_SANITY(.4，戴帅气装备的用 DAPPER_BEARDLING_SANITY .3，
        --tuning.lua:2339-2340)。其余 27 个(熊獾/座狼/蜘蛛/影怪/月亮裂隙/沃尔特营火…)
        --全是纯读。
        --所以分三种情况：官方条件成立(safe)时随便调——它本来每 tick 都在调；
        --条件不成立但悬停者没疯，也照调；悬停者疯了且官方此刻不会调，就只读静态
        --aura 字段，绝不碰闭包。最后这种情况只有兔人这类动态光环会少一行，
        --换来的是面板绝不凭空把兔人变成胡子领主。
        do
            local crazy = false
            do
                local prs = (player ~= nil and player.replica ~= nil)
                    and player.replica.sanity or nil
                if prs ~= nil and prs.IsInsanityMode ~= nil and prs.GetPercentNetworked ~= nil then
                    local oki, ins = GLOBAL.pcall(prs.IsInsanityMode, prs)
                    if oki and ins then
                        local okp, pct = GLOBAL.pcall(prs.GetPercentNetworked, prs)
                        local dapper = player.HasTag ~= nil and player:HasTag("dappereffects")
                        local tv = dapper and GLOBAL.TUNING.DAPPER_BEARDLING_SANITY
                            or GLOBAL.TUNING.BEARDLING_SANITY
                        local thresh = (type(tv) == "number" and tv == tv) and tv
                            or (dapper and 0.3 or 0.4)
                        if okp and type(pct) == "number" and pct == pct and pct <= thresh then
                            crazy = true
                        end
                    end
                end
            end
            local base = nil
            if safe or not crazy then
                local okb, v = GLOBAL.pcall(c.sanityaura.GetBaseAura, c.sanityaura, player)
                if okb then base = v end
            elseif c.sanityaura.aurafn == nil then
                --没有闭包可跑，读静态字段等价且零风险(sanityaura.lua:17)
                base = c.sanityaura.aura
            end
            if type(base) == "number" and base == base then
                --【射程判定照官方口径，别拿"实际值是不是0"倒推】
                --sanityaura.lua:29 的门槛是 distsq <= (max_distsq or 射程²)。
                --默认 SANITY_EFFECT_RANGE=10(世界单位，合 2.5 格)，而 max_distsq
                --各 prefab 自己定：沃尔特营火故事 16(半径4)、月台三阶段 225、
                --虚空伞按穹顶半径、支撑柱按 TUNING 半径、月亮裂隙按月相在
                --UpdateState 里实时改成 (半径x1.25)²(moon_fissure.lua:106，
                --构造期那个 1 立刻就被覆盖)、四阶段月亮裂隙 40² 与 WX 音乐模块
                --(模块数x12)² —— 前者、以及 WX 装两个及以上模块时，都超过官方 20 的
                --搜索半径，实际吃不满(单个音乐模块射程 12，吃得满)。
                --【为什么不用 here == 0 倒推】樱花林覆盖的 GetAura 会在官方返回 0
                --之后再加一份不随距离衰减的量(1289779251/.../sanityaura.lua:18-21)，
                --射程外也非零，倒推会把"够不着"误判成"正在生效"。
                --(文件头的 RK 规则：`(x or 字面量)` 不能直接当算术操作数，先落局部变量)
                local erv = GLOBAL.TUNING.SANITY_EFFECT_RANGE
                local er = (type(erv) == "number" and erv == erv) and erv or 10
                local maxsq = type(c.sanityaura.max_distsq) == "number"
                    and c.sanityaura.max_distsq or (er * er)
                --距离取不到(目标没有 Transform)按"射程内"处理，只是不给实效
                local inrange = dsq == nil or dsq <= maxsq
                --【射程外也要问一次 GetAura，不能直接跳过】官方射程外返回 0，
                --但内容模组覆盖 GetAura 之后会在这个 0 之上继续加：樱花林给嗑了
                --薄荷糖的生物加的那一份不看距离(1289779251/.../sanityaura.lua:18-21)，
                --射程外照样吃得到。跳过调用就会把"正在生效"写成"太远"，方向正好
                --反了。所以只要 safe 就问，inrange 只用来决定该不该打"太远"这个标签。
                --射程外官方不会调 aurafn(sanityaura.lua:29-31 的门槛在外层)，
                --多问一次也不会多跑一次闭包。
                --safe 为假(搜索半径外/无敌/复活保护/睡眠/传送/INLIMBO)时 here 留 nil：
                --官方此刻不会把它算进来，行里就只报"最大"或"太远/最大"。
                local here = nil
                if safe and c.sanityaura.GetAura ~= nil then
                    local oka, v = GLOBAL.pcall(c.sanityaura.GetAura, c.sanityaura, player)
                    if oka and type(v) == "number" and v == v then here = v end
                end
                --【贴身上限要过一遍 fallofffn，不能直接用基础值】官方贴身(distsq≤1)
                --时分母是 `fallofffn(inst, observer, 1) or math.max(1,1)`。对默认衰减
                --和返回常数 1 的那几种，分母就是 1、上限等于基础值；但月亮裂隙的
                --fallofffn 是 aurafn+sqrt(距离)(moon_fissure.lua:131-134)，贴身分母
                --是 (基础值+1) 而不是 1 —— 直接拿基础值当上限会高报四成以上。
                local bound = base
                if c.sanityaura.fallofffn ~= nil then
                    local okf, d = GLOBAL.pcall(c.sanityaura.fallofffn, c.sanityaura.inst, player, 1)
                    if not okf or type(d) ~= "number" or d ~= d then d = 1 end
                    if d ~= 0 then bound = base / d end
                end
                --每分值。小到四舍五入成 0.0 时写"0"，别写出"-0.0"这种东西
                local function Per(v)
                    return math.abs(v) < 0.05 and "0" or string.format("%+.1f", v)
                end
                local bmin = bound * 60
                --【出不出这一行，看实际值与基础值哪个不为零，不能只看基础值】
                --樱花林那份覆盖能给基础值为 0 的生物凭空加出一整个光环
                --(它自己的注释原话是 "or a whole new sanity aura")：普通兔人的
                --CalcSanityAura 非跟随时返回 0(bunnyman.lua:140-143)，只看基础值
                --就会把这份真实存在的光环整行漏掉。
                if base ~= 0 or (here ~= nil and here ~= 0) then
                local s
                if here == nil and not inrange then
                    --射程之外，官方压根不把它算进来
                    s = _L"太远/最大" .. Per(bmin) .. _L" 每分"
                elseif here == nil then
                    --射程内但取不到实际值(safe 为假：无敌/复活保护/睡眠/传送/揣在
                    --包里；或 GetAura 缺失/抛错)：只报这只生物本身多强
                    s = _L"最大" .. Per(bmin) .. _L" 每分"
                elseif here == 0 then
                    --算出来就是 0：射程外写"太远"，射程内如实写 0
                    s = (not inrange and _L"太远/最大" or _L"0/最大") .. Per(bmin) .. _L" 每分"
                elseif bound == 0 then
                    --基础值为零、实际值却不为零：整份光环都是模组加出来的，
                    --没有"最大"可言，只报实际值
                    s = Per(here * 60) .. _L" 每分"
                elseif math.abs(here - bound) <= math.abs(bound) * 0.005 then
                    --两个数一样：要么贴到跟前，要么这个光环本来就不衰减
                    --(金库调节器 vault_sanity_adjuster.lua:1-3、沃尔特营火故事
                    -- walter.lua:1260-1262、WX 音乐模块
                    -- wx78_moduledefs.lua:936-938 的 fallofffn 都恒返回 1)
                    s = Per(here * 60) .. _L" 每分"
                elseif here / bound > 1.005 or here / bound < 0 then
                    --【实际反而比"最大"还强、或者符号都反了，就别写"最大"】
                    --GetAura 是官方的汇总口，内容模组会往里加东西，而基础值不会
                    --跟着变：樱花林给嗑了薄荷糖的生物在 GetAura 里额外加一份正光环，
                    --能让实际值超过基础值甚至翻转正负，这时"最大"就是假标签。
                    s = Per(here * 60) .. _L" 每分"
                else
                    s = Per(here * 60) .. _L"/最大" .. Per(bmin) .. _L" 每分"
                end
                --【颜色按屏幕上那个数取】上面有一条分支显示的是 here 而不是 bound，
                --两者符号可能相反(薄荷糖把负光环加成正的)，按 bound 取色会把
                --"正在回理智"涂成警告红。
                local shown = here or bound
                add(_L"理智光环:", s, shown < 0 and "warn" or "life", "life", ORD.AURA)
                end
            end
        end
    end

    --理智(玩家; sanity.lua:40-41)
    --分母走 GetMaxWithPenalty()(sanity.lua:323)：麦斯威尔放出傀儡后的上限惩罚
    --与 HUD 一致；有惩罚时括号里给原上限。
    if c.sanity ~= nil and type(c.sanity.current) == "number" and type(c.sanity.max) == "number" then
        local mx = c.sanity.max
        if c.sanity.GetMaxWithPenalty ~= nil then
            local okm, v = GLOBAL.pcall(c.sanity.GetMaxWithPenalty, c.sanity)
            if okm and type(v) == "number" then mx = v end
        end
        local s = string.format("%.0f/%.0f", c.sanity.current, mx)
        if mx < c.sanity.max - 0.5 then s = s .. string.format(_L"(上限%.0f)", c.sanity.max) end
        add(_L"理智:", s, "life", "life", ORD.VITAL + 2)
    end

    --角色自带的伤害倍率与减伤 —— 薇格弗德 x1.25 / 受伤-25%(wathgrithr.lua:199-200)、
    --温蒂 x0.75、沃尔夫冈随力量值变、还有骑牛/辣椒 buff 这类外部倍率。
    --【为什么单独一行】上面那条「伤害:」要求 combat.defaultdamage > 0，玩家
    --是靠武器打人的，defaultdamage 恒为 0，所以那行对玩家永远不出，角色自带的
    --增伤减伤就一直看不见——这正是"女武神的增伤没显示"的原因。
    --【别拿 defaultdamage==0 当"这是玩家"的判据】玩家有拳头伤害
    --(player_common.lua:2699 SetDefaultDamage(UNARMED_DAMAGE=10))，
    --所以原来那个门槛对任何玩家都走不到，这行等于死代码。
    --玩家真正的输出来自武器，倍率必须单独成行；怪物那边则由上面的「伤害」行
    --把倍率折进实际值，不用重复。
    --只在悬停生物/玩家时出（装备物品没有 combat/health 这两个组件）。
    --【分组放 combat 不放 char】这两条不是角色专有：克劳斯的减伤随人数缩放
    --(klaus.lua:64)、墙和栅栏会把 absorb 设成 1、伍迪变身后也走同一套
    --(woodie.lua:1256/1314)。放进「人物专属」会让墙出现在人物栏里，
    --而且用户关掉人物专属就连怪物的减伤也看不到了。
    local is_player = target.HasTag ~= nil and target:HasTag("player")
    if c.combat ~= nil and (is_player
        or type(c.combat.defaultdamage) ~= "number" or c.combat.defaultdamage <= 0) then
        local mult = type(c.combat.damagemultiplier) == "number" and c.combat.damagemultiplier or 1
        if c.combat.externaldamagemultipliers ~= nil
            and c.combat.externaldamagemultipliers.Get ~= nil then
            local okm, m = GLOBAL.pcall(c.combat.externaldamagemultipliers.Get,
                c.combat.externaldamagemultipliers)
            if okm and type(m) == "number" then mult = mult * m end
        end
        local flat = type(c.combat.damagebonus) == "number" and c.combat.damagebonus or 0
        local parts = {}
        if math.abs(mult - 1) > 0.005 then
            table.insert(parts, (string.format("x%.2f", mult):gsub("%.?0+$", "")))
        end
        if flat ~= 0 then table.insert(parts, string.format("%+.0f", flat)) end
        if #parts > 0 then
            add(_L"伤害倍率:", table.concat(parts, " "), "attack", "combat")
        end
    end

    --骑乘时的出手伤害(combat.lua:879-905 CalcDamage)：骑在牛背上不走武器，
    --基础伤害换成坐骑的 defaultdamage x 坐骑自身倍率 + 坐骑 damagebonus，再加鞍具的
    --GetBonusDamage(战鞍 +16)。骑手自己的 damagemultiplier 此时不参与——薇格弗德
    --骑牛没有 x1.25，所以单独一行说清来源。
    if c.rider ~= nil and c.rider.IsRiding ~= nil and c.combat ~= nil then
        local okr, riding = GLOBAL.pcall(c.rider.IsRiding, c.rider)
        local mount = okr and riding and c.rider.mount or nil
        local mcb = mount ~= nil and mount.components ~= nil and mount.components.combat or nil
        if mcb ~= nil and type(mcb.defaultdamage) == "number" then
            local base = mcb.defaultdamage
            local mult = type(mcb.damagemultiplier) == "number" and mcb.damagemultiplier or 1
            if mcb.externaldamagemultipliers ~= nil and mcb.externaldamagemultipliers.Get ~= nil then
                local okm, m = GLOBAL.pcall(mcb.externaldamagemultipliers.Get, mcb.externaldamagemultipliers)
                if okm and type(m) == "number" then mult = mult * m end
            end
            local mbonus = type(mcb.damagebonus) == "number" and mcb.damagebonus or 0
            local mountdmg = base * mult + mbonus
            local saddlebonus = 0
            local saddle = c.rider.saddle
            local sd = saddle ~= nil and saddle.components ~= nil and saddle.components.saddler or nil
            if sd ~= nil and sd.GetBonusDamage ~= nil then
                local oks, b = GLOBAL.pcall(sd.GetBonusDamage, sd)
                if oks and type(b) == "number" then saddlebonus = b end
            end
            --【鞍具加伤先并进基础再乘倍率】combat.lua:897 basedamage = basedamage +
            --saddler:GetBonusDamage()，然后 :912-921 才乘 basemultiplier 与外部倍率。
            --加在乘完之后，坐骑倍率不为 1 时就错。
            local total = (base + saddlebonus) * mult + mbonus
            local s = U.FmtNumber(total)
            if saddlebonus ~= 0 then
                s = s .. string.format(_L" (坐骑%s +鞍具%s)",
                    U.FmtNumber(mountdmg), U.FmtNumber(saddlebonus * mult))
            end
            add(_L"骑乘伤害:", s, "attack", "combat")
        end
    end

    --减伤。官方结算 health.lua:628：
    --  实际伤害 = 原伤害 x clamp(1-absorb,0,1) x max(1-externalabsorbmodifiers,0)
    --两层是相乘的，不是相加，所以合并减伤 = 1-(1-absorb)x(1-external)。
    --absorb 是被 SourceModifierList 取代的旧字段(health.lua:89)，但薇格弗德
    --至今还在用 SetAbsorptionAmount 写它(wathgrithr.lua:200)，两个都要算。
    --【这不是护甲】护甲走的是 armor 组件、在 combat:GetAttacked 里先扣，
    --跟这里的 health 层吸收是两回事，两行可以同时出现，各说各的。
    if c.health ~= nil then
        local a = type(c.health.absorb) == "number" and c.health.absorb or 0
        local ext = 0
        if c.health.externalabsorbmodifiers ~= nil
            and c.health.externalabsorbmodifiers.Get ~= nil then
            local oke, e = GLOBAL.pcall(c.health.externalabsorbmodifiers.Get,
                c.health.externalabsorbmodifiers)
            if oke and type(e) == "number" then ext = e end
        end
        --第一层官方是 clamp(1-absorb, 0, 1)——上界也夹住，absorb 为负时
        --官方按"没有影响"处理，不会变成"多挨伤害"。
        --(playerabsorb 只在攻击者是玩家时叠加，属于 PVP 分支，这里不并进来。)
        --固定值减免 externalreductionmodifiers(health.lua:93 additive，:629
        --amount = min(0, amount + Get()))：温蒂的鬼魂护盾药剂给 50 点
        --(ghostly_elixirs.lua:235，TUNING.GHOSTLYELIXIR_PLAYER_SHIELD_REDUCTION)。
        --它跟上面的百分比不同量纲——是每次挨打先扣掉这么多点——所以同一行里
        --分开写，不折进百分比。
        local flat = 0
        if c.health.externalreductionmodifiers ~= nil
            and c.health.externalreductionmodifiers.Get ~= nil then
            local okr, r = GLOBAL.pcall(c.health.externalreductionmodifiers.Get,
                c.health.externalreductionmodifiers)
            if okr and type(r) == "number" then flat = r end
        end
        local keep = math.min(math.max(1 - a, 0), 1) * math.max(1 - ext, 0)
        local parts = {}
        if math.abs(keep - 1) > 0.005 then
            --措辞跟 BuffEffectDesc 的"受伤-33%"统一
            table.insert(parts, string.format("%+.0f%%", (keep - 1) * 100))
        end
        if flat > 0 then
            table.insert(parts, string.format(_L"每次再减%.0f点", flat))
        end
        if #parts > 0 then
            add(_L"受伤:", table.concat(parts, " "),
                (keep < 1 or flat > 0) and "defense" or "warn", "combat")
        end
    end

    --【什么时候该"有组件就报"，什么时候该"有值才报"】
    --  持久状态表(开花阶段、变身值、力量值、灵感)——只要这个角色有这个组件就报，
    --  哪怕当前是 0；玩家想看的就是"我现在处在哪一格"，要求它先进入某个特殊状态
    --  才肯显示，等于平时永远看不见（这正是开花与变身值之前的 bug）。
    --  瞬时累计器(下面的怪物肉、战斗回复)——归零是常态，且几秒内自己就会衰减掉，
    --  常驻一行 0 只是噪音，所以有值才报。
    --怪物肉计数(伍迪)。人形态下真正要盯的是这个：吃到第 2 块怪物肉就强制变身
    --(wereeater.lua:64-66)，超过 duration 没再吃会掉一块(:38-44)。
    --变身后组件会被 ResetFoodMemory 清零(woodie.lua:1274)，那时这行自然消失。
    if c.wereeater ~= nil and type(c.wereeater.monster_count) == "number"
        and c.wereeater.monster_count > 0 then
        add(_L"怪物肉:", string.format("%d/2", c.wereeater.monster_count),
            "warn", "char", ORD.VITAL + 5)
    end

    --战斗回复(薇格弗德)。攒够 battleborn_trigger_threshold 结算一次：
    --受伤时回血、满血时修装备(battleborn.lua:105-120)。
    --【这个字段是懒惰衰减的】组件没有 OnUpdate，battleborn 只在下一次攻击时
    --才按 battleborn.lua:88-99 补算衰减。直接读字段的话，砍完一只怪走开十分钟，
    --面板还会一直挂着"0.5/1.0"，而实际早就归零了。所以这里照搬那段公式现算：
    --  dt = 现在 - 上次攻击时刻 - 保留期；dt ≥ 衰减期 → 0；
    --  否则按 Lerp(v, 0, k²) 衰减，k = dt/衰减期。
    if c.battleborn ~= nil and type(c.battleborn.battleborn) == "number"
        and type(c.battleborn.battleborn_trigger_threshold) == "number"
        and c.battleborn.battleborn > 0 then
        local v = c.battleborn.battleborn
        local t0 = c.battleborn.battleborn_time
        local store = c.battleborn.battleborn_store_time
        local decay = c.battleborn.battleborn_decay_time
        if type(t0) == "number" and type(store) == "number"
            and type(decay) == "number" and decay > 0 then
            local dt = GLOBAL.GetTime() - t0 - store
            if dt >= decay then
                v = 0
            elseif dt > 0 then
                local k = dt / decay
                v = v * (1 - k * k)
            end
        end
        if v > 0.05 then
            add(_L"战斗回复:", string.format("%.1f/%.1f",
                v, c.battleborn.battleborn_trigger_threshold),
                "life", "char", ORD.VITAL + 8)
        end
    end

    --灵感值(薇格弗德)。战歌就是拿它当消耗的(battlesongdefs.lua:234)。
    if c.singinginspiration ~= nil and type(c.singinginspiration.current) == "number"
        and type(c.singinginspiration.max) == "number" and c.singinginspiration.max > 0 then
        add(_L"灵感:", string.format("%.0f/%.0f",
            c.singinginspiration.current, c.singinginspiration.max),
            "magic", "char", ORD.VITAL + 3)
    end

    --理智速率。麦斯威尔白送的 dapperness、威洛的 rate_modifier、温蒂/沃拓克斯的
    --负光环倍率……这些招牌被动全落在同一个出口上：sanity.rate 已经把帅气值、
    --光环、光照、潮湿和 rate_modifier 全算完了(sanity.lua:592-594)，x60 就是每分。
    --它随环境实时变，所以只在明显不为 0 时报。
    if c.sanity ~= nil and type(c.sanity.rate) == "number" then
        local r = c.sanity.rate * 60
        if math.abs(r) >= 0.05 then
            add(_L"理智速率:", string.format(_L"%+.1f/分", r),
                r < 0 and "warn" or "life", "life", ORD.VITAL + 3)
        end
    end

    --饥饿速率。沃姆伍德开花的代价、沃利常驻 x1.2、沃尔夫冈瘦弱 x0.75、
    --WX 大胃电路 -20% 全在这儿：实际速率 = hungerrate x burnrate x burnratemodifiers
    --(hunger.lua:154，官方自己的 GetDebugString:198-203 也是这么拼的)，x60 即每分。
    --只在偏离基准值时报，免得每个人都常驻一行。
    if c.hunger ~= nil and type(c.hunger.hungerrate) == "number" then
        local rate = c.hunger.hungerrate
        local burn = type(c.hunger.burnrate) == "number" and c.hunger.burnrate or 1
        if c.hunger.burnratemodifiers ~= nil and c.hunger.burnratemodifiers.Get ~= nil then
            local okb, m = GLOBAL.pcall(c.hunger.burnratemodifiers.Get, c.hunger.burnratemodifiers)
            if okb and type(m) == "number" then burn = burn * m end
        end
        --【基准只对玩家成立】WILSON_HUNGER_RATE 是玩家的基准；皮弗娄牛/鱼人王/幼鸟
        --各有自己的 hungerrate(beefalo.lua:1211 用 BEEFALO_HUNGER_RATE)，拿威尔逊当
        --基准会给牛编出一个"x4"的假倍率。非玩家只报实际值，不报"基础/倍率"。
        local base = GLOBAL.TUNING.WILSON_HUNGER_RATE
        if is_player and type(base) == "number" and base > 0
            and math.abs(rate * burn - base) > base * 0.005 then
            add(_L"饥饿速率:", FmtActual(rate * burn * 60, base * 60, rate * burn / base, 0, "%.1f")
                .. _L"/分", "food", "life", ORD.VITAL + 4)
        elseif not is_player and rate * burn > 0 then
            add(_L"饥饿速率:", string.format(_L"%.1f/分", rate * burn * 60), "food", "life", ORD.VITAL + 4)
        end
    end

    --年龄(旺达)。她的血量就是年龄：官方按血量百分比切三档
    --(wanda.lua:176-190 与 WANDA_AGE_THRESHOLD_OLD/YOUNG)，
    --age_state 是官方自己维护的当前档位字段。
    --三档决定她的伤害系数(见武器行并入的 customdamagemultfn)，所以要摆出来。
    if c.oldager ~= nil and type(target.age_state) == "string" then
        local AGE = { young = _L"年轻", normal = _L"壮年", old = _L"年老" }
        local nm = AGE[target.age_state]
        if nm ~= nil then
            local T = GLOBAL.TUNING
            local lo, hi = T.WANDA_AGE_THRESHOLD_OLD, T.WANDA_AGE_THRESHOLD_YOUNG
            local s2 = nm
            --把切换点也报出来：血量掉到 25% 以下变年老、涨到 75% 以上变年轻
            if type(lo) == "number" and type(hi) == "number" then
                s2 = s2 .. string.format(_L" (血量%.0f%%以下年老 %.0f%%以上年轻)", lo * 100, hi * 100)
            end
            add(_L"年龄:", s2, "magic", "char", ORD.VITAL + 2)
        end
    end

    --护盾(WX-78)。【组件是无条件加的】wx78.lua:787-789 给每个 WX 都装了
    --wx78_shield 并 SetMax(1)，真正的护盾池要蜂后电路+α技能才撑起来
    --(wx78_moduledefs.lua bee 段 SetMax(块数 x BEE_SHIELDPERCENT x 最大生命))。
    --所以判空必须是 maxshield > 1，否则每个 WX 都常驻一条没意义的"0/1"。
    --【阈值是加在护盾余量上的，不是加在伤害上】Impenetrable() 的定义是
    --currentshield >= penetrationthreshold(wx78_shield.lua:149-151)：
    --护盾够厚时整击全由护盾吃下、血量伤害归零，多大一击都一样；
    --护盾低于阈值才会被打穿见血。写成"单次超N伤害穿透"是把主语和方向都搞反了。
    if c.wx78_shield ~= nil and type(c.wx78_shield.currentshield) == "number"
        and type(c.wx78_shield.maxshield) == "number" and c.wx78_shield.maxshield > 1 then
        local s2 = string.format("%.0f/%.0f", c.wx78_shield.currentshield, c.wx78_shield.maxshield)
        local th = c.wx78_shield.penetrationthreshold
        if type(th) == "number" and th > 0 then
            s2 = s2 .. (c.wx78_shield.currentshield >= th
                and string.format(_L" (≥%.0f，整击免疫)", th)
                or string.format(_L" (低于%.0f会被打穿)", th))
        end
        add(_L"护盾:", s2, "defense", "char", ORD.VITAL + 1)
    end

    --宠物数(温蒂的阿比盖尔、麦斯威尔的暗影仆从、沃姆伍德的守卫……)。
    --跟"随从数量"不是一回事：那条读的是 leader，抓不到 petleash 的宠物。
    if c.petleash ~= nil and c.petleash.GetNumPets ~= nil and c.petleash.GetMaxPets ~= nil then
        local okn, n = GLOBAL.pcall(c.petleash.GetNumPets, c.petleash)
        local okx, mx = GLOBAL.pcall(c.petleash.GetMaxPets, c.petleash)
        --【所有玩家都有这个组件】player_common.lua:2818-2819 无条件 AddComponent
        --并 SetMaxPets(1)，拿 mx > 0 判空会让每个人都常驻一条"宠物: 0/1"。
        --有宠物才报。
        if okn and okx and type(n) == "number" and type(mx) == "number"
            and mx > 0 and n > 0 then
            add(_L"宠物:", string.format("%d/%d", n, mx), "life", "char", ORD.BOND + 2)
        end
    end
end

--人物专属：技能点/灵魂/力量/变身/胡须/暗影/年龄/护盾/宠物/体温
local function Sec_CharSpec(target, player, c, add, rows, visible)

    --可用技能点。GetAvailableSkillPoints 是官方接口(skilltreeupdater.lua:39)，
    --按角色各自的技能树算，返回的是"还没花掉的点数"。
    if c.skilltreeupdater ~= nil and c.skilltreeupdater.GetAvailableSkillPoints ~= nil then
        local okp, n = GLOBAL.pcall(c.skilltreeupdater.GetAvailableSkillPoints, c.skilltreeupdater)
        if okp and type(n) == "number" and n > 0 then
            add(_L"可用技能点:", string.format("%d", n), "magic", "char", ORD.RARE)
        end
    end

    --灵魂数(沃拓克斯)。souleater 是他独有的组件(wortox.lua:777)。
    --【别自己数背包格】官方把汇总值缓存在 inst.soulcount 上(wortox.lua:368/425)，
    --它把灵魂罐里的也算进去了；自己遍历 itemslots 会漏掉罐子，带罐的沃拓克斯
    --会一直只看到个位数，离炸魂还有多远完全判断不出来。
    --超过 WORTOX_MAX_SOULS 会掉一半并扣理智，所以上限一起报。
    if c.souleater ~= nil then
        local n = target.soulcount
        if type(n) ~= "number" then
            --拿不到缓存值时退回自己数(与 inventory.lua:1507-1520 同算法)，
            --不含罐子，聊胜于无
            n = 0
            if c.inventory ~= nil and type(c.inventory.itemslots) == "table" then
                for _, it in pairs(c.inventory.itemslots) do
                    if type(it) == "table" and it.prefab == "wortox_soul" then
                        local st = it.components ~= nil and it.components.stackable or nil
                        local okz, z = false, nil
                        if st ~= nil and st.StackSize ~= nil then
                            okz, z = GLOBAL.pcall(st.StackSize, st)
                        end
                        n = n + ((okz and type(z) == "number") and z or 1)
                    end
                end
            end
        end
        --【不写上限】官方的溢出判定拿的是散装灵魂数(GetSouls 只 FindItems，
        --不含罐内)去比一个会随灵魂罐数量与技能增长的上限
        --(wortox.lua:313-327)，而 soulcount 是含罐总数——两个口径凑一起会得出
        --"28/20 像是早该炸了"这种假警报。只报总数，不编上限。
        add(_L"灵魂:", string.format("%d", n), "magic", "char", ORD.VITAL + 4)
    end

    --力量值(沃尔夫冈)。措辞取自 Insight mightiness(chinese.lua:950)"力量值: %s / %s"。
    --GetCurrent/GetMax 是官方取数接口(mightiness.lua:186-194)，别直接读字段。
    if c.mightiness ~= nil and c.mightiness.GetCurrent ~= nil then
        local okc, cur = GLOBAL.pcall(c.mightiness.GetCurrent, c.mightiness)
        local okm, mx = GLOBAL.pcall(c.mightiness.GetMax, c.mightiness)
        if okc and okm and type(cur) == "number" and type(mx) == "number" and mx > 0 then
            --【为什么要带体格】决定沃尔夫冈伤害的是体格状态：mightiness 按状态往
            --combat.externaldamagemultipliers 写 0.75/无/2(mightiness.lua:10/31/49/325)。
            --普通体格那一档官方是"不写修正"，所以倍率就是 1，上面那条「伤害倍率」
            --自然不出——不是漏了。把体格摆在这里，读的人才知道现在处在哪一档。
            --三档官方没有现成的中文名词，这里用通行叫法。
            local s2 = string.format("%.0f/%.0f", cur, mx)
            local tail = {}
            if c.mightiness.GetState ~= nil then
                local oks, st = GLOBAL.pcall(c.mightiness.GetState, c.mightiness)
                local NAMES = { wimpy = _L"瘦弱", normal = _L"普通", mighty = _L"强壮", over = _L"强壮" }
                if oks and NAMES[tostring(st)] ~= nil then
                    table.insert(tail, NAMES[tostring(st)])
                end
            end
            --体格带来的伤害倍率就写在这一行里。它和下面那条通用的「伤害倍率」
            --同源(mightiness 把 0.75/无/2 写进 combat.externaldamagemultipliers，
            --见 mightiness.lua:10/31/49/325)，但那条是"所有来源的合计"，
            --放在战斗组、离力量值很远；玩家问的是"我这个体格打多少"，
            --答案就该跟力量值挨着。
            if c.combat ~= nil and c.combat.externaldamagemultipliers ~= nil
                and c.combat.externaldamagemultipliers.Get ~= nil then
                local okx, m = GLOBAL.pcall(c.combat.externaldamagemultipliers.Get,
                    c.combat.externaldamagemultipliers)
                if okx and type(m) == "number" and math.abs(m - 1) > 0.005 then
                    table.insert(tail, (string.format(_L"伤害x%.2f", m):gsub("%.?0+$", "")))
                end
            end
            if #tail > 0 then s2 = s2 .. " (" .. table.concat(tail, " ") .. ")" end
            add(_L"力量值:", s2, "attack", "char", ORD.VITAL + 3)
        end
    end

    --变身值(伍迪)。措辞取自 Insight wereness_remaining(chinese.lua:1498)"变身值: %s / %s"。
    --【别拿 weremode 当门槛】它是"待变身成哪种形态"的瞬时标记，官方在变身真正
    --完成的那一刻就把它清成 nil(woodie.lua:1277/1335/1393)，人形态下也是 nil，
    --拿它当条件等于永远不显示。变身期间 current 由满值往下掉(woodie.lua:1532
    --SetPercent(1) → 1568 DoDelta 递减)，人形态是 0，所以看 current > 0 才对。
    --(Insight descriptors/wereness.lua 用的正是 weremode，而且它把 description
    -- 拼错成 desription，那一行其实从来没显示过。)
    --【原来的 bug】要求 current>0，于是人形态的伍迪(current 恒为 0)悬停
    --自己什么都看不到。组件只有伍迪有，有就报。
    if c.wereness ~= nil and type(c.wereness.current) == "number"
        and type(c.wereness.max) == "number" and c.wereness.max > 0 then
        local s2 = string.format("%.0f/%.0f", c.wereness.current, c.wereness.max)
        --变身期间真正要看的是还能撑多久。rate 是每秒掉多少(wereness.lua:80-86
        --DoDelta(rate*dt))，官方存的是负值，所以剩余秒数 = 当前值 / -rate。
        if type(c.wereness.rate) == "number" and c.wereness.rate < 0
            and c.wereness.current > 0 then
            s2 = s2 .. " (" .. FmtTime(c.wereness.current / -c.wereness.rate) .. _L"后变回)"
        end
        add(_L"变身值:", s2, "magic", "char", ORD.VITAL + 4)
    end

    --变身值(猪人这类月圆变身生物; werebeast 只有 pigman 在用)。
    --措辞同上(Insight werebeast, chinese.lua:1495)。
    if c.werebeast ~= nil and type(c.werebeast.triggeramount) == "number"
        and type(c.werebeast.triggerlimit) == "number" and c.werebeast.triggerlimit > 0 then
        --猪人这类是普通生物不是玩家角色，归"生存状态"；
        --放进"人物专属"会让用户关掉那组就看不到猪的变身进度
        add(_L"变身值:", string.format("%.0f/%.0f", c.werebeast.triggeramount, c.werebeast.triggerlimit),
            "magic", "life", ORD.VITAL + 4)
    end

    --胡须。措辞取自 Insight beard(chinese.lua:217)"你的胡须将于 %s 天后长好"。
    --callbacks 以"第几天"为键(beard.lua:1-4)，取下一个大于当前天数的键即可：
    --官方是先 daysgrowth+1 再跑当天回调(beard.lua:9-11)，daysgrowth 这天的回调
    --必然已经发生过。
    --注意 Insight(descriptors/beard.lua)在"当天正好是回调日"时从 daysgrowth+1
    --往后找，会漏掉恰好落在明天的那一档，这里不跟它。
    if c.beard ~= nil and c.beard.isgrowing and type(c.beard.daysgrowth) == "number"
        and type(c.beard.callbacks) == "table" then
        local nxt = nil
        for day in pairs(c.beard.callbacks) do
            if type(day) == "number" and day > c.beard.daysgrowth
                and (nxt == nil or day < nxt) then nxt = day end
        end
        --callbacks 是按"第几档"注册的(wilson.lua 三档)，取到的是下一档不是终点；
        --pause 期间官方不涨天数(beard.lua:8)，倒数会失真，此时不报。
        if nxt ~= nil and not c.beard.pause then
            --【天数不等于档位差】威尔逊的胡须技能每过一天往 daysgrowthaccumulator
            --里加 0.05/0.30/0.55，攒够 1 就在同一天里多推一档(beard.lua:12-31)，
            --所以真实天数比 nxt-daysgrowth 少——tuning.lua:7060-7062 官方自注
            --"4, 8, 16 -> 2, 5, 10"。照那段逐日推演；没技能时 acc 恒为 0，
            --结果与档位差完全相同，皮弗娄牛不受影响。
            local acc = 0
            local stu = c.skilltreeupdater
            if stu ~= nil and stu.IsActivated ~= nil then
                local SK = GLOBAL.TUNING.SKILLS or {}
                for _, k in ipairs({ "6", "5", "4" }) do
                    local oka, on = GLOBAL.pcall(stu.IsActivated, stu, "wilson_beard_" .. k)
                    if oka and on then
                        acc = type(SK["WILSON_BEARD_" .. k]) == "number" and SK["WILSON_BEARD_" .. k] or 0
                        break
                    end
                end
            end
            local pool = type(c.beard.daysgrowthaccumulator) == "number"
                and c.beard.daysgrowthaccumulator or 0
            local grow, days = c.beard.daysgrowth, 0
            while grow < nxt and days < 64 do
                days = days + 1
                grow = grow + 1
                if acc > 0 then
                    pool = pool + acc
                    local bonus = math.ceil(pool)
                    if bonus > 0 then
                        pool = pool - bonus
                        grow = grow + bonus
                    end
                end
            end
            --beard 不是玩家专有，皮弗娄牛剃了毛也走这个组件(beefalo.lua:1135-1143)。
            --跟猪人变身值同一条原则：普通生物归"生存状态"，别塞进人物专属。
            add(_L"胡须:", string.format(_L"%d天后长长", days),
                "resource",
                (target.HasTag ~= nil and target:HasTag("player")) and "char" or "life",
                ORD.RARE)
        end
    end

    --暗影等级。措辞取自 Insight shadowlevel.level(chinese.lua:1240)"暗影等级: %s"。
    --【这是装备属性不是生物属性】原版里带 shadowlevel 的 21 个 prefab 全是装备
    --(暗夜剑/虚空布系列/暗影护符/图勒护甲…)，一个生物都没有；麦斯威尔的暗影
    --决斗者强度正是按他手持装备的 shadowlevel 算的(waxwell.lua:193)。
    --归 life 会让它排在"武器/耐久"上面(GROUP_RANK life=1 < gear=4)，
    --而且关掉"装备与工具"关不掉它、关掉"生存状态"反而没了。
    --必须走 GetCurrentLevel()：levelfn 存在时 level 字段是过期的(shadowlevel.lua:22-24)。
    if c.shadowlevel ~= nil and c.shadowlevel.GetCurrentLevel ~= nil then
        local okl, lv = GLOBAL.pcall(c.shadowlevel.GetCurrentLevel, c.shadowlevel)
        if okl and type(lv) == "number" and lv > 0 then
            add(_L"暗影等级:", string.format("%d", lv), "magic", "gear")
        end
    end

    --卡路里(沃特的鱼人王候选/小鱼人进食量)。
    --措辞取自 Insight mermcandidate(chinese.lua:944)"卡路里: %s / %s"。
    if c.mermcandidate ~= nil and type(c.mermcandidate.calories) == "number"
        and type(c.mermcandidate.transformation_calories) == "number" then
        add(_L"卡路里:", string.format("%.0f/%.0f",
            c.mermcandidate.calories, c.mermcandidate.transformation_calories),
            "food", "life", ORD.RARE)
    end

    --刷毛(牛/羊驼)。lastbrushcycle 记的是世界天数(brushable.lua:27)。
    --Insight 是无前缀的一句"3 天前刷过"，这里按本模组的规矩改成带前缀的短行。
    --【lastbrushcycle 的 0 是"从没刷过"不是"第0天刷的"】构造初值就是 0
    --(brushable.lua:15)，OnLoad 也是 or 0(:69)，只有真刷过才会写成当天。
    --不排掉的话，第 40 天走到一只从没刷过的牛跟前会报"40天前"。
    if c.brushable ~= nil and type(c.brushable.lastbrushcycle) == "number"
        and c.brushable.lastbrushcycle > 0
        and GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.state ~= nil
        and type(GLOBAL.TheWorld.state.cycles) == "number" then
        local d = GLOBAL.TheWorld.state.cycles - c.brushable.lastbrushcycle
        if d >= 0 then
            add(_L"刷毛:", d == 0 and _L"今天" or string.format(_L"%d天前", d),
                "life", "life", ORD.RARE)
        end
    end

    --开花(沃姆伍德)。"开花"是官方中文本地化里的固定说法(chinese_s.po:356272
    --"还会使沃姆伍德开花4分钟")；倒计时沿用面板里其他倒计时的写法"(xx后…)"。
    --剩余时间 = timer/rate(bloomness.lua:9-13 与 Insight descriptors/bloomness.lua 同)；
    --rate<=0 表示当前不推进(如被暂停)，此时不报时间。
    --【原来的 bug】要求 level>0 或正在开花才显示，于是没开花的沃姆伍德悬停
    --自己什么都看不到。这个组件只有沃姆伍德有，有就报，跟血量/理智一样，
    --不要求它"处于某个特殊状态"才肯出现。
    if c.bloomness ~= nil and type(c.bloomness.level) == "number"
        and type(c.bloomness.max) == "number" and c.bloomness.max > 0 then
        local s = string.format("%d/%d", c.bloomness.level, c.bloomness.max)
        --【什么时候没有倒计时】
        --  timer == 0：不在开花也不在凋谢(0/3 的常态)，本来就没有"下一阶段"，
        --    要施肥才会起步(bloomness.lua:67-88 Fertilize)；
        --  rate == 0：春天不开花时官方把凋谢速率设成 0(WORMWOOD_SPRING_BLOOMDRAIN_RATE=0)，
        --    计时器是冻住的，报秒数会骗人。
        --两种情况都写明原因，别留一个光秃秃的"1/3"让人以为是漏了。
        if type(c.bloomness.timer) == "number" and c.bloomness.timer > 0
            and type(c.bloomness.rate) == "number" and c.bloomness.rate > 0 then
            --【方向别搞反】is_blooming 只有"还在往上长"时才为真；
            --到了 max 那一刻它就被置 false(bloomness.lua:34 level ~= max 这个条件)，
            --此后 timer 数的是掉级倒计时。满开花是最常被悬停的状态，报成"进阶"是错的。
            s = s .. string.format(_L" (%s后%s)",
                FmtTime(c.bloomness.timer / c.bloomness.rate),
                c.bloomness.is_blooming and _L"进阶" or _L"凋谢")
        elseif type(c.bloomness.timer) == "number" and c.bloomness.timer > 0 then
            s = s .. _L" (暂停)"
        else
            s = s .. _L" (施肥后开花)"
        end
        add(_L"开花:", s, "farm", "char", ORD.RARE)
    end

    --特质(小动物/宠物的主导性格)。措辞取自 Insight dominant_trait(chinese.lua:390)"特质: %s"。
    --性格键是 TUNING.CRITTER_TRAITS 的键名；官方有对应中文串
    --STRINGS.UI.HUD.CRITTER_TRAITS[key](strings.lua:10133，entityscript.lua:1994
    --GetAdjective 就是这么取的)，查不到才退回键名。锁定(喂过食后
    --crittertraits.lua:39 dominanttraitlocked)的说一声，玩家就知道还能不能改。
    if c.crittertraits ~= nil and type(c.crittertraits.dominanttrait) == "string" then
        local key = c.crittertraits.dominanttrait
        local hud = GLOBAL.STRINGS.UI ~= nil and GLOBAL.STRINGS.UI.HUD or nil
        local tbl = hud ~= nil and hud.CRITTER_TRAITS or nil
        local name = type(tbl) == "table" and tbl[key] or nil
        if type(name) ~= "string" or name == "" then name = key end
        add(_L"特质:", name .. (c.crittertraits.dominanttraitlocked == true and _L"(已定型)" or ""),
            "life", "life", ORD.BOND + 2)
    end

    --传送锚点所在世界(旺达的怀表)。措辞取自 Insight recallmark
    --(chinese.lua:1147-1148)"世界编号: %s"/"世界类型: %s"。
    if c.recallmark ~= nil and c.recallmark.recall_worldid ~= nil then
        add(_L"世界编号:", tostring(c.recallmark.recall_worldid), "magic", "char")
    end

    --保暖/隔热。GetInsulation()(temperature.lua:254-280)把内在保暖(胡须、
    --沃尔夫冈的体格、威洛的 inherentinsulation)与身上所有 insulator 装备
    --一起算完，是官方唯一正确的合计口径——面板此前只显示悬停装备那一件的数值，
    --看不到"我现在总共有多少保暖"。
    --【只对活物算合计】暖石与哑铃也挂 temperature 组件，而
    --GetInsulation 在黄昏/夜里会无条件加 DUSK/NIGHT_INSULATION_BONUS
    --(temperature.lua:295-299)，于是地上的暖石一到傍晚就冒出"隔热60"。
    --用 inventoryitem 排掉可拾取的物件。
    if c.temperature ~= nil and c.temperature.GetInsulation ~= nil
        and c.inventoryitem == nil then
        local oki, w, sm = GLOBAL.pcall(c.temperature.GetInsulation, c.temperature)
        if oki and type(w) == "number" and type(sm) == "number" then
            --用词跟装备那两行对齐：冬季叫「保暖」、夏季叫「隔热」，
            --同一个概念不能在装备上叫一个名字、在人身上叫另一个
            if math.abs(w) >= 1 then
                add(_L"保暖:", string.format("%.0f", w), "life", "life", ORD.ENV + 2)
            end
            if math.abs(sm) >= 1 then
                add(_L"隔热:", string.format("%.0f", sm), "life", "life", ORD.ENV + 3)
            end
        end
    end

    --体温(temperature.lua:108)
    --【活物才叫体温】暖石、哑铃，以及 Dehydrated 的水与饮料(要靠这个组件
    --结冰/煮开)都挂 temperature——那是"温度"，一瓶水没有体温。上面保暖那段
    --用 inventoryitem 排物件，这里不能照抄：暖石的温度恰恰是玩家最想看的。
    --判据用 health：有血量的才是活物，其余走「温度」并归到装备与工具组，
    --别混进生存状态里。
    if c.temperature ~= nil and c.temperature.GetCurrent ~= nil then
        local ok, t = GLOBAL.pcall(c.temperature.GetCurrent, c.temperature)
        if ok and type(t) == "number" then
            if c.health ~= nil then
                --上下限偏离默认(temperature.lua:28-29 mintemp/maxtemp，默认
                --TUNING.MIN/MAX_ENTITY_TEMP=-20/90)时附注：WX 的冷热模块、模组
                --角色改过它，读者才知道这具身体能扛到几度。
                local s = string.format("%.1f°", t)
                local mn, mx = c.temperature.mintemp, c.temperature.maxtemp
                local dmn, dmx = GLOBAL.TUNING.MIN_ENTITY_TEMP, GLOBAL.TUNING.MAX_ENTITY_TEMP
                if type(mn) == "number" and type(mx) == "number"
                    and (mn ~= dmn or mx ~= dmx) then
                    s = s .. string.format(_L" (范围%.0f~%.0f)", mn, mx)
                end
                add(_L"体温:", s, "life", "life", ORD.ENV)
            else
                add(_L"温度:", string.format("%.1f°", t), "resource", "gear", ORD.ENV)
            end
        end
    end

    --热源/冷源(heater.lua)。三条给热路径对应 temperature.lua 的三处结算：
    --  · GetHeat：环境热源(篝火/火坑/降温火堆/龙鳞火炉/地上的暖石)，:437-475
    --  · GetEquippedHeat：装备时(冰帽/西瓜帽/冰护符)，:373-381
    --  · GetCarriedHeat：放在物品栏里(暖石 carriedheatfn，倍率 2.1)，:382-411
    --【这个值不是常数】篝火/火坑/降温火堆的 heatfn 读的是火焰级别——
    --campfirefire.lua:38-39 heats={70,85,100,115}[firefx.level]，coldfirefire.lua:13-15
    --是{-10,-20,-30,-40}——级别随燃料段位实时刷新(firepit.lua:48 SetFXLevel)。把火焰
    --级别一并写出来，读者才看得出这个数会随火变大，也知道还能烧到多旺。
    --【报的是你站的位置的实效温度】官方不是把你直接拉到 heat：exothermic 的目标
    --温度是 heat x 衰减，衰减 = 1 - 距离²/100(ZERO_DISTANCE=10)，玩家潮湿时再乘
    --0.75；endothermic 的目标是 (heat - 你的过热阈值) x 衰减 + 过热阈值(:456-476)。
    --只报贴脸的那个数会让人以为站在五格外也能烤到 115°，所以分子给实效值、
    --分母给贴近上限，写成"86/115°"。
    --火焰是 burnable 的子实体(burnable.lua:534 登记进 fxchildren)，本体没有 heater，
    --要往下找一层；有多个火源时取热量绝对值最大的那个。
    do
        local ht, firefx = c.heater, nil
        if ht == nil and c.burnable ~= nil and type(c.burnable.fxchildren) == "table" then
            local bestabs = -1
            for _, fx in ipairs(c.burnable.fxchildren) do
                local h = (fx ~= nil and fx.components ~= nil) and fx.components.heater or nil
                if h ~= nil and h.GetHeat ~= nil then
                    local okh, v = GLOBAL.pcall(h.GetHeat, h, player)
                    local a = (okh and type(v) == "number") and math.abs(v) or 0
                    if a > bestabs then
                        bestabs, ht, firefx = a, h, fx.components.firefx
                    end
                end
            end
        end
        if ht ~= nil then
            --两个返回值：携带/装备热量还带一个倍率，别把它吞掉
            local function HG(fn)
                if ht[fn] == nil then return nil end
                local ok, v, m = GLOBAL.pcall(ht[fn], ht, player)
                if ok and type(v) == "number" then return v, (type(m) == "number" and m or 1) end
                return nil
            end
            --先 GetHeat 再读冷热属性：暖石的 heatfn 会顺手改 thermics
            --(heatrock.lua:55-61)，官方结算也是这个顺序(temperature.lua:438-439)。
            local heat = HG("GetHeat")
            local exo = ht.IsExothermic ~= nil and ht:IsExothermic() or false
            local endo = ht.IsEndothermic ~= nil and ht:IsEndothermic() or false
            --火焰级别：level 是当前档，levels 是这团火一共几档
            local lvl = ""
            if firefx ~= nil and type(firefx.level) == "number" and type(firefx.levels) == "table"
                and #firefx.levels > 0 then
                lvl = string.format(_L"(火焰%d/%d)", firefx.level, #firefx.levels)
            end
            --在谁的背包/身上(INLIMBO)时官方的环境热源那一段根本不会遍历到它
            --(temperature.lua:436 v:IsInLimbo() 跳过)，这时只有随身/装备两条生效，
            --再报"可暖至60°"是说了句用不上的话，也不必算距离。
            --【声明必须写在 AtPlayer 之前】Lua 的局部变量只对声明之后的代码可见；
            --放在闭包后面的话，闭包里读到的是同名全局(恒为 nil)，那道守卫就成了死代码。
            local inbag = target:HasTag("INLIMBO")
            --玩家此刻站的位置实际会被拉到几度。
            --【这个数只跟"热源 + 距离"有关，与你此刻的体温无关】它是站在这儿这个
            --热源能把你拉到的温度：放热源 heat x 衰减(衰减→0，所以远处数字**变小**)，
            --吸热源 (heat-过热阈值) x 衰减 + 过热阈值(衰减→0，所以远处数字**变大**、
            --趋近过热阈值 70)。两边都会在远处给出一个"看着不对劲"的数——降温火堆
            --八格外报 +38°，快熄的篝火九格外报 +18°——但它们都是真的：那就是这个
            --距离上它能把你降到/暖到的温度，只是拉不动已经比它凉/暖的你了。
            --【谁负责说"现在到底有没有用"】官方 temperature.lua:465-475 有一道方向
            --守卫(放热要 warmingtemp > 体温、吸热要 coolingtemp < 体温，否则整个跳过)。
            --那道判断要拿你的当前体温去比，而体温就印在紧邻的上一行(ORD.ENV)，
            --读者自己一眼能比出来。本行只报能降/暖到多少度，不替他下这个结论——
            --所以这里**不读 temperature.current**，只用到 overheattemp(过热阈值，
            --角色身上的固定值)，因为官方的吸热公式本身就是绕着它算的。
            --dsq0=true 表示"按贴到跟前算"，用来求上限/下限那个数。
            local function AtPlayer(h, dsq0)
                if player == nil or player == target or inbag then return nil end
                local pt = player.components ~= nil and player.components.temperature or nil
                if pt == nil or player.GetDistanceSqToInst == nil then return nil end
                local okd, dsq = true, 0
                if not dsq0 then
                    okd, dsq = GLOBAL.pcall(player.GetDistanceSqToInst, player, target)
                end
                if not okd or type(dsq) ~= "number" then return nil end
                --【v2.2.0 不衰减的热源也有采样半径】temperature.lua:4-5 ZERO_DISTANCE=10，
                --:349-351 环境热源只从 TheSim:FindEntities(x,y,z, ZERO_DISTANCE, ...) 里取，
                --10 单位(2.5 格)之外的热源根本不参与体温结算，跟它衰不衰减无关。
                --有衰减的 f=1-dsq/100 在这里恰好归零；不衰减的(热喷气孔 cave_vents.lua:404
                --SetShouldFalloff(false))原来在面板采集距离(50 单位)内一直报"升温至X°"，
                --实际站在 15 单位外体温零影响。
                if dsq >= 100 then return nil, true end
                local f = 1
                if ht.ShouldFalloff == nil or ht:ShouldFalloff() then
                    f = 1 - dsq / 100
                    if f < 0 then f = 0 end
                end
                local cut = ht.GetHeatRadiusCutoff ~= nil and ht:GetHeatRadiusCutoff() or nil
                if type(cut) == "number" and dsq > cut * cut then f = 0 end
                if f > 0 and player.GetIsWet ~= nil and player:GetIsWet() then
                    local pen = GLOBAL.TUNING.WET_HEAT_FACTOR_PENALTY
                    if type(pen) == "number" and pen ~= 0 then
                        f = h > 0 and (f * pen) or (f / pen)
                    end
                end
                if f <= 0 then return nil, true end
                --第三个返回值是衰减系数本身：烘干那一项要用它，别再算一遍
                if endo and not exo then
                    local over = type(pt.overheattemp) == "number" and pt.overheattemp
                        or GLOBAL.TUNING.OVERHEAT_TEMP or 70   --tuning.lua:2291
                    return (h - over) * f + over, nil, f
                end
                return h * f, nil, f
            end
            --【版式】"升温至86°/上限115°"。
            --【为什么不写成"86/115°"】斜杠两边不是同一种量：前一个是你站在这儿
            --实际会被拉到的温度，后一个是贴到跟前的极限。看着像血量那种"现值/上限"，
            --读法却不一样；冷源那边前一个数还会比后一个大(降温火堆八格外 38°、
            --贴身 -20°)，纯数字摆在一起只会被读成加热。把动词和上限/下限写出来，
            --每个数是什么就不用猜了。
            --超出十格或 radius_cutoff 时前一个写"太远"——那时官方压根不把这个热源
            --算进来，写成 0° 会被读成"它会把你冻到 0 度"。
            --【上限/下限按你当前状态算，不是照抄火焰的标称值】潮湿时官方要改衰减
            --(temperature.lua:456-462)：放热 x0.75、吸热 ÷0.75。所以浑身湿透时四级
            --火坑贴脸也只到 86°，标称的 115° 你根本拿不到；降温火堆反过来比标称
            --更凉。干燥时这个数与标称值分毫不差，只有淋湿了才会变——它才是真的
            --"这东西现在最多能把我怎么样"。
            --取不到玩家(悬停自己、或距离算不出来)时退回标称值，只报上限/下限。
            local parts = {}
            local dryfactor = nil   --这个热源给你的衰减系数，烘干那一项要用
            if heat ~= nil and not inbag then
                if not exo and not endo then
                    table.insert(parts, _L"当前不放热")
                else
                    local cold = endo and not exo
                    local verb = cold and _L"降温至" or _L"升温至"
                    local cap = cold and _L"下限" or _L"上限"
                    local bound = AtPlayer(heat, true) or heat
                    local here, outofrange, hfac = AtPlayer(heat)
                    dryfactor = exo and hfac or nil
                    if outofrange then
                        table.insert(parts, string.format(_L"太远/%s%.0f°%s", cap, bound, lvl))
                    elseif here == nil then
                        table.insert(parts, string.format("%s%.0f°%s", cap, bound, lvl))
                    elseif math.abs(here - bound) < 0.5 then
                        --已经贴到跟前了，两个数是同一个，不必重复一遍
                        table.insert(parts, string.format("%s%.0f°%s", verb, here, lvl))
                    else
                        table.insert(parts, string.format("%s%.0f°/%s%.0f°%s",
                            verb, here, cap, bound, lvl))
                    end
                end
            end
            --烘干。跟升温是两码事，速率另算：temperature.lua:471 把每个放热源的
            --衰减系数累加进 externalheaterpower，moisture.lua:293-299 取
            --clamp(它,0,1) 乘一个档位系数，就是每秒掉多少湿度。档位系数看你湿到
            --什么程度——满 3 滴(:294 GetSegs() < 3，第一个返回值是满滴数 :201-208，
            --即湿度 >60%)用 maxPlayerTempDrying=5，没到用 optimalPlayerTempDrying=2。
            --湿度上限 100，所以这个数直接就是每秒掉几个百分点，与"潮湿:"行同一把尺。
            --【吸热源没有这一项】:471 那一句只在 IsExothermic 分支里，降温火堆
            --一点都不烘干，所以这里只看 exo。
            --【正在变湿时官方不烘干】moisture.lua:288-291：只要还在进水(淋雨且没
            --防住)，整个 drying 直接归零。那时报速率是假的，索性不报这一项。
            --【只算这一团火】官方是把附近所有放热源加起来再 clamp 到 1，旁边还有
            --别的火时实际会摊薄；这里报的是"只靠它"能有多快。
            if dryfactor ~= nil and dryfactor > 0 then
                local pm = (player ~= nil and player.components ~= nil)
                    and player.components.moisture or nil
                if pm ~= nil and pm.GetSegs ~= nil then
                    local wetting = 0
                    if pm.GetMoistureRate ~= nil then
                        local okr, r = GLOBAL.pcall(pm.GetMoistureRate, pm)
                        if okr and type(r) == "number" then wetting = r end
                    end
                    local oks, segs = GLOBAL.pcall(pm.GetSegs, pm)
                    if wetting <= 0 and oks and type(segs) == "number" then
                        local hi = type(pm.maxPlayerTempDrying) == "number"
                            and pm.maxPlayerTempDrying or 5
                        local lo = type(pm.optimalPlayerTempDrying) == "number"
                            and pm.optimalPlayerTempDrying or 2
                        local dry = (segs < 3 and lo or hi) * math.min(1, dryfactor)
                        if dry > 0 then
                            table.insert(parts, _L"烘干" .. U.FmtNumber(dry) .. _L"%/秒")
                        end
                    end
                end
            end
            if exo or endo then
                --装备/随身这两条不看距离，只有一个值，没有"现值/上限"可分
                --装备槽同样乘 carriedheatmultiplier(temperature.lua:373-379)，
                --哑铃暖石那类装备件的 2.1 倍不能吞掉。
                local eh, em = HG("GetEquippedHeat")
                if eh ~= nil then
                    table.insert(parts, string.format(_L"装备时%.0f°%s", eh,
                        (em ~= nil and math.abs(em - 1) > 0.005)
                            and (_L"(速度x" .. U.FmtNumber(em) .. ")") or ""))
                end
                local ch, cm = HG("GetCarriedHeat")
                if ch ~= nil then
                    table.insert(parts, string.format(_L"随身时%.0f°%s", ch,
                        (cm ~= nil and math.abs(cm - 1) > 0.005) and (_L"(速度x" .. U.FmtNumber(cm) .. ")") or ""))
                end
            end
            if #parts > 0 then
                add((endo and not exo) and _L"冷源:" or _L"热源:", table.concat(parts, " "),
                    "life", c.health ~= nil and "life" or "gear", ORD.ENV + 1)
            end
        end
    end
end

--状态与产出：潮湿/睡眠/增益/燃烧/作业/晾晒/生长
local function Sec_StateProd(target, player, c, add, rows, visible)

    --潮湿度。
    --【按百分比，不按绝对值】游戏自己的湿度表画的就是占比(moisture.lua:201
    --GetSegs = moisture/maxmoisture x 段数)，官方也直接给了
    --GetMoisturePercent(:171)。脱离上限的"45"看不出湿到什么程度。
    --【玩家永远显示，其它目标湿了才显示】玩家面板是一张状态读数，"0%"本身
    --就是信息(还没湿)，要和体温并排读；而一只没淋雨的兔子多出一行
    --"潮湿: 0%"只是噪音。原来对谁都卡 >0.5，于是玩家没淋雨时整行消失，
    --看着就像漏做了。
    if c.moisture ~= nil then
        local pct = nil
        if c.moisture.GetMoisturePercent ~= nil then
            local ok, p = GLOBAL.pcall(c.moisture.GetMoisturePercent, c.moisture)
            if ok and type(p) == "number" then pct = p end
        end
        --没有 GetMoisturePercent 的(改过组件的模组)退回自己算
        if pct == nil and c.moisture.GetMoisture ~= nil then
            local ok, m = GLOBAL.pcall(c.moisture.GetMoisture, c.moisture)
            local ok2, mm = GLOBAL.pcall(c.moisture.GetMaxMoisture, c.moisture)
            if ok and type(m) == "number" and ok2 and type(mm) == "number" and mm > 0 then
                pct = m / mm
            end
        end
        local wet_is_player = target.HasTag ~= nil and target:HasTag("player")
        if pct ~= nil and (wet_is_player or pct > 0.005) then
            if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
            add(_L"潮湿:", string.format("%.0f%%", pct * 100), "life", "life", ORD.ENV + 1)
        end
    end

    --睡眠状态(sleeper.lua:209)
    if c.sleeper ~= nil and c.sleeper.IsAsleep ~= nil then
        local ok, asleep = GLOBAL.pcall(c.sleeper.IsAsleep, c.sleeper)
        if ok and asleep then
            add("", _L"睡眠中", "life", "life", ORD.MOVE + 1)
        end
    end

    --身上正生效的增益/减益。措辞取自 Insight buff_text(chinese.lua:421)"加成: %s, %s"。
    --debuffable.debuffs 是 名字 → {inst=增益实体}(debuffable.lua:66-72)；
    --剩余时间的两种存法(与 Insight descriptors/debuffable.lua 同):
    --  ① 增益实体挂 timer 组件且只有一个计时器 → GetTimeLeft
    --  ② 挂在 inst.task 这个 DoTaskInTime 上(如酸性药膏)
    --效果文案复用上面的 BuffEffectDesc：能量化的就给量化值，不能的只报名字。
    if type(c.debuffable) == "table" and type(c.debuffable.debuffs) == "table" then
        local names = {}
        for _, v in pairs(c.debuffable.debuffs) do
            local bi = type(v) == "table" and v.inst or nil
            if bi ~= nil and bi.prefab ~= nil then
                local left = nil
                local bc = bi.components or {}
                if bc.timer ~= nil and type(bc.timer.timers) == "table"
                    and bc.timer.GetTimeLeft ~= nil then
                    local only, cnt = nil, 0
                    for tn in pairs(bc.timer.timers) do cnt = cnt + 1 only = tn end
                    if cnt == 1 then
                        local okt, t = GLOBAL.pcall(bc.timer.GetTimeLeft, bc.timer, only)
                        if okt and type(t) == "number" and t > 0 then left = t end
                    end
                elseif bi.task ~= nil then
                    local okt, t = GLOBAL.pcall(GLOBAL.GetTaskRemaining, bi.task)
                    if okt and type(t) == "number" and t > 0 then left = t end
                end
                --有剩余时间就写"名字 剩余"；没有时间的退回 BuffEffectDesc 的
                --量化描述(它带的是满时长，不与剩余时间同时出现，免得两个时长打架)。
                --【nameoverride】官方 debuff 实体可以用 nameoverride 指向另一个
                --STRINGS.NAMES 键(《能力勋章》的一批 buff 就靠它复用同一套名字)，
                --只读 prefab 会让这些行显示成一串英文 id。优先按它查名。
                local s = BUFF_NAMES[bi.prefab]
                --内容模组可以登记私有 buff 的显示名，但不能覆盖面板已经核实过的
                --官方名字。函数延迟到采集时调用，兼容晚于本模组加载的汉化包。
                local api = GLOBAL.IPDST_API
                if s == nil and api ~= nil and type(api._buff_names) == "table" then
                    local extname = api._buff_names[bi.prefab]
                    if type(extname) == "function" then
                        local okn, nv = GLOBAL.pcall(extname, bi, target)
                        extname = okn and nv or nil
                    end
                    if type(extname) == "string" and extname ~= "" then s = extname end
                end
                if s == nil and type(bi.nameoverride) == "string" then
                    local nm = GLOBAL.STRINGS.NAMES[string.upper(bi.nameoverride)]
                    if type(nm) == "string" and nm ~= "" then s = nm end
                end
                if s == nil then s = PrefabName(bi.prefab) end
                --【层数】叠加型 buff 把层数记在实体的 buff_layer 上(《能力勋章》
                --的通用写法，见其 medal_buff_defs.lua 的 AddBuffLayerCommon)。
                --层数决定实际强度，不显示的话同一行在1层和5层时长得一模一样。
                if type(bi.buff_layer) == "number" and bi.buff_layer > 0 then
                    s = s .. string.format("x%s", tostring(bi.buff_layer))
                end
                if left ~= nil then
                    s = s .. " " .. FmtTime(left)
                else
                    local eff = BuffEffectDesc(bi.prefab)
                    if eff ~= nil then s = s .. " " .. eff end
                end
                table.insert(names, s)
            end
        end
        if #names > 0 then
            table.sort(names)
            add(_L"加成:", table.concat(names, "  "), "magic", "life", ORD.MOVE + 2)
        end
    end

    --剩余工作次数(树砍/矿挖/建筑锤; workable.lua)
    --【只对世界里的目标出行】被网住的孢子/萤火虫/蝴蝶/蜜蜂/月蛾这一批，进了
    --背包还是同一个 prefab、workable 组件原样带着，于是背包里那只已经捉到手的
    --孢子照样报"捕捉:还需1次"——它已经捉住了，这行是纯噪音。
    --判据用 INLIMBO，因为这正是原版自己的门禁：工具动作只在
    --componentactions.lua:2450 的 tool 分支里产出，第一句就是
    --not target:HasTag("INLIMBO")；进了任何容器/手里都会被 RemoveFromScene
    --打上这个标签(entityscript.lua:348-349)。所以带着它的目标根本不可能被作业，
    --报剩余次数没有任何可执行的含义。不用 inventoryitem.owner 是因为那只覆盖
    --"在物品栏里"，而 INLIMBO 覆盖一切离开场景的情形，与原版判定逐字一致。
    --【月亮冰雹堆积的玻璃】components/lunarhailbuildup.lua：会积雪的实体
    --(standardcomponents.lua MakeSnowCovered → MakeLunarHailBuildup，建筑/树/作物/
    --石头都在内)在月亮冰雹里积满后 WorkInit：workleft = totalworkamount，打上
    --LunarBuildup 标签。此后手持开采工具时，左键动作不再是 MINE，而是优先级更高的
    --REMOVELUNARBUILDUP(componentactions.lua tool 分支、playercontroller.lua
    --GetPickupAction 都把它排在 TOOLACTIONS 之前)，每下 workleft-1(actions.lua
    --REMOVELUNARBUILDUP.fn)，清完 DropRewards：月亮碎片 x floor(moonglassamount)，
    --每块按 Lerp(CHARGED_CHANCE_MIN, MAX, buildupcurrent) 的概率换成注能月亮碎片
    --(还会过一次 TryLuckRoll 幸运修正，这里报基础概率)。清掉之后才恢复原来的开采。
    --所以：本来的作业就是开采时，原来那对"作业/产物"在清理前是错的，换成清玻璃的；
    --砍/敲/挖不受影响，原样保留，清玻璃那对另外列出(开采工具照样能清)。
    local lunar_mine_override = false
    do
        local lb = c.lunarhailbuildup
        if lb ~= nil and type(lb.workleft) == "number" and lb.workleft > 0
            and not (target.HasTag ~= nil and target:HasTag("INLIMBO")) then
            local A = GLOBAL.ACTIONS
            local mverb = A ~= nil and A.MINE ~= nil and ActionName(A.MINE, WORK_NAMES) or nil
            local s = string.format(_L"还需%d次", math.ceil(lb.workleft))
            add(_L"作业:", (type(mverb) == "string" and mverb ~= "") and (mverb .. " " .. s) or s,
                "resource", "produce")
            local n = type(lb.moonglassamount) == "number" and math.floor(lb.moonglassamount) or 0
            if n > 0 then
                local T = GLOBAL.TUNING
                local mn = type(T.LUNARHAIL_BUILDUP_MOONGLASS_REWARDS_CHARGED_CHANCE_MIN) == "number"
                    and T.LUNARHAIL_BUILDUP_MOONGLASS_REWARDS_CHARGED_CHANCE_MIN or 0.2
                local mx = type(T.LUNARHAIL_BUILDUP_MOONGLASS_REWARDS_CHARGED_CHANCE_MAX) == "number"
                    and T.LUNARHAIL_BUILDUP_MOONGLASS_REWARDS_CHARGED_CHANCE_MAX or 0.4
                local cur = type(lb.buildupcurrent) == "number" and lb.buildupcurrent or 1
                local bmax = type(lb.buildupmax) == "number" and lb.buildupmax > 0 and lb.buildupmax or 1
                local p = mn + (mx - mn) * math.max(0, math.min(1, cur / bmax))
                local loot = PrefabName("moonglass") .. "x" .. n
                    .. string.format(_L"（每块%d%%概率为%s）", math.floor(p * 100 + 0.5),
                        PrefabName("moonglass_charged"))
                add(_L"产物:", (type(mverb) == "string" and mverb ~= "") and (mverb .. " " .. loot) or loot,
                    "farm", "loot")
            end
            lunar_mine_override = c.workable ~= nil and A ~= nil and c.workable.action == A.MINE
        end
    end

    if c.workable ~= nil and type(c.workable.workleft) == "number"
        and c.workable.workleft > 0 and c.workable.workable ~= false
        and not lunar_mine_override
        and not (target.HasTag ~= nil and target:HasTag("INLIMBO")) then
        --动作名=官方 STRINGS.ACTIONS 中文(chinese_s.po): 砍/开采/敲/挖/捕捉/收割；
        --模组自定义动作退回其 Action 自带的 str(见 ActionName)，叫不出名字就不写动词。
        --【行名固定写"作业"，动作进值里】与巢穴那行同一个道理：拿动作当行名，
        --树写"砍:"、石头写"开采:"、萤火虫写"捕捉:"，每种目标一个标签，既排不齐，
        --也等于把行名绑死在原版那几个动作上。模组用 AddAction 加的作业动作
        --(能力勋章的移植/破坏)照样落进同一个形状里。
        local act = c.workable.action ~= nil and ActionName(c.workable.action, WORK_NAMES) or nil
        --maxwork(workable.lua:32 默认 -1，SetMaxWork 只有雕像/月台/墙/蜂后巢等
        --二十来个 prefab 设了)：有总量时写"还需N/共M次"，让人知道敲了几成。
        local mw = c.workable.maxwork
        local s = string.format(_L"还需%d次", math.ceil(c.workable.workleft))
        if type(mw) == "number" and mw > 0 and mw >= c.workable.workleft then
            s = string.format(_L"还需%d/共%d次", math.ceil(c.workable.workleft), math.ceil(mw))
        end
        add(_L"作业:", (type(act) == "string" and act ~= "") and (act .. " " .. s) or s,
            "resource", "produce")

        --作业产物(开采/砍/敲)。挂在作业行同一组守卫下，所以"有『作业:』行就有
        --『产物:』行"在这三个动作上是个不变量——除非掉落表读不出东西
        --(动作白名单与逐条理由见 WORK_LOOT_ACTIONS)。
        --【为什么和采摘那一行共用「产物:」这个行名】它们回答的是同一个问题，
        --只是取法不同；动词写进值里，与「作业:」行同一套规矩(见上面那段注释)。
        --格罗姆雕像正是两种取法都有的实体：采集给格罗姆花、开采给大理石。
        --【不传 ord，就跟在作业行后面】两行说的是同一个动作的两半——先"还要
        --敲几下"，再"敲完给什么"，是因果次序，倒过来读着别扭。同组同档时
        --SortRows 按产出序排(ipdst_panel 的 _seq)，而这一句就紧挨在上面那句
        --add 之后，所以不必显式给档位，也不会被别的 produce 行插进中间。
        --【采摘那一行不跟着挪】它虽然同名，却不与这里的作业行配对：浆果丛的
        --作业动作是"挖"(挖起来得到一丛)，采摘产物讲的是另一个动作的结果，
        --两者没有因果关系，硬排在挖后面反而是错的对应。
        local lootstr = WorkLootText(target, c, act)
        if lootstr ~= nil then
            add(_L"产物:", lootstr, "farm", "loot")
        end
    end

    --Boss 掉落。分组同为 loot，但不挂在作业行下面——它与作业没有关系。
    --【为什么放在这里】紧跟作业/产物那一段，是因为三行讲的是同一类事
    --("这东西能给你什么")；loot 与 produce 在面板侧是同一个档位
    --(ipdst_panel 的 GROUP_RANK 两者都是 5)，所以这一行照旧排在生产进度那一簇里。
    local killstr = KillLootText(target, c)
    if killstr ~= nil then
        add(_L"掉落:", killstr, "farm", "loot")
    end

    --晾肉架(dryer.lua:116/120/124/128 IsDrying/IsDone/GetTimeToDry/GetTimeToSpoil)
    --措辞取自 Insight dry_time="完成还需: %s"、dryer_paused="暂停晾干"(chinese.lua:538-539)
    if c.dryer ~= nil and c.dryer.product ~= nil then
        local function DR(fn)
            if c.dryer[fn] == nil then return nil end
            local ok, v = GLOBAL.pcall(c.dryer[fn], c.dryer)
            return ok and v or nil
        end
        local pname = PrefabName(c.dryer.product)
        if DR("IsDrying") then
            local t = DR("GetTimeToDry")
            --下雨会暂停晾晒：Pause() 把剩余时间存进 remainingtime、清掉 tasktotime
            --(dryer.lua:251-254)，GetTimeToDry 此时返回的是冻结的 remainingtime(:124-125)，
            --不是 0——只看 t 永远走不到"暂停"，会显示一个不走的倒计时。判据用 IsPaused。
            local paused = DR("IsPaused") == true
            add(_L"晾晒:", pname .. (paused and (_L" 暂停晾干"
                    .. (type(t) == "number" and t > 0 and (_L"，还需" .. FmtTime(t)) or ""))
                or (type(t) == "number" and t > 0 and (_L" 完成还需" .. FmtTime(t)) or "")),
                "farm", "produce")
        elseif DR("IsDone") then
            local t = DR("GetTimeToSpoil")
            add(_L"晾晒:", _L"已完成 " .. pname .. (type(t) == "number" and t > 0
                and (" (" .. FmtTime(t) .. _L"后腐烂)") or ""), "farm", "produce")
        end
    end

    --生长阶段(growable.lua:103/107/111 GetStage/GetCurrentStageData/IsGrowing；
    --pausedremaining ~= nil 即"暂停生长"，见 growable.lua:193 IsPaused)
    --措辞取自 Insight growable.stage/next_stage/paused(chinese.lua:767-771)
    if c.growable ~= nil and type(c.growable.stage) == "number"
        and type(c.growable.stages) == "table" and #c.growable.stages > 0 then
        local st = c.growable.stage
        local data = c.growable.stages[st]
        local s = string.format("%d/%d", st, #c.growable.stages)
        if type(data) == "table" and data.name ~= nil then
            local stage_name = LocalGrowableStageName(target, data.name)
            s = stage_name .. " " .. s
        end
        if type(c.growable.pausedremaining) == "number" then
            s = s .. _L" 暂停生长"
        elseif type(c.growable.targettime) == "number" then
            local left = c.growable.targettime - GLOBAL.GetTime()
            if left > 0 then
                s = s .. " " .. FmtTime(left) .. _L"后进入下一阶段"
            end
        end
        add(_L"阶段:", s, "farm", "produce")
    end
end

--【没有 childspawner/spawner 的巢】这类巢自己不记住户，是住户反过来记巢：
--  · entitytracker 的 "burrow"：裸鼹蝠记自己的裸鼹蝠丘(molebatbrain.lua:37，
--    丘是 actions.lua:3749 现挖的，本身只有 workable/lootdropper)
--  · entitytracker 的 "home"：小浣猫记小浣猫窝(kitcoonden.lua:67)、沙拉蝾螈记家
--    (fruitdragon.lua:66)
--  · homeseeker:GetHome()：通用的"我家在哪"，内容模组的自制巢常走这条
--只能反查附近已加载的住户，所以写"附近"。spider_home/hound_home/remember_home
--不收：那是尸体记的(spider.lua:562 等)，数进来会把尸体当住户。
--【开销】只扫带生命/战斗(_health/_combat 是组件自动加的标签)或小浣猫标签的实体，
--树、石头、地上物品不进结果，悬停一棵树不会把周围几百个实体过一遍。
local RESIDENT_ROLES = { "burrow", "home" }
local RESIDENT_RADIUS = 20
local RESIDENT_CANT_TAGS = { "INLIMBO", "FX", "DECOR", "player", "corpse" }
local RESIDENT_ONEOF_TAGS = { "_health", "_combat", "kitcoon" }

local function HomeResidentsText(target)
    if target.Transform == nil then return nil end
    local x, y, z = target.Transform:GetWorldPosition()
    local ents = GLOBAL.TheSim:FindEntities(x, y, z, RESIDENT_RADIUS, nil,
        RESIDENT_CANT_TAGS, RESIDENT_ONEOF_TAGS)
    local counts, order = {}, {}
    for _, ent in ipairs(ents) do
        if ent ~= target and ent.components ~= nil then
            local lives = false
            local et = ent.components.entitytracker
            if et ~= nil and type(et.entities) == "table" then
                for _, role in ipairs(RESIDENT_ROLES) do
                    local rec = et.entities[role]
                    if type(rec) == "table" and rec.inst == target then lives = true break end
                end
            end
            local hs = ent.components.homeseeker
            if not lives and hs ~= nil and hs.home == target then lives = true end
            if lives and type(ent.prefab) == "string" then
                if counts[ent.prefab] == nil then
                    counts[ent.prefab] = 0
                    table.insert(order, ent.prefab)
                end
                counts[ent.prefab] = counts[ent.prefab] + 1
            end
        end
    end
    if #order == 0 then return nil end
    table.sort(order)
    local parts = {}
    for _, prefab in ipairs(order) do
        table.insert(parts, string.format(_L"%s %d只", PrefabName(prefab), counts[prefab]))
    end
    return table.concat(parts, _L"、") .. _L"(附近)"
end

--农田与巢穴：老农田/成熟重生/巢穴/单住户/浣猫/驯服
local function Sec_NestFarm(target, player, c, add, rows, visible)

    --老农田里的作物(crop.lua:16-18 product_prefab/growthpercent；只有 plant_normal
    --用这个组件，新农场走的是 farmplantstress 那一套)。种的是什么、长到几成是
    --看这块地的全部理由，与"可采集"同档。
    --【不报剩余时间】生长速度要乘世界倍率(crop.lua:114-124 低温停长、下雨加成、
    --春季加成)，夜里除非有光源照着否则完全不长(:126-140)——按 rate 直接换算出来的
    --秒数会比实际差出很远，宁可只报进度。枯萎是挂在实体上的 withered 标签，
    --不走 witherable 组件，另报。
    if c.crop ~= nil and type(c.crop.growthpercent) == "number" then
        local cp = c.crop
        local s = type(cp.product_prefab) == "string" and PrefabName(cp.product_prefab) or _L"作物"
        if target:HasTag("withered") then
            s = s .. _L" 已枯萎(施肥恢复)"
        elseif cp.matured == true or cp.growthpercent >= 1 then
            s = s .. _L" 已成熟"
        else
            s = s .. string.format(" %.0f%%", cp.growthpercent * 100)
        end
        add(_L"庄稼:", s, "farm", "produce", ORD.VITAL)
    end

    --成熟/重新生长(pickable.lua:58/61 targettime；paused 即"生长暂停")
    --对一丛浆果/一根芦苇，"能不能采、还要多久、还能采几次"就是看它的全部理由，
    --四行同取 ORD.VITAL 排在 produce 组最前并连成一块。
    --措辞取自 Insight pickable.regrowth/regrowth_paused/cycles(chinese.lua:1079-1084)
    if c.pickable ~= nil then
        local pk = c.pickable
        --pickable.lua:536 真正的采集判定是 canbepicked 且 caninteractwith 且非 stuck，
        --缺一都采不了(月岛石果 stuck、长按互动关闭时 caninteractwith=false)。
        --pickable.lua:536 是 `canbepicked and caninteractwith and not stuck` 的真值
        --判定，写成 ~= false 会把 nil 当成可采集
        if pk.canbepicked == true and pk.caninteractwith and pk.stuck ~= true then
            add("", _L"可采集", "farm", "produce", ORD.VITAL)
        elseif pk.paused == true then
            add("", _L"生长暂停", "farm", "produce", ORD.VITAL)
        elseif pk.useexternaltimer == true then
            --发光花等走世界设置计时器的(见 WorldTimerLeft)
            local left, paused = WorldTimerLeft(target, WORLD_TIMER.PICKABLE_REGEN)
            if paused then
                add("", _L"生长暂停", "farm", "produce", ORD.VITAL)
            elseif left ~= nil and left > 0 then
                add("", FmtTime(left) .. _L"后重新生长", "farm", "produce", ORD.VITAL)
            end
        elseif type(pk.targettime) == "number" and pk.task ~= nil then
            --【v2.2.0 必须同时看 task】pickable.lua:398-411 MakeBarren(枯萎 witherable.lua:64-66
            --也走它)只 Cancel 掉 task、cycles_left=0，**不清 targettime**；targettime 只在
            --Regen(:394)里才置 nil。再生途中被晒枯/打成贫瘠的浆果丛，原版永远不会到点长回来，
            --原来这里却照 targettime 报"3分后重新生长"，下面还跟着"已枯萎"一行自相矛盾。
            --非外部计时器的每一次真实排程(:111/:157/:363/:442/:567)都同时写 task，
            --所以 task ~= nil 就是"确实在长"的判据。
            local left = pk.targettime - GLOBAL.GetTime()
            if left > 0 then
                --附上整段再生时长(pickable.lua:36 regentime；季节倍率已折进 targettime，
                --所以只作参照)，看得出这一丛刚采还是快好了。
                local total = type(pk.regentime) == "number" and pk.regentime > 0 and pk.regentime or nil
                add("", FmtTime(left) .. _L"后重新生长"
                    .. ((total ~= nil and total >= left) and (_L"(共" .. FmtTime(total) .. ")") or ""),
                    "farm", "produce", ORD.VITAL)
            end
        end
        --采到什么、几个(pickable.lua:224/227 product/numtoharvest；use_lootdropper_for_product
        --的走掉落表，报不出单一产物，不报)。浆果丛/蘑菇/芦苇各是什么、一次几个，
        --是看这一丛的核心信息之一，与状态行同档、紧随其后。
        --【数量一律写出来，包括 x1】这一行与开采产物行同名同列，而那一行是并列
        --清单；只要面板上并排出现过 x3，一个不带数字的名字就会被读成"数量不详"。
        --原版 numtoharvest > 1 的有：多汁浆果丛 3(berrybush.lua:354 SetUp 的第三参)、
        --洞穴荧光花 2/3、蓝宝石果树丛 3、远古树 3/4、发光腐烂物 2/3。
        --【n < 1 连行都不出】堆肥桶三处把 numtoharvest 设成 0(compostingbin.lua:54/
        --185/399，产物走自己的 onpickedfn)，写成"产物: xx x0"是错的，不是省略。
        if type(pk.product) == "string" and pk.product ~= "" and pk.use_lootdropper_for_product ~= true then
            local n = type(pk.numtoharvest) == "number" and pk.numtoharvest or 1
            if n >= 1 then
                add(_L"产物:", PickVerb() .. " " .. PrefabName(pk.product) .. "x" .. n,
                    "farm", "loot", ORD.VITAL)
            end
        end
        --pickable.lua:208-211/537 只有移植过的丛才计次，野生丛的 cycles 字段不生效。
        if pk.transplanted == true and type(pk.cycles_left) == "number"
            and type(pk.max_cycles) == "number" and pk.max_cycles > 0 then
            add(_L"剩余收获次数:", string.format("%d/%d", pk.cycles_left, pk.max_cycles), "farm", "produce", ORD.VITAL)
        end
    end

    --巢穴存量(childspawner.lua:55-57 childreninside/maxchildren + 巢外数量)
    --措辞参考 Insight childspawner.children="%s里 + %s外 / %s"(chinese.lua:342)
    --【补齐】前面带上子代名字(蜘蛛巢里是蜘蛛还是蜘蛛战士一眼可辨)；未满且在再生时
    --追加"再生 X后"——timetonextregen 是相对秒数、OnUpdate 每帧递减(:199)，不是
    --绝对时刻；regening 为 false(蜘蛛巢喂满/猎犬丘冬季停产)不报。稀有子代
    --(rarechild，蜗牛龟/季节猎犬)单独一行带概率，是"它还能出什么"的附加说明，
    --取 ORD.NOTE；rarechild 是函数(噩梦裂隙按阶段选)时报不出名字，不报。
    if c.childspawner ~= nil and type(c.childspawner.childreninside) == "number"
        and type(c.childspawner.maxchildren) == "number" and c.childspawner.maxchildren > 0 then
        local cs = c.childspawner
        local outside = type(cs.numchildrenoutside) == "number" and cs.numchildrenoutside or 0
        local who = type(cs.childname) == "string" and (PrefabName(cs.childname) .. " ") or ""
        local str = string.format(_L"%s%d里 + %d外 / %d", who, cs.childreninside, outside, cs.maxchildren)
        if cs.regening == true and (cs.childreninside + outside) < cs.maxchildren then
            local left, paused = nil, false
            if cs.useexternaltimer == true then
                left, paused = WorldTimerLeft(target, WORLD_TIMER.CHILDSPAWNER_REGEN)
            elseif type(cs.timetonextregen) == "number" then
                left = cs.timetonextregen
            end
            --未满且 regening 为真时计时器仍暂停，只剩一种解释：世界设置把这项关了
            --(worldsettingstimer enabled=false → IsPaused 恒真)。
            if paused then
                str = str .. _L" 再生已关闭"
            elseif left ~= nil and left > 0 then
                --带上整个再生周期(childspawner.lua:78/117-119 regenperiod，实际每次
                --还会在 ±regenvariance 里抖一下，所以是参照值不是精确分母)，
                --与采集行的"(共X)"同一副写法
                local period = cs.regenperiod
                str = str .. _L" 再生 " .. FmtTime(left) .. _L"后"
                    .. ((type(period) == "number" and period >= left)
                        and (_L"(共" .. FmtTime(period) .. ")") or "")
            end
        end
        add(_L"生物:", str, "farm", "produce")
        if type(cs.rarechild) == "string" and type(cs.rarechildchance) == "number"
            and cs.rarechildchance > 0 then
            add(_L"稀有子代:", string.format("%s %.0f%%", PrefabName(cs.rarechild), cs.rarechildchance * 100),
                "farm", "produce", ORD.NOTE)
        end
    end

    --单住户巢穴(spawner.lua)：猪屋/猪人火炬/鼹鼠洞/隐士小屋/月光洞穴的鼹蝠，以及
    --波莉·罗杰斯帽和咸狗帽。与 childspawner 的"多子代计数"不同，它只有一个 child：
    --IsOccupied() = child 是自己的子实体(在家)；child 存在但不在家 = 外出；child 为
    --nil 时若 nextspawntime 在未来(或 useexternaltimer 的外部计时)= 重生中；否则空置。
    --nextspawntime 是 GetTime 基准的绝对时刻(spawner.lua:114)。
    --【与蜘蛛巢同一副格式】行首固定写"生物:"，住户名字进值里——"生物: 猪人 在家"、
    --"生物: 兔人 30秒后重生"，跟上面 childspawner 的"生物: 蜘蛛 3里 + 1外 / 5"对齐。
    --早先把住户名当行名(猪人: 在家)，每种巢穴的标签都不一样，既排不齐，也等于把
    --"这行叫什么"绑死在原版那几种住户上；内容模组的新巢穴照样能落进这个格式里。
    if c.spawner ~= nil and type(c.spawner.childname) == "string" then
        local sp = c.spawner
        local who = PrefabName(sp.childname)
        local state
        local okc, occupied = GLOBAL.pcall(sp.IsOccupied, sp)
        if okc and occupied then
            state = _L"在家"
        elseif sp.child ~= nil and sp.child:IsValid() then
            state = _L"外出"
        else
            local left, paused = nil, false
            if sp.useexternaltimer == true then
                left, paused = WorldTimerLeft(target, WORLD_TIMER.SPAWNER_DELAY)
            elseif type(sp.nextspawntime) == "number" then
                left = sp.nextspawntime - GLOBAL.GetTime()
            end
            local okt, pending = GLOBAL.pcall(sp.IsSpawnPending, sp)
            --spawner 的世界计时器只在 enabled=false 时才会是暂停态(StartTimer 不传
            --paused)，所以 paused 就是"世界设置关掉了重生"。
            --到点但没出来：spawnoffscreen 的巢(猪人火炬等)要等实体休眠(玩家走远)
            --才放人(spawner.lua:7-18；外部计时器版 worldsettingsutil.lua:175-179 把
            --externaltimerfinished 置真后同样等休眠)。这不是空置，是"等你走开"。
            local due = sp.externaltimerfinished == true
                or (type(sp.nextspawntime) == "number" and sp.nextspawntime <= GLOBAL.GetTime())
            if paused then
                state = _L"重生已关闭"
            elseif left ~= nil and left > 0 then
                --spawner.lua:24/104 delay 是这座巢的整个重生间隔
                local period = sp.delay
                state = FmtTime(left) .. _L"后重生"
                    .. ((type(period) == "number" and period >= left)
                        and (_L"(共" .. FmtTime(period) .. ")") or "")
            elseif okt and pending then
                state = _L"重生中"
            elseif due and sp.spawnoffscreen then
                state = _L"离开后重生"
            else
                state = _L"空置"
            end
        end
        add(_L"生物:", who .. " " .. state, "farm", "produce")
    end

    --住户反查(裸鼹蝠丘等)：自带 childspawner/spawner 的巢上面已经报过，不重复。
    --物品、生物本身不是巢，跳过，省得每悬停一只怪都扫一圈。
    if c.childspawner == nil and c.spawner == nil and c.inventoryitem == nil
        and c.health == nil then
        local okr, residents = GLOBAL.pcall(HomeResidentsText, target)
        if okr and residents ~= nil then
            add(_L"生物:", residents, "farm", "produce")
        end
    end

    --空心树桩的浣猫余量(catcoonden.lua:27/82-91)。lives_left 挂在实体上，每死一只
    --浣猫减 1(OnChildKilled)，减到 0 树桩枯空：childspawner 停止再生并把 maxchildren
    --置 0——所以上面的"生物"行这时会消失——同时 delay_end 记下恢复的绝对时刻
    --(GetTime 基准，15 天加非夏季最多 5 天随机)，到点后在 OnEntityWake 里重置为
    --MAX_LIVES=9 并重新出猫。MAX_LIVES 是文件局部量，运行时读不到，所以不报分母。
    --【口径】lives_left 是"这一轮总共还能死几只"，它把当前活着的那只也算在内(初始
    --9 只、第一只已经在巢里)。玩家问的是"还能再生成几只"，所以要减掉此刻活着的
    --(巢里 + 巢外，上限 1)：9 条命、一只活着 → 还能再生成 8 只；刚被杀、再生
    --还没到点时活着的是 0，此时 lives_left 全是待生成的，数字不减。
    if type(target.lives_left) == "number" and c.childspawner ~= nil then
        if target.lives_left > 0 then
            local alive = (type(c.childspawner.childreninside) == "number"
                    and c.childspawner.childreninside or 0)
                + (type(c.childspawner.numchildrenoutside) == "number"
                    and c.childspawner.numchildrenoutside or 0)
            add(_L"可再生成浣猫:", string.format(_L"%d只", math.max(0, target.lives_left - alive)),
                "farm", "produce")
        else
            local left = type(target.delay_end) == "number"
                and (target.delay_end - GLOBAL.GetTime()) or nil
            add("", left ~= nil and left > 0
                and (_L"树桩已空，" .. FmtTime(left) .. _L"后恢复") or _L"树桩已空，即将恢复",
                "warn", "produce")
        end
    end

    --驯化/顺从(domesticatable.lua:52/56 GetObedience/GetDomestication，均为0..1)
    --措辞取自 Insight domestication="驯化: %s%%" / obedience="顺从: %s%%"(chinese.lua:517-518)
    if c.domesticatable ~= nil then
        local function DM(fn)
            if c.domesticatable[fn] == nil then return nil end
            local ok, v = GLOBAL.pcall(c.domesticatable[fn], c.domesticatable)
            return ok and type(v) == "number" and v or nil
        end
        local ob, dom = DM("GetObedience"), DM("GetDomestication")
        local parts = {}
        if dom ~= nil then table.insert(parts, string.format(_L"驯化%.0f%%", dom * 100)) end
        if ob ~= nil then
            --驯化完成后 SetMinObedience 抬升下限(domesticatable.lua:208)，顺从掉不到
            --下限以下；有下限时附注，玩家知道"这头牛不会再把我甩下来"。
            local mo = c.domesticatable.minobedience
            table.insert(parts, string.format(_L"顺从%.0f%%", ob * 100)
                .. ((type(mo) == "number" and mo > 0) and string.format(_L"(下限%.0f%%)", mo * 100) or ""))
        end
        --倾向(beefalo.lua:565-580 SetTendency)：驯化完成前按喂食/骑乘/攻击的累计值
        --实时判定并写在 inst.tendency 上，完成后锁定。官方没有给四种倾向起显示名
        --(只有台词键)，这里用社区通行叫法。占比取 tendencies 表里最大项的份额，
        --驯化前给玩家看"往哪边走、走了多远"，驯化后已锁定只报名字。
        local TENDENCY_NAMES = { DEFAULT = _L"普通", ORNERY = _L"战斗", RIDER = _L"骑乘", PUDGY = _L"宠物" }
        local tname = type(target.tendency) == "string" and TENDENCY_NAMES[target.tendency] or nil
        if tname ~= nil then
            local okd, domesticated = GLOBAL.pcall(c.domesticatable.IsDomesticated, c.domesticatable)
            local share = nil
            if not (okd and domesticated) and type(c.domesticatable.tendencies) == "table" then
                local sum, maxv = 0, 0
                for _, v in pairs(c.domesticatable.tendencies) do
                    if type(v) == "number" then
                        sum = sum + v
                        if v > maxv then maxv = v end
                    end
                end
                if sum > 0 and target.tendency ~= "DEFAULT" then share = maxv / sum end
            end
            table.insert(parts, _L"倾向" .. tname
                .. (share ~= nil and string.format("%.0f%%", share * 100) or ""))
        end
        if #parts > 0 then
            add(_L"驯服:", table.concat(parts, " "), "life", "life", ORD.BOND + 1)
        end
    end

    ----------------------------------------------------------------
end

--保鲜与腐烂倍率
local function Sec_Perish(target, player, c, add, rows, visible)
    -- 保鲜/腐烂倍率(v0.23 重写：严格对齐官方 perishable.lua:78-95 判定链)
    -- 官方是四条互斥路径 + 一个叠加项，此前只覆盖了前两条：
    --   1) preserver 组件 —— 必须调 GetPerishRateMultiplier(preserver.lua:12)，
    --      因为倍率可以是函数(FunctionOrValue)，如渔网箱按鱼种动态计算；
    --      直读 perish_rate_multiplier 字段会漏掉函数型与 0(永不腐烂)
    --   2) fridge 标签 —— 冰箱(它没有 preserver 组件)
    --   3) foodpreserver 标签 —— 厨师袋(spicepack.lua:88)
    --   4) cage 标签 —— 鸟笼(仅对小型牲畜生效)
    --   叠加: spoiler 标签 —— 暗影切斯特/某些帽子，反而加速腐烂
    ----------------------------------------------------------------
    local prate, pnote = ContainerPerishRate(target, nil)
    if prate ~= nil and prate ~= 1 then
        if prate <= 0 then
            add("", _L"永不腐烂" .. (pnote ~= nil and (" " .. pnote) or ""), "food", "food")
        elseif prate < 1 then
            add(_L"保鲜:", string.format("x%.1f", 1 / prate)
                .. (pnote ~= nil and (" " .. pnote) or ""), "food", "food")
        else
            add(_L"腐烂:", string.format(_L"加速x%.1f", prate), "warn", "food")
        end
    end

    --堆肥桶(compostingbin.lua:54-57)
    if c.compostingbin ~= nil and type(c.compostingbin.max_materials) == "number" then
        local g = type(c.compostingbin.greens) == "number" and c.compostingbin.greens or 0
        local b = type(c.compostingbin.browns) == "number" and c.compostingbin.browns or 0
        if g + b > 0 then
            add(_L"堆肥:", string.format(_L"绿%d 棕%d (%d/%d)", g, b, g + b, c.compostingbin.max_materials), "farm", "produce")
        end
    end

    --陷阱状态(trap.lua:36-40)
    if c.trap ~= nil then
        if c.trap.issprung then
            add("", _L"陷阱已触发", "warn", "produce")
        elseif c.trap.isset then
            add("", c.trap.bait ~= nil and (_L"陷阱已放置，饵:" .. PrefabName(c.trap.bait.prefab)) or _L"陷阱已放置", "warn", "produce")
        end
    end

    ----------------------------------------------------------------
end

--战斗数值：位面伤防/阵营/套装/充能/冷却/格挡/标签
local function Sec_Planar(target, player, c, add, rows, visible)
    -- 批次2：战斗数值(planardamage.lua:5 / damagetypebonus:Get经SourceModifierList:Get)
    ----------------------------------------------------------------

    --位面伤害/防御(v0.23 修正)：必须走 GetDamage/GetDefense
    --(planardamage.lua:18 = 基础值 x 外部倍率 + 外部加成)。
    --直读 basedamage/basedefense 只是基础值，附魔词条/技能树/套装/
    --壮汉加成等一切外部修正全都看不见——正是本模组最该显示的部分。
    --权威取法见官方 spdamageutil.lua:24/27。
    --【单位】位面防御是"绝对值直减"，不是百分比减伤：
    --  spdamageutil.lua:ApplySpDefense —— v = (v - def) * mult + bonus，
    --  即先从位面伤害里直接扣掉 def 点，扣光则完全免疫。故只能写绝对数值。
    --  Insight 同样只输出四舍五入后的绝对数(descriptors/planardefense.lua)，
    --  格式 chinese.lua:1094 planar_defense="位面防御: %s" + 1095 additional_defense=" (+%s额外)"。
    --【并行显示】位面伤害/防御与普通伤害/护甲是同一件事的两条通道，
    --拆成两行读者要自己配对，所以直接并进对应行。
    --【v1.4.0 挪到服务端】原先普通伤害/护甲行来自附魔、位面行来自本模组，
    --两边数据在客户端才碰头，于是合并只能在面板里做(靠 m/ms 两个随行字段
    --跨模块传递合并意图)。现在两行同出一处，合并就地完成——客户端那套
    --MERGED 表、DecodeRows 的 merge/merge_str 字段一并作废删除。
    --插在首段之后而不是甩到行尾：首段才是"普通伤害/普通减伤率"，
    --位面值紧跟着它才读得出对应关系，范围/系数/耐久这些次要项顺推到右边。
    local function MergeInto(prefixes, str)
        for _, want in ipairs(prefixes) do
            for _, r in ipairs(rows) do
                if r.p == want then
                    local head, tail = string.match(r.s, "^(%S+)(.*)$")
                    r.s = head ~= nil and (head .. " +" .. str .. tail) or (r.s .. " +" .. str)
                    return true
                end
            end
        end
        return false
    end

    --【位面与倍率的关系，官方公式核实】combat.lua:923-926：位面(spdamage)的
    --结算倍率只有 damagetypemult x pvpmultiplier——角色系数(女武神1.25)与
    --externaldamagemultipliers(辣椒/壮汉)【不】作用于位面，所以位面行不乘
    --玩家攻击修正。但位面走加算通道：攻击者自身的 planardamage(技能树等)
    --会与武器的位面相加(:874 CollectSpDamage(self.inst))，防御侧同理
    --(玩家自身 planardefense 与护甲叠加)。own_comp 就是这条通道。
    local function PlanarLine(comp, getter, base_field, label, sem, mergeprefixes, own_comp)
        --悬停者自身的同类位面值(装备之外的加算来源)
        local own = 0
        if own_comp ~= nil and own_comp[getter] ~= nil then
            local oko, ov = GLOBAL.pcall(own_comp[getter], own_comp)
            if oko and type(ov) == "number" and ov > 0 then own = ov end
        end
        if comp == nil and own <= 0 then return end
        local base, total = 0, 0
        if comp ~= nil then
            base = type(comp[base_field]) == "number" and comp[base_field] or 0
            total = base
            if comp[getter] ~= nil then
                local ok, v = GLOBAL.pcall(comp[getter], comp)
                if ok and type(v) == "number" then total = v end
            end
        end
        local combined = total + own
        if combined <= 0 and base <= 0 then return end
        --【单位"点"】同一面板里护甲行写的是百分比(附魔 hh_06_armor: "80% 420/525")，
        --位面这两行却是点数直减，不标单位极易被当成百分比误读。"点"是中文里
        --伤害/防御数值的通用量词，不是自造的游戏术语，这里补上以消除歧义。
        local val
        if own > 0 and total > 0 then
            --装备与自身两路都有：合计在前，来源拆解备查
            val = string.format(_L"%.0f点 (装备%.0f+自身%.0f)", combined, total, own)
        elseif own > 0 then
            val = string.format(_L"%.0f点 (自身)", own)
        else
            --只有装备：实际高于基础时把外部加成单列(格式对齐 Insight additional_defense)
            local extra = total - base
            if math.abs(extra) > 0.05 then
                val = string.format(_L"%.0f点 (%+.0f额外)", total, extra)
            else
                val = string.format(_L"%.0f点", total)
            end
        end
        --目标行在就并进去；不在(阿比盖尔、伯尼这类有位面防御却没有护甲行的
        --目标)才退回独立成行
        if not MergeInto(mergeprefixes, _L"位面" .. val) then
            add(label, val, sem, "combat")
        end
    end
    --自身位面只在"悬停的是可装备物品"时并入显示：悬停生物/建筑时
    --玩家自己的位面与目标无关，不该出现在目标的面板上
    local own_pd, own_pdef = nil, nil
    if c.equippable ~= nil or c.inventoryitem ~= nil then
        local pc2 = player ~= nil and player.components or nil
        own_pd = pc2 ~= nil and pc2.planardamage or nil
        own_pdef = pc2 ~= nil and pc2.planardefense or nil
    end
    PlanarLine(c.planardamage, "GetDamage", "basedamage", _L"位面伤害:", "attack",
        { _L"武器:", _L"伤害:" }, c.weapon ~= nil and own_pd or nil)
    PlanarLine(c.planardefense, "GetDefense", "basedefense", _L"位面防御:", "defense",
        { _L"护甲:" }, c.armor ~= nil and own_pdef or nil)
    --pairs 遍历顺序不稳定会让多词条物品的行序在两次刷新间跳动，先排序键
    local function SortedTags(t)
        local keys = {}
        for k in pairs(t) do table.insert(keys, tostring(k)) end
        table.sort(keys)
        return keys
    end
    if c.damagetypebonus ~= nil and type(c.damagetypebonus.tags) == "table" then
        for _, tag in ipairs(SortedTags(c.damagetypebonus.tags)) do
            local mods = c.damagetypebonus.tags[tag]
            local ok, mult = GLOBAL.pcall(function() return mods:Get() end)
            if ok and type(mult) == "number" and mult ~= 1 then
                --【这两行不带冒号】其余行都是「前缀: 值」，这里读成一句话更顺：
                --"对月亮阵营敌人 +10%伤害"。官方自己也是这么说的
                --("对暗影阵营敌人的伤害增加5%")，硬拆成"对暗影阵营: +5%伤害"
                --反而绕。前缀/值仍然分开发，配色分层不受影响。
                local desc = string.format(_L"%+.0f%%伤害", (mult - 1) * 100)
                --月光玻璃刀与月光玻璃斧会在 OnAttack 中按暗影目标动态改
                --weapon.attackwear；当前字段只代表上一次攻击，不能直接展示。
                --按官方 prefab 的同一条件，在伤害加成行补全对应磨损规则；数值
                --仍从 TUNING 读取，平衡改动会自然跟随。
                local wear = ConditionalWeaponWearDesc(target.prefab, tag)
                if wear ~= nil then desc = desc .. _L"，" .. wear end
                add(_L"对" .. (ALIGN_NAMES[tag] or tag) .. _L"敌人",
                    desc, "attack", "combat")
            end
        end
    end
    if c.damagetyperesist ~= nil and type(c.damagetyperesist.tags) == "table" then
        for _, tag in ipairs(SortedTags(c.damagetyperesist.tags)) do
            local mods = c.damagetyperesist.tags[tag]
            local ok, mult = GLOBAL.pcall(function() return mods:Get() end)
            if ok and type(mult) == "number" and mult ~= 1 then
                --同上，读成"受暗影阵营敌人 -20%伤害"
                add(_L"受" .. (ALIGN_NAMES[tag] or tag) .. _L"敌人",
                    string.format(_L"%+.0f%%伤害", (mult - 1) * 100), "defense", "combat")
            end
        end
    end
    if c.setbonus ~= nil and c.setbonus.enabled ~= nil then
        add("", c.setbonus.enabled and _L"套装加成已激活" or _L"套装加成未激活(需成套装备)", "magic", "gear", ORD.NOTE)
    end
    if c.rechargeable ~= nil and type(c.rechargeable.current) == "number"
        and type(c.rechargeable.total) == "number" and c.rechargeable.total > 0 then
        local pct = c.rechargeable.current / c.rechargeable.total
        if pct < 1 then
            --这一行只在 pct < 1 时出，用 %.0f 会把 0.996 四舍五入成"100%"，
            --出现"没充满却写满"。向下取整。
            add(_L"充能:", string.format("%d%%", math.floor(pct * 100)), "resource", "gear")
        end
    end
    --cooldown.lua:33/59 charged=false 且没有 deadline 是"还没开始计时"(骨甲未装备)，
    --不是冷却中，此时不报。
    if c.cooldown ~= nil and c.cooldown.charged ~= nil then
        if c.cooldown.charged then
            add("", _L"冷却就绪", "resource", "gear")
        elseif c.cooldown.cooldown_deadline ~= nil or c.cooldown.task ~= nil then
            local left = TaskRemaining(c.cooldown.task)
            if left == nil and type(c.cooldown.cooldown_deadline) == "number" then
                left = c.cooldown.cooldown_deadline - GLOBAL.GetTime()
            end
            local dur = c.cooldown.cooldown_duration
            add("", (left ~= nil and left > 0)
                and (FmtTime(left) .. _L"后冷却就绪"
                    .. ((type(dur) == "number" and dur >= left) and (_L"(共" .. FmtTime(dur) .. ")") or ""))
                or _L"冷却中", "resource", "gear")
        end
    end
    if c.parryweapon ~= nil and type(c.parryweapon.arc) == "number" then
        add(_L"格挡:", string.format("%.0f°", c.parryweapon.arc), "attack", "combat")
    end

    ----------------------------------------------------------------
end

--农业与生产：土壤/压力/孵化/笼中/研制/复活点
local function Sec_Farming(target, player, c, add, rows, visible)
    -- 批次3：农业与生产
    ----------------------------------------------------------------

    --耕地肥力+水分(悬停农场作物时按其所在地块; farming_manager.lua:368)
    --水分值存于 farming_manager 的局部 _moisturegrid，无公开取值API，
    --与月相同款 upvalue 提取(Insight 同做法)；失败则退化为公开的
    --IsSoilMoistAtPoint 布尔(farming_manager.lua:472)只报 湿润/干燥
    if c.farmsoildrinker ~= nil and GLOBAL.TheWorld ~= nil
        and GLOBAL.TheWorld.components ~= nil
        and GLOBAL.TheWorld.components.farming_manager ~= nil
        and target.Transform ~= nil then
        local fm = GLOBAL.TheWorld.components.farming_manager
        local x, _, z = target.Transform:GetWorldPosition()
        local ok, tx, ty = GLOBAL.pcall(function()
            return GLOBAL.TheWorld.Map:GetTileCoordsAtPoint(x, 0, z)
        end)
        if ok and tx ~= nil then
            local ok2, n1, n2, n3 = GLOBAL.pcall(fm.GetTileNutrients, fm, tx, ty)
            if ok2 and type(n1) == "number" then
                --养分官方名: 催长剂/堆肥/粪肥(STRINGS.UI.PLANTREGISTRY.NUTRIENTS, Insight同)
                add(_L"土壤养分:", string.format(_L"催长剂%d 堆肥%d 粪肥%d", n1, n2 or 0, n3 or 0), "farm", "farm")
            end
        end
        --土壤水分
        local moisture = nil
        if fm.IsSoilMoistAtPoint ~= nil then
            local okm, grid = GLOBAL.pcall(function()
                local i = 1
                while true do
                    local n, v = GLOBAL.debug.getupvalue(fm.IsSoilMoistAtPoint, i)
                    if n == nil then return nil end
                    if n == "_moisturegrid" then return v end
                    i = i + 1
                end
            end)
            if okm and grid ~= nil and grid.GetDataAtPoint ~= nil then
                local okv, v = GLOBAL.pcall(function()
                    return grid:GetDataAtPoint(GLOBAL.TheWorld.Map:GetTileCoordsAtPoint(x, 0, z))
                end)
                if okv and type(v) == "number" then
                    --值域 0~SOIL_MAX_MOISTURE_VALUE(=100，tuning.lua:5766)，本身
                    --就是百分数；不写 % 的话跟世界面板的"地面湿度%"两把尺子。
                    moisture = string.format("%.0f%%", v)
                end
            end
            if moisture == nil then
                local okb, moist = GLOBAL.pcall(fm.IsSoilMoistAtPoint, fm, x, 0, z)
                if okb then
                    moisture = moist and _L"湿润" or _L"干燥"
                end
            end
        end
        if moisture ~= nil then
            add(_L"土壤水分:", moisture, "farm", "farm")
        end
    end

    --肥料肥效(fertilizer.lua:9)
    if c.fertilizer ~= nil and type(c.fertilizer.nutrients) == "table" then
        local n = c.fertilizer.nutrients
        --mod环境白名单没有 tonumber，须走 GLOBAL
        local n1 = GLOBAL.tonumber(n[1]) or 0
        local n2 = GLOBAL.tonumber(n[2]) or 0
        local n3 = GLOBAL.tonumber(n[3]) or 0
        if n1 + n2 + n3 > 0 then
            add(_L"肥效:", string.format(_L"催长剂+%d 堆肥+%d 粪肥+%d", n1, n2, n3), "farm", "farm")
        end
    end

    --作物压力分成两件事显示：等级是已经记入生长检查点的累计结果；来源是
    --七项检测函数在此刻的实际结果。不能拿 stress_points 充当当前压力来源。
    if c.farmplantstress ~= nil then
        local level, sources, count, level_stressed = FarmStressInfo(c.farmplantstress, target)
        add(_L"压力等级:", level, level_stressed and "warn" or "farm", "farm")
        add(_L"压力来源:", sources, count > 0 and "warn" or "farm", "farm")
    end

    --枯萎(witherable.lua:20)
    if c.witherable ~= nil and c.witherable.withered == true then
        add("", _L"已枯萎(施肥恢复)", "life", "life", ORD.MOVE + 1)
    end

    --孵化(hatchable.lua:4-7)
    if c.hatchable ~= nil and type(c.hatchable.progress) == "number" then
        local h = c.hatchable
        local total = (h.state == "unhatched") and h.cracktime or h.hatchtime
        --【v1.5.0 修正】完成态叫 "hatch" 不是 "hatched"(hatchable.lua:78/181)，
        --另有失败态 "dead"——两者都不该再显示进度条
        if type(total) == "number" and total > 0
            and h.state ~= "hatch" and h.state ~= "dead" then
            --向下取整：%.0f 会把 0.996 写成"100%"，而这时候还没孵出来
            add(_L"孵化:", string.format("%d%%", math.floor(math.min(1, h.progress / total) * 100)),
                "farm", "produce")
        end
    end

    --笼中占用(鸟笼等; occupiable.lua)
    if c.occupiable ~= nil and c.occupiable.occupant ~= nil
        and c.occupiable.occupant.prefab ~= nil then
        add(_L"笼中:", PrefabName(c.occupiable.occupant.prefab), "farm", "produce")
        --饿死倒计时：笼中鸟的 perishable 到 0 就饿死(birdcage.lua occupiable
        --onperishfn=OnBirdStarve，喂食 SetPercent(1) 重置)。这条挂在占用物身上，
        --玩家悬停的是笼子，核心的腐烂行读的是笼子自己的组件，读不到——所以在
        --这里穿过 occupant 单独取。
        --【必须换算速率】笼子是 cage、鸟是 small_livestock，perishable.lua:74-90
        --对这对组合套 TUNING.PERISH_CAGE_MULT = 0.25，冬夏温度也另有倍率。
        --直接报 perishremainingtime 会把 20 天说成 5 天(v2.1.3 第一版的错)。
        --CurrentPerishRate 已经走了 occupier:GetOwner() → ContainerPerishRate
        --→ cage 这条路，把占用物本身喂给它即可。
        local occupant = c.occupiable.occupant
        local oc = occupant.components
        local perish = type(oc) == "table" and oc.perishable or nil
        if perish ~= nil and type(perish.perishremainingtime) == "number"
            and perish.perishremainingtime > 0 then
            --【分组必须跟"笼中"一致】面板不按代码顺序显示，而是先按分组
            --(GROUP_RANK: food=3 < produce=5)再按组内 order、最后按产出序号。
            --早先给了 food 组，这一行就会被排到"笼中"上面、中间还隔着别的行。
            --放同一个 produce 组后，两行 order 相同、又是连续产出，_seq 保证
            --"距离饿死"紧跟在"笼中: 某鸟"下面，读起来是一个整体。
            local text
            if perish.updatetask == nil then
                text = FmtTime(perish.perishremainingtime) .. _L"（已暂停）"
            else
                local rate = CurrentPerishRate(occupant)
                text = (type(rate) == "number" and rate > 0)
                    and FmtTime(perish.perishremainingtime / rate)
                    or _L"当前不会饿死"
            end
            add(_L"距离饿死:", text, "farm", "produce")
        end
    end

    --疯狂科学实验室(madsciencelab.lua:23-35)：task 只是当前阶段的计时，总剩余
    --= 当前阶段剩余 + 后续各阶段 stages[i].time。
    if c.madsciencelab ~= nil and c.madsciencelab.task ~= nil then
        local left = TaskRemaining(c.madsciencelab.task)
        local ml = c.madsciencelab
        if left ~= nil and type(ml.stages) == "table" and type(ml.stage) == "number" then
            for i = ml.stage + 1, #ml.stages do
                local st = ml.stages[i]
                if type(st) == "table" and type(st.time) == "number" then
                    left = left + st.time
                end
            end
        end
        local pname = c.madsciencelab.product ~= nil and PrefabName(c.madsciencelab.product) or _L"药剂"
        add(_L"研制:", pname .. (left ~= nil and (" " .. FmtTime(left) .. _L"后完成") or _L" 进行中"), "farm", "produce")
    end

    --复活绑定(试金石/肉雕像; attuner.lua:13 以请求玩家判定)
    if c.attunable ~= nil and player ~= nil
        and player.components ~= nil and player.components.attuner ~= nil then
        local ok, attuned = GLOBAL.pcall(player.components.attuner.IsAttunedTo,
            player.components.attuner, target)
        if ok then
            add("", attuned and _L"复活点已绑定(你)" or _L"复活点未绑定",
                attuned and "magic" or "warn", "world")
        end
    end

    ----------------------------------------------------------------
end

--新版本内容：好感度/建造材料/喷发/计时器/温泉
local function Sec_NewBuild(target, player, c, add, rows, visible)
    -- 新版本内容(build 739495 核实)
    ----------------------------------------------------------------

    --好感度(寄居蟹奶奶等; friendlevels.lua:83/87)
    if c.friendlevels ~= nil and c.friendlevels.GetLevel ~= nil
        and c.friendlevels.GetMaxLevel ~= nil then
        local ok, lv = GLOBAL.pcall(c.friendlevels.GetLevel, c.friendlevels)
        local ok2, mx = GLOBAL.pcall(c.friendlevels.GetMaxLevel, c.friendlevels)
        if ok and ok2 and type(lv) == "number" and type(mx) == "number" and mx > 0 then
            --Insight: friendlevel = "友善等级: %s / %s"
            add(_L"友善等级:", string.format("%d/%d", lv, mx), "life", "life", ORD.BOND + 2)
        end
    end

    --建造材料进度(奶奶小屋升级/温泉/月岛拱门等; constructionsite.lua:195
    -- GetMaterialCount + 全局 CONSTRUCTION_PLANS(recipes.lua:1522)——
    -- 新版已是干净API，此前搁置的建造站信息就此补上)
    if c.constructionsite ~= nil and c.constructionsite.GetMaterialCount ~= nil
        and type(GLOBAL.CONSTRUCTION_PLANS) == "table" then
        local plan = GLOBAL.CONSTRUCTION_PLANS[target.prefab]
        if type(plan) == "table" and #plan > 0 then
            local parts = {}
            local done = true
            for _, pi in ipairs(plan) do
                if type(pi) == "table" and pi.type ~= nil and type(pi.amount) == "number" then
                    local ok, have = GLOBAL.pcall(c.constructionsite.GetMaterialCount,
                        c.constructionsite, pi.type)
                    have = (ok and type(have) == "number") and have or 0
                    if have < pi.amount then done = false end
                    table.insert(parts, string.format("%s%d/%d",
                        PrefabName(pi.type), have, pi.amount))
                end
            end
            if #parts > 0 then
                add(_L"建造材料:", table.concat(parts, " ") .. (done and _L" (已齐)" or ""), "farm", "world")
            end
        end
    end

    --暂停中的计时器不会重算剩余时间：timer.lua:88-95 的 GetTimeLeft 只在
    --未暂停时才用 end_time - GetTime()，暂停时原样返回冻结值，而那个值仍然
    --大于 0，光看返回值区分不出"在倒计时"和"停在那儿"。所以凡是要说"X后"的
    --地方都得先问一句 IsPaused，否则就是把一个不动的数字当倒计时报出去。
    local function TimerPaused(name)
        if c.timer.IsPaused == nil then return false end
        local ok, paused = GLOBAL.pcall(c.timer.IsPaused, c.timer, name)
        return ok and paused == true
    end

    --地热喷气孔(cave_vents.lua: timer组件 spew_hot_air/spew_miasma 喷发倒计时)
    --【暂停】cave_vents.lua:347-357 只在实体休眠(离屏)时暂停，玩家悬停得到的
    --一定是醒着的，实测碰不到；这里照样判一下，免得以后改动踩空。
    if c.timer ~= nil and c.timer.GetTimeLeft ~= nil then
        for name, label in pairs(SPEW_NAMES) do
            local ok, left = GLOBAL.pcall(c.timer.GetTimeLeft, c.timer, name)
            if ok and type(left) == "number" and left > 0 and not TimerPaused(name) then
                add(_L"喷发:", string.format(_L"%s %s后", label, FmtTime(left)), "warn", "world")
            end
        end
    end

    --通用计时器兜底(见文件级 TIMER_NAMES/TIMER_SKIP 的说明)。
    --【次序必须稳定】timer.timers 是哈希表，pairs 的遍历顺序在 Lua 里不确定，
    --不排序的话同一个实体两帧之间条目会换位置，面板看着在抖。
    if c.timer ~= nil and type(c.timer.timers) == "table" and c.timer.GetTimeLeft ~= nil then
        --【名字尾部的数字要剥掉再查】原版有一批计时器名是拼出来的：
        --crabking.lua:1198 StartTimer("claw_regen_delay"..armpos) 真实名字是
        --claw_regen_delay1..N，beequeenhive 的 hivegrowth1/2、moonbase 的
        --mooncharge2/3、yots_snakeshrine 的 sound1/2 同理。按全名精确查，
        --这些永远查不到，于是整条被丢掉——明明是核实过的计时器。
        --先查全名(保留特意区分的条目)，再查剥掉尾数的，两次都不中才算没名字。
        local function base(name)
            return (string.gsub(name, "%d+$", ""))
        end
        local function label_of(name)
            return TIMER_NAMES[name] or TIMER_NAMES[base(name)]
        end
        local names = {}
        for name in pairs(c.timer.timers) do
            if type(name) == "string"
                and not TIMER_SKIP[name] and not TIMER_SKIP[base(name)]
                --AI 内部冷却一律不报：原版以 _cd/_cooldown 结尾的有几十种。
                --【v759671 起 "cd" 也算】新 Boss 与跟着改的老怪物把冷却直接写成
                --xxxcd、不带下划线：rocky_boss/rocky 的 bouldercd、dashcd，
                --bat_boss/bat 的 chompcd、howlcd，shrouden 的 opticblastcd/portalcd/
                --teleportcd。只认 _cd 的话，悬停石虾、蝙蝠都会多出一行无名秒数。
                --全原版以 cd 结尾的计时器就这 7 个，全是技能冷却，没有误杀。
                and not string.find(name, "cd$") and not string.find(name, "_cooldown$") then
                table.insert(names, name)
            end
        end
        --【次序】timers 是哈希表，pairs 次序不定，不排就会两帧之间抖。
        --认识的排前面：只留 TIMER_MAX 条，否则唯一有名字的那条会被无名的挤掉
        --(蜂后巢上有 firsthivegrowth/hivegrowth/hivegrowth1/hivegrowth2/
        --shorthivegrowth/hiveregen 六个，beequeenhive.lua:117/120/365/380/561
        --与 218/229)。认识的之间按显示名排(玩家看到的就是它)，同名(多条共用
        --"消失")或同为无名时按 id 兜底——id 唯一，保证是全序，
        --table.sort 不会报 invalid order function。
        table.sort(names, function(a, b)
            local la, lb = label_of(a), label_of(b)
            if (la ~= nil) ~= (lb ~= nil) then return la ~= nil end
            if la ~= nil and la ~= lb then return la < lb end
            return a < b
        end)
        local shown = 0
        for _, name in ipairs(names) do
            if shown >= TIMER_MAX then break end
            local ok, left = GLOBAL.pcall(c.timer.GetTimeLeft, c.timer, name)
            if ok and type(left) == "number" and left == left and left > 0 then
                shown = shown + 1
                --暂停的照报但要注明：dustmothden.lua:42 没蛾子修时暂停 repair、
                --rabbit.lua:143 兔子进物品栏时暂停 forcenightmare——不注明就是
                --把一个永远不动的数字当倒计时。
                --名字自己就是前缀；没名字就只出时间(p="" 是面板约定的"值本身
                --已是完整一条"，见本文件 add 定义前的【行的两种形式】)。
                local label = label_of(name)
                --【玩家身上的无名计时器一律不报】无名兜底的本意是"至少答得上
                --这东西还有多久"，对世界实体成立；对玩家角色不成立。
                --【原来这里写"原版在玩家身上一个 timer 都不挂"，是错的】那次只
                --按字面量 grep 了 StartTimer("...")，漏掉常量拼名的写法。原版至少
                --有 5 条挂在玩家身上：wx78.lua:139/259/487 的 chargeregenupdate /
                --moisturetrackingupdate / hungerdraintick、wx78_common.lua:424 的
                --heatsteam_tick、ipecacsyrup.lua:71 的 pooptick——全是内部 tick，
                --已进 TIMER_SKIP。剩下还能漏到这里的，才是内容模组的内部记账；
                --玩家看到的是一行光秃秃的
                --"5秒"，不知道是什么、也没法处置，正是这张表开头写的
                --"报一个玩家看不懂的东西才是坏"。核实过名字的照常显示。
                --HasTag 用 pcall 包：兜底跑在任意目标上，不假定它一定是实体。
                local okp, isplayer = GLOBAL.pcall(target.HasTag, target, "player")
                if label == nil and okp and isplayer then
                    --挡掉归挡掉，但要留得下线索：开了诊断日志时把 id 报出来，
                    --每个 id 一辈子只报一次。这样"玩家面板上冒出一行看不懂的
                    --倒计时"以后永远是一条可查的日志，而不是又一次靠猜。
                    --(DLOGP 定义在本函数之后，够不着，直接用 print。)
                    if (GLOBAL.TUNING.IPDST or {}).debuglog
                        and not logged_player_timers[name] then
                        logged_player_timers[name] = true
                        GLOBAL.print(string.format(
                            "[IPDST诊断|服务端] 玩家身上的无名计时器: %s (已隐藏，来自某个内容模组)",
                            tostring(name)))
                    end
                else
                add(label ~= nil and (label .. ":") or "",
                    FmtTime(left) .. (TimerPaused(name) and _L"(暂停)" or ""),
                    "resource", "produce", ORD.NOTE)
                end
            end
        end
        --技能冷却：上面挡掉的 cd/_cooldown 里，是招式的收成一行(见 COOLDOWN_NAMES)
        --只对 Boss：按游戏自己的 epic 标签判(Boss 血条/Boss 音乐用的同一个)。
        --石虾、蝙蝠、伯尼这类普通生物不出这一行。
        local okb, isboss = GLOBAL.pcall(target.HasTag, target, "epic")
        local cdrow = okb and isboss and CooldownRow(c.timer, target.prefab) or nil
        --分组 cooldown：由客户端分组开关「Boss技能冷却」过滤，两个预设下都关，
        --只在「自定义」里打开(见 modmain 的 PRESETS 与 modinfo 的 ipdst_g_cooldown)
        if cdrow ~= nil then add(_L"技能冷却:", cdrow, "attack", "cooldown") end
    end

    --温泉泡澡(hermithotspring; bathingpool.lua 占用者)
    if c.bathingpool ~= nil and type(c.bathingpool.occupants) == "table" then
        local n = 0
        for _ in pairs(c.bathingpool.occupants) do n = n + 1 end
        if n > 0 then
            local mx = type(c.bathingpool.maxoccupants) == "number"
                and ("/" .. c.bathingpool.maxoccupants) or ""
            add(_L"泡澡中:", string.format("%d%s", n, mx), "life", "world")
        end
    end

    ----------------------------------------------------------------
end

--对外接口与实体自述
local function Sec_External(target, player, c, add, rows, visible)
    -- 对外接口：第三方注册的实体行提供者(modmain 的 GLOBAL.IPDST_API)
    -- 逐个 pcall 隔离——第三方出错只丢自己的行，面板其余不受影响
    ----------------------------------------------------------------
    --【为什么另给一个 ext_add 而不是把内部 add 直接递出去】
    --内部 add 是实现细节，签名要跟着重构走；对外的这一个是契约，
    --多一个 opts 参数(head/tail/late 排序标志)，且不会因内部改动而变。
    --注册制(IPDST_API)与实体自述(ipdst_describe)共用它，两条路只有一份契约。
    local function ext_add(prefix, str, color, group, opts)
        if str == nil or str == ""
            or (type(group) == "string" and visible[group] == false) then return end
        local row = { p = tostring(prefix or ""), s = tostring(str),
                      c = color, g = type(group) == "string" and group or nil }
        if type(opts) == "table" then
            row.h = opts.head == true or nil
            row.t = opts.tail == true or nil
            row.l = opts.late == true or nil
            row.o = type(opts.order) == "number" and opts.order or nil
        end
        table.insert(rows, row)
    end

    local api = GLOBAL.IPDST_API
    if api ~= nil and type(api._entity) == "table" then
        for _, provider in ipairs(api._entity) do
            provider.guard(provider.fn, target, player, ext_add)
        end
    end

    ----------------------------------------------------------------
    -- 实体自述：prefab 上挂一个 ipdst_describe 函数就能加行
    --
    -- 【为什么除了 IPDST_API 还要这个】Register 那套要求第三方知道我们的注册
    -- 协议、在自己的 modmain 里找时机调用；而内容模组最自然的写法是
    -- AddPrefabPostInit 里给自己的 prefab 挂个函数。契约就一句话：
    --     inst.ipdst_describe = function(inst, player, add) add("名称:", "值", "life", "produce") end
    -- add 与 IPDST_API 的那个是同一个(prefix, str, color, group, opts)，分组
    -- 开关、颜色解析、排序标志全部照走，不另开一套。
    -- 【与 Register 的取舍】这条路径整条共用一个熔断器、且限行数——出错只能整条
    -- 停，要精细隔离就去用 Register。行数上限只截断，不报错。
    ----------------------------------------------------------------
    if type(target.ipdst_describe) == "function" then
        local added = 0
        local function capped_add(prefix, str, color, group, opts)
            if added >= DESCRIBE_MAX_ROWS then return end
            local before = #rows
            ext_add(prefix, str, color, group, opts)
            if #rows > before then added = added + 1 end
        end
        DESCRIBE_BREAKER(target.ipdst_describe, target, player, capped_add)
    end

end

-- luacheck: pop

--分节表。次序即产出次序：同一分组内 ORD 相同的行按这里的先后排。
local COLLECT_SECTIONS = {
    { "Vitals", Sec_Vitals },
    { "Gear", Sec_Gear },
    --特性紧跟装备数值：它讲的是同一件东西。ORD.NOTE 保证它排在本组常规行之后，
    --这里的先后只决定它与同为 ORD.NOTE 的「睡眠:」谁在前(睡眠在前)。
    { "Trait", Sec_Trait },
    { "Food", Sec_Food },
    { "Common1", Sec_Common1 },
    { "Common2", Sec_Common2 },
    { "CharSpec", Sec_CharSpec },
    { "StateProd", Sec_StateProd },
    { "NestFarm", Sec_NestFarm },
    { "Perish", Sec_Perish },
    { "Planar", Sec_Planar },
    { "Farming", Sec_Farming },
    { "NewBuild", Sec_NewBuild },
    { "External", Sec_External },
}

--每节的上报名。只进日志，不上屏。
for i = 1, #COLLECT_SECTIONS do
    COLLECT_SECTIONS[i][3] = _L"采集:" .. COLLECT_SECTIONS[i][1]
end

----------------------------------------------------------------
-- 描述行：只读，不"检查"
--
-- 【为什么不能直接调 inspectable:GetDescription】那是"玩家按了检查"时才走的入口，
-- 有模组把检查当开关、把副作用写在里面——《为爽而虐重制版》的木人桩检查一次
-- 切换一次伤害显示(role/combat.lua:280-290)、温度计检查一次往聊天播报一次季节
-- 温度(weather/seasons.lua:452-456)，玩家反馈还有检查切换大视野的道具。面板每个
-- 刷新周期都要采一次描述，等于每秒替玩家按一次检查：悬停不动就来回触发。
--
-- 【做法】照抄原版 Inspectable:GetDescription / GetStatus(components/inspectable.lua)
-- 的逻辑，但三个钩子(getspecialdescription / descriptionfn / getstatus)只调游戏
-- 自带脚本里定义的；模组定义的一律跳过，退回原版的描述查表(stringutil GetDescription)。
-- 实例上被整个替换掉的 GetDescription 方法(上面那几处的写法)根本不经过——我们
-- 不调它。原版 GetStatus 里记"被检查过"的 ProfileStatsSet 也不做：那也是检查的副作用。
-- 【代价】模组物品的动态描述(descriptionfn 现算的那种)换成它在 STRINGS 里的
-- 静态描述；玩家名字的填充、看不见时说"太黑了"、阴燃中另说一句这些原版行为照旧。
----------------------------------------------------------------
--IsModFn 定义在文件前部(耐久次数也要用)
local function GameHook(fn)
    if type(fn) == "function" and not IsModFn(fn) then return fn end
    return nil
end

--原版 Inspectable:GetStatus，去掉 ProfileStatsSet，模组的 getstatus 不调
local function QuietStatus(insp, viewer)
    local inst = insp.inst
    if inst == viewer then return nil end
    local gs = GameHook(insp.getstatus)
    if gs ~= nil then
        local ok, s = GLOBAL.pcall(gs, inst, viewer)
        if ok and s then return s end
    end
    local c = inst.components
    local function Is(comp, method)
        local o = c[comp]
        if o == nil or o[method] == nil then return false end
        local ok, v = GLOBAL.pcall(o[method], o)
        return ok and v and true or false
    end
    if Is("health", "IsDead") then return "DEAD" end
    if Is("sleeper", "IsAsleep") then return "SLEEPING" end
    if Is("burnable", "IsBurning") then return "BURNING" end
    if c.diseaseable ~= nil then
        if Is("diseaseable", "IsDiseased") then return "DISEASED" end
        if Is("diseaseable", "IsBecomingDiseased") then return "DISEASING" end
    end
    if c.pickable ~= nil then
        if Is("witherable", "IsWithered") then return "WITHERED" end
        if Is("pickable", "IsBarren") then return "BARREN" end
        if c.pickable.CanBePicked ~= nil and not Is("pickable", "CanBePicked") then return "PICKED" end
    end
    if Is("inventoryitem", "IsHeld") then return "HELD" end
    if Is("occupiable", "IsOccupied") then return "OCCUPIED" end
    if inst.HasTag ~= nil and inst:HasTag("burnt") then return "BURNT" end
    return nil
end

--原版 Inspectable:GetDescription，钩子只调游戏自带的
local function QuietDescription(insp, viewer)
    local inst = insp.inst
    if inst == viewer then return nil end
    if GLOBAL.CanEntitySeeTarget ~= nil and not GLOBAL.CanEntitySeeTarget(viewer, inst) then
        local inv = inst.components.inventoryitem
        local owner = inv ~= nil and inv.owner or nil
        if not (owner ~= nil and owner:HasTag("pocketdimension_container")
                and owner.components.container ~= nil
                and owner.components.container:IsOpenedBy(viewer)) then
            return GLOBAL.GetString(viewer, "DESCRIBE_TOODARK")
        end
    end
    local desc = nil
    local special, descfn = GameHook(insp.getspecialdescription), GameHook(insp.descriptionfn)
    if special ~= nil then
        local ok, v = GLOBAL.pcall(special, inst, viewer)
        desc = ok and v or nil
    elseif descfn ~= nil then
        local ok, v = GLOBAL.pcall(descfn, inst, viewer)
        desc = ok and v or nil
    elseif insp.getspecialdescription == nil and insp.descriptionfn == nil then
        --静态描述(只认字符串；被跳过的模组钩子不落到这里，统一走下面的查表)
        desc = type(insp.description) == "string" and insp.description or nil
    end
    if desc == nil or viewer:HasTag("playerghost") or viewer:HasTag("mime") then
        return GLOBAL.GetDescription(viewer, inst, QuietStatus(insp, viewer))
    end
    local burnable = inst.components.burnable
    if burnable ~= nil and burnable.IsSmoldering ~= nil and burnable:IsSmoldering() then
        return GLOBAL.GetString(viewer, "DESCRIBE_SMOLDERING")
    end
    return desc
end

local function Collect(target, player)
    local rows = {}
    local c = target.components or {}
    local visible = GLOBAL.TUNING.IPDST ~= nil and GLOBAL.TUNING.IPDST.show or {}

    --每一行都必须带上"语义色(c)"与"所属分组(g)"：
    --  c 决定颜色(见 ipdst_style 的 PALETTE)，g 决定它受哪个显示开关控制。
    --  两者都不给默认值兜底成"随便显示"——漏标会在测试里被抓出来。
    --ord：组内次序(小在上)，省略即默认档 ORD.NORMAL。
    --【为什么需要它】同组内此前只按"产出先后"排，而产出顺序是按采集逻辑
    --分块的历史产物，不是阅读优先级——淘气值恰好排在理智/体温/潮湿之前，
    --把核心数值挤下去了。次序在产出点显式声明，不会与显示层失同步。
    --【行的两种形式】p 非空 → "名称: 值"，用于值本身不成句的数据(数字/分数/时间/
    --名字/清单)，以及少数刻意强调的条目(特性/提示/描述/效果)。p 为空串 → 面板
    --单独排一行、与带前缀行同列起笔(ipdst_panel.lua EmitExtra)，用于值已是完整陈述的行
    --("睡眠中"、"可扩容"、"可种植海芽")——给整句再配个名字只是重复，必要的主语
    --直接写进句子里。判据是语法而不是话题，新增行照此二选一即可。
    local function add(p, s, sem, group, ord)
        if s ~= nil and s ~= "" and visible[group] ~= false then
            table.insert(rows, { p = p, s = tostring(s), c = sem, g = group,
                                 o = type(ord) == "number" and ord or nil })
        end
    end

    --描述(stringutil.lua:364 GetDescription，即"检查"时角色说的那句话)。
    --固定排在补充信息第一条：它是对"这是个什么东西"的整句说明，夹在一串
    --数值中间读起来是断的。h=true 由客户端面板提到最前(见 ipdst_panel 的 SortRows)。
    --【为什么不用附魔的 hh_01_text】它在发之前先 SubStringUTF8(desc,1,20).."..."
    --(hh_rpc.lua:527-531)——超过20字一律截断，长描述只剩半句。这里发完整句。
    --【必须走组件那套逻辑(QuietDescription 照抄的就是它)，不能直接调全局 GetDescription】
    --全局那个只负责查表，返回的是**没填过占位符的模板**。悬停玩家时模板是
    --"你好，%s！"这类(chinese_s.po 的 CHARACTERS.*.DESCRIBE.PLAYER.*)，
    --真正把名字填进去的是 player_common.lua:167-174 挂在
    --inspectable.getspecialdescription 上的那个函数(string.format(模板, 显示名))。
    --绕过组件直接查表，玩家的描述里就会原样冒出一个 %s。
    --组件入口还顺带处理了：看自己不给描述、看不见时说"太黑了"、阴燃中另说一句。
    --【看自己不出描述】inspectable:GetDescription 对本人刻意返回 nil
    --(inspectable.lua:54-55)，下面的全局 GetDescription 兜底查不到 DESCRIBE.<角色>
    --只会掉到 DESCRIBE_GENERIC("那是个……东西")，等于对着自己胡说。
    if player ~= nil and target ~= player then
        local desc = nil
        --不调 c.inspectable:GetDescription：那会触发别的模组挂在"检查"上的副作用，
        --见上面 QuietDescription 的说明
        if c.inspectable ~= nil then
            local oki, v = GLOBAL.pcall(QuietDescription, c.inspectable, player)
            if oki and type(v) == "string" then desc = v end
        end
        if desc == nil then
            local okd, v = GLOBAL.pcall(GLOBAL.GetDescription, player, target)
            if okd and type(v) == "string" then desc = v end
        end
        --兜底：万一还有别的路径漏出模板(别的模组自己写的 descriptionfn)，
        --按官方的做法把显示名填进去，绝不把 %s 摆给玩家看
        if type(desc) == "string" and desc:find("%%s") ~= nil then
            local nm = U.EntityName(target)
            local okf, v = GLOBAL.pcall(string.format, desc, nm, nm, nm)
            desc = okf and v or nil
        end
        if type(desc) == "string" and desc ~= "" then
            --【必须确认真的插进去了再改它】add 会被分组开关挡掉(见上面 add 的
            --定义)。描述是 Collect 里第一次 add，玩家在"自定义"预设里关掉
            --「描述」分组时 rows 仍是空表，rows[#rows] 就是 rows[0] = nil，
            --下一句直接抛"attempt to index a nil value"——那是必崩，不是偶发。
            local before = #rows
            add(_L"描述:", desc, "neutral", "desc")
            if #rows > before then rows[#rows].h = true end
        end
    end


    ----------------------------------------------------------------
    -- 分节执行
    --
    -- 【为什么每节各自兜住】拆之前整个采集是一个函数，任何一行抛异常，外层
    -- DIAG.Guard 接住之后这次采集就整个作废——玩家看到的是"面板一片空白"，
    -- 而不是"少了一行"。别的模组把某个冷门组件的字段改成了别的类型，就足以
    -- 让整块面板消失。分节之后一节出错只丢这一节，其余照出；出错那一节在抛
    -- 之前已经 add 进去的行也照样留着（rows 是同一张表）。
    --
    -- 【为什么用 Guard 而不是 MakeBreaker】熔断器是给"每帧执行、坏了就一直坏"
    -- 的入口准备的：连续失败到上限就在本局永久停用。采集不是那种入口——它是
    -- 按请求跑的（最快也就每秒一次），而且失败与否取决于悬停的是哪个实体。
    -- 用熔断器的话，对着一个有问题的实体连刷二十次，就会把这一节对**所有**
    -- 实体永久关掉，比原来的行为更糟。Guard 只报不停：日志由 DIAG.Report 去重
    -- （同一条异常只详报一次，之后只计数），不会刷屏。
    ----------------------------------------------------------------
    for i = 1, #COLLECT_SECTIONS do
        local sec = COLLECT_SECTIONS[i]
        DIAG.Guard(sec[3], sec[2], target, player, c, add, rows, visible)
    end

    return rows
end

----------------------------------------------------------------
-- RPC
----------------------------------------------------------------
--诊断日志(ipdst_debuglog 配置开启时生效)。
--服务端诊断行经 dbg RPC 回传给请求方——带洞穴时服务器是独立进程，
--其日志(server_log.txt)用户不易查看；回传后客户端日志(Ctrl+L)一屏看全链路
U.RegisterRPC(AddClientModRPCHandler, DIAG, "IPDST_PANEL", "dbg", function(msg)
    if type(msg) == "string" then
        print(_L"[IPDST诊断|服务端] " .. msg)
    end
end)

local function DLOG(fmt, ...)
    if GLOBAL.TUNING.IPDST ~= nil and GLOBAL.TUNING.IPDST.debuglog then
        print(_L"[IPDST诊断] " .. string.format(fmt, ...))
    end
end

--带回传的服务端诊断(有明确请求方时)
local function DLOGP(player, fmt, ...)
    if GLOBAL.TUNING.IPDST ~= nil and GLOBAL.TUNING.IPDST.debuglog then
        local msg = string.format(fmt, ...)
        print(_L"[IPDST诊断] " .. msg)
        if player ~= nil and player.userid ~= nil then
            GLOBAL.pcall(function()
                SendModRPCToClient(GetClientModRPC("IPDST_PANEL", "dbg"), player.userid, msg)
            end)
        end
    end
end

--client_guid：客户端实体GUID回显令牌。GUID是进程本地编号，带洞穴时
--服务端与客户端对同一实体的GUID不同(实测 103890 vs 117584)，服务端
--绝不能用自己的GUID标记应答，必须原样回显客户端令牌
U.RegisterRPC(AddModRPCHandler, DIAG, "IPDST_PANEL", "ent_req", function(player, target, client_guid, want_full)
    --【TheWorld 必须判空】与 ipdst_worldinfo.lua 的 world_req 同一个坑：回滚/重生成
    --世界的那几帧里世界实体已被移除，而 RPC 队列跟 sim 无关照样派发，裸取
    --GLOBAL.TheWorld.ismastersim 会抛"index a nil value"。当时只补了 world_req，
    --这个入口漏了(hunttrail 那个入口本来就判了)。
    local world = GLOBAL.TheWorld
    if world == nil or not world.ismastersim then
        return
    end
    if player == nil or not player:IsValid() then
        DLOG(_L"服务端: 拒绝(玩家无效)")
        return
    end
    --【必须先判 type 再取字段】RPC 的实参完全由发送方决定，引擎不做任何类型
    --校验(networkclientrpc.lua:1896-1926 只检查 sender 是不是 table，data 原样
    --入队)。改造客户端发一个数字当 target，`target.IsValid` 就是
    --"attempt to index local 'target' (a number value)"——在 RPC 派发里抛，
    --等于谁都能定向把服务器搞崩。
    if type(target) ~= "table" or target.IsValid == nil or not target:IsValid() then
        DLOGP(player, _L"服务端: 拒绝(目标实体无效/未送达)")
        return
    end
    --距离守卫只适用于世界实体。物品入包时 Transform 被重置到原点
    --(inventoryitem.lua:343 SetPosition(0,0,0))，对背包/箱子里的物品做
    --距离判定会把它们全部误拒(玩家几乎不可能在原点附近)
    --【距离要用 pcall 算】GetDistanceSqToInst 在 assert 之后无条件执行
    --inst.Transform:GetWorldPosition()(entityscript.lua:1399-1403)，而"有网络
    --ID 却没有 Transform"的实体是存在的：TheWorld.net 就是一个
    --(world_network.lua:40-49 只有 AddShardClient/AddNetwork)，每个客户端手里
    --都有它的引用，components 是空表、IsValid() 为真，一路能走到这儿。
    --顺手只算一次，原来超距日志里又算了一遍。
    if target.components ~= nil and target.components.inventoryitem == nil
        and player.GetDistanceSqToInst ~= nil then
        local okd, dsq = GLOBAL.pcall(player.GetDistanceSqToInst, player, target)
        if okd and type(dsq) == "number" and dsq > MAX_DISTANCE_SQ then
            if GLOBAL.TUNING.IPDST ~= nil and GLOBAL.TUNING.IPDST.debuglog then
                DLOGP(player, _L"服务端: 拒绝(超距) %s 距离=%s(上限%s)",
                    tostring(target.prefab), FmtTiles(math.sqrt(dsq)),
                    FmtTiles(math.sqrt(MAX_DISTANCE_SQ)))
            end
            return
        end
    end
    local now = GLOBAL.GetTime()
    --节流必须按"目标"算，不能按"玩家"算。
    --【原来的 bug】只看 player._ipdst_ent_last：鼠标从 A 移到 B 时客户端会立刻
    --为 B 发一次请求，但因为刚刚才为 A 请求过(<0.3秒)，这一次被服务端静默丢弃；
    --而客户端已经把 last_req 记成了当前时间，要等满一个刷新间隔(默认1秒)才重发
    --——于是每换一个目标都要等 1 秒多才看到描述等服务端行。
    --改成按目标记账：换目标必定立即应答，只有对同一目标的连续轮询才节流。
    --【v1.5.0 加固】节流 key 来自客户端，两道防线：
    --  1) 非有限数令牌(NaN 与自身不等、±inf)一律回退服务端 GUID——
    --     NaN 会让 key 比对永假，等于免节流；
    --  2) 换目标绕过按目标节流是设计(见上)，但再加一道 per-player 硬下限，
    --     防止改造客户端(或在重叠实体间抖动鼠标)以网络速率驱动采集。
    local tkey = client_guid
    if type(tkey) ~= "number" or tkey ~= tkey or tkey == math.huge or tkey == -math.huge then
        tkey = target.GUID
    end
    if player._ipdst_ent_key == tkey and player._ipdst_ent_last ~= nil
        and now - player._ipdst_ent_last < UPDATE_COOLDOWN then
        return --同一目标的高频重复请求，静默(不消耗下方预算)
    end
    --换目标必须立即应答(硬下限会复活"换目标等1秒"的老bug——客户端被
    --静默拒绝后要等满一个刷新间隔才重发)，所以用预算窗口：每 0.3 秒
    --窗口内最多应答 4 次。正常玩法一个窗口至多换 1-2 个目标，够用；
    --轮换伪造令牌的改造客户端从"网络速率"被压到 ~13次/秒。
    local wnd = player._ipdst_ent_wnd
    if wnd == nil or now - wnd.t0 >= UPDATE_COOLDOWN then
        player._ipdst_ent_wnd = { t0 = now, n = 1 }
    else
        wnd.n = wnd.n + 1
        if wnd.n > 4 then
            return
        end
    end
    player._ipdst_ent_last = now
    player._ipdst_ent_key = tkey

    --【边界】RPC handler 由引擎调用，抛出去会带崩服务端
    local ok, rows = DIAG.Guard(_L"实体采集", Collect, target, player)
    if not ok or type(rows) ~= "table" then
        return
    end
    if #rows == 0 then
        DLOGP(player, _L"服务端: %s 无补充行(采集正常,该实体没有可补充的信息)", tostring(target.prefab))
        return --无补充信息不发包
    end
    --回显客户端令牌；旧版客户端未传令牌时退回服务端GUID(仅无洞穴主机时两端相同)
    --与上面 tkey 同一道门：NaN/±inf 会拼出 {"g":inf} 这种非法 JSON(客户端
    --解码失败后静默丢弃)，小数则让客户端两条归属路径(ent.g==GUID、缓存键
    --tostring(GUID))双双对不上——服务端照常采集发包，客户端永远不上屏。
    local echo = target.GUID
    if type(client_guid) == "number" and client_guid == client_guid
        and client_guid ~= math.huge and client_guid ~= -math.huge
        and client_guid == math.floor(client_guid) then
        echo = client_guid
    end

    --【为什么要分批】DST 的 mod RPC 字符串长度是引擎侧的硬限制(Lua 里读不到，
    --实测一千字节上下)，超了这一包会被悄悄丢掉——表现就是"排在后面的那些行
    --莫名其妙不显示"，而且随悬停对象的信息量变化，像是随机的。
    --中文一个字三字节，一个信息齐全的玩家很容易就过千。
    --按行切成若干包，每包自带 (令牌, 第几包, 共几包)，客户端攒齐再解码。
    --按"整行"切而不是按字节切字符串：不会把一个 UTF-8 字符劈成两半，
    --每一包自己也是合法 JSON，中途丢包只影响那一批。
    --预算是**整包**的字节数，不只是行的部分：外壳
    --{"g":...,"i":1,"n":2,"r":[...]} 还要占几十字节，预留固定余量。
    ----------------------------------------------------------------
    -- 【内容没变就不发包】
    --
    -- 客户端每 refresh(默认 1 秒)就重发一次请求，哪怕它看着的是一块石头、
    -- 一段墙、一个箱子——这些目标的行内容一个字节都不会变。服务端此前每次
    -- 都要跑满切分 + json 编码 + 发 1~4 个包：实测 4 行 84 微秒、20 行 397 微秒，
    -- 外加 2~14 KB 垃圾与 0.3~2.1 KB 出站流量。人越多乘得越狠。
    --
    -- 指纹就是行内容本身(前缀/正文/语义色/分组/次序拼起来)，所以"指纹相同
    -- 但玩家该看到的东西变了"不可能发生。实测指纹开销 4 行 2.3 微秒、20 行
    -- 9.6 微秒，命中时省掉 96~98% 的应答开销。
    --
    -- 【为什么客户端不会因此空白】客户端那一份 ipdst_ent_rows 没有过期时间
    -- (ipdst_panel 的 GetEntRows：只要 ent.g == target.GUID 就一直用)，只有换过
    -- 目标才会被别的应答顶掉；而换目标时 tkey 变了，下面这一条判断必定不成立、
    -- 必定重发。再叠一道"最长 RESEND_MAX 秒无论如何重发"，兜住客户端那个按
    -- GUID 的备份缓存的 8 秒 TTL 与 8 条上限淘汰。
    ----------------------------------------------------------------
    local sig
    --【颜色必须按分量拼，不能 tostring】第三方 API 的 entity 回调多半是
    --每次调用都 new 一张 {r,g,b,a}：tostring 出来是地址，帧帧不同，指纹就
    --帧帧不同，"内容没变就不发包"这条永远不成立——省下的包一个都没省。
    local function SigColor(c)
        if type(c) ~= "table" then return tostring(c) end
        return tostring(c[1]) .. "," .. tostring(c[2]) .. ","
            .. tostring(c[3]) .. "," .. tostring(c[4])
    end
    do
        local parts = {}
        for i = 1, #rows do
            local r = rows[i]
            --g/o 是 string|number|nil，h/t/l 是 true|nil：直接 or/and 比
            --tostring 快 38%(实测 4 行 3.28µs → 2.02µs)，且指纹在命中时也要先算。
            parts[i] = r.p .. "\1" .. r.s .. "\1" .. SigColor(r.c)
                .. "\1" .. (r.g or "") .. "\1" .. (r.o or "")
                .. "\1" .. (r.h and "1" or "") .. "\1" .. (r.t and "1" or "")
                .. "\1" .. (r.l and "1" or "")
        end
        sig = table.concat(parts, "\2")
    end
    --【客户端手上没数据时一定要发】客户端在还没拿到这个目标的行时会带上
    --want_full 请求整份(见 ipdst_panel 的 DoUpdate)。没有这一条的话，"服务端
    --认为没变所以不发 + 客户端其实一行都没有"会僵在一起，最长僵 RESEND_MAX 秒。
    --【为什么必须是多槽】原来是单槽(_sig_key/_sig/_sig_t)。DST 自己的悬停判定
    --会在重叠实体间逐帧跳(实测密林里一秒跳 5 棵树)，A→B→A 回到 A 时单槽里
    --存的还是 B，key 比对必假 → 指纹必然 miss → 必然编码 + 必然发包。实测这条
    --轨迹 70 次请求里 64 次走完全程；改成按 tkey 索引后降到 13 次。
    --槽数与客户端 _ipdst_ent_cache 的 8 条对齐：客户端记得住的，服务端就该记得住。
    local sigs = player._ipdst_ent_sigs
    if sigs == nil then sigs = {}; player._ipdst_ent_sigs = sigs end
    local slot = sigs[tkey]
    if want_full ~= true and slot ~= nil and slot.sig == sig
        and now - slot.t < RESEND_MAX then
        return
    end
    if slot ~= nil then
        slot.sig, slot.t = sig, now
    else
        --满了先淘汰最旧的一条，表长恒 <= SIG_SLOTS
        local cnt, oldk, oldt = 0, nil, nil
        for k, v in pairs(sigs) do
            cnt = cnt + 1
            if oldt == nil or v.t < oldt then oldk, oldt = k, v.t end
        end
        if cnt >= SIG_SLOTS and oldk ~= nil then sigs[oldk] = nil end
        sigs[tkey] = { sig = sig, t = now }
    end

    local batches = U.BatchEncodedRows(rows, 700, 48)

    local total = #batches
    for i, batch in ipairs(batches) do
        --行已经在切分时编好了，这里只拼外壳，不再把同一份数据编码第二遍
        local payload = U.JoinBatch(
            '{"g":' .. tostring(echo) .. ',"i":' .. i .. ',"n":' .. total .. ',"r":[', batch)
        if payload ~= nil then
            SendModRPCToClient(GetClientModRPC("IPDST_PANEL", "ent_resp"), player.userid, payload)
        else
            --编码失败意味着这批信息永远发不出去，是真故障不是"没数据"，
            --必须无条件上报(原来只有开了诊断日志才看得见)
            DIAG.Report(_L"实体应答编码", string.format(
                _L"%s 的第%d/%d批(%d行)无法编码为 JSON: %s",
                tostring(target.prefab), i, total, #batch,
                string.format(_L"第%d行编不出来", U.BadRow(batch) or 0)))
        end
    end
    --把每一行的前缀也打出来：排查"某一行看不到"时，这一条能直接分清
    --是"根本没采到"、还是"采到了但没送到"、还是"送到了但没显示"，
    --省掉一轮来回猜。
    --【关着诊断就别拼】DLOGP 进去第一句才判 debuglog，而实参在调用点就已经算完了。
    --这段每次应答都要建一张表 + 逐行 insert + concat，日志关着时全是白烧。
    if GLOBAL.TUNING.IPDST ~= nil and GLOBAL.TUNING.IPDST.debuglog then
        local names = {}
        for _, r in ipairs(rows) do
            --无前缀的行光报"(无前缀)"等于什么都没说：面板上十几处都能产出
            --无前缀行(特性续行、可扩容、无名计时器…)，出问题时根本分不清是哪一处。
            --把值也带上，一行日志就能定位。
            if r.p ~= nil and r.p ~= "" then
                table.insert(names, tostring(r.p))
            else
                table.insert(names, _L"(无前缀)" .. "[" .. tostring(r.s) .. "]")
            end
        end
        DLOGP(player, _L"服务端: %s 采集%d行 分%d批 回显令牌=%s | %s",
            tostring(target.prefab), #rows, total, tostring(echo),
            table.concat(names, " "))
    end
end)

U.RegisterRPC(AddClientModRPCHandler, DIAG, "IPDST_PANEL", "ent_resp", function(payload)
    if type(payload) ~= "string" or GLOBAL.ThePlayer == nil then return end
    --【先比字符串再解码】静态目标(石头、墙、建筑)每秒重发的这一包与上一包
    --逐字节相同，解出来的表随后整个丢掉。判重原本在解码之后(见下面的
    --_ipdst_ent_payload)，等于每秒白解一次整张表。字符串比较是 O(1) 的指针
    --比较优先、内容比较兜底，比 json.decode 便宜两个数量级。
    --多批那一路的指纹里有 \30 分隔符，永远不会与单批 payload 相等，不会误命中。
    local me0 = GLOBAL.ThePlayer
    if me0._ipdst_ent_payload == payload then
        --内容没变：只把这一份在按 GUID 的缓存里的时间戳往前推(见下面 CacheTouch)
        local c0 = me0._ipdst_ent_cache
        local e0 = c0 ~= nil and me0._ipdst_ent_payload_g ~= nil
            and c0[tostring(me0._ipdst_ent_payload_g)] or nil
        if e0 ~= nil then e0.t = GLOBAL.GetTime() end
        return
    end
    local ok, data = GLOBAL.pcall(GLOBAL.json.decode, payload)
    if not (ok and type(data) == "table" and type(data.r) == "table") then
        DLOG(_L"客户端: 应答解码失败")
        return
    end
    local total = type(data.n) == "number" and data.n or 1
    local idx = type(data.i) == "number" and data.i or 1
    local me = GLOBAL.ThePlayer

    ----------------------------------------------------------------
    -- 【最近看过的目标留一份】应答天生比鼠标慢一拍：A 的应答到货时，目标
    -- 往往已经是 B 了。旧实现只有 ipdst_ent_rows 一个槽位，A 那份当场被
    -- 下一次应答顶掉；回头再看 A 又得从头等一轮。实测快速扫过一片树时，
    -- 有 27% 的悬停从头到尾没等到服务端行——面板上只有名字，看着就是
    -- "有时候半天不出内容"。
    -- 这里按 GUID 多留几份：再看到同一个目标立刻有内容垫着，刷新请求照发，
    -- 新数据到了(实测中位 33 毫秒)就替换。所以"旧"最多旧这几十毫秒，
    -- 不是 TTL 那么久；TTL 只是防止缓存无限长大。
    ----------------------------------------------------------------
    local CACHE_MAX = 8

    local function CachePut(g, v)
        local c = me._ipdst_ent_cache
        if c == nil then c = {}; me._ipdst_ent_cache = c end
        c[tostring(g)] = { v = v, t = GLOBAL.GetTime() }
        --超量就丢最旧的那份(条目很少，线性扫比维护链表便宜)
        local n = 0
        for _ in pairs(c) do n = n + 1 end
        if n > CACHE_MAX then
            local oldest, key = nil, nil
            for k, e in pairs(c) do
                if oldest == nil or e.t < oldest then oldest, key = e.t, k end
            end
            if key ~= nil then c[key] = nil end
        end
    end

    --内容没变时只把时间戳往前推：引用必须保持不变，否则面板那边的
    --引用比较会每秒误判成"数据变了"，整块重建一次。
    local function CacheTouch(g)
        local c = me._ipdst_ent_cache
        local e = c ~= nil and c[tostring(g)] or nil
        if e ~= nil then e.t = GLOBAL.GetTime() end
    end

    --【往返耗时】起点由面板在发包时写进 _ipdst_req_at(见 ipdst_panel 的 DoUpdate)。
    --必须自己算：日志行的时间戳只有秒精度，看不出一次悬停到底是等了 80 毫秒
    --还是等了 900 毫秒，而这两者对玩家是完全不同的体验。顺带报第几次请求才
    --拿到——服务端有两处静默丢包，"第2次"就说明第1次被丢了。
    --只在开了诊断日志时记账，平时一个字段都不写。
    local function RTT(g)
        local at = me._ipdst_req_at
        if type(at) ~= "table" or tostring(at.g) ~= tostring(g) then return "?" end
        me._ipdst_req_at = nil
        return string.format(_L"%.0f毫秒/第%d次", (GLOBAL.GetTime() - at.t) * 1000, at.n or 1)
    end

    if total <= 1 then
        --单批：老路径，内容未变就保持旧表引用(面板按引用判断要不要重建，
        --静态数据每秒换新表会造成无意义的整面板重建)
        me._ipdst_ent_payload = payload
        me._ipdst_ent_payload_g = data.g
        me.ipdst_ent_rows = data
        CachePut(data.g, data)
        me._ipdst_ent_buf = nil
        DLOG(_L"客户端: 收到%d行 GUID=%s 往返%s", #data.r, tostring(data.g), RTT(data.g))
        return
    end

    if total < 2 or total > 64 or idx < 1 or idx > total
        or idx ~= math.floor(idx) or total ~= math.floor(total) then return end

    --多批：按令牌攒。换目标(令牌变了)就丢掉半截的旧缓冲，
    --否则两个目标的行会混在一起。
    local buf = me._ipdst_ent_buf
    if buf == nil or buf.g ~= data.g or buf.n ~= total then
        buf = { g = data.g, n = total, got = 0, parts = {}, raw = {} }
        me._ipdst_ent_buf = buf
    end
    if buf.parts[idx] == nil then
        buf.got = buf.got + 1
    end
    buf.parts[idx] = data.r
    buf.raw[idx] = payload
    if buf.got < total then return end

    local merged = {}
    for i = 1, total do
        for _, row in ipairs(buf.parts[i] or {}) do table.insert(merged, row) end
    end
    --必须覆盖全部批次：旧实现只把最后到达的 payload 放进指纹，若前几批
    --变化而最后一批没变，会错误保留旧表。原始 JSON 已经在手，直接拼接即可。
    local sig = table.concat(buf.raw, "\30", 1, total)
    if me._ipdst_ent_payload ~= sig then
        me._ipdst_ent_payload = sig
        me._ipdst_ent_payload_g = buf.g
        me.ipdst_ent_rows = { g = buf.g, r = merged }
        CachePut(buf.g, me.ipdst_ent_rows)
    else
        CacheTouch(buf.g)
    end
    me._ipdst_ent_buf = nil
    DLOG(_L"客户端: 攒齐%d批共%d行 GUID=%s 往返%s", total, #merged, tostring(buf.g), RTT(buf.g))
end)
