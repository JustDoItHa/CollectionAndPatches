--- 《樱花林》(workshop-1289779251) 适配层
---
--- 读取模组已经挂到实体/世界上的组件、字段、网络变量与运行时本地化文本，
--- 经 IPDST_API 合入既有 IPDST_PANEL 应答。不 require 对方私有脚本、不新建 RPC，
--- 通用生命、当前实际伤害、护甲、耐久、容器等仍只由核心采集一次。

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime, PrefabName = U.FmtNumber, U.FmtTime, U.PrefabName
local SafeCall, NetValue = U.SafeCall, U.NetValue
local API = GLOBAL.IPDST_API
if API == nil then return end

--樱花林在 init_assets 中把自己的图鉴条目并入这张官方表。缓存表引用即可：
--后续原地写入的条目仍然可见，同时避免每次悬停重新 require。
local scrapbookdata = nil

--当前樱花林中文包漏掉了这四条 SPECIALINFO，因此运行时会退回英文。
--只覆盖明确缺失的键，其余说明仍以樱花林自己的运行时翻译为准。
local SPECIALINFO_ZH = {
    CHERRY_BLOSSOM_PINK = _L"一种制作材料，也是皮弗娄牛喜爱的清爽零食。食用后会在一天内小幅提高驯化度。",
    CHERRY_BLOSSOM_WHITE = _L"一种制作材料，也是皮弗娄牛喜爱的清爽零食。食用后会在一天内大幅提高驯化度。",
    CHERRYREPUTATION_TIMEPIECE = _L"手持这枚徽章时，可以得知森林对你及你的行为的看法。",
    CHERRY_FLOWERSEEDS = _L"绿手指须知\n普通品种：袋中装有少量森林花卉种子，可从袋上的图案和翅膀判断预计的品种与颜色。\n首次培育：袋中装有一种由科学与爱培育的新花卉。开袋后，蝶龙会让这种花开始在野外自然出现。\n祝园艺愉快！",
}

--原模组定义了 CHERRIFT 说明，却没有在 cherrift_portal 的图鉴条目上声明复用。
local SPECIALINFO_KEY_OVERRIDES = { cherrift_portal = "CHERRIFT" }

local function CherryOn()
    local tuning = GLOBAL.TUNING or {}
    return type(tuning.CHERRYFOREST_DIFFICULTY) == "number"
end

local function FlowerName(flower)
    if flower == nil then return "?" end
    local registry = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.CHERRYFLOWERREGISTRY or nil
    local descriptions = type(registry) == "table" and registry.DESCRIPTIONS or nil
    local key = string.upper(tostring(flower))
    return (type(descriptions) == "table" and descriptions[key]) or PrefabName(flower)
end

local function SpecialInfoKey(target)
    local prefab = target.prefab
    local override = SPECIALINFO_KEY_OVERRIDES[prefab]
    if override ~= nil then return override end
    local entry = type(scrapbookdata) == "table" and scrapbookdata[prefab] or nil
    local key
    if type(entry) == "table" then
        key = entry.specialinfo or prefab
    else
        local inspectable = target.components ~= nil and target.components.inspectable or nil
        local nameoverride = inspectable ~= nil and inspectable.nameoverride or nil
        if nameoverride ~= nil then
            entry = type(scrapbookdata) == "table" and scrapbookdata[nameoverride] or nil
            key = (type(entry) == "table" and entry.specialinfo) or nameoverride
        end
    end
    return string.upper(tostring(key or prefab))
end

local specialinfo_clean_cache = {}
local function CleanSpecialInfo(block)
    local cached = specialinfo_clean_cache[block]
    if cached ~= nil then return cached end
    local source = block
    local lines = {}
    block = tostring(block):gsub("\r\n", "\n"):gsub("\r", "\n")
    for line in string.gmatch(block .. "\n", "(.-)\n") do
        line = U.Trim(line)
        if line ~= "" then table.insert(lines, line) end
    end
    local cleaned = table.concat(lines, "\n")
    specialinfo_clean_cache[source] = cleaned
    return cleaned
end

