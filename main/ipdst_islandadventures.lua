--- 《岛屿冒险 - 海难》(workshop-1467214795) / IA Core 共享机制适配层
---
--- 只读取模组已挂到实体/世界上的公开字段、组件和 OnSave 快照，再经 IPDST_API
--- 合入信息面板现有 IPDST_PANEL 应答；不 require 对方私有脚本、不读取闭包上值，
--- 也不新增 RPC。通用生命、伤害、护甲、耐久、燃料、食物三维等仍只由核心采集。
--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime, PrefabName = U.FmtNumber, U.FmtTime, U.PrefabName
local TaskRemaining, SafeCall, SafeSave = U.TaskRemaining, U.SafeCall, U.SafeSave
local API = GLOBAL.IPDST_API
if API == nil then return end

--岛屿冒险与云霄国度都使用 IA Core 的同一批航海、毒素、劈砍、货币等组件。
--只挂这一份采集器：两个模组同时开启也不会重复产生一套信息行。
local function IAOn()
    --可选模组全局必须 rawget：DST strict.lua 会把“读取未声明全局”视为错误，
    --不能用 GLOBAL.XXX ~= nil 这种普通 Lua 中看似安全的写法。
    --【三个握手位】IA_SW_CONFIG 是海难本体，PL_CONFIG 是云霄国度，IA_CONFIG 是
    --IA Core 自己(modmain.lua:4 setfenv 到 GLOBAL 后 :65 赋值)。只装核心、在普通
    --世界里开船(has_ia_boats)的玩法同样用这一批组件——船体/船帆/毒素/劈砍都在
    --核心里——以前少了第三个握手位，这种装法整份适配不注册。世界行仍按
    --island/volcano 标签走，普通世界没有海难天气，不会误报。
    return type(GLOBAL.rawget(GLOBAL, "IA_SW_CONFIG")) == "table"
        or type(GLOBAL.rawget(GLOBAL, "PL_CONFIG")) == "table"
        or type(GLOBAL.rawget(GLOBAL, "IA_CONFIG")) == "table"
end

--火山的一切读数都以"段"计：volcanomanager 的日程用 CYCLE_SEGS=16 段/天，
--祭坛安抚在它自己的日志里也写着 "%d seg appeasement"，与 volcanometer 的
--target_segs/max_segs 同一把尺子。一段 = 1/16 天 = TUNING.SEG_TIME = 30 秒。
--【为什么必须换算】面板里"格"已经是距离单位(1格=4墙体单位，望远范围等用的
--就是它)。让仪表段数也叫"格"，同一块面板上相邻两行的同一个字会是两种量纲。
local function SegsToSeconds(segs)
    if type(segs) ~= "number" then return nil end
    local tuning = GLOBAL.TUNING or {}
    local segtime = type(tuning.SEG_TIME) == "number" and tuning.SEG_TIME
        or (type(tuning.TOTAL_DAY_TIME) == "number" and tuning.TOTAL_DAY_TIME / 16)
        or 30
    return segs * segtime
end

local function SecondsFromSegments(segments)
    if type(segments) ~= "number" then return nil end
    local tuning = GLOBAL.TUNING or {}
    local segtime = tuning.SEG_TIME
    local daytime = tuning.TOTAL_DAY_TIME
    local time = (GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.state ~= nil)
        and GLOBAL.TheWorld.state.time or nil
    if type(segtime) ~= "number" or type(daytime) ~= "number" or type(time) ~= "number" then
        return nil
    end
    local actual = daytime * time
    local time_in_seg = actual - math.floor(actual / segtime) * segtime
    return math.max(0, segments * segtime - time_in_seg)
end

