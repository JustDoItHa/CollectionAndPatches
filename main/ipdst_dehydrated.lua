----
--- 《Don't Starve: Dehydrated》(workshop-3004639365) 适配层
---
--- 边界与其余几份内容适配一致：只读它已经挂在实体上的组件与字段，经 IPDST_API
--- 合入本面板现有的 IPDST_PANEL 应答；不 require 它的私有脚本、不新增 RPC、
--- 也不把通用的 perishable/stackable/container 再采一遍。
---
--- 【为什么几乎全走服务端 entity 回调】它的三个 replica 形同虚设：
---   · waterlevel_replica 有四个 netvar(_noneboil/_accepting/_isdepleted 三个
---     net_bool 加一个 net_hash 的 _watertype)，但写 _watertype 的 onwatertype
---     在 components/waterlevel.lua:31-33 被整段注释掉了，那个 netvar 从不被
---     赋值。客户端实际只知道"空/非空"，拿不到 8/10 这种数；
---   · distill_replica 只有 _isfull。
--- 所以水量、进度、盐量、补水数值一律在服务端读。
---
--- 【玩家口渴尤其不能走客户端】player_classified 只同步给本人。悬停别人时
--- thirst_replica 的 Max()/GetPercent()/GetCurrent() 会**静默返回写死的
--- 100/1/100**(components/thirst_replica.lua:67/83/93 一带)——不是读不到而是
--- 读到假值，照着上屏就是骗人。Dehydrated 自己为了让 Insight 能显示他人口渴，专门在
--- 服务端起了每秒全员广播(modcompats/2189004162/prefabs/players.lua)，反过来
--- 正说明客户端本来拿不到。本面板的实体行本就在服务端采集，直接读组件即可。
---
--- 【STRINGS 现查不缓存】它 priority = -10000010001，比本模组晚得多才加载，
--- modimport 阶段拿到的字符串表还没写完；与永不妥协适配同一条纪律。
----

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime, PrefabName = U.FmtNumber, U.FmtTime, U.PrefabName
local API = GLOBAL.IPDST_API
if API == nil then return end

--握手位：constants.lua:640-643 无条件把这四张表挂到 _G，且 tuning.lua:246-248
--把 HYDRATION_* 整批并进 TUNING。两者一起判，比工坊目录名稳，也不会跟别的
--模组的同名全局撞车(WATERTYPE.CLEAN 的字面量是它自己的)。
local function DehydratedOn()
    local watertype = GLOBAL.rawget(GLOBAL, "WATERTYPE")
    local tuning = GLOBAL.TUNING
    return type(watertype) == "table" and watertype.CLEAN == "water_clean"
        and type(tuning) == "table" and type(tuning.HYDRATION_SMALLTINY) == "number"
end

--第二重开关。口渴玩法是可以整个关掉的(tuning.lua:225 IS_ENABLE_THIRST 来自
--配置 enable_thirst)，关掉时 thirst 组件与那批 netvar 根本不会创建
--(postinits/prefabs/player.lua:17 起整块被这个配置包着)。涉及口渴的行必须
--单独判一次，不能只靠模组在场。
local function ThirstOn()
    return GLOBAL.TUNING.IS_ENABLE_THIRST == true
end

--水质名。取自模组自带的中文表(scripts/languages/strings/zh/common.lua:178-184)——
--它是有中文的，早先"只有 en/es/ko/vi"那句判断有误，据此自造了三个名字。
--键取 WATERTYPE 的字面值(constants.lua:1-10)，不去引用它的表，省一次查表也
--免得它改表名时这里跟着崩。
local WATER_NAMES = {
    water_clean     = _L"净水",
    water_dirty     = _L"脏水",
    water_mineral   = _L"矿泉水",
    water_clean_ice = _L"冻结的水",
    water_dirty_ice = _L"冻结的脏水",
    water_salty     = _L"海水",
    none            = _L"无",
}

local function WaterName(watertype)
    if watertype == nil then return _L"空" end
    return WATER_NAMES[watertype] or tostring(watertype)
end

--组内次序。与 ipdst_entityinfo 的 ORD 同一把尺子：核心三围 10、环境 20、
--普通 50。口渴排在血量/饥饿/理智紧后面，补水紧跟"食用:"那一行(默认 50)。
local ORD = {
    --12.5：核心 life 组里 理智=VITAL+2=12、理智速率=VITAL+3=13、饥饿速率=14，
    --整数位全被占了。取 12 或 13 都会与核心行同值，先后就要靠"外部行在核心行
    --之后产出"这条没写在任何地方的默契。order 只做数值比较，小数可以精确插在
    --理智与理智速率之间——"紧随三围"这句才真正成立。
    THIRST   = 12.5, -- 生存状态里紧随三围
    DRUNK    = 26,   -- 环境之后
    HYDRATE  = 51,   -- "食用:"(默认50)之后
    FRESH    = 60,
    LEVEL    = 20,   -- 装备与工具里的存量类
    TOOL     = 25,
    STEAM    = 30,
    COOK     = 10,   -- 生产进度里的主进度
    COOK2    = 12,
    COOK3    = 14,
    SALT     = 20,
    WATERING = 30,
}