--樱花林自己维护了 Scrapbook 的 SPECIALINFO。图鉴条目可能通过 specialinfo
--复用另一个键，不能只拿 prefab 直查；否则数十个别名物品都会漏掉专属说明。
--整个说明只作为一条记录提交，让面板统一换行、截断和缩进，避免樱石巨木这类
--带空段落的文本在第二段突然贴到左边。
local function EmitRuntimeSpecialInfo(target, add)
    if target.prefab == nil then return end
    local strings = GLOBAL.STRINGS or {}
    local special = type(strings.SCRAPBOOK) == "table" and strings.SCRAPBOOK.SPECIALINFO or nil
    local key = SpecialInfoKey(target)
    local block = SPECIALINFO_ZH[key] or (type(special) == "table" and special[key] or nil)
    if type(block) ~= "string" or block == "" then return end
    block = CleanSpecialInfo(block)
    if block ~= "" then
        add(_L"樱花林:", block, "neutral", "desc", { order = 80, late = true })
    end
end

--樱花林自己的声誉分档在 init/init_tuning.lua:70-79，一共十档，且那批
--CHERRYREP_CAP_* 是每一档的【上限】而不是下限——组件里
--`cur <= CHERRYREP_CAP_TRUSTED 就挂 lowcherryrep 标签` 是它自己的用法示范。
--所以判定必须按上限升序找第一个装得下当前值的档；把上限当下限用会让
--除恰好等于阈值的那十个点以外的全部取值低报一档。
--档位名照它的常量名一一对应，不多不少十档(不另造"敌视"这种它没有的档)。
local REP_LEVELS = {
    { "CHERRYREP_CAP_HATE",      10, _L"仇恨"   },
    { "CHERRYREP_CAP_DISLIKE",   20, _L"不喜欢" },
    { "CHERRYREP_CAP_NEUTRAL",   30, _L"中立"   },
    { "CHERRYREP_CAP_TRUSTED",   40, _L"信任"   },
    { "CHERRYREP_CAP_GOOD",      50, _L"友好"   },
    { "CHERRYREP_CAP_FRIEND",    60, _L"朋友"   },
    { "CHERRYREP_CAP_HELPER",    70, _L"帮手"   },
    { "CHERRYREP_CAP_LEADER",    80, _L"领袖"   },
    { "CHERRYREP_CAP_PROTECTOR", 90, _L"守护者" },
    { "CHERRYREP_CAP_BFF",       99, _L"挚友"   },
}

--阈值现查 TUNING：它们是模组自己的可调常量，写死会在它调档后悄悄失准。
local function RepCap(def)
    local tuning = GLOBAL.TUNING or {}
    local v = tuning[def[1]]
    return type(v) == "number" and v or def[2]
end

--【常量是下限不是上限】模组自己的判据是 current_rep >= minrep
--(cherrycomponents.lua:64-71 GetCherryReputation)，樱花守望者也是这么分档的
--(cherry_watcher.lua:217-219 >= CAP_FRIEND 判"朋友"、< CAP_DISLIKE 判"敌人")。
--原来按 <= 从低往高找，55 点会报成"朋友"——而同文件的守望者那行同时判成
--"观望"，一行里自相矛盾。改成从高往低找第一个够得着的档。
local function ReputationLevel(value)
    for i = #REP_LEVELS, 1, -1 do
        local def = REP_LEVELS[i]
        if value >= RepCap(def) then return def[3] end
    end
    return REP_LEVELS[1][3]
end

local function EmitReputation(c, add)
    local rep = c.cherryreputation
    if rep == nil then return end
    local current = SafeCall(rep, "GetReputation")
    local maximum = SafeCall(rep, "GetMaxReputation")
    if type(current) ~= "number" then return end
    local text = FmtNumber(current)
    if type(maximum) == "number" then text = text .. "/" .. FmtNumber(maximum) end
    text = text .. _L"（" .. ReputationLevel(current) .. _L"）"
    --配色也落在真实档位边界上：中立及以下告警、朋友以上为正面，
    --免得色块和括号里的档名在同一行里互相矛盾。
    local warn_at = RepCap(REP_LEVELS[3])   --CAP_NEUTRAL
    local good_at = RepCap(REP_LEVELS[6])   --CAP_FRIEND
    add(_L"森林声誉:", text,
        current <= warn_at and "warn" or current >= good_at and "life" or "resource",
        "char", { order = 18 })