----------------------------------------------------------------
-- 航海：船体、船帆、船桨、拖网与撞角
----------------------------------------------------------------
local function EmitBoat(c, add)
    local health = c.boathealth
    if health ~= nil and type(health.currenthealth) == "number"
        and type(health.maxhealth) == "number" then
        local text = FmtNumber(health.currenthealth) .. "/" .. FmtNumber(health.maxhealth)
        local states = {}
        if health.invincible == true then table.insert(states, _L"无敌") end
        if SafeCall(health, "IsLeaking") == true then table.insert(states, _L"漏水") end
        if #states > 0 then text = text .. _L"（" .. table.concat(states, _L"、") .. _L"）" end
        add(_L"船体:", text, health.currenthealth <= (health.leakinghealth or 0)
            and "warn" or "life", "life", { order = 20 })

        --【不看 moving】它由 boatstartmoving/boatstopmoving 实时翻转
        --(boathealth.lua:37-43)，跟着它出行会让这一行随停走闪烁，而且停靠着
        --比较两条船的时候恰恰看不到——那正是最想比的数。改成常驻，文案说明
        --这是航行时的速率。
        if health.consuming == true
            and type(health.rate) == "number" and health.rate > 0 then
            local rate = health.rate * (type(health.depletionmultiplier) == "number"
                and health.depletionmultiplier or 1)
            local wear = _L"航行时" .. FmtNumber(rate) .. _L"/秒"
            if rate > 0 then wear = wear .. _L"（按当前船体约" .. FmtTime(health.currenthealth / rate) .. _L"）" end
            add(_L"航行损耗:", wear, "warn", "life", { order = 21 })
        end
    end

    local sailable = c.sailable
    if sailable ~= nil then
        local sailor = sailable.sailor
        local sailor_components = sailor ~= nil and sailor.components or nil
        local sailor_state = sailor_components ~= nil and sailor_components.sailor or nil
        --云霄国度的航速保存在 sailor.boatspeed；IA Core 则把船速加到 locomotor。
        --先取专用当前值，取不到再走 IA Core 的当前实际移动速度。
        local speed = sailor_state ~= nil and sailor_state.boat == sailable.inst
            and type(sailor_state.boatspeed) == "number" and sailor_state.boatspeed or nil
        if speed == nil then
            speed = SafeCall(sailor_components ~= nil and sailor_components.locomotor or nil,
                "GetRunSpeed")
        end
        if type(speed) == "number" then
            add(_L"当前航速:", FmtNumber(speed), "resource", "gear", { order = 20 })
        elseif type(sailable.movementbonus) == "number" then
            --这是加值不是倍率(sailor.lua:257 SetExternalSpeedAdder)，而且多为负数
            --(tuning.lua:1378-1418 木筏 -1、圆木筏/结壳船 -2、冲浪板 +0.5)。
            --裸写一个 -2 看不出量级，折成相对威尔逊跑速的百分比作参照。
            local base = (GLOBAL.TUNING or {}).WILSON_RUN_SPEED
            local pct = (type(base) == "number" and base > 0)
                and string.format(_L"（约%s%.0f%%）",
                    sailable.movementbonus >= 0 and "+" or "",
                    sailable.movementbonus / base * 100) or ""
            add(_L"基础航速加值:", FmtNumber(sailable.movementbonus) .. pct,
                "resource", "gear", { order = 20 })
        end
        --船自带的地图视野加值(sailable.lua:15/120-122 maprevealbonus，登船时经
        --sailor.lua:295-297 交给 farseer)：各船差别明显，木筏 0.5 格、货船 1.5 格。
        --单位与 farseer 那行一致(farseer.lua:95 target_radius = bonus * TILE_SCALE)。
        if type(sailable.maprevealbonus) == "number" and sailable.maprevealbonus > 0 then
            add(_L"地图视野加值:", FmtNumber(sailable.maprevealbonus) .. _L"格",
                "resource", "gear", { order = 21 })
        end
    end

    local trawler = c.boattrawler
    if trawler ~= nil and SafeCall(trawler, "IsTrawling") == true
        and type(trawler.distance_counter) == "number" then
        --distance_counter 与 TRAWLNET_ITEM_DISTANCE 都是墙体单位，按面板的
        --距离规矩换算成格(1格=4)再显示，和望远范围/地图视野加值同一把尺子。
        local goal = GLOBAL.TUNING and GLOBAL.TUNING.TRAWLNET_ITEM_DISTANCE or nil
        local text = FmtNumber(trawler.distance_counter / 4)
        if type(goal) == "number" and goal > 0 then
            text = text .. "/" .. FmtNumber(goal / 4)
        end
        --颜色键必须是语义色，"produce" 只是分组名，传作颜色会退成灰色；生产类行用 farm 色
        add(_L"拖网里程:", text .. _L"格", "farm", "produce", { order = 20 })
    end
end

local function EmitBoatEquipment(target, c, add)
    if type(target.sail_speed_mult) == "number" then
        local text = string.format(_L"航速%.0f%%", target.sail_speed_mult * 100)
        if type(target.sail_accel_mult) == "number" then
            text = text .. string.format(_L"，加减速%.0f%%", target.sail_accel_mult * 100)
        end
        add(_L"船帆倍率:", text, "resource", "gear", { order = 22 })
    end

    local oar = c.oar
    if oar ~= nil and type(oar.force) == "number" then
        local text = _L"推力" .. FmtNumber(oar.force)
        if type(oar.max_velocity) == "number" then
            text = text .. _L"，最高航速" .. FmtNumber(oar.max_velocity)
        end
        add(_L"划桨:", text, "resource", "gear", { order = 23 })
    end

    local rammer = c.rammer
    if rammer ~= nil then
        local text = _L"启用航速≥" .. FmtNumber(rammer.minSpeed or 0)
        local damage = GLOBAL.TUNING and GLOBAL.TUNING.QUACKERINGRAM_DAMAGE or nil
        if type(damage) == "number" then
            text = string.format(_L"伤害%s，", FmtNumber(damage)) .. text
        end
        if rammer.wasactive == true then text = text .. _L"（当前启用）" end
        add(_L"冲撞:", text, "attack", "gear", { order = 24 })
    end
end

----------------------------------------------------------------
-- 毒素：当前阶段与实际每跳伤害、防毒类型、附毒与解药
----------------------------------------------------------------
local POISON_TYPE_NAMES = {
    PHYSICAL = _L"物理毒",
    GAS = _L"气体毒",
    INGESTION = _L"食入毒",
}