local function SafeNum(value, fallback)
    if type(value) == "number" then return value end
    return fallback
end

--组件方法可能被别的模组包过，一律 pcall
local function CallNum(object, method, ...)
    local fn = object ~= nil and object[method] or nil
    if type(fn) ~= "function" then return nil end
    local ok, value = GLOBAL.pcall(fn, object, ...)
    return (ok and type(value) == "number") and value or nil
end

local function CallBool(object, method, ...)
    local fn = object ~= nil and object[method] or nil
    if type(fn) ~= "function" then return nil end
    local ok, value = GLOBAL.pcall(fn, object, ...)
    if not ok then return nil end
    return value and true or false
end

----------------------------------------------------------------
-- 口渴
--
-- 每秒实际流失 = thirstrate * burnrate * burnratemodifiers:Get() * temp_per_dry
-- (components/thirst.lua:155-161 的 DoDec)。前三项是"这个人身上的减耗"，
-- temp_per_dry 是季节与体温的乘数，thirst.lua:20-33 每次结算时现算并存回字段：
-- 夏天高温 x2~x4、冬天低温 x0.25~x0.5、洞穴不受季节影响。
--
-- 【为什么要带上 temp_per_dry】Insight 的那份描述器(modcompats/2189004162/
-- components/thirst.lua)算速率时漏了它，于是盛夏显示的还是基础速率，跟实际
-- 掉得多快对不上。本面板既然在服务端读，就把它乘进去，并在不为 1 时把乘数
-- 明写出来——数字对得上，玩家才知道该躲太阳。
--
-- 变成鬼时它把口渴设成 2/3 并 Pause(postinits/prefabs/player.lua 的 SetToDeath)，
-- 所以 burning 为假时不能报速率，要说"已暂停"。
----------------------------------------------------------------
local function EmitThirst(target, c, add)
    local thirst = c.thirst
    if thirst == nil then return end
    local current = SafeNum(thirst.current, nil)
    local max = SafeNum(thirst.max, nil)
    if current == nil or max == nil or max <= 0 then return end

    local text = string.format("%.0f/%.0f", current, max)

    if thirst.burning == false then
        text = text .. _L" 已暂停"
    elseif SafeNum(thirst.current, 1) <= 0 then
        --口渴归零后 DoDec 不再扣口渴，改按 hurtrate 每秒扣血(thirst.lua:159-167)；
        --这时再报"每天-X"是在描述一个已经不存在的过程。
        local hurt = SafeNum(thirst.hurtrate, 1)
        --死因的官方名是"缺水"(zh/common.lua:255 NAMES.DEHYDRATION)
        text = text .. string.format(_L" 缺水 每秒-%s血", FmtNumber(hurt))
    else
        local rate = SafeNum(thirst.thirstrate, 0)
        local burn = SafeNum(thirst.burnrate, 1)
        local mods = CallNum(thirst.burnratemodifiers, "Get")
        if mods == nil then mods = 1 end
        local temp = SafeNum(thirst.temp_per_dry, 1)
        local day = SafeNum(GLOBAL.TUNING.TOTAL_DAY_TIME, 480)
        local perday = rate * burn * mods * temp * day
        if perday > 0 then
            text = text .. _L" 每天-" .. FmtNumber(perday)
            if math.abs(temp - 1) > 0.005 then
                text = text .. string.format(_L"(环境x%s)", FmtNumber(temp))
            end
        end
    end

    --阈值取它自己的 TUNING.THIRST_THRESH(tuning.lua:168 = .333)，
    --与它 HUD 上口渴条变色的判据同一个数，不另立标准。
    local thresh = SafeNum(GLOBAL.TUNING.THIRST_THRESH, 0.333)
    local sem = (current / max) <= thresh and "warn" or "life"
    add(_L"口渴:", text, sem, "life", { order = ORD.THIRST })
end

