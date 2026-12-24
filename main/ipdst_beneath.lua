--- 《深埋之下 / Beneath the World Below》(0.4.15.7) 适配层
---
--- 深埋之下仍在测试，适配尽量依赖它公开在实体上的组件、方法、标签和字段，
--- 不 require 私有脚本、不取闭包 upvalue，也不增加 RPC、网络变量或常驻任务。
--- 通用血量、伤害、护甲、耐久、燃料、食物、农作物与生长信息仍由核心采集；
--- 这里只补真菌感染、孢子雾、活体包裹、人工虫洞和深渊蠕虫等专属状态。

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime = U.FmtNumber, U.FmtTime
local SafeCall = U.SafeCall
local API = GLOBAL.IPDST_API
if API == nil then return end

local function BeneathOn()
    return type(GLOBAL.rawget(GLOBAL, "BWBAPI")) == "table"
end

local function HasTag(inst, tag)
    return inst ~= nil and inst.HasTag ~= nil and inst:HasTag(tag)
end

local function Clamp01(value)
    return math.max(0, math.min(1, type(value) == "number" and value or 0))
end

local function Percent(value)
    return FmtNumber(Clamp01(value) * 100) .. "%"
end

local function EquippedChemisProtection(player, infection)
    local equipped = SafeCall(infection, "GetImmuneFromEquipment")
    if type(equipped) == "table" and type(equipped.fungusproofness_chemis) == "number" then
        return equipped.fungusproofness_chemis
    end

    --0.4.15.7 的原方法会直接相加装备字段；其他模组若复用了标签却没给字段，
    --该方法会报错。这里逐项检查数值，让混装时的食物预览仍然安全。
    local inventory = player ~= nil and player.components ~= nil
        and player.components.inventory or nil
    local slots = inventory ~= nil and inventory.equipslots or nil
    if type(slots) ~= "table" then return 0 end
    local total = 0
    for _, item in pairs(slots) do
        if HasTag(item, "fungusinfectionproofer")
            and type(item.fungusinfectionproofer_chemis) == "number" then
            total = total + item.fungusinfectionproofer_chemis
        end
    end
    return total
end

local function EmitFungusInfection(c, add)
    local infection = c.fungusinfection
    if infection == nil then return end

    local current = SafeCall(infection, "GetFungusInfection")
    local maximum = SafeCall(infection, "GetMaxFungusInfection")
    local minimum = SafeCall(infection, "GetMinFungusInfection")
    if type(current) ~= "number" or type(maximum) ~= "number" or maximum <= 0 then return end

    local text = FmtNumber(current) .. "/" .. FmtNumber(maximum)
    if type(minimum) == "number" and minimum > 0 then
        text = text .. _L"（最低" .. FmtNumber(minimum) .. _L"）"
    end

    --GetRate 是组件每帧已经算好的实际净变化，包含天气、潮湿、食物、孢子雾、
    --装备/食物抗性与恢复效果；读取它比在本适配里重算公式更准确，也更耐更新。
    local rate = SafeCall(infection, "GetRate")
    if type(rate) == "number" and math.abs(rate) >= .005 then
        text = text .. string.format(_L"（%+.2f/秒）", rate)
    elseif SafeCall(infection, "IsForceCure") == true then
        text = text .. _L"（治疗中）"
    end

    add(_L"真菌感染:", text,
        (current >= maximum * .2 or (type(rate) == "number" and rate > 0)) and "warn" or "life",
        "char", { order = 22 })
end

local function EmitFungusProtection(target, add)
    if not HasTag(target, "fungusinfectionproofer") then return end
    local physic = target.fungusinfectionproofer_physic
    local chemis = target.fungusinfectionproofer_chemis
    if type(physic) ~= "number" and type(chemis) ~= "number" then return end

    local parts = {}
    if type(physic) == "number" and physic > 0 then
        table.insert(parts, _L"物理" .. Percent(physic))
    end
    if type(chemis) == "number" and chemis > 0 then
        table.insert(parts, _L"化学" .. Percent(chemis))
    end
    if #parts > 0 then
        add(_L"真菌防护:", table.concat(parts, " "), "defense", "gear", { order = 22 })
    end
end