local function PoisonTypeName(value)
    --没有类型(云霄国度的蝎子只置 poisonous=true)时不能进循环：POISON_TYPES 不在场
    --时 types[key] 与 value 同为 nil，会"匹配"到 pairs 碰到的第一项，随机报一种毒。
    if value == nil then return _L"毒素" end
    local types = GLOBAL.rawget(GLOBAL, "POISON_TYPES") or {}
    for key, name in pairs(POISON_TYPE_NAMES) do
        if types[key] == value then return name end
    end
    return _L"毒素"
end

local function EmitPoison(target, c, add)
    local poisonable = c.poisonable
    if poisonable ~= nil and poisonable.poisoned == true then
        local severity = type(poisonable.severity) == "number" and poisonable.severity or 1
        local damage_scale = SafeCall(poisonable, "GetDamageRampScale")
        local interval_scale = SafeCall(poisonable, "GetIntervalRampScale")
        local level = SafeCall(poisonable, "GetRampLevel")
        local damage = type(poisonable.damage_per_interval) == "number"
            and poisonable.damage_per_interval * severity * (damage_scale or 1) or nil
        local interval = type(poisonable.interval) == "number"
            and poisonable.interval * (interval_scale or 1) or nil
        local parts = {}
        if type(level) == "number" then
            table.insert(parts, string.format(_L"第%d阶段", math.floor(level)))
        end
        if type(damage) == "number" and type(interval) == "number" then
            table.insert(parts, string.format(_L"每%s伤害%s", FmtTime(interval), FmtNumber(damage)))
        end
        if type(poisonable.duration) == "number" and poisonable.duration > 0
            and type(poisonable.start_time) == "number" then
            table.insert(parts, _L"剩余" .. FmtTime(poisonable.duration - (U.GetTime() - poisonable.start_time)))
        else
            table.insert(parts, _L"持续至治愈")
        end
        add(_L"中毒:", table.concat(parts, _L"，"), "warn", "life", { order = 22 })
    elseif poisonable ~= nil and poisonable.immune == true then
        local left = TaskRemaining(poisonable.immunetask)
        add(_L"毒素免疫:", left ~= nil and (_L"剩余" .. FmtTime(left)) or _L"生效中",
            "defense", "life", { order = 22 })
    end

    local blocked = {}
    local blocker = c.poisonblocker
    if blocker ~= nil and type(blocker.blocked_types) == "table" then
        local types = GLOBAL.rawget(GLOBAL, "POISON_TYPES") or {}
        for _, key in ipairs({ "PHYSICAL", "GAS", "INGESTION" }) do
            local value = types[key]
            if value ~= nil and blocker.blocked_types[value] == true then
                blocked[POISON_TYPE_NAMES[key]] = true
            end
        end
    end
    --云霄国度把两种防毒标志直接挂在 equippable 上，而不是 poisonblocker 组件。
    local equippable = c.equippable
    if equippable ~= nil then
        if equippable.poisonblocker == true then blocked[_L"物理毒"] = true end
        if equippable.poisongasblocker == true then blocked[_L"气体毒"] = true end
    end
    local blocked_names = {}
    for _, name in ipairs({ _L"物理毒", _L"气体毒", _L"食入毒" }) do
        if blocked[name] then table.insert(blocked_names, name) end
    end
    if #blocked_names > 0 then add(_L"防毒:", table.concat(blocked_names, _L"、"), "defense", "gear") end

    local combat = c.combat
    if combat ~= nil and combat.poisonous == true then
        local text = combat.gasattack == true and _L"气体毒" or PoisonTypeName(combat.poison_type)
        if type(combat.poisonstrength) == "number" then
            text = text .. _L"（强度" .. FmtNumber(combat.poisonstrength) .. _L"）"
        end
        add(_L"攻击附毒:", text, "attack", "combat", { order = 35 })
    end

    local poison_weapons = {
        spear_poison = _L"物理毒",
        blowdart_poison = _L"物理毒",
        slingshotammo_poison = _L"物理毒",
    }
    if poison_weapons[target.prefab] ~= nil then
        add(_L"命中附毒:", poison_weapons[target.prefab], "attack", "combat", { order = 35 })
    end

    local healer = c.poisonhealer
    if healer ~= nil and healer.enabled == true then
        --【不报免疫时长】poisonhealer.lua:22 治疗时调的是 poisonable:Cure(self.inst)，
        --第二个参数(免疫时长)根本没传，SetImmunityDuration 在两份源码里零调用，
        --immunity_duration 恒为 nil。报出来只会是假数。
        add(_L"解毒:", _L"治愈中毒", "life", "food", { order = 30 })
    end
end