----------------------------------------------------------------
-- 补水
--
-- edible:GetThirst(eater) 已经算进了腐败倍率与食物亲和(postinits/components/
-- edible.lua:19-42)，但 foodmemory 递减与 eater.thirstabsorption 不在里面——
-- 它们是在 eater:Eat 里才乘上去的(postinits/components/eater.lua:17-23)。
-- 这跟本面板"食用:"行处理三围的方式完全一致：edible 给基数，这里补上吃的人
-- 那一侧的系数，否则不同角色吃同一份东西显示的收益会写错。
----------------------------------------------------------------
local function EmitHydration(target, player, c, add)
    local edible = c.edible
    if edible == nil or player == nil then return end
    local pc = player.components
    if pc == nil or pc.eater == nil or pc.thirst == nil then return end

    --【准入判断】这个模组给**所有** edible 都补了 GetThirst，没定义就按 hungervalue
    --现算(postinits/components/edible.lua:19-22)。于是原版宝石那类 ELEMENTAL 食物
    --也会算出一个补水值——可它根本吃不下：eater:Eat 第一句就是 PrefersToEat 门槛
    --(postinits/components/eater.lua:12)，不过门连 thirst_delta 都不会算。
    --照搬那道门，别在吃不下的东西上报一个永远不会生效的收益。
    local eater = pc.eater
    local prefers = eater.PrefersToEat or eater.CanEat
    if type(prefers) == "function" then
        local okp, yes = GLOBAL.pcall(prefers, eater, target)
        if okp and yes == false then return end
    end

    local fn = edible.GetThirst
    if type(fn) ~= "function" then return end
    local ok, base = GLOBAL.pcall(fn, edible, player)
    if not ok or type(base) ~= "number" then return end

    local memo = 1
    local foodmemory = pc.foodmemory
    if foodmemory ~= nil and type(foodmemory.GetFoodMultiplier) == "function" then
        local okm, m = GLOBAL.pcall(foodmemory.GetFoodMultiplier, foodmemory, target.prefab)
        if okm and type(m) == "number" then memo = m end
    end
    local absorption = SafeNum(pc.eater.thirstabsorption, 1)

    local value = base * memo * absorption
    if math.abs(value) < 0.005 then return end
    add(_L"补水:", (value > 0 and "+" or "") .. FmtNumber(value),
        "food", "food", { order = ORD.HYDRATE })
end

----------------------------------------------------------------
-- 咖啡因饮品
--
-- 照岛屿冒险适配同一行的写法(ipdst_islandadventures.lua:275-279)：
-- "咖啡因: 移速+25%"。那边的数值来自 edible.caffeinedelta 字段；本模组把
-- 效果写在 oneatenfn 闭包里读不到，改从配方定义反查：声明了
-- prefabs = {"caffeinbuff"} 的饮品就是(prepareddrinks.lua:176/195/214)。
-- 倍率用 TUNING.CAFFEIN_SPEED，它是全局配置，所有咖啡一致，报出来不会错。
--
-- 【不报持续时间】各饮品在闭包里各自改 caffeinbuff_duration——拿铁 x1.5、
-- 卢因茶拿铁 x0.5、烈酒 x3、陈酿 x0.5(prepareddrinks.lua:198/217 等)，
-- 读不到。报默认时长等于对一半饮品说错，宁可不报。
----------------------------------------------------------------
--速度增量 → "移速+25%"，与岛屿冒险适配同一写法；非负才补"+"号。
local function SpeedPct(delta)
    local pct = delta * 100
    return _L"移速" .. (pct >= 0 and "+" or "") .. FmtNumber(pct) .. "%"
end

local caffeine_cache = {}

--prefabs 表里漏写 caffeinbuff、却在 oneatenfn 里直接 AddDebuff 的饮品
--(preparedageddrinks.lua:114-120 量子可乐)——按配方表扫不到，点名补上。
local CAFFEINE_EXPLICIT = { colaquantum = true }

local function IsCaffeineDrink(prefab)
    if CAFFEINE_EXPLICIT[prefab] then return true end
    local cached = caffeine_cache[prefab]
    if cached ~= nil then return cached end
    local found = false
    local ok, cooking = GLOBAL.pcall(GLOBAL.require, "cooking")
    if ok and type(cooking) == "table" and type(cooking.recipes) == "table" then
        for _, pot in pairs(cooking.recipes) do
            local def = type(pot) == "table" and pot[prefab] or nil
            if type(def) == "table" and type(def.prefabs) == "table" then
                for _, bn in ipairs(def.prefabs) do
                    if bn == "caffeinbuff" then
                        found = true
                        break
                    end
                end
            end
            if found then break end
        end
    end
    caffeine_cache[prefab] = found
    return found
end