end

--声誉徽章借 finiteuses.current 保存声誉值，并不是真的耐久。核心会按语义标签
--跳过那条“耐久”，这里再用正确含义显示。
local function EmitReputationDisplay(target, c, add)
    if target.HasTag == nil or not target:HasTag("reputationdisplayer") then return end
    local uses = c.finiteuses
    if uses == nil or type(uses.current) ~= "number" then return end
    local text = FmtNumber(uses.current)
    if type(uses.total) == "number" and uses.total > 0 then
        text = text .. "/" .. FmtNumber(uses.total)
    end
    text = text .. _L"（" .. ReputationLevel(uses.current) .. _L"）"
    add(_L"森林声誉:", text, "resource", "gear", { order = 18 })
end

local function EnchantName(enchant)
    if enchant == nil then return nil end
    local ui = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.UI or nil
    local bismuth = type(ui) == "table" and ui.BISMUTHENCHANTS or nil
    local names = type(bismuth) == "table" and bismuth.NAMES or nil
    local key = string.upper(tostring(enchant))
    return (type(names) == "table" and names[key]) or tostring(enchant)
end

local function EmitBismuth(c, add)
    local item = c.bismutableitem
    if item ~= nil then
        local enchant = SafeCall(item, "GetEnchant") or item.enchant
        if enchant ~= nil and enchant ~= "" then
            local text = EnchantName(enchant)
            local active = SafeCall(item, "IsActive")
            if type(item.charges) == "number" and type(item.maxcharges) == "number" then
                text = text .. _L"，充能" .. FmtNumber(item.charges) .. "/" .. FmtNumber(item.maxcharges)
                if active == false then text = text .. _L"（已耗尽）" end
            else
                text = text .. _L"（永久）"
            end
            --模组自己的名字是"铋变"(cherry_strings/ch/strings.lua:314 BISMUTHENCHANT)
            add(_L"铋变:", text, active == false and "warn" or "magic",
                "gear", { order = 18 })
        end
    end

    local station = c.bismutable
    if station ~= nil and type(station.spectrum) == "table" then
        --【tonumber 要走 GLOBAL】模组环境只给了十个 Lua 全局(mods.lua:302-315)，
        --tonumber 不在里面，裸调会直接抛 "attempt to call global 'tonumber'"，
        --而这是在 RPC 处理里跑的，一抛就是断线。
        local r = GLOBAL.tonumber(station.spectrum[1]) or 0
        local g = GLOBAL.tonumber(station.spectrum[2]) or 0
        local b = GLOBAL.tonumber(station.spectrum[3]) or 0
        --同上，模组里矿石叫"铋矿"、附魔叫"铋变"，没有"铋晶"这个词
        add(_L"铋变光谱:", string.format(_L"红%.0f%% 绿%.0f%% 蓝%.0f%%", r * 100, g * 100, b * 100),
            "magic", "craft", { order = 21 })
    end
end

local function EmitBattery(c, add)
    local battery = c.friendlyfirebattery
    if battery == nil or type(battery.current) ~= "number" or type(battery.max) ~= "number" then return end
    local text = FmtNumber(battery.current) .. "/" .. FmtNumber(battery.max)
    if type(battery.tier) == "number" then text = text .. _L"（等级" .. FmtNumber(battery.tier) .. _L"）" end
    add(_L"友谊火焰充能:", text, battery.current > 0 and "magic" or "warn", "gear", { order = 22 })
end

local function EmitHive(c, add)
    local hive = c.cherryhive
    if hive ~= nil and SafeCall(hive, "IsInfected") == true then
        --蜂的官方名是"翠蜂"(strings.lua:117 CHERRY_BEE)
        add("", _L"已被翠蜂感染", "warn", "produce", { order = 24 })
    end
    local queen = c.cherryqueenhive
    if queen ~= nil and type(queen.level) == "number" then
        local need = (GLOBAL.TUNING and GLOBAL.TUNING.CHERRY_BEEQUEEN_MORPHLEVEL) or 10
        local text = FmtNumber(queen.level) .. "/" .. FmtNumber(need) .. _L"朵附近花卉"
        if SafeCall(queen, "IsInfected") == true then text = text .. _L"（已转化）" end
        add(_L"蜂后巢感染:", text, queen.level >= need and "warn" or "farm", "produce", { order = 24 })
    end