----------------------------------------------------------------
-- 物品与生产：只补 IA 私有字段
----------------------------------------------------------------
local function EmitObsidian(c, add)
    local obsidian = c.obsidiantool
    if obsidian == nil or type(obsidian.charge) ~= "number"
        or type(obsidian.maxcharge) ~= "number" then return end
    local text = FmtNumber(obsidian.charge) .. "/" .. FmtNumber(obsidian.maxcharge)
    if obsidian.charge > 0 and type(obsidian.cooldowntime) == "number"
        and type(obsidian.cooltimer) == "number" then
        text = text .. _L"（下次降档" .. FmtTime(obsidian.cooldowntime - obsidian.cooltimer) .. _L"）"
    end
    --两条会改变打法的规则(obsidiantool.lua:94-95 CanCharge、:106-108 满充能点燃)：
    --雨季攻击不但不涨充能，还会 Sizzle 清零；充满后每次攻击点燃目标。
    local rules = {}
    --Use() 先把 charge 抬到 min(charge+1, maxcharge) 再判是否点燃
    --(obsidiantool.lua:98-108)，所以差一格时的下一击就已经点燃。
    if obsidian.charge + 1 >= obsidian.maxcharge then
        table.insert(rules, _L"满充能攻击点燃目标")
    end
    local world = GLOBAL.TheWorld
    if world ~= nil and world.state ~= nil and world.state.iswetseason == true then
        --iswetseason 就是飓风季(worldstate.lua:24/125 ishurricane = iswetseason)，
        --"雨季"在 IA 里是另一个季节(isgreenseason/ismonsoon)，不能混叫。
        table.insert(rules, _L"飓风季无法充能")
    end
    if #rules > 0 then text = text .. _L"（" .. table.concat(rules, _L"，") .. _L"）" end
    --武器当前伤害会被该组件实时写回 weapon.damage，通用采集器已经显示，不再重复推导。
    add(_L"黑曜充能:", text, "magic", "gear", { order = 25 })
end

local function EmitUtility(c, add)
    local wind = c.windproofer
    local effectiveness = SafeCall(wind, "GetEffectiveness")
    if type(effectiveness) == "number" then
        add(_L"防风:", string.format("%.0f%%", effectiveness * 100), "defense", "gear")
    end

    local telescope = c.telescope
    if telescope ~= nil and type(telescope.range) == "number" then
        --夜里视野减半(telescope.lua:40-41)，报当前实际值并注明
        local isday = GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.state ~= nil
            and GLOBAL.TheWorld.state.isday == true
        local r = isday and telescope.range or telescope.range / 2
        add(_L"望远范围:", FmtNumber(r / 4) .. _L"格" .. (isday and "" or _L"(夜间减半)"),
            "resource", "gear", { order = 30 })
    end

    local currency = c.currency
    if currency ~= nil and type(currency.gacha_value) == "number" and currency.gacha_value > 0 then
        add(_L"老虎机价值:", FmtNumber(currency.gacha_value), "resource", "trade")
    end

    local fuse = c.fuse
    if fuse ~= nil and fuse.consuming == true and type(fuse.fusetime) == "number" then
        add(_L"引信:", _L"剩余" .. FmtTime(fuse.fusetime), "warn", "gear", { order = 10 })
    end

    local farseer = c.farseer
    local reveal = SafeCall(farseer, "GetTotalBonus")
    if type(reveal) == "number" and reveal > 0 then
        add(_L"地图视野加值:", FmtNumber(reveal) .. _L"格", "resource", "char", { order = 32 })
    end

    local flotsam = c.flotsamfisher
    if flotsam ~= nil and type(flotsam.lootleft) == "number" then
        add(_L"可打捞:", FmtNumber(flotsam.lootleft) .. _L"次", "farm", "produce")
    end
end

--速度增量 → "移速+5(约+83%)"。这些 delta 是**加值**不是倍率：IA Core 用
--locomotor:SetExternalSpeedAdder 挂上去(ia_foodbuffs.lua:10/52/82)，最终速度 =
--(基础 + 加值) x 倍率(postinit/components/locomotor.lua:736)；tuning 里
--CAFFEINE_FOOD_BONUS_SPEED = 5 旁边就写着 "player base speed plus this"。
--以前按倍率增量乘 100 写成"+500%"，错了一个数量级。括号里给出相对威尔逊基础
--速度(WILSON_RUN_SPEED=6)的百分比，方便和别的加成比较。
local function SpeedAdd(delta)
    local base = GLOBAL.TUNING and GLOBAL.TUNING.WILSON_RUN_SPEED or 6
    local pct = base > 0 and (delta / base * 100) or 0
    return _L"移速" .. (delta >= 0 and "+" or "") .. FmtNumber(delta)
        .. string.format(_L"(约%s%.0f%%)", pct >= 0 and "+" or "", pct)
end