local function EmitCaffeine(target, c, add)
    if c.edible == nil or type(target.prefab) ~= "string" then return end
    --辣椒调味版(*_spice_caffeinpepper)的 caffeinbuff 已由核心"调味:"行按 SPICES 表
    --报出(含移速与持续时间)，这里再扫配方表会重复一行。
    if c.edible.spice ~= nil then return end
    if not IsCaffeineDrink(target.prefab) then return end
    local speed = GLOBAL.TUNING.CAFFEIN_SPEED
    if type(speed) ~= "number" then return end
    --CAFFEIN_SPEED 是倍率(1.25)，减 1 再乘 100 就是百分比；与 IA 那行同一写法
    add(_L"咖啡因:", SpeedPct(speed - 1), "food", "food",
        { order = ORD.HYDRATE + 1 })
end

----------------------------------------------------------------
-- 水位
--
-- 【为什么在酿造时让位】Insight 的那份描述器(modcompats/2189004162/components/
-- waterlevel.lua:9-13)在 brewing 有产物或走蒸馏时直接返回，理由是这时水已经
-- 变成"正在做的那杯东西"了，再报一次原料水量只会跟酿造行打架。照抄这个判断。
----------------------------------------------------------------
local function EmitWaterLevel(c, add)
    local level = c.waterlevel
    if level == nil then return end
    local brewing = c.brewing
    if brewing ~= nil and (brewing.product ~= nil or brewing.usedistill) then return end

    local current = SafeNum(level.currentwater, nil)
    local max = SafeNum(level.maxwater, nil)
    if current == nil or max == nil or max <= 0 then return end

    --水量为 0 时 watertype 还留着上一次的值，报出来是假的(它自己的描述器
    --也是先判 currentwater > 0 才取 watertype)
    local name = current > 0 and WaterName(level.watertype) or _L"空"
    add(_L"水位:", string.format("%s %s/%s", name, FmtNumber(current), FmtNumber(max)),
        "resource", "gear", { order = ORD.LEVEL })
end

----------------------------------------------------------------
-- 取水保鲜
--
-- waterspoilage 记的是"从这里打出来的水有多新鲜"：装水时按来源的 perishable
-- 剩余时间调和(waterlevel.lua:254-256 SetMaxFreshness + Dilute)，取水时把这个
-- **百分比**套到新物品上(watertaker.lua:14/22-25、bucket.lua:38-41)。
--
-- 【只报百分比，不报秒数】能传给新物品的只有百分比。max_freshness 来自灌进来
-- 那件东西的 perishtime，而生成物 water_clean 有它自己的 perishtime——把
-- freshness 直接当秒数写成"保质X天"，既不是桶里水的寿命也不是取出那瓶的寿命，
-- 是个源头刻度上的中间量。何况本模组的「保鲜:」行是要按当前腐烂速率换算的
-- (见 ipdst_entityinfo 里 CurrentPerishRate 的说明)，同屏两个时间不能用两把尺子。
--
-- 【回鲜与否看 updatetask，不看 GetModifier】GetModifier() 的四个因子全非负
-- (waterspoilage.lua:69-86，localPerishMultiplyer 只有 1 / 0.5 / 0 三种取值)，
-- 所以它永远 >= 0："变质中"是一条永不可达的死分支，而 ">0 就报回鲜中"也是错的：
-- 任务可能已被 Update 在满/空时停掉、或被 OnLoad 的 paused 停掉，此时 percent
-- 仍 < 1，照报就是说了一件没在发生的事。真正的开关是 IsRefreshing()。
----------------------------------------------------------------
local function EmitWaterSpoilage(c, add)
    local spoilage = c.waterspoilage
    if spoilage == nil then return end
    local freshness = SafeNum(spoilage.freshness, nil)
    local maxfresh = SafeNum(spoilage.max_freshness, nil)
    if freshness == nil or maxfresh == nil or maxfresh <= 0 or freshness <= 0 then return end

    local percent = math.max(0, math.min(1, freshness / maxfresh))
    local text = string.format("%.0f%%", percent * 100)
    --酿造桶的回鲜倍率是 0(BREWERY_FRESHENING_RATE，tuning.lua:126)，updatetask 却
    --一直挂着，IsRefreshing() 恒真；Insight 同样按 modifier==0 排除。倍率为 0 不报。
    local modifier = CallNum(spoilage, "GetModifier")
    if percent < 1 and CallBool(spoilage, "IsRefreshing")
        and (modifier == nil or modifier > 0) then
        text = text .. _L" 回鲜中"
    end

    local sem = percent <= 0.25 and "warn" or "food"
    add(_L"取水保鲜:", text, sem, "food", { order = ORD.FRESH })
end