end

local function EmitRoyalLoot(c, add)
    local royal = c.royallootdropper
    if royal == nil then return end
    if royal.exhausted == true then
        add("", _L"皇家战利品已耗尽", "neutral", "combat", { order = 28 })
    elseif type(royal.resistance) == "number" then
        add(_L"皇家抗性:", _L"剩余" .. FmtNumber(royal.resistance), "defense", "combat", { order = 28 })
    end
end

local function EmitBloomState(c, add)
    local bloom = c.bloomprintlooter
    if bloom ~= nil and bloom.active == true then
        local text = bloom.bloomprint ~= nil and (PrefabName(bloom.bloomprint) .. _L"已就绪") or _L"绽放掉落已就绪"
        add(_L"绽放:", text, "farm", "produce", { order = 25 })
    end

    local plant = c.bloombannerplant
    if plant ~= nil then
        local buffs = {}
        if plant.redbuff == true then table.insert(buffs, _L"红：防枯萎") end
        if plant.bluebuff == true then table.insert(buffs, _L"蓝：快速采摘") end
        if plant.greenbuff == true then table.insert(buffs, _L"绿：快速再生") end
        if plant.yellowbuff == true then table.insert(buffs, _L"黄：增产") end
        if #buffs > 0 then add(_L"花旗增益:", table.concat(buffs, " / "), "farm", "produce", { order = 26 }) end
    end

    local flower = c.cherryflowerdata
    if flower ~= nil and flower.flower ~= nil then
        local text = FlowerName(flower.flower)
        local colours = { red = _L"红", blue = _L"蓝", green = _L"绿", yellow = _L"黄", orange = _L"橙",
            purple = _L"紫", pink = _L"粉", white = _L"白", cyan = _L"青", crimson = _L"深红",
            black = _L"黑", magenta = _L"品红" }
        if flower.colour ~= nil then text = text .. _L"（" .. (colours[flower.colour] or tostring(flower.colour)) .. _L"）" end
        add(_L"花卉品种:", text, "farm", "produce", { order = 27 })
    end
end

--【名字跟它自己的中文包走】樱花林把大部分名字写进 STRINGS.NAMES(cherry_strings/ch/
--strings.lua)，面板里的叫法必须和游戏里一致，否则玩家看到的是两套名字。现取，
--不在 modimport 阶段缓存(它的字符串表在 init 后才写入)；取不到才退回字面量。
local function S(path, fallback)
    local t = GLOBAL.STRINGS
    for key in string.gmatch(path, "[^.]+") do
        t = type(t) == "table" and t[key] or nil
    end
    return type(t) == "string" and t or fallback
end
local function BugTrialName(mode)
    if mode == "expert" then return S("NAMES.CHERRYBUG_CATCHLIST_EXPERT", _L"精英实验") end
    if mode == "speedrun" then return S("NAMES.CHERRYBUG_CATCHLIST_SPEEDRUN", _L"快速实验") end
    return S("NAMES.CHERRYBUG_CATCHLIST", _L"甲虫风暴实验")
end

local function PrefabStringCountText(prefabs)
    if type(prefabs) ~= "table" then return nil end
    local counts = {}
    for _, prefab in ipairs(prefabs) do
        if prefab ~= nil then counts[prefab] = (counts[prefab] or 0) + 1 end
    end
    local parts = {}
    for prefab, count in pairs(counts) do
        table.insert(parts, PrefabName(prefab) .. (count > 1 and ("x" .. count) or ""))
    end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, _L"、") or nil
end