local function EmitIslandFood(c, add)
    local edible = c.edible
    if edible == nil then return end
    if type(edible.caffeinedelta) == "number" and edible.caffeinedelta ~= 0
        and type(edible.caffeineduration) == "number" and edible.caffeineduration > 0 then
        add(_L"咖啡因:", SpeedAdd(edible.caffeinedelta)
            .. _L"，持续" .. FmtTime(edible.caffeineduration), "food", "food", { order = 25 })
    end
    if type(edible.surferdelta) == "number" and edible.surferdelta ~= 0
        and type(edible.surferduration) == "number" and edible.surferduration > 0 then
        add(_L"冲浪增益:", SpeedAdd(edible.surferdelta)
            .. _L"，持续" .. FmtTime(edible.surferduration), "food", "food", { order = 26 })
    end
    if type(edible.autodrydelta) == "number" and edible.autodrydelta ~= 0
        and type(edible.autodryduration) == "number" and edible.autodryduration > 0 then
        local dryrate = GLOBAL.TUNING and GLOBAL.TUNING.HYDRO_FOOD_BONUS_DRY_RATE or nil
        local text = SpeedAdd(edible.autodrydelta)
        if type(dryrate) == "number" then text = text .. _L"，干燥速率加值" .. FmtNumber(dryrate) end
        add(_L"速干增益:", text .. _L"，持续" .. FmtTime(edible.autodryduration),
            "food", "food", { order = 27 })
    end
    if type(edible.autocooldelta) == "number" and edible.autocooldelta ~= 0 then
        add(_L"即时降温:", FmtNumber(edible.autocooldelta) .. _L"度", "food", "food", { order = 28 })
    end
    if type(edible.naughtyvalue) == "number" and edible.naughtyvalue > 0 then
        add(_L"淘气值:", _L"食用后增加" .. FmtNumber(edible.naughtyvalue),
            "warn", "food", { order = 29 })
    end
end

local function EmitHackable(c, add)
    local hack = c.hackable
    if hack == nil then return end
    --云霄国度的新实现是第二个 workable（CanBeWorked/GetWorkLeft），没有旧版
    --canbehacked/product/regen 字段；先识别它，避免把仍需劈砍的对象静默漏掉。
    --【行名跟核心统一】劈砍(ACTIONS.HACK 的官方译名)是个作业动作，与砍/挖/敲同类，走"作业:"；
    --产物走"产物:"、再生走无前缀整句、移植轮次走"剩余收获次数:"——四行的名字
    --与核心 pickable/workable 那几块一模一样，玩家不会看到同一件事两套说法。
    --(竹子同时挂 workable SetWorkAction(ACTIONS.DIG)，bamboo.lua:168-171，
    -- 不统一的话一丛竹子上会并排出现"作业: 挖"和"劈砍: 可采"。)
    if type(hack.CanBeWorked) == "function" and type(hack.GetWorkLeft) == "function" then
        if SafeCall(hack, "CanBeWorked") == true then
            local left = SafeCall(hack, "GetWorkLeft")
            add(_L"作业:", type(left) == "number"
                and string.format(_L"劈砍 还需%s次", FmtNumber(left)) or _L"劈砍",
                "resource", "produce", { order = 25 })
        end
        return
    end
    --照 components/hackable.lua:2 `canbehacked and caninteractwith` 的真值判定，
    --~= false 会把 nil 当成可劈砍
    if hack.canbehacked == true and hack.caninteractwith then
        --maxhacks 绝大多数是 1(组件默认值)，那时进度恒为 0/1，
        --每一丛可砍植物都会挂一句废话。只有真正多刀才值得报次数。
        if type(hack.hacksleft) == "number" and type(hack.maxhacks) == "number"
            and hack.maxhacks > 1 then
            add(_L"作业:", string.format(_L"劈砍 还需%s/共%s次",
                FmtNumber(hack.hacksleft), FmtNumber(hack.maxhacks)),
                "resource", "produce", { order = 25 })
        else
            add("", _L"可劈砍", "farm", "produce", { order = 25 })
        end
        if hack.product ~= nil then
            local n = type(hack.numtoharvest) == "number" and hack.numtoharvest or 1
            add(_L"产物:", PrefabName(hack.product) .. (n > 1 and ("x" .. FmtNumber(n)) or ""),
                "farm", "produce", { order = 25 })
        end
    elseif SafeCall(hack, "IsBarren") == true then
        add("", _L"已枯竭，需施肥", "warn", "produce", { order = 25 })
    else
        local left = type(hack.targettime) == "number" and hack.targettime - U.GetTime()
            or TaskRemaining(hack.task)
        if type(left) == "number" and left > 0 then
            add("", FmtTime(left) .. _L"后重新生长", "farm", "produce", { order = 26 })
        end
    end
    if hack.transplanted == true and type(hack.cycles_left) == "number"
        and type(hack.max_cycles) == "number" and hack.max_cycles > 0 then
        add(_L"剩余收获次数:", FmtNumber(hack.cycles_left) .. "/" .. FmtNumber(hack.max_cycles),
            "farm", "farm", { order = 27 })
    end
    --施肥换来的免枯萎轮数(hackable.lua:214-225 protected_cycles，每砍完一轮减一，
    --:408-415)：夏季枯萎期这是能据以行动的信息。
    if type(hack.protected_cycles) == "number" and hack.protected_cycles > 0 then
        add(_L"施肥保护:", FmtNumber(hack.protected_cycles) .. _L"轮不枯萎",
            "farm", "farm", { order = 27 })
    end