----------------------------------------------------------------
-- 酿造（brewing，茶壶/酿造台/蒸馏器的"做饮料"过程）
--
-- 结构与原版 stewer 同构：targettime 在烹饪时是完成时刻、完成后是腐坏时刻
-- (components/brewing.lua:117-135)。产量的算法照它自己的写法
-- (modcompats/2189004162/components/brewing.lua 里的 stacksize)：走蒸馏时按
-- distill_stack，否则按锅里的水量除以 reduce。
----------------------------------------------------------------
local function EmitBrewing(c, add)
    local brewing = c.brewing
    if brewing == nil or brewing.product == nil then return end

    local name = PrefabName(brewing.product)
    local reduce = SafeNum(brewing.reduce, 1)
    if reduce <= 0 then reduce = 1 end

    local count
    if brewing.usedistill then
        count = math.floor(SafeNum(brewing.distill_stack, 0) * reduce)
    else
        local water = c.waterlevel ~= nil and SafeNum(c.waterlevel.currentwater, 1) or 1
        count = math.ceil(water / reduce)
    end
    if count > 1 then name = name .. "x" .. tostring(count) end

    if CallBool(brewing, "IsCooking") then
        local left = CallNum(brewing, "GetTimeToCook")
        local text = name
        if left ~= nil and left > 0 then text = text .. _L" 剩余" .. FmtTime(left) end
        add(_L"酿造:", text, "farm", "produce", { order = ORD.COOK })
        return
    end

    if brewing.done then
        local text = name .. _L" 已完成"
        local spoil = CallNum(brewing, "GetTimeToSpoil")
        if spoil ~= nil and spoil > 0 then
            text = text .. _L"（" .. FmtTime(spoil) .. _L"后变质）"
        end
        add(_L"酿造:", text, "farm", "produce", { order = ORD.COOK })
        return
    end

    --【兜底】product 已经定下、却既不在烹饪也没标记完成(targettime 为空的
    --中间态，读档时出现过)。这时上面的水位行已经因为 product 存在而让位了，
    --不补这一行的话，锅里明明有东西却整块信息都不见——宁可只报产物名。
    add(_L"酿造:", name, "farm", "produce", { order = ORD.COOK })
end

----------------------------------------------------------------
-- 煮沸（distiller，烧水/化开/去咸是同一个计时器，看当前水质决定叫什么）
-- 判据照它自己的描述器(modcompats/2189004162/components/distiller.lua:24-27)。
----------------------------------------------------------------
local function EmitDistiller(c, add)
    local distiller = c.distiller
    if distiller == nil then return end
    if not CallBool(distiller, "isBoiling") then return end
    local left = CallNum(distiller, "GetTimeToBoil")
    if left == nil or left <= 0 then return end

    local watertype = c.waterlevel ~= nil and c.waterlevel.watertype or nil
    local what = _L"净化"
    if watertype == "water_salty" then
        what = _L"去咸"   --zh/insight.lua:17 STATE.DESALINATION
    elseif watertype == "water_clean_ice" or watertype == "water_dirty_ice" then
        what = _L"化开"   --zh/insight.lua:15 STATE.MELT
    end
    add(_L"煮沸:", what .. _L" 剩余" .. FmtTime(left), "farm", "produce", { order = ORD.COOK2 })
end

----------------------------------------------------------------
-- 蒸馏备料（distill，只装在蒸馏器上：第一格堆够 require_stack 且盖上盖子才开工）
-- isfull / isfull_open 的两种含义见 components/distill.lua:36-50。
----------------------------------------------------------------
local function EmitDistill(c, add)
    local distill = c.distill
    if distill == nil then return end
    --蒸馏器同时挂 distill 与 brewing(distillers.lua:221-224)。开工时容器会被
    --Close+DestroyContents(brewing.lua:198-200)，于是 slots[1] 为空、这一行变成
    --"0/4"，和旁边的"酿造: xxx 剩余5分"并排出现，纯属噪音。正在酿造时让位。
    --【判据不能照抄 EmitWaterLevel】那边多判了一个 usedistill——对水位行来说
    --蒸馏器永久让位是有意的(它的水位没有独立意义)；但 usedistill 在蒸馏器
    --创建时就写死为 true 且从不清除(distillers.lua:224)，把它搬到这里等于
    --让"蒸馏备料"这一行永远不显示。第一版修复就是这么把它修死的。
    --只看 product：有产物 = 正在酿或酿完待收，容器锁着，备料行才该让。
    local brewing = c.brewing
    if brewing ~= nil and brewing.product ~= nil then return end
    local need = SafeNum(distill.require_stack, 4)

    local have = 0
    local container = c.container
    if container ~= nil and type(container.slots) == "table" then
        local item = container.slots[1]
        local stackable = item ~= nil and item.components ~= nil and item.components.stackable or nil
        local size = CallNum(stackable, "StackSize")
        if size ~= nil then
            have = size
        elseif item ~= nil then
            have = 1
        end
    end

    local text = string.format("%d/%d", have, need)
    if distill.isfull then
        text = text .. _L" 可开始"
    elseif distill.isfull_open then
        text = text .. _L" 已够，关盖后开始"
    end
    add(_L"蒸馏备料:", text, "farm", "produce", { order = ORD.COOK3 })
