-- renderers：MY_DATA 条目的渲染函数与 fn 装配
local tonumber = _G.tonumber
local unpack = _G.unpack
local MainConvertTemperature = Import(MODROOT .. "modules/show_me/main/temperature_client.lua", env)

local function FormatTemplate(arr)
    return string.format(arr.data.desc, unpack(arr.param))
end

for _, data in pairs(MY_DATA) do
    if data.template then
        data.fn = FormatTemplate
    end
end

-- modmain.lua 中的 round2 是局部函数，此处沿用相同的舍入规则
local round2 = function(num, idp)    -- num处理的目标数字, idp保留的小数位数
    return _G.tonumber(string.format("%." .. (idp or 0) .. "f", num)) -- 例如：idp传入数字为2，则连接字符串是 %.2f
end

-- 实时配置表
local live_config

local function SetConfigTable(config_table)
    live_config = config_table
end

local function DefaultDisplayFn(arr) --输入有一个特殊的结构：{ data, param }。 data 是对 MY_DATA 元素的引用，param 是对数组 p 的引用。
    if arr.data == nil then
        return arr.param_str --以来自服务器的形式显示字符串（没有第一个字符）。 对“@”符号的适配
    end
    if arr.data.sign ~= nil and (tonumber(arr.param[1]) or -1) >= 0 then
        arr.param[1] = "+" .. tostring(arr.param[1])
    end
    local s = arr.data.desc .. " " .. tostring(arr.param[1])
    if arr.data.percent ~= nil then
        s = s .. "%"
    end
    return s
end