end

local function EmitBreeder(c, add)
    local breeder = c.breeder
    if breeder == nil then return end
    if breeder.seeded == true then
        local text = PrefabName(breeder.product) .. " " .. FmtNumber(breeder.volume or 0)
            .. "/" .. FmtNumber(breeder.max_volume or 0)
        local left = TaskRemaining(breeder.BreedTask)
        if left ~= nil then text = text .. _L"（下次" .. FmtTime(left) .. _L"）" end
        add(_L"鱼场养殖:", text, "farm", "produce", { order = 20 })
    else
        add(_L"鱼场养殖:", _L"未投放鱼卵", "neutral", "produce", { order = 20 })
    end
end

local function EmitSeedable(target, c, add)
    local seed = c.seedable
    if seed == nil or seed.product == nil then return end
    local product = seed.product
    --鱼卵的 product 是加权随机挑选函数(roe.lua:5-18)，投放时才掷一次骰
    --(breeder.lua:167-168)。面板每次刷新去调它等于替玩家反复掷骰、还消耗服务端
    --随机数——报"随机鱼种"即可。
    if type(product) == "function" then
        add(_L"养殖产物:", _L"随机鱼种", "farm", "produce")
    elseif product ~= nil then
        add(_L"养殖产物:", PrefabName(product), "farm", "produce")
    end
end

local function EmitVolcanoItems(target, c, add)
    local appeasement = c.appeasement
    local value = SafeCall(appeasement, "GetValue")
    if type(value) == "number" and value ~= 0 then
        local helpful = value > 0
        --同一个组件同一份数据，行名不该在两个词之间跳；正负进值里
        add(_L"火山祭品:", (helpful and _L"推迟喷发" or _L"提前喷发")
                .. FmtTime(SegsToSeconds(math.abs(value))),
            helpful and "magic" or "warn", "world", { order = 20 })
    end

    --玩家悬停的是祭坛主体；仪表组件实际挂在它的无点击子实体 meterprefab 上。
    local meter = c.volcanometer
    if meter == nil and target.meterprefab ~= nil and target.meterprefab.components ~= nil then
        meter = target.meterprefab.components.volcanometer
    end
    --非旱季祭坛的 UpdateMeterSegs 走 SetEmpty()(volcano_altar.lua:24-36)，
    --target_segs = max_segs = 默认 10 段，读出来是一个假倒计时；只在旱季报。
    local isdry = GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.state ~= nil
        and GLOBAL.TheWorld.state.isdry == true
    if isdry and meter ~= nil and type(meter.target_segs) == "number"
        and type(meter.max_segs) == "number" then
        --祭坛的 UpdateMeterSegs 是把管理器的两个读数直接塞进来的：
        --  target_segs = GetNumSegmentsUntilEruption() —— 字面就是"距喷发还有多少段"
        --  max_segs    = GetNumSegmentsOfEruption()    —— 本轮喷发周期的总长
        --                (volcanoschedule_defs.lua:481 = next_start_seg - start_erupt_seg)
        --所以 max_segs 不是"祭坛安全线"，单独报它对玩家没有意义。真正能用的是
        --它加上 extra_segs 之后的安抚封顶——SetTargetSegs 就 clamp 在这个值上，
        --也就是"最多还能把喷发往后推到什么时候"。
        local extra = type(meter.extra_segs) == "number" and meter.extra_segs or 0
        --【要减掉当前段内已过的时间】UpdateAltars 只在段边界触发
        --(volcanomanager.lua:313-316)，target_segs 是"段边界那一刻剩余的整段数"；
        --直接乘 30 秒最多虚报一整段，而且跟世界行那条"距火山喷发"(同样走
        --SecondsFromSegments)对不上，同一件事两个数。模组自己的描述器也是这么减的。
        local function SegsLeft(n)
            return FmtTime(SecondsFromSegments(n) or SegsToSeconds(n))
        end
        local text = _L"距喷发" .. SegsLeft(meter.target_segs)
            .. _L"，最多可推迟至" .. SegsLeft(meter.max_segs + extra)
        --告警只在真正接近喷发时给。target_segs 是"离喷发还剩多少"
        --(volcanometer:IsFull() 判的是 target_segs <= 0)，所以拿它和 max_segs
        --比大小等于"只要没安抚满就报警"——祭坛几乎永远是红的，等于没有告警。
        add(_L"祭坛读数:", text,
            meter.target_segs <= meter.max_segs * 0.25 and "warn" or "magic",
            "world", { order = 21 })
    end
end