--食用感染没有公开的预览方法，只能按 0.4.15.7 的 OnEatInfection 逐项读取。
--所有入口先做能力检查；深埋之下将来移除某个字段时只会少这一行，不会报错。
local function EmitEatInfection(target, player, c, add)
    local world = GLOBAL.TheWorld
    local pc = player ~= nil and player.components or nil
    local infection = pc ~= nil and pc.fungusinfection or nil
    if world == nil or world.state == nil or world.state.isverdant ~= true
        or infection == nil or c.edible == nil then return end

    local equip_chemis = EquippedChemisProtection(player, infection)
    local inherent = SafeCall(infection, "GetChemisImmuneBonus")
    local multiplier = math.max(0, 1
        - (type(inherent) == "number" and inherent or 0)
        - (type(equip_chemis) == "number" and equip_chemis or 0))

    local delta, chance, hunger_penalty = 0, nil, 0
    if target.prefab == "spoiled_food" then
        delta = 15 * multiplier
    elseif c.perishable ~= nil and multiplier > 0 then
        local current = SafeCall(infection, "GetFungusInfection")
        if type(current) == "number" and current > 0
            and c.edible.degrades_with_spoilage == true then
            local hunger = type(c.edible.hungervalue) == "number" and c.edible.hungervalue or 0
            local hunger_infect = math.floor(hunger / 10 + .5)
            local x = math.max(0, math.min(current, 60))
            local bonus = (math.exp(.5 * (x / 60)) - 1) / (math.exp(.5) - 1)
            local raw_mushroom = HasTag(target, "mushroom")
                and not HasTag(target, "preparedfood")
                and not tostring(target.prefab):find("cooked", 1, true)

            if not raw_mushroom and SafeCall(c.perishable, "IsFresh") == true
                and not HasTag(target, "preparedfood")
                and not tostring(target.prefab):find("cooked", 1, true) then
                chance = bonus
                delta = delta + (2.5 + .5 * hunger_infect) * multiplier * bonus
                hunger_penalty = (1.25 + .5 * hunger_infect) * multiplier * bonus / 175
            elseif SafeCall(c.perishable, "IsStale") == true then
                delta = delta + (2.5 + hunger_infect) * multiplier * bonus
                hunger_penalty = (2.5 + hunger_infect) * multiplier * bonus / 175
            elseif SafeCall(c.perishable, "IsSpoiled") == true then
                delta = delta + (10 + 1.25 * hunger_infect) * multiplier * bonus
                hunger_penalty = (10 + 1.25 * hunger_infect) * multiplier * bonus / 175
            end
        end
    end

    if HasTag(target, "mushroom") and not HasTag(target, "preparedfood")
        and not tostring(target.prefab):find("cooked", 1, true) then
        delta = delta + 7.5 * multiplier
    end

    if delta > .005 then
        local text = "+" .. FmtNumber(delta)
        if type(chance) == "number" and chance > 0 and chance < 1 then
            text = string.format(_L"%.1f%%概率%s", chance * 100, text)
        end
        local hunger = pc.hunger
        if hunger_penalty > 0 and hunger ~= nil and type(hunger.max) == "number" then
            text = text .. _L"，饥饿惩罚+" .. FmtNumber(hunger_penalty * hunger.max)
        end
        --模组自己的说法是"化学真菌感染"(wormstrings.lua:6623 FUNGUSINFECTION_EAT)
        add(_L"化学真菌感染:", text, "warn", "food", { order = 24 })
    end
end

local function EmitFungusAura(target, player, c, add)
    local aura = c.fungusinfectionaura
    if aura == nil or player == nil or player == target then return end
    local value = SafeCall(aura, "GetAura", player)
    --深埋之下只把负光环换算成感染。【这是未计防护的原始值】它进入总速率前还要乘
    --物理防护系数、有日照时再乘 0.65(fungusinfection.lua:573/581-582)，净变化以
    --玩家那行的 GetRate 为准。
    if type(value) == "number" and value < -.005 then
        add(_L"感染光环:", "+" .. FmtNumber(-value) .. _L"/秒（当前位置，未计防护）",
            "warn", "combat", { order = 23 })
    end
end

