--- 《田园物语-花卉篇 / Story of Farm》(V0.1.5) 适配层
---
--- 只读取对方已经挂到实体上的字段、组件和运行时本地化名称，经 IPDST_API
--- 合入现有实体应答。食物属性、当前实际伤害、护甲、耐久、移速、保鲜、
--- 农作物压力与生长等通用信息仍由核心采集；这里不 require 私有脚本，
--- 不加网络变量、RPC、定时器或 prefab post-init。

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime, PrefabName = U.FmtNumber, U.FmtTime, U.PrefabName
local SafeCall = U.SafeCall
local API = GLOBAL.IPDST_API
if API == nil then return end

local function StoryOfFarmOn()
    local tuning = GLOBAL.TUNING or {}
    local strings = GLOBAL.STRINGS or {}
    local names = type(strings.NAMES) == "table" and strings.NAMES or nil
    return type(tuning.JT_HEARTWATERINGCAN_USES) == "number"
        and type(names) == "table" and names.JT_SELLBOX ~= nil
end

local function HasTag(inst, tag)
    return inst ~= nil and inst.HasTag ~= nil and inst:HasTag(tag)
end

local function FmtTiles(units)
    if type(units) ~= "number" then return nil end
    local tile = GLOBAL.TILE_SCALE or 4
    local value = units / tile
    if math.abs(value - math.floor(value + .5)) < .005 then
        return string.format(_L"%d格", math.floor(value + .5))
    end
    return (string.format(_L"%.2f格", value):gsub(_L"0+格$", _L"格"))
end

local SELL_PREFABS = {
    carrot = true, corn = true, potato = true, tomato = true,
    asparagus = true, eggplant = true, pumpkin = true, watermelon = true,
    dragonfruit = true, durian = true, garlic = true, onion = true,
    pepper = true, pomegranate = true,
}

--顺序严格复刻 jt_sellbox.lua 的结算链；若别的模组误加了多个价格标签，
--出货箱本身会优先取前面的标签，面板不能擅自改成最高价。
local function TaggedSellValue(item)
    if HasTag(item, "jtsell02") then return 2 end
    if HasTag(item, "jtsell04") then return 4 end
    if HasTag(item, "jtsell05") then return 5 end
    if HasTag(item, "jtsell10") then return 10 end
    return 1
end

local function IsSellable(item)
    if item == nil then return false end
    return HasTag(item, "jt_sell") or HasTag(item, "oceanfish")
        or HasTag(item, "jtsell02") or HasTag(item, "jtsell04")
        or HasTag(item, "jtsell05") or HasTag(item, "jtsell10")
        or SELL_PREFABS[item.prefab] == true
end

local function StackSize(item)
    local stackable = item ~= nil and item.components ~= nil and item.components.stackable or nil
    local count = SafeCall(stackable, "StackSize")
    return type(count) == "number" and count or 1
end

local function EmitSale(target, c, add)
    if target.prefab == "jt_sellbox" then
        local slots = c.container ~= nil and c.container.slots or nil
        if type(slots) ~= "table" then return end
        local total = 0
        for _, item in pairs(slots) do
            --rpchandler 不再检查白名单：进入箱子的每件物品都会按标签结算。
            total = total + StackSize(item) * TaggedSellValue(item)
        end
        add(_L"预计出货:", total > 0
                and (FmtNumber(total) .. _L"枚" .. PrefabName("jt_coin")) or _L"空",
            --颜色键只能用语义色(neutral/life/attack/resource/...)，"trade" 只是分组名，
            --当颜色传会退成灰色，"有货/空箱"的区分就没了；价值类一律 resource。
            total > 0 and "resource" or "neutral", "trade", { order = 18 })
        return
    end

    if not IsSellable(target) then return end
    local each = TaggedSellValue(target)
    local count = StackSize(target)
    local text = FmtNumber(each) .. _L"枚" .. PrefabName("jt_coin") .. _L"/个"
    if count > 1 then
        text = text .. _L"（当前堆叠" .. FmtNumber(each * count) .. _L"枚）"
    end
    add(_L"出售价:", text, "resource", "trade", { order = 18 })