local function EmitMiscState(c, add)
    local fixer = c.autofixer
    if fixer ~= nil then
        --【不报 locked】sea_yard.lua:275 只在 onbuilt 置真，:196 建造动画一放完的
        --onplaced 就置回假，玩家能看见的窗口只有那一瞬，看见了也无从行动。
        local n = type(fixer.users) == "table" and #fixer.users or 0
        add(_L"修船状态:", n > 0 and (_L"正在修理" .. n .. _L"艘船") or _L"空闲", "resource", "craft")
    end

    local gamble = c.gamblingaddiction
    if gamble ~= nil and type(gamble.times_gambled) == "number" and gamble.times_gambled > 0 then
        local loss = SafeCall(gamble, "GetSanityLoss")
        local text = _L"累计" .. math.floor(gamble.times_gambled) .. _L"次"
        if type(loss) == "number" then text = _L"下次理智消耗" .. FmtNumber(loss) .. _L"（" .. text .. _L"）" end
        add(_L"赌博:", text, "warn", "char", { order = 30 })
    end

    local mateable = c.mateable
    if mateable ~= nil then
        if SafeCall(mateable, "PartnerValid") == true then
            --动作官方叫"繁殖"(ACTIONS.MATE)，与下一行的"可繁殖"同一套词
            add("", _L"繁殖中", "farm", "life", { order = 31 })
        elseif SafeCall(mateable, "CanMate") == true then
            add("", _L"当前可繁殖", "farm", "life", { order = 31 })
        end
    end
end

----------------------------------------------------------------
-- 世界：天气与目标模组自己为 Insight 暴露的七类世界机制，再补种群/迁徙
----------------------------------------------------------------
local function IsIslandWorld(world)
    return world ~= nil and world.HasTag ~= nil
        and (world:HasTag("island") or world:HasTag("volcano"))
end

local function EmitShipwreckedWeather(world, add)
    local netc = world.net ~= nil and world.net.components or nil
    local weather = netc ~= nil and netc.shipwreckedweather or nil
    local data = SafeSave(weather)
    if data == nil then return end

    if type(data.hurricane_duration) == "number" and type(data.hurricane_timer) == "number" then
        add(_L"飓风剩余:", FmtTime(data.hurricane_duration - data.hurricane_timer), "warn")
    else
        local kind, seconds = U.PrecipitationTime(data)
        if kind == "until" then
            add(_L"距降雨:", FmtTime(seconds), "resource")
        elseif kind == "remaining" then
            add(_L"降雨剩余:", FmtTime(seconds), "resource")
        elseif kind == "idle" then
            add("", _L"降雨目前不接近", "neutral")
        end
    end

    local st = world.state or {}
    if st.ishailing == true then add("", _L"冰雹进行中", "warn") end
    if st.isgusting == true then
        local text = type(st.gustspeed) == "number" and (_L"风速" .. FmtNumber(st.gustspeed)) or _L"进行中"
        add(_L"强风:", text, "warn")
    end
    if st.ispuddlesactive == true then add("", _L"雨季积水活跃", "warn") end
end

--潮汐是岛屿世界本身的环境状态，不属于“玩家脚下是什么地形”。
local function EmitIslandTide(world, add)
    local tide = world.components ~= nil and world.components.tidalflooding or nil
    local depth = SafeCall(tide, "GetDepth")
    if type(depth) ~= "number" then return end

    local maxdepth = GLOBAL.TUNING ~= nil and GLOBAL.TUNING.MAX_TIDE_LEVEL or nil
    local text = FmtNumber(depth)
    if type(maxdepth) == "number" then text = text .. "/" .. FmtNumber(maxdepth) end
    add(_L"潮汐水位:", text, depth > 0 and "resource" or "neutral")
end

local function EmitVolcanoWorld(world, add)
    local manager = world.components ~= nil and world.components.volcanomanager or nil
    if manager ~= nil then
        local eruption = SecondsFromSegments(SafeCall(manager, "GetNumSegmentsUntilEruption"))
        if eruption ~= nil then
            --与祭坛行、喷发中行统一用"喷发"(源码里一律是 eruption)，行名也短些
            add(_L"距火山喷发:", FmtTime(eruption), eruption <= 30 and "warn" or "magic")
        end
    end

    local netc = world.net ~= nil and world.net.components or nil
    local activity = netc ~= nil and netc.volcanoactivity or nil
    local data = SafeSave(activity)
    if data == nil then return end
    if data.eruption == true and type(data.eruption_timer) == "number" then
        --一次喷发 = 火雨(1 段) + 灰雨(1+5 段) + 烟云，各有 delay 与 duration
        --(volcanoschedule_defs.lua:33)。火雨一停 StopFireRain 就把
        --firerain_duration/delay 清零(volcanoactivity.lua:131-137)，而 eruption 要到
        --烟云散尽才为假；只看火雨会在后面两三分钟一直报"剩余0秒"。
        --按三段各自的 delay+duration 取最晚结束，再减已过时间。
        local ends = 0
        for _, k in ipairs({ "firerain", "ashrain", "smokecloud" }) do
            local d = data[k .. "_duration"]
            local dl = data[k .. "_delay"]
            if type(d) == "number" and d > 0 then
                ends = math.max(ends, d + (type(dl) == "number" and dl or 0))
            end
        end
        local left = ends - data.eruption_timer
        if left > 0 then
            add(_L"火山喷发:", _L"剩余" .. FmtTime(left), "warn")
        end
    end
    if data.minor_eruption == true and type(data.minor_firerains_data) == "table" then
        local count, areas = 0, 0
        for _, v in pairs(data.minor_firerains_data) do
            if type(v) == "table" and type(v.count) == "number" and v.count > 0 then
                count = count + v.count
                areas = areas + 1
            end
        end
        if count > 0 then
            --物品官方名是"火山魔杖"(ia_sc.po STRINGS.NAMES.VOLCANOSTAFF)
            add(_L"火山魔杖余波:", string.format(_L"剩余%d枚火山弹（%d处）", count, areas), "warn")
        end
    end

    --喷发总倒计时之外，再报此刻实际落下的天气；延迟阶段不会提前写成“火雨中”。
    local weather = {}
    local st = world.state or {}
    if st.israiningfire == true then table.insert(weather, _L"火雨") end
    local timer = data.eruption_timer
    local ash_delay = type(data.ashrain_delay) == "number" and data.ashrain_delay or 0
    if data.eruption == true and type(timer) == "number"
        and type(data.ashrain_duration) == "number" and data.ashrain_duration > 0
        and timer >= ash_delay and timer <= ash_delay + data.ashrain_duration then
        table.insert(weather, _L"火山灰雨")
    end
    if type(st.smokecloudintensity) == "number" and st.smokecloudintensity > 0.01 then
        table.insert(weather, string.format(_L"烟云%.0f%%", math.min(1, st.smokecloudintensity) * 100))
    end
    if #weather > 0 then add(_L"火山天气:", table.concat(weather, _L"、"), "warn") end