--装备栏里带这几类标签之一时，孢子雾强度封顶 0.5(fungusfog.lua:411-420)。
--这才是"上限50%"那条规则真正的对象——不是火把。
local FOG_CAP_TAGS = { "miasmaimmune", "bearhead", "gasmask", "has_gasmask" }

local function EmitFogLevelCap(target, add)
    for _, tag in ipairs(FOG_CAP_TAGS) do
        if HasTag(target, tag) then
            add("", _L"装备时孢子雾强度上限50%", "defense", "gear", { order = 23 })
            return
        end
    end
end

local function EmitFogProtection(target, add)
    if not HasTag(target, "fungusfogprotection") then return end
    --【物品栏道具不出行】带这个标签的物品栏道具只有火把与打火机
    --(fungusfogprotection.lua:18-19/35-41)，而封顶 50% 那条规则的条件是装备栏里有
    --fire / miasmaimmune / bearhead / gasmask 一类标签(fungusfog.lua:411-420)——
    --原版火把身上并没有 fire 标签(整个官方脚本里 AddTag("fire") 一次都没出现)，
    --深埋之下也没补。它们真实剩下的作用只有"扔在地上时当半径 0.5 格的庇护物"
    --(庇护搜索排除 INLIMBO，fungusfog.lua:105/391)，不值一行。
    if target.components ~= nil and target.components.inventoryitem ~= nil then return end
    local radius = type(target.fungusfogprotect_rad) == "number"
        and target.fungusfogprotect_rad or 4
    local tile = GLOBAL.TILE_SCALE or 4
    add(_L"孢子雾庇护:", _L"半径" .. FmtNumber(radius / tile) .. _L"格",
        "defense", "world", { order = 23 })
end

local function EmitFogCreatureBuff(c, add)
    local buff = c.fungusfogbuff
    if buff == nil then return end
    local infused = SafeCall(buff, "IsInfused")
    if infused ~= true and buff.infused ~= true then return end

    local parts = {}
    if type(buff.damagemult) == "number" then
        table.insert(parts, _L"伤害x" .. FmtNumber(buff.damagemult))
    end
    if type(buff.damagetakenmult) == "number" then
        table.insert(parts, _L"承伤x" .. FmtNumber(buff.damagetakenmult))
    end
    if type(buff.speedmult) == "number" then
        table.insert(parts, _L"移速x" .. FmtNumber(buff.speedmult))
    end
    add(_L"孢子雾强化:", #parts > 0 and table.concat(parts, " ") or _L"生效中",
        "warn", "combat", { order = 23 })
end

--腐烂食物和孢子在丰沃季位于玩家附近或物品栏时会持续贡献物理感染。这里显示该堆
--食物在当前感染值下的基础贡献；最终净变化仍以玩家行的 GetRate 为准，
--因为装备防护、日光和恢复效果会在组件汇总后继续修正它。
local function EmitCarriedFoodInfection(target, player, c, add)
    local world = GLOBAL.TheWorld
    local pc = player ~= nil and player.components or nil
    local infection = pc ~= nil and pc.fungusinfection or nil
    local forced_spoiled = HasTag(target, "spore") or HasTag(target, "spore_special")
        or HasTag(target, "show_spoiled")
    --模组只把"既可食用又会腐烂"的物品算进物理感染(fungusinfection.lua:392)，外加
    --孢子/show_spoiled 那几类；南瓜灯、格罗姆花、土壤改良剂这些会腐烂但不能吃的
    --不算，以前对它们也出行是错的。
    if world == nil or world.state == nil or world.state.isverdant ~= true
        or infection == nil
        or (not forced_spoiled and (c.perishable == nil or c.edible == nil)) then return end

    local current = SafeCall(infection, "GetFungusInfection")
    if type(current) ~= "number" then return end
    local stack = c.stackable ~= nil and SafeCall(c.stackable, "StackSize") or 1
    if type(stack) ~= "number" or stack < 1 then stack = 1 end
    local stack_mult = 1
    if stack > 1 then
        local normalized = (math.min(stack, 20) - 1) / 19
        stack_mult = 1 + .5 * (math.exp(1.5 * normalized) - 1) / (math.exp(1.5) - 1)
    end

    local freshness = forced_spoiled and 0 or SafeCall(c.perishable, "GetPercent")
    if type(freshness) ~= "number" then return end
    local base = 0
    if freshness < .01 then
        base = .225 * stack * stack_mult
    elseif current > 0 and freshness < .2 then
        base = .15 * stack * stack_mult
    elseif current > 0 and freshness < .5 then
        base = .1 * stack * stack_mult
    end
    if base <= 0 then return end

    local x = math.max(0, math.min(current, 60)) / 60
    local infection_mult = 1 + 2.5 * (math.exp(2 * x) - 1) / (math.exp(2) - 1)
    --模组自己的说法是"物理真菌感染"(wormstrings.lua:6622 FOODINFECTIONRATE)
    add(_L"物理真菌感染:", _L"靠近或携带时基础+" .. FmtNumber(base * infection_mult) .. _L"/分",
        "warn", "food", { order = 25 })