local function EmitBugTrial(target, add)
    if type(target.buglist) ~= "table" or target.minigamename == nil then return end
    --模式名走它自己的 NAMES(甲虫风暴实验/精英实验/快速实验)，和游戏里的叫法一致
    local mode = BugTrialName(target.minigamename)
    local remaining = #target.buglist
    add(_L"捕虫考验:", mode .. (remaining == 0 and _L"（已完成）" or (_L"，剩余" .. remaining .. _L"只")),
        remaining == 0 and "life" or "resource", "world", { order = 20 })
    local names = PrefabStringCountText(target.buglist)
    if names ~= nil then
        add(_L"剩余目标:", names, "farm", "world", { order = 21 })
    end
end

local function EmitCherryPot(c, add)
    local pot = c.cherrypot
    if pot == nil then return end
    local potname = SafeCall(pot, "GetPotName")
    if potname ~= nil then
        add(_L"花盆样式:", PrefabName(potname), "resource", "craft", { order = 22 })
    end
    local plant = SafeCall(pot, "GetPlantItem")
    add(_L"盆栽:", plant ~= nil and PrefabName(plant) or _L"空",
        plant ~= nil and "farm" or "neutral", "produce", { order = 23 })
end

local function EmitPacifier(c, add)
    local pacifier = c.friendlypacifier
    local machine = c.machine
    if pacifier == nil or machine == nil then return end
    local text
    if machine.ison ~= true then
        text = _L"关闭"
    elseif U.IsValid(pacifier.target) and pacifier.target.prefab ~= nil then
        text = _L"开启，正在安抚" .. PrefabName(pacifier.target.prefab)
    else
        text = _L"开启，等待目标"
    end
    --官方名"安抚之心"(strings.lua:266 CHERRY_PACIFIER)
    add(_L"安抚之心:", text, machine.ison == true and "life" or "neutral",
        "world", { order = 22 })
end

local function EmitTrader(target, add)
    if target.prefab ~= "cherrytrader" or type(target.shopscore) ~= "number" then return end
    local t = GLOBAL.TUNING and GLOBAL.TUNING.CHERRYTRADER or {}
    local one = type(t.UPGRADESCORE_ONE) == "number" and t.UPGRADESCORE_ONE or 4
    local two = type(t.UPGRADESCORE_TWO) == "number" and t.UPGRADESCORE_TWO or 8
    local nextscore = target.shopscore < one and one or target.shopscore < two and two or nil
    local text = FmtNumber(target.shopscore)
    if nextscore ~= nil then text = text .. "/" .. FmtNumber(nextscore) .. _L"（下次商店升级）"
    else text = text .. _L"（商店已完成升级）" end
    add(_L"商店关系:", text, nextscore == nil and "life" or "resource", "trade", { order = 18 })
end

local function EmitNestHat(target, c, add)
    if target.prefab ~= "cherry_nesthat" then return end
    local inv = c.inventory
    local egg = SafeCall(inv, "GetItemInSlot", 1)
    if egg ~= nil then
        local progress = type(target.egg_hatching) == "number" and target.egg_hatching or 0
        add(_L"孵化:", PrefabName(egg.prefab) .. " " .. FmtNumber(progress) .. "/10",
            "farm", "produce", { order = 20 })
    end
end

local function EmitMinigame(target, c, add)
    if target.prefab ~= "cherry_foreststatue" or SafeCall(target, "IsMinigameActive") ~= true then return end
    --GetMinigameScore() 会直接结算游戏，绝不能把它当 getter 调用；只读当前跟随者数。
    local score = SafeCall(c.leader, "CountFollowers")
    --模组自己叫"樱花林"，不是"樱桃林"
    add(_L"樱花林小游戏:", _L"进行中" .. (type(score) == "number" and (_L"，当前聚集" .. score .. _L"只") or ""),
        "magic", "world", { order = 20 })
end