end

--【已删除】龙卷风来袭 / 虎鲨再次出现 / 海上骑士调查倒计时 / 克拉肯冷却：
--四条都是"下一次首领何时出现"，与 ipdst_worldinfo.lua 顶部那条边界说明冲突
--(猎犬来袭、噩梦阶段等就是照这条删掉的)。天气与火山是环境状态、且祭坛本身
--在游戏里就有仪表，留下不违和；首领刷新表是藏起来的日程，不该由信息面板来答。

local function EmitIslandEcology(world, add)
    local c = world.components or {}
    local doydoy = c.doydoyspawner
    if doydoy ~= nil and type(doydoy.numdoydoys) == "number"
        and type(doydoy.doydoycap) == "number" then
        --只报当前种群数。原先那句"（下次繁殖检查…）"同样是未来事件倒计时，
        --与上面删掉的四条同类，一并去掉。
        local text = FmtNumber(doydoy.numdoydoys) .. "/" .. FmtNumber(doydoy.doydoycap)
        --行名固定写"生物:"，名字进值里(与核心的巢穴行同一副格式)
        add(_L"生物:", PrefabName("doydoy") .. " " .. text,
            doydoy.numdoydoys <= 2 and "warn" or "farm")
    end

    local migration = c.rainbowjellymigration
    if migration ~= nil and SafeCall(migration, "IsMigrationActive") == true then
        add("", _L"彩虹水母新月迁徙中", "magic")
    end
end

--IA 把咖啡因与鱼类效果全部改走 debuff(postinit/components/edible.lua:37 原话
--"We switched to food buffs")，ia_foodbuffs.lua:253-259 一共注册了四个；只译一个的话
--另外三个会在"加成"行里露出英文 prefab 名。
local BUFF_NAMES = {
    --剩余时间继续由核心 debuff 汇总器从 buffover 计时器读取。
    buff_caffeine              = _L"咖啡因提速",
    buff_purple_grouper        = _L"冲浪提速",
    buff_pierrot_fish          = _L"速干",
    buff_tropicalbouillabaisse = _L"提速+速干",
}

local function EntityInfo(target, player, add)
    if target == nil or target.HasTag == nil then return end
    local c = target.components or {}
    EmitBoat(c, add)
    EmitBoatEquipment(target, c, add)
    EmitPoison(target, c, add)
    EmitObsidian(c, add)
    EmitUtility(c, add)
    EmitIslandFood(c, add)
    EmitHackable(c, add)
    EmitBreeder(c, add)
    EmitSeedable(target, c, add)
    EmitVolcanoItems(target, c, add)
    EmitMiscState(c, add)
end

local function WorldInfo(world, add)
    if not IsIslandWorld(world) then return end
    EmitIslandTide(world, add)
    EmitShipwreckedWeather(world, add)
    EmitVolcanoWorld(world, add)
    EmitIslandEcology(world, add)
end

local function RegisterAdapter()
    --本文件由 modmain 在所有模组加载完后按需载入；这里再次校验握手位，
    --防止外部状态在检测与注册之间变化。
    if not IAOn() then return end

    local ok, err = API.Register({
        id = "ipdst:islandadventures",
        entity = EntityInfo,
        world = WorldInfo,
        buff_names = BUFF_NAMES,
    })

    if ok then
        DIAG.Notice(_L"IA Core共享适配", _L"检测到岛屿冒险/云霄国度/IA Core，已按需注册")
    else
        DIAG.Report(_L"IA Core共享适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
