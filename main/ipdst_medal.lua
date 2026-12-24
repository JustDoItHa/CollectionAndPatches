----
--- 《能力勋章》(workshop-1909182187) 适配层
---
--- 【为什么单独一个文件】它是个内容量极大的模组(230 个脚本、上百个 prefab、
--- 十几个自定义组件)，而本面板对它的适配全部是"读它的字段、翻成本模组的行"。
--- 这类代码与本模组自己的采集逻辑没有任何交叉，混进 ipdst_entityinfo 只会让
--- 那个已经两千多行的文件更难读。放在这里的另一个好处是：SimPostInit 未
--- 检测到它时不注册任何入口，删掉这一个文件本模组也照常工作。
---
--- 【全部走对外接口 IPDST_API，不碰内部函数】本模组自己也用一遍自己给第三方
--- 的接口。这不是洁癖：接口是有契约的(参数含义、错误隔离、分组过滤)，
--- 而内部 add() 是实现细节、会跟着重构变。走接口意味着这份适配跟任何一个
--- 第三方写的适配是同一个待遇——接口哪天不够用，第一个疼的是我们自己。
---
--- 【加载顺序，重要】《能力勋章》的 modinfo priority = -10001，比本模组的
--- -100 更低；DST 按 priority 降序加载，所以它在本模组之后加载。modmain
--- 因此等到 SimPostInit 确认握手位后才载入本文件；文件仍不 require 它的
--- 私有脚本，只读运行时实体上的组件与字段。
---
--- 【它自己的悬停显示怎么处理】见 modmain 的 hoverer 段：原版悬停文字改为
--- 每帧置零透明度而不是 Hide()。它把自己的信息拼进原版那行文字里，还在同一
--- 条链路上驱动"范围圈"特效——直接 Hide 会把范围圈一起掐掉。
----

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime = U.FmtNumber, U.FmtTime
--【名字先查它自己的 MEDAL_INFO 表】能力勋章显示记录时的取名顺序是
--MEDAL_INFO[大写] → NAMES[大写] → 原样(functional_medal_defs.lua:3093、
--medal_mission_defs.lua:217)。它靠这一层把三种池塘区分成"池塘/沼泽池塘/洞穴池塘"
--——原版 NAMES 里 POND/POND_MOS/POND_CAVE 全叫"池塘"，只走 PrefabName 会显示
--"池塘、池塘、池塘"。本文件里所有取名都照它的顺序来。
local function PrefabName(prefab)
    local mi = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.MEDAL_INFO or nil
    local s = type(mi) == "table" and type(prefab) == "string" and mi[string.upper(prefab)] or nil
    if type(s) == "string" and s ~= "" then return s end
    return U.PrefabName(prefab)
end

--本模组的对外接口。理论上必然存在(modmain 在 modimport 之前就建好了)，
--但万一有人把这个文件单独摘出去用，静默早退比抛错好。
local API = GLOBAL.IPDST_API
if API == nil then
    return
end

----------------------------------------------------------------
-- 在场判定
--
-- 判据用它自己在 modmain 第一行设的 TUNING.FUNCTIONAL_MEDAL_IS_OPEN ——
-- 那个字段的注释原文就是"勋章Mod已开启，方便其他Mod读取"，是作者明确留给
-- 外部的握手位，比按工坊 id 查 KnownModIndex 稳(工坊名和启用状态都会变)。
--
-- 每次采集现查一次而不是缓存：世界重载后 TUNING 会重建，缓存住反而会错。
----------------------------------------------------------------
local function MedalOn()
    return GLOBAL.TUNING.FUNCTIONAL_MEDAL_IS_OPEN == true
end

--它的"更多信息展示"档位(0关闭 / 1必要信息 / 2全部信息)。
--【这是每台机器各自保存的客户端设置】(modmain.lua:26 默认 2，medal_globalfn.lua:
--605-633 按机器存取，只在它的设置界面里改)。本文件的实体行在服务端采集，这里
--读到的是服务端/主机那一份：专用服务器上永远是默认 2，玩家在自己客户端调的档位
--管不到服务端行；只有 ClientInfo 里的提示行(客户端产出)是按悬停者自己的档位走的。
--主机开档在局域网/主机模式下对所有人生效——这一点与它自己的行为一致。
local function ShowInfoLevel()
    local v = GLOBAL.TUNING.MEDAL_SHOW_INFO
    return type(v) == "number" and v or 0
end

--女武神历史的 prefab 钩子必须在 SimPostInit 前登记，已拆到
--main/ipdst_medal_history.lua；显示适配只读取双方约定的同一个字段。
local VALKYRIE_HISTORY_FIELD = "_ipdst_valkyrie_history"

----------------------------------------------------------------
-- getMedalInfo：它自己的"物品特殊信息"出口
--
-- 这是整份适配里性价比最高的一条。它给三十多个 prefab 各自挂了一个
-- inst.getMedalInfo()，返回一段已经本地化好的中文(烹饪勋章的已记录料理数、
-- 空间勋章的绑定目标、果树的当前等级、奉纳盒的收集进度…)，它自己的悬停
-- 显示走的也是这个函数(medal_rpc.lua 的 Showinfo)。
--
-- 【为什么不直接读它同步过来的那个网络变量】它的客户端确实会把结果写进
-- player_classified.medal_info，白拿一份不用过网络。但那条链路要它的
-- hoverer 钩子每帧跑到、要目标带 showmedalinfo 标签、还要它的 1 秒节流窗口
-- 恰好开着——本面板的显示时机与它并不一致，会出现"面板已经弹出来了但那一行
-- 要等一秒才补上"。我们自己在服务端调一次，进本模组已有的那个采集包一起下发，
-- 时序上和面板其余每一行完全同步，代价只是包里多几十字节(而实体应答本来
-- 就是按行分批的，不会因此丢包)。
--
-- 【怎么排版，v1.9.8 二次修正】它这串东西不是一张整齐的表，硬套
-- "前缀:值" 会死板到失真。分三类处理：
--
--   1. 短前缀的 → 当 "前缀:值" 用。它那批标签("肥力:""当前目标:""饵力:"
--      "当前等级:")本来就是这个形状，落进面板的前缀列，与"血量:""耐久:"
--      对齐成一列。闸门是显示宽度 PREFIX_MAX。
--   2. 前缀超宽的、以及压根没冒号的 → **不给前缀**，整句当正文行。
--      "在不同水域进行陆钓可增加钓鱼经验，每种水域上限10次"这种就是一句话，
--      它没有"标签"这个部件；硬安一个"说明:"是我们替它编的，既占前缀列宽度
--      又把一句话切成两半。面板本来就支持无前缀行(见 ipdst_panel 的 EmitExtra，
--      name 为空串时整行左缩进排版)，用它就是了。
--   3. 内容本身是**别处已有的东西** → 根本不走这条路，回到组件去读，
--      并入面板已有的行。见下面 EmitFusionMedal 与 EmitChaosCreature：
--      融合勋章那串 "名字|名字|名字\n名字|…" 是它为自己界面排的版，
--      竖线和换行在本面板里毫无意义，重排成一条普通的内容列表才对。
--
-- 宽度按全角=1、半角=0.55 估算，与 ipdst_style.DisplayWidth 同一套口径——
-- 用字节数会把中文算成三倍，闸门形同虚设。
----------------------------------------------------------------
local PREFIX_MAX = 6            --前缀最大显示宽度(全角字数)