local function SplitHintData(value, separator) -- 拆分提示数据
    local parts = {}
    local start = 1
    for first, last in function()
        return string.find(value, separator, start, true)
    end do
        parts[#parts + 1] = value:sub(start, first - 1)
        start = last + 1
    end
    parts[#parts + 1] = value:sub(start)
    return parts
end

-- 将服务器发来的词条拼成提示文字，并返回可见词条数供悬浮框定位
local function FormatHoverHint(encoded_hint)
    local entries = {}
    for _, encoded_entry in ipairs(SplitHintData(encoded_hint, "\2")) do
        if encoded_entry ~= "" then
            -- 编号词条使用 ?编号:参数，旧版文本以 @ 开头
            local _, prefix_end, id = encoded_entry:find("^%?(%d+):")
            local param_str = encoded_entry:sub(prefix_end and prefix_end + 1 or 2)
            local key = MY_DATA_BY_ID[tonumber(id) or 0]
            entries[#entries + 1] = {
                data = key and MY_DATA[key],
                param = SplitHintData(param_str, ","),
                param_str = param_str,
            }
        end
    end

    -- 倒序删掉隐藏词条，将其余词条原地替换成提示文字
    for i = #entries, 1, -1 do
        local entry = entries[i]
        local data = entry.data
        if data and data.hidden ~= nil then
            table.remove(entries, i)
        elseif data and data.fn ~= nil then
            entries[i] = data.fn(entry)
        else
            entries[i] = DefaultDisplayFn(entry)
        end
    end
    return table.concat(entries, "\n"), #entries
end

local function DefaultFraction(arr) --典型输出：“名称：cur / max”
    local cur,mx = arr.param[1], arr.param[2]
    return arr.data.desc .. " " .. cur .. " / " .. mx
end

--农作物
MY_DATA.nutrient.fn = function(arr)
    return string.format(MY_STRINGS.farmplantstress.nutrients_format, arr.param[1] or 0, arr.param[2] or 0, arr.param[3] or 0, arr.param[4] or 0)
end

local function slice(tbl, start)
    local result = {}
    for i = start, #tbl do
        result[#result + 1] = tbl[i]
    end
    return result
end

MY_DATA.stress_tag.fn = function(arr)
    local subArr = slice(arr.param, 2)
    local arr1 = {}
    for key, value in pairs(subArr) do
        table.insert(arr1, MY_STRINGS.farmplantstress.categories[value] or "未知")
    end
    return string.format(MY_STRINGS.farmplantstress.pressure, arr.param[1]) .. "\n" .. table.concat(arr1, ", ")
end


--创建其他tag
MY_DATA.other_tag.fn = function(arr)
    local key = arr.param[1]
    if MY_STRINGS.special_items.notes[key] then
        return MY_STRINGS.special_items.notes[key]
    end
end

MY_DATA.sanity.fn = function(arr)
    local str = DefaultDisplayFn(arr)
    if arr.param[2] == '1' then -- on pick up
        return str .. MY_STRINGS.special_items.onpickup --花朵采摘
    end
    return str
end
--BUFF
MY_DATA.buff.fn = function(arr)
    local name = MY_STRINGS.buffs.names[arr.param[1]] or arr.param[1]
    local bonus = tonumber(arr.param[3])
    local days = arr.param[2]
    if bonus then
        bonus = round2((bonus - 1) * 100)
        if bonus >= 0 then
            bonus = "+" .. tostring(bonus)
        end
    end
    arr.param[1] = name
    arr.param[3] = bonus
    if bonus then
        return name .. ' ' .. tostring(bonus) .. '%'
            .. (days ~= '0' and MY_STRINGS.common.chixu .. tostring(days) .. MY_STRINGS.common.days or '')
    end
    return name .. MY_STRINGS.common.chixu .. tostring(days) .. ' ' .. MY_STRINGS.common.days
end
--生物巢
MY_DATA.children.fn = function(arr)
    local inside = arr.param[1]
    local maximum = arr.param[2]
    local outside = arr.param[3]
    if outside then
        return arr.data.desc .. "(" .. inside .. "+" .. outside .. ") / " .. maximum
    else
        return arr.data.desc .. inside .. " / " .. maximum
    end
end
--BOSS对玩家的伤害信息
MY_DATA.strength.fn = function(arr)
    if not arr.param[2] then
        return DefaultDisplayFn(arr)
    end
    return arr.data.desc .. " " .. tostring(arr.param[1]) .. " ( " .. MY_STRINGS.combat.pvp .. round2(tostring(arr.param[2]) * tostring(arr.param[1]) * 0.01 + tostring(arr.param[1]),1).." )" --BOSS对玩家的伤害值，直接显示常值好了
end

MY_DATA.hp.fn = function(arr)
    if arr.param[2] ~= nil then
        return DefaultFraction(arr)
    end
    return DefaultDisplayFn(arr)
end
MY_DATA.hp.sign = true
MY_DATA.hunger.fn = DefaultFraction
MY_DATA.sanity_character.fn = DefaultFraction

MY_DATA.weight.fn = function(arr)
    local str = DefaultDisplayFn(arr)
    if arr.param[2] then
        str = str .. " (" .. arr.param[2] .. "%)"
    end
    return str
end

MY_DATA.owner.fn = function(arr)
    return arr.data.desc .. " " .. arr.param_str  --如果名称中有逗号，将忽略逗号。
end
MY_DATA.loyal.fn = function(arr)
    if (tonumber(arr.param[1]) or 0) > 9000 then --忠诚大于9000
        return arr.data.desc .. " " .. MY_STRINGS.follower.loyal_forever
    end
    return DefaultDisplayFn(arr)
end

MY_DATA.water.fn = DefaultFraction
MY_DATA.water_poisoned.fn = function(arr)
    return arr.data.desc
end

local function DataTimerFn(seconds)
    if (not seconds) then
        return 'error'
    end
    local total = tonumber(seconds)
    if not total then
        return "???"
    end
    total = math.abs(total)
    local hours = math.floor(total / 3600)
    local mins = math.floor((total % 3600) / 60)
    local secs = math.floor(total % 60)
    return
        (hours > 0 and (hours .. ':'
            .. (mins > 9 and mins or ('0' .. mins)) .. ':'
            .. (secs > 9 and secs or ('0' .. secs))
        ) or ( mins .. ':'
            .. (secs > 9 and secs or ('0' .. secs))
        ))
end

local function DisplayTimeTemplate(arr)
    return string.format(arr.data.desc, DataTimerFn(arr.param[1]))
end

MY_DATA.fuel_value.fn = DisplayTimeTemplate
MY_DATA.freeze_thaw_start.fn = DisplayTimeTemplate
MY_DATA.freeze_thaw_complete.fn = DisplayTimeTemplate
MY_DATA.sleep_wake_attempt.fn = DisplayTimeTemplate
MY_DATA.time_for_next_tool.fn = DisplayTimeTemplate
MY_DATA.rain_start.fn = DisplayTimeTemplate
MY_DATA.rain_stop.fn = DisplayTimeTemplate
MY_DATA.frog_start.fn = DisplayTimeTemplate
MY_DATA.frog_stop.fn = DisplayTimeTemplate

MY_DATA.experiment_time.fn = function(arr)
    return DisplayTimeTemplate(arr)
        .. (arr.param[2] == "1" and " (" .. MY_STRINGS.common.paused .. ")" or "")
end

MY_DATA.king_cane_decay.fn = function(arr)
    return string.format(arr.data.desc, DataTimerFn(arr.param[1]), DataTimerFn(arr.param[2]))
end

MY_DATA.cooldown.fn = function(arr)
    if arr.param[2] == "1" then
        return arr.data.desc .. DataTimerFn(arr.param[1])
    end
    return DefaultDisplayFn(arr)
end

MY_DATA.nightmare_timepiece.fn = function(arr)
    local phase = arr.param[1]
    local label = MY_STRINGS.nightmare_timepiece["nightmare_" .. phase] or phase
    return string.format(arr.data.desc, label, DataTimerFn(arr.param[2]))
end

MY_DATA.fueled_details.fn = function(arr)
    local seconds, percent, paused, structure, efficiency, wear_style, wear_days = unpack(arr.param)
    local has_time = seconds ~= ""
    local common = MY_STRINGS.common
    local time = has_time and DataTimerFn(seconds) or common.stopped
    local percent_text = " ( " .. percent .. "% )"
    local pause_text = paused == "1" and " (" .. common.paused .. ")" or ""
    local lines = {}

    if structure == "1" then
        lines[#lines + 1] = MY_STRINGS.hint.fuel .. time .. percent_text .. pause_text
        if efficiency ~= "" then
            lines[#lines + 1] = string.format(MY_STRINGS.templates.fuel_value, efficiency .. "x")
        end
    end
    if wear_style ~= "" then
        local detail = time
        if not has_time then
            detail = time .. percent_text
        elseif wear_style == "2" then
            detail = wear_days .. common.days
        elseif wear_style == "3" then
            detail = time .. " ( " .. wear_days .. common.days .. " )"
        end
        lines[#lines + 1] = arr.data.desc .. detail .. pause_text
    end
    return table.concat(lines, "\n")
end

MY_DATA.lureplant_progress.fn = function(arr)
    local current, maximum, stage, seconds = unpack(arr.param)
    local strings = MY_STRINGS.minionspawner
    if stage == "meat_only" then
        return strings.lureplant_meat_soon .. DataTimerFn(seconds)
    end
    local counts = string.format(arr.data.desc, current, maximum)
    if stage then
        counts = counts .. " | " .. strings["lureplant_" .. stage] .. DataTimerFn(seconds)
    end
    return counts
end

--植物生长时间
MY_DATA.timer.fn = function(arr)
    local name = arr.param[2]
    local s;
    if MY_STRINGS.timer.names[name] and MY_STRINGS.timer.names[name] ~= "" then
        s = MY_STRINGS.timer.names[name] .. ': '
    else
        s = arr.data.desc .. (name and (' "'..name..'": ') or ': ')
    end
    return s .. DataTimerFn(arr.param[1])
        .. (arr.param[3] == '1' and ' ('..MY_STRINGS.common.paused..')' --作物生长状态
            or (arr.param[3] == '2' and ' ('..MY_STRINGS.common.stopped..')' or ''))
end
--例如：蜂箱，蘑菇农场
MY_DATA.harvest.fn = function(arr)
    local maxproduce = arr.param[3]
    if not maxproduce then
        return DefaultDisplayFn(arr)
    end
    local name = arr.param[1]
    local produce = arr.param[2]
    local count_str = produce .. '/' .. maxproduce
    local tm = arr.param[4]
    local paused = (arr.param[5] == '0')
    if (tm) then
        return count_str .. ', +1 ' .. (_G.STRINGS.NAMES[name:upper()] or name) .. MY_STRINGS.common._in .. DataTimerFn(tm)
            .. (paused and '('..MY_STRINGS.common.paused..')' or '')
    else
        return count_str .. ' ' .. (_G.STRINGS.NAMES[name:upper()] or name)
    end
end


MY_DATA.durability.fn = DefaultFraction
MY_DATA.reinforce.fn = DefaultFraction
--武器上显示的攻击BUFF
MY_DATA.dmg.fn = function(arr)
    local str = DefaultDisplayFn(arr)
    if arr.param[2] then --buff 时间
        str = str .. ' ↑ ' .. DataTimerFn(arr.param[2])
    end
    return str
end
MY_DATA.armor.fn = MY_DATA.dmg.fn
MY_DATA.effectiveness.fn = MY_DATA.dmg.fn

MY_DATA.dmg_with_resist.fn = function(arr)
    local result = string.format(arr.data.desc, MY_STRINGS.hint.dmg, arr.param[1], arr.param[2])
    return arr.param[3] and result .. " ↑ " .. DataTimerFn(arr.param[3]) or result
end

local function DisplayWithUnit(arr, unit)
    -- 旧版第三方描述器可能已经把单位拼进参数
    return DefaultDisplayFn(arr) .. (tonumber(arr.param[1]) and unit or "")
end

MY_DATA.basearmor.fn = function(arr)
    return DisplayWithUnit(arr, MY_STRINGS.armor.point)
end

MY_DATA.precipitationrate.fn = function(arr)
    return DisplayWithUnit(arr, "/s")
end

local function DisplayDays(arr)
    return DisplayWithUnit(arr, MY_STRINGS.common.days)
end

MY_DATA.trade_volcano.fn = DisplayDays
MY_DATA.volcano_erupt.fn = DisplayDays

MY_DATA.shadow_battleaxe.fn = function(arr)
    local level, maximum, kills, next_kills, lifesteal, sanity_loss = unpack(arr.param)
    local strings = MY_STRINGS.shadow_battleaxe
    local result = string.format(arr.data.desc, level, maximum)
    if tonumber(next_kills) > 0 then
        result = result .. " | " .. string.format(strings.kills, kills, next_kills)
    end
    if tonumber(lifesteal) > 0 then
        result = string.format(strings.life_stealing, lifesteal, MY_STRINGS.hint.sanity, sanity_loss) .. "\n" .. result
    end
    return result
end

MY_DATA.temperature.sign = true
MY_DATA.temperature.fn = function(arr)
    arr.param[1] = MainConvertTemperature(arr.param[1])
    return DefaultDisplayFn(arr)
end

-- Temperature: +10, 0:05
MY_DATA.food_temperature.fn = function(arr) -- { temperature, time }
    local temperature_str = arr.param[1]
    if tonumber(temperature_str) > 0 then
        temperature_str = '+' .. temperature_str
    end
    local time_str = DataTimerFn(arr.param[2])
    return MY_STRINGS.edible.temperature .. ': ' .. temperature_str .. ', ' .. time_str
end

MY_DATA.sanity.sign = true
MY_DATA.sanityaura.sign = true
MY_DATA.dmg_character.percent = true
MY_DATA.dmg_character.sign = true
MY_DATA.speed.percent = true
MY_DATA.speed.sign = true
MY_DATA.armor.percent = true
MY_DATA.armor_character.percent = true
MY_DATA.armor_character.sign = true
MY_DATA.waterproof.percent = true
MY_DATA.dmg_bonus.sign = true

MY_DATA.watergainspeed.sign = true
MY_DATA.sip.sign = true

MY_DATA.trade_gold.sign = true
MY_DATA.trade_rock.sign = true

MY_DATA.effectiveness.percent = true
MY_DATA.force.percent = true
MY_DATA.repairer.sign = true

--从STRINGS.NAMES获取物品名称
local showme_item_names = {}
local function GetPrefabFancyName(prefab)
    local product = tostring(prefab or "nil")
    local name = _G.STRINGS.NAMES[string.upper(product)] or showme_item_names[string.upper(product)]
    if name == nil then    --如果NAMES获取不到就获取一个prefab的对象, 为解决部分在容器里不显示中文的问题
        local item = _G.SpawnPrefab(prefab)
        if item then
            if item.GetDisplayName then
                name = string.gsub(item:GetDisplayName(), "\n", "")    --通过对象获取 GetDisplayName
                if name then
                    showme_item_names[string.upper(product)] = name -- 保存到局部变量里
                end
            end
            item:Remove()
            item = nil
        end
    end
    return name or product
end

MY_DATA.children_named.fn = function(arr)
    local prefab, current, maximum = unpack(arr.param)
    local name = prefab ~= "" and GetPrefabFancyName(prefab) or MY_STRINGS.hint.children
    return string.format(arr.data.desc, name, current, maximum)
end

MY_DATA.dryingrack_item.fn = function(arr)
    local prefab, days, custom_name = unpack(arr.param)
    -- 自定义名位于最后一个字段，保留名字里的逗号
    local name = custom_name and table.concat(arr.param, ",", 3) or GetPrefabFancyName(prefab)
    return string.format(arr.data.desc, name, days)
end

MY_DATA.king_cane_gem.fn = function(arr)
    local prefab = arr.param[1]
    local result = string.format(arr.data.desc, GetPrefabFancyName(prefab))
    local effect = MY_STRINGS.king_cane.gem_effects[prefab]
    return effect and result .. " (" .. effect .. ")" or result
end

--烹饪锅
MY_DATA.cookpot.fn = function(arr)
    return arr.data.desc .. " " .. GetPrefabFancyName(arr.param[1])
end
--食物信息
MY_DATA.food.fn = function(arr)
    local hg,sn,hp = arr.param[1],arr.param[2],arr.param[3]
    local show_food_stats_order = live_config.show_food_stats_order
    local show_food_stats_style = live_config.show_food_stats_style
    if show_food_stats_order <= 1 then
        if show_food_stats_style <= 1 then
            return MY_DATA.hunger.desc .. " "..hg.." / "..MY_DATA.sanity.desc.." "..sn.." / "..MY_DATA.hp.desc.." "..hp
        else
            return hg.." / "..sn.." / "..hp
        end
    else
        if show_food_stats_style <= 1 then
            return MY_DATA.hp.desc.." "..hp.." / "..MY_DATA.hunger.desc.." "..hg.." / "..MY_DATA.sanity.desc.." "..sn
        else
            return hp.." / "..hg.." / "..sn
        end
    end
end
--食物填充单位
MY_DATA.units_of.fn = function(arr)
    local units = MY_STRINGS.food_units
    local amount = arr.param[1]
    local tag = arr.param[2]
    local name = units.tags[tag]
    -- 英文在数量为 1 时使用单数单位
    local unit = amount == "1" and units.units_1 or units.units_many
    return amount .. unit .. (name ~= "" and name or tag)
end
--工具可用度：前缀用自身 desc（MY_STRINGS.hint.uses_of），后接 当前/总次数
MY_DATA.uses_of.fn = function(arr)
    return arr.data.desc .. arr.param[1] .. "/" .. arr.param[2]
end
--距离腐烂
MY_DATA.perish.fn = function(arr)
    local days = MY_STRINGS.common.days
    local t1 = arr.param[1]           -- 距下一阶段
    local stage = arr.param[2]        -- "stale" | "spoiled" | "" 
    local t2 = arr.param[3] or t1     -- 距真正腐烂（服务端新增的第3参数）
	local desc = arr.data.desc

    -- 非食物（如 will_die/grow_in 等复用本 fn 的调用），保持原有阶段输出
    if arr.data ~= MY_DATA.perish then
        if stage == "stale" then
            desc = MY_STRINGS.perishable.stale_in
        elseif stage == "spoiled" then
            desc = MY_STRINGS.perishable.spoiled_in
        end
        return desc .. t1 .. days
    end

    local perish_style = live_config.perish_style
    if perish_style == 1 then	-- 阶段：距离不新鲜 / 变质 / 腐烂
        if stage == "stale" then
            desc = MY_STRINGS.perishable.stale_in
        elseif stage == "spoiled" then
            desc = MY_STRINGS.perishable.spoiled_in
        end
        return desc .. t1 .. days

    elseif perish_style == 2 then	-- 两者
        if stage ~= "stale" and stage ~= "spoiled" then	-- 已经变质：没有下一阶段可报，只显示腐烂
            return desc .. t1 .. days
        end
        local stage_desc = (stage == "stale") and MY_STRINGS.perishable.stale_in or MY_STRINGS.perishable.spoiled_in
        return stage_desc .. t1 .. days .. "( " .. t2 .. days .. " )"

    else	-- 默认：距离腐烂
        return desc .. t2 .. days
    end
end
--将生物的距离腐烂定义为距离死亡
local PerishFunction = function(arr)
    return MY_DATA.perish.fn(arr) --Redirect to perish function with another description - "Will die in..."
end

MY_DATA.will_die.fn = PerishFunction
MY_DATA.will_dry.fn = PerishFunction --Здесь тоже просто делаем ссылку.
MY_DATA.grow_in.fn = PerishFunction
MY_DATA.just_time.fn = PerishFunction
--鱼桶返鲜
MY_DATA.fresh.fn = function(arr)
    if (arr.param[1] == "0" or arr.param[1] == "-0") then
        return MY_STRINGS.perishable.already_fresh;
    elseif (arr.param[1] and arr.param[1]:sub(1,1) == '-') then
        return MY_STRINGS.perishable.cheat_fresh;
    end
    return PerishFunction(arr);
end
--冰箱保鲜程度
MY_DATA.frigde.fn = function(arr)
    local v = tonumber(arr.param[1])
    if not v or v ~= v or math.abs(v) == math.huge then
        return "???"
    elseif v == 0 then
        return MY_STRINGS.fridge.norot
    elseif v > 0 then
        local lifetime = 1 / v
        return lifetime < math.huge and (MY_STRINGS.fridge.cold .. round2(lifetime, 2) .. "x") or "???"
    else
        local refresh = -v * 100
        return refresh < math.huge and (MY_STRINGS.fridge.refresh .. round2(refresh, 2) .. "%") or "???"
    end
end

local CONST_COUNT = { ['1'] = '(1)', ['2'] = '(2)', ['3'] = '(3)', ['4'] = '(4)', ['5'] = '(5)', ['6'] = '(6)', ['7'] = '(7)',
     ['8'] = '(8)', ['9'] = '(9)', ['10'] = '(10)', ['11'] = '(11)', ['12'] = '(12)', ['13'] = '(13)', ['14'] = '(14)',
     ['15'] = '(15)', ['16'] = '(16)', ['17'] = '(17)', ['18'] = '(18)', ['19'] = '(19)', ['20'] = '(20)',
     ['21'] = '(21)', ['22'] = '(22)', ['23'] = '(23)', ['24'] = '(24)', ['25'] = '(25)',
     ['26'] = '(26)', ['27'] = '(27)', ['28'] = '(28)', ['29'] = '(29)', ['30'] = '(30)',
     ['31'] = '(31)', ['32'] = '(32)', ['33'] = '(33)', ['34'] = '(34)', ['35'] = '(35)',
     ['36'] = '(36)', ['37'] = '(37)', ['38'] = '(38)', ['39'] = '(39)', ['40'] = '(40)',
     ['0'] = '', --如果没有可堆叠的组件，那么根本不会显示数量。
}

--包裹生物食物信息
--param[1] - 产品
--param[2] - 剩余天数或为零
MY_DATA.perish_product.fn = function(arr)
    local name = GetPrefabFancyName(arr.param[1]) .. (
        CONST_COUNT[arr.param[2]] or ('(' .. tostring(arr.param[2]) .. ')')
    )
    if not arr.param[3] then --未指定时间
        return name
    end
    arr.param[1] = arr.param[3] --dirty hack!!! Preparing for using in PerishFunction
    --arr.param[2] = nil --need not
    return name.. ":" .. PerishFunction(arr) -- desc == ""
end

MY_DATA.fuel.percent = true
MY_DATA.obedience.percent = true
MY_DATA.domest.percent = true
--MY_DATA.fuel.percent = true
--MY_DATA.fuel.percent = true
--MY_DATA.fuel.percent = true
--物品：百分比
MY_DATA.crop.fn = function(arr) -- Product: percent
    return GetPrefabFancyName(arr.param[1]) .. ": " .. tostring(arr.param[2]) .. "%"
end
--用于石果、大理石
MY_DATA.growable.fn = function(arr) -- stage num or name, time, paused (1/0)
    arr=arr.param;
    local stagename = tonumber(arr[1]) and (MY_STRINGS.growable.jieduan .. arr[1]) or arr[1];  --大理石生长
    if MY_STRINGS.growable.stages[stagename] and MY_STRINGS.growable.stages[stagename] ~= "" then
        stagename = MY_STRINGS.growable.stages[stagename]
    end
    local time_str = DataTimerFn(arr[2]);
    return stagename .. (arr[3] == '1' and ' ('..MY_STRINGS.common.paused..') : ' or ' : ') .. time_str;
end
--厨师食物记忆
MY_DATA.food_memory.fn = function(arr)
    local perc = tonumber(arr.param[1])
    perc = perc and (round2(perc * 100) .. '%') or tostring(arr.param[1])
    return arr.data.desc .. '(' .. perc .. '): ' .. DataTimerFn(arr.param[2])
end

return {
    DataTimerFn = DataTimerFn,
    GetPrefabFancyName = GetPrefabFancyName,
    FormatHoverHint = FormatHoverHint,
    SetConfigTable = SetConfigTable,
}