end

local function EmitSlurperBundle(target, add)
    if target.prefab ~= "slurperbundle" or type(target._hunger) ~= "number" then return end
    --上限是 prefab 内常量 HUNGER_MAX(slurperbundle.lua:132)，0.4.15.17 起为 500
    --(早先版本 200)；若后续版本公开实例上限则自动优先使用。存量超过常量时以存量
    --为准，免得常量再改时报出 "350/200" 这种自相矛盾的数。
    local maximum = type(target._hungermax) == "number" and target._hungermax
        or math.max(500, target._hunger)
    local text = FmtNumber(target._hunger) .. "/" .. FmtNumber(maximum)
    --饿到 0 之后每 10 秒一跳(slurperbundle.lua:134)：先吃掉包里的东西，包空了就
    --扣携带者的饥饿，饥饿见底再扣生命(:229-253)。"正在觅食"把它说得太无害。
    if target._hunger <= 0 then text = text .. _L"（已饿，会吞食内容物或吸取携带者饥饿/生命）" end
    add(_L"活体饥饿:", text, target._hunger <= 0 and "warn" or "life",
        "container", { order = 21 })
end

local TECH_NAMES = {
    CELESTIAL = _L"天体",
    SCIENCE = _L"科学",
    MAGIC = _L"魔法",
    ANCIENT = _L"远古",
    SHADOW = _L"暗影",
}

local function EmitTemporaryTech(c, add)
    local tech = c.fxprototyper
    if tech == nil or type(tech.trees) ~= "table"
        or type(tech.trees_uses) ~= "table" then return end

    local categories = {}
    for category, level in pairs(tech.trees) do
        if type(category) == "string" and type(level) == "number"
            and type(tech.trees_uses[category]) == "number"
            and tech.trees_uses[category] > 0 then
            table.insert(categories, category)
        end
    end
    table.sort(categories)
    if #categories == 0 then return end

    local parts = {}
    for _, category in ipairs(categories) do
        local uses = tech.trees_uses[category]
        local maximum = type(tech.trees_maxuses) == "table"
            and tech.trees_maxuses[category] or nil
        local text = (TECH_NAMES[category] or tostring(category))
            .. FmtNumber(tech.trees[category]) .. _L"级 " .. FmtNumber(uses)
        if type(maximum) == "number" then text = text .. "/" .. FmtNumber(maximum) end
        table.insert(parts, text .. _L"次")
    end
    local text = table.concat(parts, _L"，")
    if type(tech.timeleft) == "number" and tech.timeleft > 0 then
        text = text .. _L"（剩余" .. FmtTime(tech.timeleft) .. _L"）"
    end
    add(_L"临时科技:", text, "magic", "char", { order = 23 })
end

local function EmitComplexMine(c, add)
    local mine = c.complex_mine
    if mine == nil then return end
    local text, color
    if mine.issprung == true then
        text, color = _L"已触发", "warn"
    elseif mine.inactive == true then
        text, color = _L"未布置", "neutral"
    else
        text, color = _L"已布置", "attack"
    end
    if type(mine.radius) == "number" and mine.radius > 0 then
        local tile = GLOBAL.TILE_SCALE or 4
        text = text .. _L"（范围" .. FmtNumber(mine.radius / tile) .. _L"格）"
    end
    add(_L"陷阱状态:", text, color, "gear", { order = 22 })