end

----------------------------------------------------------------
-- 制盐（saltmaker，只装在晒盐台上）
-- pickablevalue 是"现在能收几块"(components/saltmaker.lua:97-98 CalculateSalt)，
-- 上限块数由 maxsaltvalue/saltvalue_per_salt 得出(:37-39 SetMax)，
-- 与它自己给 Insight 写的描述器同一算法。
----------------------------------------------------------------
local function EmitSaltMaker(c, add)
    local salt = c.saltmaker
    if salt == nil then return end
    local persalt = SafeNum(salt.saltvalue_per_salt, 1)
    if persalt <= 0 then return end
    local maxvalue = SafeNum(salt.maxsaltvalue, 0)
    if maxvalue <= 0 then return end

    local pickable = SafeNum(salt.pickablevalue, 0)
    local maxsalt = math.floor(maxvalue / persalt)
    local text = string.format("%d/%d", pickable, maxsalt)

    --【不报总进度】GetSaltPercent 是 saltvalue/maxsaltvalue，跟上面的 12/40
    --几乎是同一个数，并排放着只是把同一件事说两遍。真正看不见的是"离下一块
    --还差多少"——尤其一块都还没结出来的时候，没有这个数就完全不知道有没有在动。
    if pickable < maxsalt then
        local value = SafeNum(salt.saltvalue, 0)
        local partial = (value - pickable * persalt) / persalt
        --【partial >= 1 时不报】pickablevalue 只在煮完那一刻刷新
        --(saltmaker.lua:97-98 CalculateSalt，desalinator.lua:121 才调)，而 saltvalue
        --打水时就加了。煮沸期间两者不同步，硬夹到 100% 会挂出一条长时间不动的
        --"下一块100%"。不同步时干脆不说这一段。
        if partial > 0.005 and partial < 1 then
            text = text .. string.format(_L"（下一块%.0f%%）", partial * 100)
        end
    end
    add(_L"制盐:", text, "resource", "produce", { order = ORD.SALT })
end

----------------------------------------------------------------
-- 蒸汽压力（steampressure，只装在蒸汽水泵上）
-- GetTime() 返回的是下一次充能的剩余时间(components/steampressure.lua:118)。
----------------------------------------------------------------
local function EmitSteamPressure(c, add)
    local steam = c.steampressure
    if steam == nil then return end
    local current = SafeNum(steam.curpressure, nil)
    local max = SafeNum(steam.maxpressure, nil)
    if current == nil or max == nil or max <= 0 then return end

    local text = string.format("%s/%s", FmtNumber(current), FmtNumber(max))
    local left = CallNum(steam, "GetTime")
    if left ~= nil and left > 0 then
        text = text .. _L"（" .. FmtTime(left) .. _L"后+1）"
    end
    local sem = CallBool(steam, "IsDepleted") and "warn" or "resource"
    add(_L"蒸汽压力:", text, sem, "gear", { order = ORD.STEAM })
end

----------------------------------------------------------------
-- 酒量（dcapacity，挂在每个玩家身上，与口渴开关无关：
-- postinits/prefabs/player.lua:9-10 是无条件添加的）
-- left_timer 是"醉意消退的绝对时刻"(components/dcapacity.lua:102)。
-- 【已知偏差，是被适配模组自己的 bug】left_timer 乘了 mult_time，而真正清零的
-- DoTaskInTime 没乘(:102-104)。女武神的 wathgrithr_combat_defense 技能下
-- mult_time 是 0.25/0.5、nonedrunk 模块下是 0.125/0.6，这些情况下倒计时会比
-- 实际消退早到。我们只如实转述它自己记的值，不去替它算一个"更对"的时间。
----------------------------------------------------------------
local function EmitCapacity(c, add)
    local cap = c.dcapacity
    if cap == nil then return end
    local current = SafeNum(cap.capacity, 0)
    if current <= 0 then return end
    local max = SafeNum(cap.max_capacity, 0)
    if max <= 0 then return end

    local text = string.format("%s/%s", FmtNumber(current), FmtNumber(max))
    local sem = "magic"
    if CallBool(cap, "IsDrunk") then
        text = text .. _L" 醉倒"
        sem = "warn"
    elseif CallBool(cap, "IsCritical") then
        text = text .. _L" 大醉"
        sem = "warn"
    elseif CallBool(cap, "IsHalf") then
        text = text .. _L" 微醺"
    end

    local left = SafeNum(cap.left_timer, nil)
    if left ~= nil then
        local remaining = left - U.GetTime()
        if remaining > 0 then
            text = text .. _L"（" .. FmtTime(remaining) .. _L"后消退）"
        end
    end
    add(_L"酒量:", text, sem, "life", { order = ORD.DRUNK })