end

local function EmitFlowerPot(target, add)
    if target.prefab ~= "jt_flowerpot" then return end
    local plant = target.jt_flowerpot_plant
    add(_L"盆栽:", type(plant) == "string" and PrefabName(plant) or _L"空",
        plant ~= nil and "farm" or "neutral", "produce", { order = 18 })
end

local function MachineIsOn(machine)
    local value = SafeCall(machine, "IsOn")
    if type(value) == "boolean" then return value end
    return machine ~= nil and machine.ison == true
end

local function FindRecord(inventory)
    --inventory 组件的格子字段是 itemslots，slots 是 container 的；写错等于永远搜不到
    local slots = inventory ~= nil and inventory.itemslots or nil
    if type(slots) ~= "table" then return nil end
    for _, item in pairs(slots) do
        if HasTag(item, "phonograph_record") then return item end
    end
end

local function EmitPhonograph(target, c, add)
    if target.prefab ~= "jt_phonograph" then return end
    local record = FindRecord(c.inventory)
    local active = MachineIsOn(c.machine)
    local text = record ~= nil and PrefabName(record.prefab) or _L"未放入唱片"
    text = text .. (active and _L"（播放中）" or _L"（未播放）")
    add(_L"唱片:", text, active and "farm" or "neutral", "produce", { order = 18 })

    local range = GLOBAL.TUNING and GLOBAL.TUNING.PHONOGRAPH_TEND_RANGE or nil
    local range_text = FmtTiles(range)
    if range_text ~= nil then
        add(_L"播放效果:", (active and _L"每秒" or _L"开启后每秒")
                .. _L"自动照料" .. range_text .. _L"内农作物",
            "farm", "produce", { order = 19 })
    end
end

local function EmitFaucet(target, c, add)
    if target.prefab ~= "jt_gardenfaucet" then return end
    local active = HasTag(target, "watersource") and MachineIsOn(c.machine)
    add("", active and _L"水源开启" or _L"水源关闭",
        active and "farm" or "neutral", "produce", { order = 18 })
end

local FIXED_PARCELS = {
    jt_parcel_01 = { { "twigs", 5 }, { "cutgrass", 5 }, { "log", 4 } },
    jt_parcel_02 = { { "rocks", 4 }, { "flint", 4 }, { "goldnugget", 2 } },
    jt_parcel_03 = { { "berries", 3 }, { "smallmeat", 1 } },
    jt_parcel_04 = { { "meat", 3 }, { "bird_egg", 3 }, { "red_cap", 3 }, { "green_cap", 3 } },
    jt_parcel_05 = { { "winterhat", 1 }, { "rainhat", 1 }, { "icehat", 1 } },
    jt_parcel_06 = { { "hambat", 1 }, { "armorwood", 1 }, { "footballhat", 1 } },
    jt_parcel_07 = { { "lightbulb", 4 }, { "wormlight", 2 }, { "thulecite_pieces", 1 }, { "moon_cap", 1 } },
    jt_parcel_11 = { { "nightmarefuel", 4 }, { "horrorfuel", 2 }, { "voidcloth", 2 } },
    jt_parcel_12 = { { "moonglass", 4 }, { "purebrilliance", 2 }, { "lunarplant_husk", 2 } },
    jt_parcel_13 = { { "jt_greenmineral", 2 }, { "jt_strawberry", 2 } },
}

local RANDOM_PARCELS = {
    jt_parcel_08 = _L"蜘蛛丝×2，犬牙/骨片随机×2，蜂刺/猪皮随机×2，额外战利品随机×1",
    jt_parcel_09 = _L"噩梦燃料×4，活木/红蓝紫宝石随机×1",
    jt_parcel_10 = _L"芦苇/猴尾草随机×2，香蕉/香蕉丛随机×2，棕榈鳞片/种子随机×2",
    jt_parcel_14 = _L"从资源、种子、食物、装备、战利品或生物中随机获得1项",
}