local function EmitRift(target, c, add)
    if target.prefab == "cherrift_portal" and type(target._stage) == "number" then
        local maxstage = target._maxstage or (GLOBAL.TUNING and GLOBAL.TUNING.RIFT_LUNAR1_MAXSTAGE) or 3
        local text
        if target._finished == true then
            text = _L"已完成（阶段" .. FmtNumber(target._stage) .. "/" .. FmtNumber(maxstage) .. _L"）"
        else
            text = _L"阶段" .. FmtNumber(target._stage) .. "/" .. FmtNumber(maxstage)
            if type(target._growth) == "number" and type(target._togrow) == "number" then
                text = text .. _L"，成长" .. FmtNumber(target._growth) .. "/" .. FmtNumber(target._togrow)
            end
            local left = SafeCall(c.timer, "GetTimeLeft", "do_stageup")
            if type(left) == "number" then text = text .. _L"（升阶" .. FmtTime(left) .. _L"）" end
        end
        add(_L"裂隙:", PrefabName("cherrift_portal") .. " " .. text,
            target._finished == true and "life" or "magic", "world", { order = 18 })
    end

    local abductor = c.cherriftabductor
    if abductor ~= nil and abductor.enabled == true and type(abductor.abducted) == "table" then
        local count = 0
        for ent in pairs(abductor.abducted) do
            if U.IsValid(ent) then count = count + 1 end
        end
        add(_L"裂隙吸引:", _L"生效中，当前卷入" .. count .. _L"个目标", "warn", "world", { order = 19 })
    end
end

local function EmitRuins(target, c, add)
    if target.prefab == "cherryruinschest" and type(target.restorecharges) == "number" then
        local max = (GLOBAL.TUNING and GLOBAL.TUNING.CHERRYRUINSCHEST_CHARGES_MAX) or 50
        add(_L"积蓄电击:", string.format(_L"%s/%s伤害",
            FmtNumber(target.restorecharges), FmtNumber(max)),
            target.restorecharges > 0 and "magic" or "neutral", "container", { order = 22 })
    elseif target.prefab == "cherryruins_altar" then
        add("", target.centerpiece == true and _L"核心完整，可用" or _L"缺少核心",
            target.centerpiece == true and "magic" or "warn", "craft", { order = 22 })
    elseif target.prefab == "cherryruins_pitcherplant" then
        local full = SafeCall(target, "IsFull")
        local food = SafeCall(target, "GetFood")
        if full ~= nil then
            local text = full and _L"已捕获食物" or _L"空"
            if type(food) == "number" and food > 0 then text = text .. _L"（总饱食度" .. FmtNumber(food) .. _L"）" end
            add(_L"捕食:", PrefabName("cherryruins_pitcherplant") .. " " .. text,
                full and "farm" or "neutral", "produce", { order = 22 })
        end
    end
end

local function EmitPrefabState(target, add)
    if target.prefab == "cherry_goosebush" and target.state ~= nil then
        local names = { normal = _L"正常", shaved = _L"已修剪", overshaved = _L"过度修剪" }
        add(_L"修剪状态:", names[target.state] or tostring(target.state),
            target.state == "overshaved" and "warn" or "farm", "produce", { order = 24 })
    elseif target.prefab == "cherry_bloombanner" or target.prefab == "cherry_bloombanner_item" then
        if target.colour ~= nil and target.colour ~= "" then
            local names = { red = _L"红：防枯萎", blue = _L"蓝：快速采摘", green = _L"绿：快速再生", yellow = _L"黄：增产" }
            add(_L"花旗:", names[target.colour] or tostring(target.colour), "farm", "produce", { order = 24 })
        end
    elseif target.prefab == "cherry_beequeen" and type(target.honeycount) == "number"
        and type(target.honeythreshold) == "number" and target.honeythreshold > 0 then
        add(_L"蜂蜜轨迹:", FmtNumber(target.honeycount) .. "/" .. FmtNumber(target.honeythreshold),
            "warn", "combat", { order = 30 })
    end
end