--烹饪类的 getMedalInfo 只给数量、不含料理名称，必须由结构化行替代；
--女武神考验原接口只给上一个目标，改由本模组保存并显示完整战绩。
--钓鱼/弹药的“已记录”文本本来就是正确的，继续保留，只在后面补“未记录”。
local REPLACE_MEDAL_INFO = {
    cook_certificate = true,
    chef_certificate = true,
    valkyrie_test_certificate = true,
}

local function EmitMedalInfo(target, add)
    if ShowInfoLevel() <= 0 or type(target.getMedalInfo) ~= "function" then
        return
    end
    --融合勋章的内容由 EmitFusionMedal 出(它那串是界面排版不是数据)
    if target:HasTag("multivariate_certificate") then
        return
    end
    if REPLACE_MEDAL_INFO[target.prefab] then
        return
    end
    local ok, s = GLOBAL.pcall(target.getMedalInfo, target)
    if not ok or type(s) ~= "string" or s == "" then
        return
    end
    --它的分组归属：能装备的算「装备与工具」(勋章、法杖、钓竿都在此列)，
    --其余是建筑/场景物(果树、奉纳盒、制冰机、拳击袋)，算「世界与特殊」。
    --不给它单开一个分组：玩家关掉"装备与工具"时期待的就是装备类信息全消失，
    --勋章信息属于装备信息，没有理由单独留在屏幕上。
    local group = (target.components ~= nil and target.components.equippable ~= nil)
        and "gear" or "world"
    --它的混沌抵抗等级那一句由 EmitChaosCreature 统一出(同一个数，但走那边
    --能拿到统一的前缀列与语义色)，这里认出来就跳过，避免同一件事两行。
    --用它自己的标签常量比对，不写死 prefab：换了实体也照样认得出。
    local mi = GLOBAL.STRINGS.MEDAL_INFO
    local chaos_label = type(mi) == "table" and mi.CHAOS_LEVEL or nil
    for line in string.gmatch(s .. "\n", "(.-)\n") do
        --它的字符串常带前导/尾随空白与空行(拼接时每段前面都加了 \n)
        local seg = string.match(line, "^%s*(.-)%s*$") or ""
        if seg ~= "" and not (chaos_label ~= nil and seg:sub(1, #chaos_label) == chaos_label) then
            --取最早的完整冒号；半角全角都认，且不会在 UTF-8 汉字中间截断。
            local p, v = U.SplitInfoPrefix(seg)
            if p ~= nil and v ~= nil and U.DisplayWidth(p) <= PREFIX_MAX then
                add(p, v, "resource", group)
            else
                add("", seg, "resource", group)
            end
        end
    end
end

----------------------------------------------------------------
-- 记录型勋章：直接读取真实存档字段
--
-- 能力勋章的升级条件不是“固定图鉴全部集齐”：钓鱼、制作和弹药都允许靠
-- 不同目标累计耐久，并给单个目标设置经验上限。因此这里把两件事分开：
--   · 已记录：物品现在真实保存了什么；
--   · 未记录：当前版本明确支持、但表里尚未出现的已知目标。
-- “未记录”绝不写成“升级必需”，以免误导玩家；其他模组动态加入的目标仍可
-- 正常计入已记录，只是不凭空猜进已知目录。
----------------------------------------------------------------
local LIST_LIMIT = 8

local function PushUnique(list, seen, prefab)
    if type(prefab) == "string" and prefab ~= "" and not seen[prefab] then
        seen[prefab] = true
        table.insert(list, prefab)
    end
end

local function ArrayPrefabs(tbl)
    local list, seen = {}, {}
    if type(tbl) == "table" then
        for _, prefab in pairs(tbl) do PushUnique(list, seen, prefab) end
    end
    return list, seen
end

local function MapPrefabs(tbl)
    local list, seen = {}, {}
    if type(tbl) == "table" then
        for prefab in pairs(tbl) do PushUnique(list, seen, prefab) end
    end
    return list, seen
end


local function SortByName(prefabs)
    local entries = {}
    for _, prefab in ipairs(prefabs or {}) do
        table.insert(entries, { prefab = prefab, name = PrefabName(prefab) })
    end
    table.sort(entries, function(a, b)
        if a.name == b.name then return a.prefab < b.prefab end
        return a.name < b.name
    end)
    return entries
end

local function FormatPrefabList(prefabs, limit)
    local entries = SortByName(prefabs)
    if #entries == 0 then return _L"无" end
    local shown, n = {}, math.min(#entries, limit or LIST_LIMIT)
    for i = 1, n do table.insert(shown, entries[i].name) end
    local text = table.concat(shown, _L"、")
    if n < #entries then text = text .. string.format(_L"（另%d种）", #entries - n) end
    return text
end

local function FormatCountMap(tbl, cap, limit)
    local prefabs = MapPrefabs(tbl)
    local entries = SortByName(prefabs)
    if #entries == 0 then return _L"无" end
    local shown, n = {}, math.min(#entries, limit or LIST_LIMIT)
    for i = 1, n do
        local value = type(tbl[entries[i].prefab]) == "number" and tbl[entries[i].prefab] or 0
        --它的上限判定是"加之前 < SINGLE_MAX"，存量会越过上限一次(defs 518-520)，
        --照抄会印出 26/25；按上限截断。
        if type(cap) == "number" then value = math.min(value, cap) end
        local progress = FmtNumber(value)
        if type(cap) == "number" then progress = progress .. "/" .. FmtNumber(cap) end
        table.insert(shown, entries[i].name .. " " .. progress)
    end
    local text = table.concat(shown, _L"、")
    if n < #entries then text = text .. string.format(_L"（另%d种）", #entries - n) end
    return text
end

local function MissingFrom(catalog, recorded)
    local result = {}
    for _, prefab in ipairs(catalog or {}) do
        if not recorded[prefab] then table.insert(result, prefab) end
    end
    return result
end

local function CountedList(prefabs, complete)
    local n = #(prefabs or {})
    if n == 0 then return complete and _L"0种（已知目标已全记录）" or _L"0种" end
    return string.format(_L"%d种 %s", n, FormatPrefabList(prefabs))
end

local function MedalTuning(section, key, default)
    local root = GLOBAL.rawget(GLOBAL, "TUNING_MEDAL")
    local values = type(root) == "table" and root[section] or nil
    local value = type(values) == "table" and values[key] or nil
    return type(value) == "number" and value or default
end

local food_catalogs = {}
local function AddPreparedFoods(module, list, seen)
    local ok, defs = GLOBAL.pcall(GLOBAL.require, module)
    if not ok or type(defs) ~= "table" then return end
    for _, def in pairs(defs) do
        if type(def) == "table" then PushUnique(list, seen, def.name) end
    end
end

local function FoodCatalog(master_only)
    local key = master_only and "master" or "all"
    if food_catalogs[key] == nil then
        local list, seen = {}, {}
        --收录判据是三张表(medal_globalfn.lua:10-21 IsNativeCookingProduct 非大师时
        --同时查 preparedfoods 与 preparednonfoods)；漏一张会让"未记录料理"缺项，
        --甚至在还有没收录的料理时误报"已全记录"。
        if not master_only then
            AddPreparedFoods("preparedfoods", list, seen)
            AddPreparedFoods("preparednonfoods", list, seen)
        end
        AddPreparedFoods("preparedfoods_warly", list, seen)
        food_catalogs[key] = list
    end
    return food_catalogs[key]
end

--目录只在对应勋章真的被查看时创建；未开启能力勋章或不查看这些勋章时不分配这些表。
local catalogs = {}
local function TargetCatalog(kind)
    if catalogs[kind] ~= nil then return catalogs[kind] end
    local list
    if kind == "pond" then
        list = {
            "pond", "pond_mos", "pond_cave", "lava_pond", "oasislake",
            "medal_seapond", "medal_spacetime_pond",
        }
    elseif kind == "fish" then
        list = { "wobster_sheller", "wobster_moonglass" }
        for i = 1, 9 do
            table.insert(list, "oceanfish_small_" .. i .. "_inv")
            table.insert(list, "oceanfish_medium_" .. i .. "_inv")
        end
    else
        --与能力勋章 1.6.7.1 的 ammo_consume_list 同源；第三方弹药仍由原有“已用”行显示。
        list = {
            "slingshotammo_rock", "slingshotammo_gold", "slingshotammo_marble",
            "slingshotammo_thulecite", "slingshotammo_honey", "slingshotammo_freeze",
            "slingshotammo_slow", "slingshotammo_poop", "slingshotammo_moonglass",
            "slingshotammo_dreadstone", "slingshotammo_gunpowder",
            "slingshotammo_lunarplanthusk", "slingshotammo_purebrilliance",
            "slingshotammo_horrorfuel", "slingshotammo_gelblob",
            "slingshotammo_scrapfeather", "slingshotammo_stinger", "trinket_1",
            "medalslingshotammo_sanityrock", "medalslingshotammo_sandspike",
            "medalslingshotammo_water", "medalslingshotammo_devoursoul",
            "medalslingshotammo_taunt", "medalslingshotammo_spines", "mandrakeberry",
        }
    end
    catalogs[kind] = list
    return list
end

local function EmitFoodRecord(target, add, master_only)
    local recorded, seen = ArrayPrefabs(target.foodlist)
    local missing = MissingFrom(FoodCatalog(master_only), seen)
    add(_L"已记录料理:", CountedList(recorded), "resource", "gear")
    add(_L"未记录料理:", CountedList(missing, true), "warn", "gear")
    if master_only then
        local max = MedalTuning("CHEF_MEDAL", "SPICE_CONSUME_MAX", 50)
        add(_L"调味进度:", FmtNumber(target.spiceconsume or 0) .. "/" .. FmtNumber(max),
            "resource", "gear")
    end
end

local function EmitHandyRecord(target, add)
    local cap = MedalTuning("HANDY_TEST", "SINGLE_MAX", 25)
    add(_L"制作记录:", FormatCountMap(target.buildlist, cap), "resource", "gear")
end

local function EmitPondRecord(target, add)
    local recorded = type(target.pondlist) == "table" and target.pondlist or {}
    local _, seen = MapPrefabs(recorded)
    add(_L"未钓水域:", CountedList(MissingFrom(TargetCatalog("pond"), seen), true), "warn", "gear")
end

local function EmitFishRecord(target, add)
    local _, seen = ArrayPrefabs(target.fishlist)
    add(_L"未钓鱼类:", CountedList(MissingFrom(TargetCatalog("fish"), seen), true), "warn", "gear")
end

local function EmitAmmoRecord(target, add)
    local recorded = type(target.ammolist) == "table" and target.ammolist or {}
    local _, seen = MapPrefabs(recorded)
    add(_L"未用弹药:", CountedList(MissingFrom(TargetCatalog("ammo"), seen), true), "warn", "gear")
end

local function EmitValkyrieTest(target, add)
    local last = type(target.lasttarget) == "string" and target.lasttarget or nil
    local history = target[VALKYRIE_HISTORY_FIELD]
    if type(history) ~= "table" then
        history = last ~= nil and { last } or {}
    end
    local recorded = ArrayPrefabs(history)
    local record_text = #recorded == 0 and _L"0种"
        or string.format(_L"%d种 %s", #recorded, FormatPrefabList(recorded, #recorded))
    add(_L"已通过考验:", record_text, "resource", "gear")

    --勋章自己的任务标签表里，epic 写作"任意Boss"(medal_strings_ch.lua:2237)
    local next_target = _L"怪物或Boss（非小动物）"
    if last ~= nil then
        next_target = next_target .. _L"，不能再选" .. PrefabName(last)
    end
    add(_L"下个考验:", next_target, "warn", "gear")

    local must = MedalTuning("VALKYRIE_TEST", "MUST_CONSUME_HEALTH", 2000)
    local double = MedalTuning("VALKYRIE_TEST", "DOUBLE_CONSUME_HEALTH", 4000)
    local mult = MedalTuning("VALKYRIE_TEST", "CONSUME_MULT", 1)
    local maxrate = MedalTuning("VALKYRIE_TEST", "MAX_CONSUME_RATE", 0.5)
    add(_L"考验规则:", string.format(_L"≥%s血推进%s点，≥%s血推进%s点；不足%s血按生命/1000概率推进（最高%s%%），攻击小动物只会被警告",
        FmtNumber(double), FmtNumber(2 * mult), FmtNumber(must), FmtNumber(mult),
        FmtNumber(must), FmtNumber(maxrate * 100)), "resource", "gear")
end

local function EmitValkyrieExamine(_, add)
    --largecreature/monster/epic 三个标签在模组自己的表里分别是巨型生物/怪物/Boss
    --(medal_strings_ch.lua:2235-2237)
    add(_L"检验目标:", _L"击杀巨型生物怪物或Boss", "warn", "gear")
end

local STRUCTURED_EMITTERS = {
    cook_certificate = function(target, add) EmitFoodRecord(target, add, false) end,
    chef_certificate = function(target, add) EmitFoodRecord(target, add, true) end,
    handy_test_certificate = EmitHandyRecord,
    smallfishing_certificate = EmitPondRecord,
    mediumfishing_certificate = EmitFishRecord,
    childishness_certificate = EmitAmmoRecord,
    valkyrie_test_certificate = EmitValkyrieTest,
    valkyrie_examine_certificate = EmitValkyrieExamine,
}

local function EmitStructuredRecord(target, add)
    local emit = STRUCTURED_EMITTERS[target.prefab]
    if emit ~= nil and ShowInfoLevel() > 0 then emit(target, add) end
end

--二级以后等级会写进物品名，但一级名称没有“Ⅰ”，且标题始终不显示上限。
--直接读取公共勋章工厂挂在实体上的 level/max，自动覆盖传承、触手、蜂王、暗影。
local function EmitMedalLevel(target, add)
    if type(target.medal_level) ~= "number" or type(target.medal_level_max) ~= "number" then
        return
    end
    add(_L"勋章等级:", string.format("%d/%d", target.medal_level, target.medal_level_max),
        "magic", "gear")
end

----------------------------------------------------------------
-- 融合勋章：装了哪几枚
--
-- 它的 getMedalInfo 返回的是给自己那个方形界面排的版——名字用 "|" 隔开、
-- 每 2 或 3 个插一个 \n 摆成方阵(multivariate_certificate.lua:111-131)。
-- 那是**版式**不是数据：搬到本面板里，竖线成了噪音，换行会把一条信息
-- 拆成互不相干的几行，宽度也全乱。
--
-- 所以回到组件去读。融合勋章就是个 container，而"列出容器里有什么"
-- 本面板早就有成熟的写法——「包裹:」行(unwrappable 的内容清单)用的就是
-- 空格分隔、整条交给面板自动换行对齐。这里照同一套来。
--
-- 名字走 GetDisplayName 而不是 prefab 查表：勋章升过级的话名字里带等级
-- ("烹饪勋章Ⅱ")，那正是想看的信息，查 STRINGS.NAMES 会把它抹平。
-- 空格子不占位置——它那边用 "*" 补齐是为了摆方阵，我们不需要。
----------------------------------------------------------------
local function EmitFusionMedal(target, add)
    if not target:HasTag("multivariate_certificate") then return end
    local cont = target.components ~= nil and target.components.container or nil
    if cont == nil or type(cont.numslots) ~= "number" then return end
    local names = {}
    for i = 1, cont.numslots do
        local item = nil
        if cont.GetItemInSlot ~= nil then
            local ok, v = GLOBAL.pcall(cont.GetItemInSlot, cont, i)
            item = ok and v or nil
        end
        if item ~= nil then
            table.insert(names, U.EntityName(item))
        end
    end
    if #names > 0 then
        --归「容器与堆叠」组：它讲的就是这个容器里装了什么，与上面那条
        --"容器: 2/4格"是同一件事的两面，关掉那一组时该一起消失。
        add(_L"已融合:", table.concat(names, " "), "magic", "container")
    end
end

----------------------------------------------------------------
-- 混沌伤害 / 混沌防御
--
-- 它通过官方的 SpDamageUtil.DefineSpType("medal_chaos", …) 注册了一条与
-- 位面(planar)平级的特殊伤害通道(medal_hook.lua:5174-5183)，组件是
-- medal_chaosdamage / medal_chaosdefense，取值方式与位面完全同构：
--   GetDamage()  = basedamage  x 外部倍率 + 外部加成
--   GetDefense() = basedefense x 外部倍率 + 外部加成
-- 所以这里的写法直接对齐本模组的位面行：实际值优先，外部加成入括号，
-- 单位写"点"(它和位面一样是绝对值直减，不是百分比减伤)。
--
-- 【为什么不并进"伤害:"/"护甲:"那一行】位面值是并进去的，混沌没有。理由是
-- 混沌防御的结算不对称：它除了挡混沌伤害，还会以五折的力度去挡**其他所有
-- 特殊伤害**(medal_hook.lua:5186-5206 重写了 ApplySpDefense)。并进护甲行会
-- 让人读成"这件甲的护甲里含这么多混沌"，而它实际上是一条独立且更宽的减免。
-- 单独成行，把这层含义写在括号里，比省一行重要。
----------------------------------------------------------------
local function EmitChaos(target, add)
    local c = target.components
    if c == nil then return end

    local cd = c.medal_chaosdamage
    if cd ~= nil and cd.GetDamage ~= nil then
        local ok, v = GLOBAL.pcall(cd.GetDamage, cd)
        if ok and type(v) == "number" and v > 0 then
            local base = type(cd.basedamage) == "number" and cd.basedamage or 0
            local extra = v - base
            local s = (math.abs(extra) > 0.05 and base > 0)
                and string.format(_L"%.0f点 (%+.0f额外)", v, extra)
                or string.format(_L"%.0f点", v)
            add(_L"混沌伤害:", s, "attack", "combat")
        end
    end

    local cf = c.medal_chaosdefense
    if cf ~= nil and cf.GetDefense ~= nil then
        local ok, v = GLOBAL.pcall(cf.GetDefense, cf)
        if ok and type(v) == "number" and v > 0 then
            local base = type(cf.basedefense) == "number" and cf.basedefense or 0
            local extra = v - base
            local s = (math.abs(extra) > 0.05 and base > 0)
                and string.format(_L"%.0f点 (%+.0f额外)", v, extra)
                or string.format(_L"%.0f点", v)
            --括号里那句是它 ApplySpDefense 重写的实际效果，不是我们的推测
            add(_L"混沌防御:", s .. _L" (另按五折抵挡其他特殊伤害)", "defense", "combat")
        end
    end
end

----------------------------------------------------------------
-- 混沌生物的抵抗等级
--
-- 带 chaos_creature 标签的生物走一套自己的减伤公式
-- (medal_hook.lua:5125-5148 重写 planarentity:AbsorbDamage)：
--   修正值 k = 2^max(5 - 击败次数, 2)
--   实际受到 = (√(伤害 x k + 4k²) - 2k) x 4
-- k 越小减伤越狠，而击败次数越多 k 越小——也就是"打得越多它越硬"。
-- 次数上限体现在 max(…,2) 上：3 次及以上 k 恒为 4，再打也不会更硬。
--
-- 击败次数三个来源，优先级与它的原始代码完全一致：
--   planarentity.chaos_times(实体自己存的) → ignore_chaos_times(恒按3档)
--   → 世界组件 medal_infosave 的全局统计。
--
-- 【等级用它自己的编号】它的混沌拳击袋(可手动切换抵抗档位)在自己的
-- getMedalInfo 里报的是 chaos_times + 1，范围 1~4，配的文案是"等级越高,
-- 减伤越多"。同一个概念在同一块面板上不能有两套编号，所以这里照用它的：
--   等级 = min(击败次数, 3) + 1，满档 4/4
-- 封顶来自公式里的 max(…, 2)：击败 3 次以后 k 恒为 4，再打不会更硬。
--
-- 【拳击袋那条重复行的处理】它 getMedalInfo 返回的那句会被 EmitMedalInfo
-- 拦下不发(见那里对 CHAOS_LEVEL 标签的判断)，统一由这里出一行——两条路
-- 算的是同一个数，但走这里能拿到统一的前缀列宽与语义色。
----------------------------------------------------------------
local function EmitChaosCreature(target, add)
    if not target:HasTag("chaos_creature") then return end
    local pe = target.components ~= nil and target.components.planarentity or nil

    --times 的来源要区分：来自世界统计的才是"打出来的"，可以说"已击败N次"；
    --实体上写死的(拳击袋手动切档、ignore_chaos_times)不是战绩，不能这么说。
    local times, from_kills = nil, false
    if pe ~= nil and type(pe.chaos_times) == "number" then
        times = pe.chaos_times
    elseif pe ~= nil and pe.ignore_chaos_times then
        times = 3
    else
        local w = GLOBAL.TheWorld
        local save = w ~= nil and w.components ~= nil and w.components.medal_infosave or nil
        if save ~= nil and save.GetChaosCreatureDeathTimes ~= nil then
            local ok, v = GLOBAL.pcall(save.GetChaosCreatureDeathTimes, save, target)
            if ok and type(v) == "number" then
                times = v
                from_kills = true
            end
        end
    end
    if type(times) ~= "number" then return end

    local lv = (times < 3 and math.floor(times) or 3) + 1
    local s = string.format("%d/4", lv)
    if from_kills then
        s = s .. string.format(_L" (已击败%d次，越多减伤越强)", math.floor(times))
    else
        s = s .. _L" (等级越高减伤越多)"
    end
    --行名用模组自己的说法(medal_strings_ch.lua:2205 MEDAL_INFO.CHAOS_LEVEL)
    add(_L"混沌实体抵抗等级:", s, "defense", "combat")
end

----------------------------------------------------------------
-- 不朽 / 时空：两套同构的升级体系
--
-- medal_immortal(不朽宝石升级，可让容器保鲜、工具不掉耐久)与
-- medal_spacetimeable(时空宝石升级)结构完全一样：level / maxlevel /
-- CountConsume() 算下一级还要几颗宝石。等级本身已经进了物品名
-- (它的 replica 改写了 displaynamefn，"不朽的XX"/"不朽XXⅡ")，所以这里
-- 只在**没满级**时报"还差几颗"——那才是名字里读不到、又真的要用的数。
-- 满级时一个字都不加：名字已经说完了。
----------------------------------------------------------------
local function EmitUpgradable(comp, label, unit, add)
    if comp == nil or type(comp.level) ~= "number" then return end
    local maxlv = type(comp.maxlevel) == "number" and comp.maxlevel or 1
    if comp.level >= maxlv then
        return
    end
    local need = nil
    if comp.CountConsume ~= nil then
        local ok, v = GLOBAL.pcall(comp.CountConsume, comp)
        if ok and type(v) == "number" and v > 0 then need = v end
    end
    local s = string.format("%d/%d", comp.level, maxlv)
    if need ~= nil then
        s = s .. string.format(_L" (升级需%d颗%s)", need, unit)
    end
    add(label, s, "magic", "gear")
end

----------------------------------------------------------------
-- 补充耐久 / 增加熟练度的材料表
--
-- 勋章的耐久不是磨完就废，而是靠喂特定材料回补；哪些材料能喂、一个回多少，
-- 全写在 prefab 上的两张表里(functional_medals.lua:113-114 从 def 挂上去)：
--   medal_repair_common = { 材料prefab = 回补量 }
--   medal_addexp_loot   = { 材料prefab = 熟练度增量 }
-- 这两张表是纯数据、就挂在实体上，读它不依赖它的任何函数。
--
-- 它自己只在 STRINGS.MEDAL_HOVER_TIPS 里给一部分勋章写了句人话提示
-- ("塞血汗钱、新华字典加耐久")，覆盖不全且不带数值。这里按表逐项列出并
-- 翻成中文名，是本适配里少数"比原模组显示得更全"的地方。
--
-- pairs 顺序不稳定，排序后再输出：否则同一个勋章两次悬停材料次序会跳。
----------------------------------------------------------------
local function EmitMaterialTable(tbl, label, add)
    if type(tbl) ~= "table" then return end
    local keys = {}
    for k in pairs(tbl) do
        if type(k) == "string" then table.insert(keys, k) end
    end
    if #keys == 0 then return end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        local v = tbl[k]
        if type(v) == "number" then
            --砍伐/采矿勋章的 medal_addexp_loot 存的是负数(tuning_medal.lua:35/41
            --CONSUME = -1*gain_mult)：MedalAddUse 把 adduse<0 当"减少已用次数"即
            --涨熟练度(medal_globalfn.lua:925-927)。面板要的是幅度，取绝对值，
            --否则会印出"木头+-1"。
            table.insert(parts, string.format("%s+%s", PrefabName(k),
                (string.format("%.1f", math.abs(v)):gsub("%.?0+$", ""))))
        else
            table.insert(parts, PrefabName(k))
        end
    end
    add(label, table.concat(parts, " "), "resource", "gear")
end

----------------------------------------------------------------
-- 玩家身上那些"不是 debuff 却按 buff 展示"的计数
--
-- 它的 buff 面板(medal_showbufftime:SetBuffInfo)除了正常的 debuffable 之外，
-- 还手工塞了七八个挂在玩家字段上的数值：时之伤、寄生值、育血值、天道酬勤、
-- 爆发力、红/蓝晶充能。本面板的"加成:"行只遍历 debuffable.debuffs，
-- 这些字段一个都看不到——而它们恰恰是玩家最需要盯的几个数(时之伤会延迟结算，
-- 寄生值会持续掉血)。
--
-- 名字全部取它自己的 STRINGS.NAMES(lang/medal_strings_ch.lua:1408-1439)，
-- 不自造译名：玩家在它的 buff 面板上看到的是哪个词，这里就是哪个词。
-- 取不到译名(它换了键名或用户开的是英文档)就整条跳过，不显示英文 id。
----------------------------------------------------------------
--取整方式逐条照抄它自己的 buff 面板(medal_showbufftime.lua:116-158)：
--育血值用 math.ceil、爆发力用 math.floor(x*10)*.1、其余三条原样取值。
--这三种写法它是分开写的，统一成一种会让同一个数在两块面板上对不上。
local function RoundCeil(v) return math.ceil(v) end
local function RoundTenth(v) return math.floor(v * 10) * 0.1 end

--字段 → STRINGS.NAMES 键。顺序即显示顺序(逐条 add，面板同分组内保序)
local PLAYER_COUNTERS = {
    { key = "MEDAL_DELAY_DAMAGE",     get = "health",  field = "medal_delay_damage",     sem = "warn" },
    { key = "MEDAL_PARASITIC_VALUE",  get = "health",  field = "medal_parasitic_value",  sem = "warn" },
    { key = "MEDAL_WITHERED_HEALTH",  get = "health",  field = "medal_withered_health",  sem = "life",
      round = RoundCeil },
    { key = "MEDAL_REWARDTOILER_MARK", get = nil,      field = "medal_rewardtoiler_mark", sem = "resource" },
    { key = "MEDAL_SILENCE_DAMAGE",   get = nil,       field = "medal_silence_damage",   sem = "attack",
      round = RoundTenth },
}

local function EmitPlayerCounters(target, add)
    if not target:HasTag("player") then return end
    local c = target.components or {}
    for _, e in ipairs(PLAYER_COUNTERS) do
        local src = e.get ~= nil and c[e.get] or target
        local v = src ~= nil and src[e.field] or nil
        if type(v) == "number" and v > 0 then
            local nm = GLOBAL.STRINGS.NAMES[e.key]
            if type(nm) == "string" and nm ~= "" then
                --先按它自己那一条的取整方式归一，再决定要不要显示小数
                --(爆发力是 x10 向下取整再除，会出现 .1)
                if e.round ~= nil then v = e.round(v) end
                local s = (math.abs(v - math.floor(v + 0.5)) < 0.005)
                    and string.format("%d", math.floor(v + 0.5))
                    or string.format("%.1f", v)
                add(nm .. ":", s, e.sem, "life")
            end
        end
    end

    --红/蓝晶甲的充能：数值挂在身上那件甲上，不在玩家身上
    --(它的判定同样是先看玩家的 has_charging_armor 标志位)
    if target.has_charging_armor and c.inventory ~= nil and c.inventory.GetEquippedItem ~= nil then
        local slots = GLOBAL.EQUIPSLOTS
        local body = slots ~= nil and slots.BODY or "body"
        local ok, armor = GLOBAL.pcall(c.inventory.GetEquippedItem, c.inventory, body)
        if ok and armor ~= nil and type(armor.medal_charging) == "number"
            and armor.medal_charging > 0 then
            local key = armor.isredarmor and "MEDAL_RED_CHARGING"
                or (armor.isbluearmor and "MEDAL_BLUE_CHARGING" or nil)
            local nm = key ~= nil and GLOBAL.STRINGS.NAMES[key] or nil
            if type(nm) == "string" and nm ~= "" then
                add(nm .. ":", string.format("%d", armor.medal_charging), "magic", "life")
            end
        end
    end
end

----------------------------------------------------------------
-- 调料效果登记
--
-- 它加了十三种调料，机制与官方调料完全一样(都是 edible.spice + 吃下时挂
-- 一个 buff)，只是种类和效果是新的。所以它们必须走**官方那条显示路径**：
-- 与蒜粉、蜂蜜水晶同一行、同一种写法，而不是另起一行说明——对玩家来说
-- "果冻粉"和"蒜粉"就是同一类东西，没有理由长得不一样。
-- 经 IPDST_API.Register 的 spice_descs 登记后，本模组的「调味:」行自动接手。
--
-- 【为什么值全是函数】这些数字大多来自它的 TUNING_MEDAL，而它比本模组
-- 晚加载(见文件顶部)，登记这一刻算不出来。函数在采集时才求值，那时它
-- 一定已经加载完毕。
--
-- 【量化到什么程度为止】能在它源码里读到确切系数的就给数值，读不到的
-- 退回它自己给玩家写的那句话(STRINGS.MEDAL_HOVER_TIPS，键是调料 prefab
-- 的小写形式，而 edible.spice 存的是大写键名，转一下正好对上)。
-- 一个字都不编：秘制酱料改的是 eater 的吸收系数，效果随角色而变；
-- 灵魂佐料压根没挂 buff。这两种就用它自己的原话。
----------------------------------------------------------------
local SPICE = {}
    local function T(key, default)
        local t = GLOBAL.rawget(GLOBAL, "TUNING_MEDAL")
        local v = type(t) == "table" and t[key] or nil
        return type(v) == "number" and v or default
    end
    local function V(key, default)
        local v = GLOBAL.TUNING[key]
        return type(v) == "number" and v or default
    end
    --它自己写给玩家的那句话(读不到确切系数时的退路)
    local function Tip(prefab)
        local tips = GLOBAL.STRINGS.MEDAL_HOVER_TIPS
        local s = type(tips) == "table" and tips[prefab] or nil
        return (type(s) == "string" and s ~= "") and s or nil
    end

    --果冻粉 → 官方 buff_moistureimmunity(medal_spice_defs.lua:3-8)
    SPICE.SPICE_JELLY = function()
        --兜底 day_time=300，不是 total_day_time(480)
        return _L"免疫潮湿 持续" .. FmtTime(V("BUFF_MOISTUREIMMUNITY_DURATION", 300))
    end
    --带电果冻粉 → 官方 buff_electricattack；倍率同官方电击结算
    --(combat.lua:1181-1184 = MULT + WET_MULT x 目标潮湿度)
    SPICE.SPICE_VOLTJELLY = function()
        local m, w = V("ELECTRIC_DAMAGE_MULT", 1.5), V("ELECTRIC_WET_DAMAGE_MULT", 1)
        return string.format(_L"攻击附电x%.1f(潮湿目标至x%.1f) 持续%s",
            m, m + w, FmtTime(V("BUFF_ELECTRICATTACK_DURATION", 300)))
    end
    --荧光粉 → 官方 wormlight_light_greater(wormlight.lua:26 GREATER=4倍时长)
    SPICE.SPICE_PHOSPHOR = function()
        return _L"身体发光 持续" .. FmtTime(V("WORMLIGHT_DURATION", 240) * 4)
    end
    --月树花粉 → sanity.yueshubuff。它重写了 sanity:DoDelta(medal_hook.lua:3410-3421)：
    --常规(暗影)模式下 delta<0 时乘 ABSORB，即理智损失打两折。
    --启蒙模式下反过来是压增益，那是少数情形，括号补一句不展开。
    SPICE.SPICE_MOONTREE_BLOSSOM = function()
        return string.format(_L"理智损失x%.1f 持续%s (启蒙状态下改为压增益)",
            T("MEDAL_BUFF_SANITYREGEN_ABSORB", 0.2),
            FmtTime(T("MEDAL_BUFF_SANITYREGEN_DURATION", 480)))
    end
    --仙人掌花粉 → locomotor 外部速度倍率(medal_buff_defs.lua:100-102)
    SPICE.SPICE_CACTUS_FLOWER = function()
        return string.format(_L"移速x%.1f 持续%s",
            T("QUICKLOCOMOTOR_MULTIPLE", 1.5),
            FmtTime(T("MEDAL_BUFF_QUICKLOCOMOTOR_DURATION", 480)))
    end
    --血糖 → medal_ningxue 标记。它重写了 health:DoDelta(medal_hook.lua:3620-3638)：
    --常规伤害乘 ABSORB，真伤与混沌伤害乘 ABSORB_LESS(减得少)
    SPICE.SPICE_BLOOD_SUGAR = function()
        return string.format(_L"受伤x%.1f(真伤/混沌x%.1f) 持续%s",
            T("MEDAL_BUFF_BLOODSUCKING_ABSORB", 0.5),
            T("MEDAL_BUFF_BLOODSUCKING_ABSORB_LESS", 0.8),
            FmtTime(T("MEDAL_BUFF_BLOODSUCKING_DURATION", 300)))
    end
    --黑暗血糖 → medal_dark_ningxue，减伤不分伤害类型；另可抵御血蜜/时空虚影
    --(抵御时按 *_CONSUME 扣 buff 时长，不是额外效果)
    SPICE.SPICE_RAGE_BLOOD_SUGAR = function()
        return string.format(_L"受伤x%.1f 可抵御血蜜与时空虚影 持续%s",
            T("MEDAL_BUFF_BLOODSUCKING_ABSORB", 0.5),
            FmtTime(T("MEDAL_BUFF_SUCKINGBLOOD_DURATION", 300)))
    end
    --土豆淀粉 → hunger.burnratemodifiers(medal_buff_defs.lua:205-207)
    SPICE.SPICE_POTATO_STARCH = function()
        return string.format(_L"饥饿速度x%.1f 持续%s",
            T("ASSUAGEHUNGER_MULTIPLE", 0.2),
            FmtTime(T("MEDAL_BUFF_ASSUAGEHUNGER_DURATION", 480)))
    end
    --叶肉酱 → eater.ignoresspoilage + 放开 caneat(medal_buff_defs.lua:239-250)
    SPICE.SPICE_PLANTMEAT = function()
        return _L"无视新鲜度且什么都能吃 持续" ..
            FmtTime(T("MEDAL_BUFF_UPAPPETITE_DURATION", 960))
    end
    --曼德拉果酱 → nostiff 标签
    SPICE.SPICE_MANDRAKE_JAM = function()
        return _L"霸体(受击无僵直) 持续" .. FmtTime(T("MEDAL_BUFF_NOSTIFF_DURATION", 480))
    end
    --山力叶酱 → medal_strong 标签 + 把低于1的角色伤害系数补到1
    --(medal_buff_defs.lua:315-322)。标签本身还挂着搬重物相关的判定，
    --那部分散在多处、没有单一系数，用它自己的原话概括。
    SPICE.SPICE_POMEGRANATE = function()
        return string.format(_L"伤害系数不低于1 持续%s%s",
            FmtTime(T("MEDAL_BUFF_STRONG_DURATION", 480)),
            Tip("spice_pomegranate") and (_L"，" .. Tip("spice_pomegranate")) or "")
    end
    --下面两种读不到确切系数，用它自己写给玩家的原话：
    --  灵魂佐料压根没挂 buff(medal_spice_defs.lua:73-74 那行 prefabs 是注释掉的)
    --  秘制酱料改的是 eater 吸收系数，效果随角色而变
    SPICE.SPICE_SOUL = function() return Tip("spice_soul") end
    SPICE.SPICE_POOP = function() return Tip("spice_poop") end

----------------------------------------------------------------
-- 服务端实体行
----------------------------------------------------------------
local function EntityInfo(target, player, add)
    if target == nil or target.components == nil then return end

    local c = target.components

    EmitStructuredRecord(target, add)
    EmitMedalLevel(target, add)
    EmitMedalInfo(target, add)
    EmitFusionMedal(target, add)
    EmitChaos(target, add)
    EmitChaosCreature(target, add)
    EmitUpgradable(c.medal_immortal, _L"不朽等级:", _L"不朽宝石", add)
    EmitUpgradable(c.medal_spacetimeable, _L"时空等级:", _L"时空宝石", add)
    EmitMaterialTable(target.medal_repair_common, _L"可补耐久:", add)
    EmitMaterialTable(target.medal_addexp_loot, _L"可加熟练度:", add)
    EmitPlayerCounters(target, add)

    --勋章组：同一组的勋章不能同时装备(functional_medals.lua:92-99)。
    --这条只在"这一格已经戴了同组的另一枚"时才有意义，单看一枚勋章说
    --"它属于 chefMedal 组"没有任何用——组名是内部标识符，也没有译名。
    --所以这里只在悬停者身上已戴同组勋章、且不是同一枚时才提示冲突。
    --【方法名照抄它的拼写】它给 inventory 挂的是 EquipMedalWithgroupTag
    --(medal_hook.lua:3029，中间那个 g 是小写)，同族还有 EquipMedalWithName /
    --EquipMedalWithTag 三个长得很像的方法。写错一个字母只会静默取不到值。
    --这个方法还顺带处理了融合勋章：戴着融合勋章时，它会去容器里找同组的那枚。
    if type(target.grouptag) == "string" and player ~= nil then
        local pinv = player.components ~= nil and player.components.inventory or nil
        if pinv ~= nil and pinv.EquipMedalWithgroupTag ~= nil then
            local ok, worn = GLOBAL.pcall(pinv.EquipMedalWithgroupTag, pinv, target.grouptag)
            if ok and worn ~= nil and worn ~= target and worn.prefab ~= nil then
                add(_L"冲突:", string.format(_L"与已装备的%s同组，不能同时戴",
                    PrefabName(worn.prefab)), "warn", "gear")
            end
        end
    end

    --传送锚点数(空间/时空勋章、传送塔)。mark_list 是它自己存的标记点表
    --(medal_delivery.lua:101，子表形如 {title=,x=,y=,z=,worldid=})。
    --只报数量不报坐标：坐标一行放不下，而且它自己有专门的传送界面可看。
    local dl = c.medal_delivery
    if dl ~= nil and type(dl.mark_list) == "table" then
        local n = 0
        for _ in pairs(dl.mark_list) do n = n + 1 end
        if n > 0 then
            add(_L"传送锚点:", string.format(_L"%d个", n), "magic", "gear")
        end
    end
end

----------------------------------------------------------------
-- 客户端行
--
-- 这一段完全不过网络：两条信息在客户端本来就有。
--   · STRINGS.MEDAL_HOVER_TIPS —— 它自带的一张 prefab → 中文提示 静态表，
--     随语言文件加载在两端都存在
--   · 勋章等级 —— 走 net 变量 changemedallevelname，客户端直接读
----------------------------------------------------------------
local function ClientInfo(target, add)
    if target == nil or target.prefab == nil then return end

    --玩法提示。它自己的档位判定是 MEDAL_SHOW_INFO > 1(见 medal_hook.lua:5327)，
    --这里照抄：玩家把档位调到"必要内容"时，这类闲话就该一起消失。
    if ShowInfoLevel() > 1 then
        local tips = GLOBAL.STRINGS.MEDAL_HOVER_TIPS
        local s = type(tips) == "table" and tips[target.prefab] or nil
        if type(s) == "string" and s ~= "" then
            --归「描述」组、排在描述行之后：它和描述是同一种东西——
            --一句给人读的整话，不是数值。用 order 压在描述(默认档)之后。
            add(_L"提示:", s, "neutral", "desc", { order = 60 })
        end
    end
end

--Register 会因 id 重复、buff/调味键撞车、字段类型不对而整份拒绝。不看返回值
--就意味着这份适配可以静默失效，而下面那句"已挂载"照打不误——日志会在最需要
--它说实话的时刻骗人。《API说明.md》要求第三方检查返回值，我们自己更得检查。
local function RegisterAdapter()
    if not MedalOn() then return end

    local ok, err = API.Register({
        id = "ipdst:medal",
        entity = EntityInfo,
        client = ClientInfo,
        spice_descs = SPICE,
    })

    if ok then
        DIAG.Notice(_L"能力勋章适配", _L"检测到能力勋章，已按需注册")
    else
        DIAG.Report(_L"能力勋章适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

--本文件本身已由 modmain 的 SimPostInit 检测器按需载入，此时直接注册；
--不能再嵌套 AddSimPostInit，否则新回调可能错过当前这轮初始化。
RegisterAdapter()