end

----------------------------------------------------------------
-- 浇水器（wateringtool，装在水桶类物品上）
-- watertype 为 nil 表示空桶；targettime 是当前那件事(晒干/接雨/结冰)的完成时刻
-- (components/wateringtool.lua:55-70)。状态判断照它自己的描述器
-- (modcompats/2189004162/components/wateringtool.lua:24-33)：装着脏水且没冻住
-- 是在晒干，其余是在变质；空桶且下雨是在接雨。
----------------------------------------------------------------
local function EmitWateringTool(c, add)
    local tool = c.wateringtool
    if tool == nil then return end
    local watertype = tool.watertype
    local left = CallNum(tool, "GetTimeLeft")
    if watertype == nil and (left == nil or left <= 0) then return end

    local text
    if watertype == nil then
        local raining = GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.state ~= nil
            and GLOBAL.TheWorld.state.israining
        text = _L"空 " .. (raining and _L"接雨中" or _L"晾干中")
        if left ~= nil and left > 0 then
            text = text .. _L" 剩余" .. FmtTime(left)
        end
    else
        --【targettime 有两种含义，必须分支】SetStates(wateringtool.lua:181-193)：
        --下雨、或"结冰且装的是脏水"时存的是**裸时长**并且不起计时任务；
        --其余情况才存 timer + GetTime() 的绝对时刻。GetTimeLeft() 没有这层分支
        --(:59-61 无条件相减)，在暂停态会算出一个大负数——或者世界刚开局
        --GetTime() 还小于那个时长时，算出一个**正的假剩余**。所以自己判。
        local frozen = tool.frozed == true
        local raining = GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.state ~= nil
            and GLOBAL.TheWorld.state.israining
        local paused = raining or (frozen and watertype == "water_dirty")

        text = WaterName(watertype)
        if frozen then text = text .. _L" 已冻结" end

        if paused then
            --计时是真的停了，不是"还剩很久"。报状态不报倒计时。
            local raw = SafeNum(tool.targettime, nil)
            text = text .. _L" 计时暂停"
            if raw ~= nil and raw > 0 then
                text = text .. _L"（需" .. FmtTime(raw) .. _L"）"
            end
        else
            text = text .. (watertype == "water_dirty" and _L" 晾干中" or _L" 变质中")
            if left ~= nil and left > 0 then
                text = text .. _L" 剩余" .. FmtTime(left)
            end
        end
    end
    add(_L"桶中水:", text, "resource", "gear", { order = ORD.TOOL })
end

----------------------------------------------------------------
-- 浇水建筑（wateringstructure，水井一类：桶放进去自动打水）
-- 注意 components/wateringstructure.lua:12 写的是 WATERTYPE.EMPTY，而 WATERTYPE
-- 表里根本没有 EMPTY 这个键(constants.lua:1-10)，所以那句的结果是 nil。
-- 也就是说"空"这个状态在这里就是 nil，不要去比对某个字符串。
----------------------------------------------------------------
local function EmitWateringStructure(c, add)
    local structure = c.wateringstructure
    if structure == nil then return end

    local parts = {}
    if structure.wateringtool ~= nil then
        --components/wateringstructure.lua:67 存进去的就是 item.prefab，
        --所以这里能直接反查显示名，不必只报"已放桶"
        table.insert(parts, PrefabName(structure.wateringtool))
    else
        table.insert(parts, _L"未放桶")
    end

    local amount = CallNum(structure, "GetWaterAmount")
    if amount ~= nil and amount > 0 then
        table.insert(parts, WaterName(structure.watertype) .. " " .. FmtNumber(amount))
    end
    if structure.frozed then table.insert(parts, _L"已冻结") end

    --与 wateringtool 同样的两义性：wateringstructure.lua:188/190-192 在
    --"结冰且脏水"时存裸时长，其余存绝对时刻；它自己的 GetPercent(:202-204)
    --就是分支处理的，这里照抄那道判断。
    local raw = SafeNum(structure.targettime, nil)
    if raw ~= nil then
        if structure.frozed and structure.watertype == "water_dirty" then
            table.insert(parts, _L"计时暂停（需" .. FmtTime(raw) .. _L"）")
        else
            local left = raw - U.GetTime()
            if left > 0 then table.insert(parts, _L"剩余" .. FmtTime(left)) end
        end
    end

    if #parts == 0 then return end
    add(_L"打水:", table.concat(parts, " "), "farm", "produce", { order = ORD.WATERING })