end

local function EmitBuiltWormhole(target, c, add)
    if target.prefab ~= "wormhole" or target.is_built ~= true or c.teleporter == nil then return end
    local paired = c.teleporter.targetTeleporter ~= nil
    --原版 Teleporter 只有 GetEnabled，没有 IsEnabled(van components/teleporter.lua:365-371)；
    --写错方法名等于这半边判据永远走不到，只剩 outuse 一条。
    local enabled = SafeCall(c.teleporter, "GetEnabled")
    local exhausted = target.outuse == true or enabled == false
    local text = exhausted and _L"已耗尽" or paired and _L"已连接" or _L"等待另一端"
    add(_L"人工虫洞:", text,
        exhausted and "warn" or paired and "magic" or "neutral",
        "world", { order = 22 })
end

local function TimerLeft(timer, name)
    local left = SafeCall(timer, "GetTimeLeft", name)
    return type(left) == "number" and left > 0 and left or nil
end

local function EmitEntityTimers(target, c, add)
    if c.timer == nil then return end
    local name, left, group = nil, nil, "produce"
    if target.prefab == "wormbosshole_hole" then
        --"守卫"只是源码注释里的说法，玩家看到的名字是"粘滑的虫窟"与
        --"位置刁钻的神秘植物"(wormstrings.lua:1207/1245)。行名只说这行在讲什么。
        name, left, group = _L"恢复:", TimerLeft(c.timer, "revive"), "world"
    elseif target.prefab == "groundwormportal" then
        name, left, group = _L"传送门剩余:", TimerLeft(c.timer, "close"), "world"
    elseif target.prefab == "mushroom_farm" then
        name, left = _L"丰沃再植冷却:", TimerLeft(c.timer, "verdant_replant_cooldown")
    elseif target.prefab == "pillar_algae" then
        --pillar_algae 的正式中文是"撑地苔藓"(wormstrings.lua:5175)，"洞穴苔柱"是自造名；
        --行名不放目标名，面板标题里已经有了。
        name, left = _L"再生:", TimerLeft(c.timer, "respawn")
    end
    if name ~= nil and left ~= nil then
        add(name, FmtTime(left), "farm", group, { order = 24 })
    end
end

local function EmitMegaWorm(target, add)
    local worm = target.prefab == "worm_megaboss" and target or target.worm
    if type(worm) ~= "table" or type(worm.PhaseLevel) ~= "number"
        or worm.SpikeBreak == nil then return end

    local maxphase = type(GLOBAL.TUNING.WORM_MEGABOSS_LASTPHASE) == "number"
        and GLOBAL.TUNING.WORM_MEGABOSS_LASTPHASE > 0 and 4 or 3
    add(_L"战斗阶段:", FmtNumber(worm.PhaseLevel) .. "/" .. FmtNumber(maxphase),
        worm.PhaseLevel >= maxphase and "warn" or "attack", "combat", { order = 24 })

    if worm.PhaseLevel < 4 and worm.components ~= nil and worm.components.timer ~= nil then
        local left = TimerLeft(worm.components.timer, "spike_cd")
        if left ~= nil then
            add(_L"尖刺状态:", _L"已破坏（" .. FmtTime(left) .. _L"后恢复）",
                "defense", "combat", { order = 25 })
        elseif type(worm.thornuse) == "number" and type(worm.thornusemax) == "number" then
            add(_L"尖刺破坏:", FmtNumber(worm.thornuse) .. "/" .. FmtNumber(worm.thornusemax),
                "attack", "combat", { order = 25 })
        end
    end
end

local function EntityInfo(target, player, add)
    if target == nil or target.prefab == nil then return end
    local c = target.components or {}
    EmitFungusInfection(c, add)
    EmitFungusProtection(target, add)
    EmitFungusAura(target, player, c, add)
    EmitFogProtection(target, add)
    EmitFogLevelCap(target, add)
    EmitFogCreatureBuff(c, add)
    EmitEatInfection(target, player, c, add)
    EmitCarriedFoodInfection(target, player, c, add)
    EmitSlurperBundle(target, add)
    EmitTemporaryTech(c, add)
    EmitComplexMine(c, add)
    EmitBuiltWormhole(target, c, add)
    EmitEntityTimers(target, c, add)
    EmitMegaWorm(target, add)