local function EmitWatcher(target, player, c, add)
    if target.prefab ~= "cherry_watcher" then return end

    local state
    if target._shopowner == true then
        state = S("UI.CUSTOMIZATIONSCREEN.CHERRY_BUGSEASON", _L"甲虫风暴") .. _L"商店"
    elseif target:HasTag("messywatcher") then
        state = _L"巢材凌乱，等待清理"
    elseif SafeCall(c.sleeper, "IsAsleep") == true then
        state = _L"睡眠"
    else
        state = _L"清醒巡守"
    end
    add(_L"守护者状态:", state,
        target._shopowner == true and "magic" or target:HasTag("messywatcher") and "warn" or "life",
        "world", { order = 18 })

    local rep = player ~= nil and player.components ~= nil and player.components.cherryreputation or nil
    local current = SafeCall(rep, "GetReputation")
    if type(current) == "number" then
        local attitude = current >= RepCap(REP_LEVELS[6]) and _L"友善"
            or current < RepCap(REP_LEVELS[2]) and _L"敌视" or _L"观望"
        local memory = type(target.patroled) == "table" and target.patroled[player] or nil
        local text = attitude .. _L"（" .. ReputationLevel(current) .. _L"）"
        if type(memory) == "number" and memory > 0 then
            text = text .. _L"，警戒记录" .. FmtNumber(memory) .. "/3"
        end
        add(_L"对你的态度:", text, attitude == _L"友善" and "life" or attitude == _L"敌视" and "warn" or "resource",
            "world", { order = 19 })
    end

    local patrol = target._patrolling
    if U.IsValid(patrol) then
        local name = patrol == player and _L"你" or U.EntityName(patrol)
        add(_L"巡逻观察:", name, "resource", "world", { order = 20 })
    end

    local cooldown = SafeCall(c.timer, "GetTimeLeft", "spell_cooldown")
    if type(cooldown) == "number" and cooldown > 0 then
        add(_L"守护者法术:", _L"冷却剩余" .. FmtTime(cooldown), "magic", "combat", { order = 24 })
    end
end

local function EmitWirly(target, add)
    if target.prefab ~= "wirlywings" then return end
    local wave = NetValue(target.wirlywave_timeleft)
    local followers = NetValue(target.wirlyfollowers)
    if type(wave) == "number" and wave > 0 then
        add(_L"挥手鼓舞:", _L"剩余" .. FmtTime(wave), "magic", "char", { order = 22 })
    end
    if type(followers) == "number" and followers > 0 then
        add(_L"普通朋友:", FmtNumber(followers) .. _L"位", "life", "char", { order = 23 })
    end
end

local function EmitMiscComponents(c, add)
    local daylily = c.daylilyfriend
    if daylily ~= nil and daylily.isleader == true then
        local bud = daylily.bud
        local who = PrefabName("cherry_daylily")
        add("", bud ~= nil and (who .. _L"正在同行") or (who .. _L"关系已建立（当前离队）"),
            "life", "char", { order = 26 })
    end

    local staff = c.masonstaff
    if staff ~= nil and SafeCall(staff, "IsCasting") == true then
        local text = _L"持续施法中"
        if staff._spelltarget ~= nil and staff._spelltarget.prefab ~= nil then
            text = text .. _L"（目标" .. PrefabName(staff._spelltarget.prefab) .. _L"）"
        end
        --动作名就叫"施放法术"(strings.lua:580 ACTIONS.CASTMASONSPELL.GENERIC)
        add(_L"施放法术:", text, "magic", "gear", { order = 26 })
    end

    local sketch = c.npc_sketchbook
    if sketch ~= nil and sketch.npc ~= nil and sketch.id ~= nil then
        local npc = tostring(sketch.npc)
        if npc == "CARLA" then
            local names = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.NAMES or nil
            npc = (type(names) == "table" and names.CHERRYTRADER_NAME) or _L"卡拉"
        end
        --物品官方名"素描簿"(strings.lua:153 CARLASKETCHBOOK)
        add(_L"素描簿:", npc .. _L" 第" .. tostring(sketch.id) .. _L"页",
            "resource", "craft", { order = 27 })
    end

    local perch = c.bugperchoccupier
    if perch ~= nil and perch.captured ~= nil then
        add("", perch.captured == true and _L"已捕获" or _L"野生",
            perch.captured == true and "farm" or "neutral", "produce", { order = 28 })
    end
end