end

----------------------------------------------------------------
-- 私有 debuff 的显示名。核心采集器会把它们并进唯一的"加成:"行并接上剩余时间，
-- 所以这里只给名字，不自己开行。
--
-- 【为什么几条写成函数】括号里的数值来自它的 TUNING，而它 priority 极低、
-- 比本模组晚得多才加载；登记这一刻算不出来，延迟到实际采集时再读。
-- 值取不到就退回不带括号的名字，绝不编造。
----------------------------------------------------------------
local BUFFS = {
    --与岛屿冒险适配同一风格：短名，不带括号里的数值(那边写的是"咖啡因提速")。
    --剩余时间由核心的"加成:"行统一接在后面，名字里再塞倍率和时长只会打架。
    caffeinbuff      = _L"咖啡因提速",
    alcoholdebuff    = _L"醉酒减速",
    immunebuff       = _L"免疫",
    resistancebuff   = _L"抗性",
    obebuff          = _L"灵魂出窍",
    detoxbuff        = _L"解酒",
    --不叫"醉倒"：那是酒量超标(EmitCapacity 的 IsDrunk)的说法。这个 buff 是催眠，
    --走 sleeper:AddSleepiness / yawn(drinkbuff.lua:81/89)，两件事不能同名。
    sleepdrinkbuff   = _L"昏睡",
    thirstregenbuff  = _L"口渴恢复",
    drunkarddebuff   = _L"宿醉",
    waterbornedebuff = _L"水传播疾病",   --zh/common.lua:257 NAMES.WATERBORNEDEBUFF
    butterhunterbuff = _L"蝴蝶猎手",
}

--模组调料的效果藏在 oneatenfn 闭包里，面板反查不到，只能登记。
--这一条挂的是 caffeinbuff(water_spicedfoods.lua:22)。
local SPICES = {
    SPICE_CAFFEINPEPPER = function()
        local speed = GLOBAL.TUNING.CAFFEIN_SPEED
        local time = GLOBAL.TUNING.CAFFEIN_TIME
        --措辞与岛屿冒险的咖啡行一致("移速+25%，持续4分0秒")。调料走的是
        --默认时长(water_spicedfoods.lua:10-16 直接用 CAFFEIN_TIME)，所以这里可以报。
        if type(speed) ~= "number" then return _L"提神" end
        local text = SpeedPct(speed - 1)
        if type(time) == "number" then
            text = text .. _L"，持续" .. FmtTime(time)
        end
        return text
    end,
}

local function EntityInfo(target, player, add)
    --任意实体都会进来。第三方模组不在场时本文件根本不加载，这里只付出
    --一次表取值；不访问组件，也不建缓存。
    if target == nil or target.HasTag == nil then return end
    local c = target.components
    if c == nil then return end

    if ThirstOn() then
        EmitThirst(target, c, add)
        EmitHydration(target, player, c, add)
    end
    EmitCaffeine(target, c, add)
    EmitCapacity(c, add)

    EmitWaterLevel(c, add)
    EmitWaterSpoilage(c, add)
    EmitBrewing(c, add)
    EmitDistiller(c, add)
    EmitDistill(c, add)
    EmitSaltMaker(c, add)
    EmitSteamPressure(c, add)
    EmitWateringTool(c, add)
    EmitWateringStructure(c, add)
end

--注册失败(尤其 buff_names 与别的适配撞键)时必须让日志说实话，见 ipdst_medal.lua
local function RegisterAdapter()
    if not DehydratedOn() then return end

    local ok, err = API.Register({
        id = "ipdst:dehydrated",
        entity = EntityInfo,
        buff_names = BUFFS,
        spice_descs = SPICES,
    })

    if ok then
        DIAG.Notice(_L"Dehydrated适配", _L"检测到 Dehydrated，已按需注册")
        if not ThirstOn() then
            DIAG.Notice(_L"Dehydrated适配",
                _L"其世界设置已关闭口渴玩法，口渴与补水两行不会出现；\n"
                .. _L"酒量行不受影响(dcapacity 是无条件添加的)")
        end
    else
        DIAG.Report(_L"Dehydrated适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