local function FixedParcelText(items)
    local parts = {}
    for _, item in ipairs(items) do
        table.insert(parts, PrefabName(item[1]) .. "×" .. FmtNumber(item[2]))
    end
    return table.concat(parts, _L"、")
end

local function EmitParcel(target, add)
    local fixed = FIXED_PARCELS[target.prefab]
    local random = RANDOM_PARCELS[target.prefab]
    if fixed ~= nil then
        add(_L"包内奖励:", FixedParcelText(fixed), "resource", "trade", { order = 19 })
    elseif random ~= nil then
        add(_L"包内奖励:", random, "resource", "trade", { order = 19 })
    end
end

--道具效果说明(投掷后如何、装备时如何、命中时如何)是"附加属性说明"，不是当前
--状态：读者不会先找它。order=70 对应主文件 ORD.NOTE，排在本组常规行之后；
--冷月光那行带剩余时间，是状态，仍留在前面。
local function EmitUniqueEffects(target, c, add)
    local prefab = target.prefab
    if prefab == "jt_blueperfume" then
        add("", _L"投掷后生成玻璃月莲（制冷与理智光环），持续3分钟",
            "magic", "gear", { order = 70 })
    elseif prefab == "jt_yellowperfume" then
        local range = GLOBAL.TUNING and GLOBAL.TUNING.BOMB_LUNARPLANT_RANGE or nil
        local text = _L"100位面伤害"
        local range_text = FmtTiles(range)
        if range_text ~= nil then text = text .. _L"，范围" .. range_text end
        add(_L"投掷爆炸:", text, "attack", "combat", { order = 70 })
    elseif prefab == "jt_redperfume" then
        add("", _L"喷洒可为可上蜡植物施蜡并永久定型",
            "farm", "gear", { order = 70 })
    elseif prefab == "jt_heartwateringcan" then
        local amount = c.wateryprotection ~= nil and c.wateryprotection.addwetness or nil
        if type(amount) == "number" then
            add(_L"浇水效果:", _L"每次湿度+" .. FmtNumber(amount),
                "farm", "gear", { order = 70 })
        end
    elseif prefab == "jt_wreath_02" then
        add("", _L"装备时提供随身照明", "magic", "gear", { order = 70 })
    elseif prefab == "jt_wreath_04" then
        add("", _L"装备时每秒自动照料1格内农作物",
            "farm", "gear", { order = 70 })
    elseif prefab == "jt_flowerweapon_heart" then
        add("", _L"命中非墙体/工程目标时，若生命未满则恢复5生命",
            "life", "combat", { order = 70 })
    elseif prefab == "jt_bluemoon" then
        local left = SafeCall(c.timer, "GetTimeLeft", "extinguish")
        local text = _L"制冷"
        if type(left) == "number" and left > 0 then
            text = text .. _L"，剩余" .. FmtTime(left)
        end
        --"冷月光"是自造名，模组自己叫"玻璃月莲"(cn.lua:435 JT_BLUEMOON)；
        --而且行名不放目标名。
        add(_L"制冷:", text, "magic", "world", { order = 18 })
    end
end

local function EntityInfo(target, player, add)
    if target == nil or target.prefab == nil then return end
    local c = target.components or {}
    EmitSale(target, c, add)
    EmitFlowerPot(target, add)
    EmitPhonograph(target, c, add)
    EmitFaucet(target, c, add)
    EmitParcel(target, add)
    EmitUniqueEffects(target, c, add)
end

local function RegisterAdapter()
    if not StoryOfFarmOn() then return end
    local ok, err = API.Register({
        id = "ipdst:storyoffarm",
        entity = EntityInfo,
    })
    if ok then
        DIAG.Notice(_L"田园物语适配", _L"检测到田园物语-花卉篇，已按需注册")
    else
        DIAG.Report(_L"田园物语适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