end

local function WorldInfo(world, add)
    if world == nil or world.state == nil or not HasTag(world, "cave") then return end

    if world.state.isverdant == true and world.state.israining == true then
        add("", _L"丰沃之雨，植物快速生长，可能增加真菌感染", "warn")
    end

    local netc = world.net ~= nil and world.net.components or nil
    local fog = netc ~= nil and netc.fungusfog or nil
    if fog ~= nil and SafeCall(fog, "IsFungusFogActive") == true then
        local left = SafeCall(fog, "GetTimeLeft")
        add(_L"孢子雾:", type(left) == "number" and left > 0
                and (_L"进行中（剩余" .. FmtTime(left) .. _L"）") or _L"进行中",
            "warn")
    end
end

--【登记的是名字，不是效果说明】核心把这张表当名字用：「加成: <名字> <剩余时间>」，
--多条之间只用两个空格并排(ipdst_entityinfo.lua 的 debuff 汇总)。这些 buff 每个都有
--自己的 buffover 计时器(BWB_buffs.lua:21-22)，所以后面一定还会接一个时长；填整段
--效果说明的话，同时挂两三个 buff 时这一行会变成一大段读不动的连排长句。
--"葱沫"、"西瓜霜"取自模组自己的中文(wormstrings.lua:3714/3842)；其余 buff 模组里
--没有 STRINGS.NAMES 词条，只能取短功能名。
local BUFF_NAMES = {
    buff_wormfriend                    = _L"蠕虫友好",
    buff_toadcapimmune                 = _L"防菌33%",
    buff_shroombisqueimmune            = _L"化学防菌50%",
    buff_mixedmushroomsauceimmune      = _L"防菌50%",
    buff_shroombisqueimmune_glow       = _L"化学防菌100%",
    buff_mixedmushroomsauceimmune_glow = _L"防菌75%",
    buff_healingsalve                  = _L"物理防菌100%",
    buff_rocktail                      = _L"装备保鲜",
    buff_spice_scallion                = _L"葱沫",
    buff_spice_watermelon              = _L"西瓜霜",
    buff_cavemanburger                 = _L"免疫黑暗掉智",
    buff_amber_pudding                 = _L"蜂蜜路径",
    --启蒙模式下把正面理智光环乘 0.25(postinit/components/sanityaura.lua:8-17)；
    --喂给装备时 dapperfn 返回 2 x WET_ITEM_DAPPERNESS = -0.2，而 dapperness 进的是
    --sanity.rate，单位是**每秒**(van sanity.lua:523/590/609)，不是每分。
    buff_roast_scallionmeat            = _L"葱肉理智抑制",
}

local SPICE_DESCS = {
    --与官方四种调料同构：效果+数值+时长。参数取自源码——科技
    --fxprototyper:Activate("scallion_knowledge", {CELESTIAL=3}, {CELESTIAL=1}, {CELESTIAL=5}, 240)
    --(bwb_spicedfoods.lua:13)；理智 delta = clamp(目标基础伤害 x 武器伤害/目标最大生命,
    --0.33, 2.0)，疯狂模式回、否则扣双倍(bwb_buff_defs.lua:293-320)。
    SPICE_SCALLION = _L"攻击时理智±0.33~2（疯狂回、否则双倍扣），并临时解锁天体3级科技1次（4分0秒）",
    SPICE_WATERMELON = function()
        local tick = GLOBAL.TUNING.JELLYBEAN_TICK_RATE or 2
        local total = math.floor(60 / tick + .5)
        return string.format(_L"每%s恢复1生命，持续%s（共%d生命）",
            FmtTime(tick), FmtTime(60), total)
    end,
}

local function RegisterAdapter()
    if not BeneathOn() then return end
    local ok, err = API.Register({
        id = "ipdst:beneath",
        entity = EntityInfo,
        world = WorldInfo,
        buff_names = BUFF_NAMES,
        spice_descs = SPICE_DESCS,
    })
    if ok then
        DIAG.Notice(_L"深埋之下适配", _L"检测到深埋之下，已按组件能力注册")
    else
        DIAG.Report(_L"深埋之下适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