--私有 debuff 继续并入核心唯一的“加成”行，计时器也仍由核心读取。
local buffnames = {}
    buffnames.cherry_beepoisonbuff = function(inst, target)
        local damage = inst ~= nil and inst.stacks or nil
        if type(damage) == "number" and damage < 0 then
            damage = math.abs(damage)
            if target ~= nil and target.HasTag ~= nil then
                if target:HasTag("allergictobees") then damage = damage * 1.5 end
                if target:HasTag("plantkin") then damage = damage * 0.5 end
                if not target:HasTag("player") then damage = damage * 2 end
            end
            --buff 自己就叫"蜂毒"(strings.lua:313 CHERRY_BEEPOISONBUFF)，不用拼生物名
            return _L"蜂毒（当前每跳" .. FmtNumber(damage) .. _L"伤害）"
        end
        return _L"蜂毒"
    end
    --以下每个名字都取自模组自己的 STRINGS.NAMES(cherry_strings/ch/strings.lua)
    buffnames.buff_bloomyhoney = _L"繁花蜜"
    buffnames.buff_blossomdomestication = _L"繁花驯化"
    buffnames.buff_cherrysorbetfreeze = _L"樱桃冰沙降温"
    buffnames.buff_bismuthmining = _L"铋矿采掘"
    buffnames.buff_masonstar = _L"石匠星光"
    buffnames.buff_wirlycandy_regen = _L"果味糖果"
    buffnames.buff_wirlycandy_minty = _L"薄荷糖果"
    buffnames.buff_wirlycandy_spicy = _L"辣味糖果"
    buffnames.buff_wirlycandy_thorn = _L"仙人掌糖果"
    buffnames.buff_wirlycandy_oblivious = _L"忘忧糖果"
    buffnames.buff_wirlycandy_shadowtarget = _L"软牛轧糖"
    buffnames.buff_wirlycandy_cherrift = _L"晶樱焦糖"
    buffnames.buff_companion_petting = _L"伙伴抚摸"
    buffnames.cherry_beesmoker_buff = _L"蜜蜂烟雾器保护"
    buffnames.wirlywings_sanitybuff = _L"挥手鼓舞"

local function EmitWorldCollection(world, add)
    local c = world.components or {}
    local collection = c.cherryflowercollection
    if collection ~= nil then
        local unlocked = SafeCall(collection, "GetUnlocked")
        if type(unlocked) == "table" then
            local text = _L"已解锁" .. #unlocked .. _L"种花卉"
            if SafeCall(collection, "HasUnlockedAll") == true then text = text .. _L"（已全部收集）" end
            add(_L"花卉图鉴:", text, "farm")
        end
    end
    if c.cherrybugseason ~= nil and GLOBAL.TUNING.CHERRY_BUGSEASON == true then
        add("", string.format(_L"%s进行中",
            S("UI.CUSTOMIZATIONSCREEN.CHERRY_BUGSEASON", _L"甲虫风暴")), "magic")
    end
end

local function EntityInfo(target, player, add)
    if target == nil or target.HasTag == nil then return end
    local c = target.components or {}
    EmitReputation(c, add)
    EmitReputationDisplay(target, c, add)
    EmitBismuth(c, add)
    EmitBattery(c, add)
    EmitHive(c, add)
    EmitRoyalLoot(c, add)
    EmitBloomState(c, add)
    EmitTrader(target, add)
    EmitNestHat(target, c, add)
    EmitMinigame(target, c, add)
    EmitRift(target, c, add)
    EmitRuins(target, c, add)
    EmitPrefabState(target, add)
    EmitWatcher(target, player, c, add)
    EmitBugTrial(target, add)
    EmitCherryPot(c, add)
    EmitPacifier(c, add)
    EmitWirly(target, add)
    EmitMiscComponents(c, add)
    EmitRuntimeSpecialInfo(target, add)
end

local function WorldInfo(world, add)
    if world == nil then return end
    EmitWorldCollection(world, add)
end

--注册失败(尤其 buff_names 与别的适配撞键)时必须让日志说实话，见 ipdst_medal.lua
local function RegisterAdapter()
    if not CherryOn() then return end

    local data_ok, data = GLOBAL.pcall(GLOBAL.require, "screens/redux/scrapbookdata")
    if data_ok and type(data) == "table" then scrapbookdata = data end

    local ok, err = API.Register({
        id = "ipdst:cherryforest",
        entity = EntityInfo,
        world = WorldInfo,
        buff_names = buffnames,
    })

    if ok then
        DIAG.Notice(_L"樱花林适配", _L"检测到樱花林，已按需注册")
    else
        DIAG.Report(_L"樱花林适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
