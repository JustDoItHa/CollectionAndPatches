--- 《云霄国度 - Above the Clouds》(workshop-3322803908) 适配层
---
--- 航海、毒素、砍割、养殖、货币等 IA Core 共用组件由
--- ipdst_islandadventures.lua 统一采集。本文件只负责哈姆雷特专属状态。
--- 所有信息继续走 IPDST_API 与既有 IPDST_PANEL 应答，不新增 RPC/channel，
--- 不 require 对方私有脚本，也不重复通用伤害、护甲、耐久等核心信息。

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime, PrefabName = U.FmtNumber, U.FmtTime, U.PrefabName
local SafeCall, SafeSave, TaskRemaining = U.SafeCall, U.SafeSave, U.TaskRemaining
local API = GLOBAL.IPDST_API
if API == nil then return end

--云霄国度的正式名称表和中文 PO 是完整配对的；遗迹中仍有一批只用于搭景的
--内部 prefab 没有独立 STRINGS.NAMES。单机版通常不会让玩家直接检查它们，
--而本面板能取得鼠标下实体，因此不能把 deco_ruins_* 原样暴露出来。
--
--变体优先复用云霄国度已经加载的哈姆雷特正式名称，当前语言自然随它变化；
--第二个参数只是专服没加载对应 UI 字符串时的官方简中后备。注册只影响面板
--自己的名称解析表，不写对方 STRINGS，也不会给这些装饰物增加组件或交互。
local function RegisterCloudAliases(canonical, chinese, prefabs)
    --试探用 LookupName(只查不报)，查不到就用官方简中后备
    local name = U.LookupName(canonical) or chinese
    for _, prefab in ipairs(prefabs) do U.RegisterNameFallback(prefab, name) end
end

RegisterCloudAliases("deco_ruins_beam_room", _L"不重要的柱子", {
    "deco_ruins_beam", "deco_ruins_beam_broken", "deco_ruins_beam_heavy",
    "deco_ruins_cornerbeam", "deco_ruins_cornerbeam_heavy",
    "deco_ruins_beam_room_broken", "deco_ruins_wallstrut",
    "deco_ruins_beam_blue", "deco_ruins_beam_broken_blue",
    "deco_ruins_beam_heavy_blue", "deco_ruins_cornerbeam_blue",
    "deco_ruins_cornerbeam_heavy_blue", "deco_ruins_beam_room_broken_blue",
})
RegisterCloudAliases("wall_pig_ruins", _L"古代墙壁", {
    "deco_ruins_wallcrumble_1", "deco_ruins_wallcrumble_side_1",
})
RegisterCloudAliases("pig_ruins_torch_wall", _L"墙上的火盆", {
    "deco_ruins_walltorch",
})
U.RegisterNameFallback("deco_ruins_corner_tree", _L"巨型树根")

--浮雕自身已有 name_override；藤蔓和裂缝本体也已有正式中文，实测正常。
--不为这些正常对象重复登记别名，避免掩盖对方模组以后给内部变体追加的名字。

--该铭文会通过 SetPrefabName 真的变成 pig_latin_1；云霄国度有检查台词却漏了
--NAMES 条目。这里使用单机哈姆雷特官方简中，而不是自拟名称。
U.RegisterNameFallback("pig_latin_1", _L"一些奇怪的猪的涂鸦")
--大鹏本体(roc)没有 NAMES 条目——它由头/腿两个 prefab 拼成，官方名挂在 ROC_HEAD 上
--(pl_chinese_s.po "友善的大鹏")；面板里指的是这只鸟，借头部的名字。
U.RegisterNameFallback("roc", _L"友善的大鹏")

local function CloudOn()
    return type(GLOBAL.rawget(GLOBAL, "PL_CONFIG")) == "table"
end

local function EmitHayfever(c, add)
    local h = c.hayfever
    --永不妥协也定义了同名组件；imune 字段只属于云霄国度的实现。
    if h == nil or h.imune == nil then return end
    if h.imune == true then
        add("", _L"花粉症免疫", "defense", "char", { order = 20 })
    elseif h.enabled == true then
        local can = SafeCall(h, "CanSneeze")
        local text = can == false and _L"发作中（当前受抑制）" or _L"发作中"
        if can ~= false and type(h.nextsneeze) == "number" then
            text = text .. _L"（下次喷嚏" .. FmtTime(h.nextsneeze) .. _L"）"
        end
        add(_L"花粉症:", text, "warn", "char", { order = 20 })
    end
end

local function EmitInfestation(target, c, add)
    local inf = c.infestable
    --【没有 infested 标签这回事】云霄国度的 infestable/infester 都不给宿主打标签
    --(infester.lua:9 只给蠓虫自己打 "infester")，以前按 HasTag("infested") 判是个
    --永远走不到的死分支——永不妥协的同名组件才打那个标签。按寄生者表非空判。
    if inf == nil or type(inf.Infest) ~= "function" or type(inf.infesters) ~= "table" then return end
    --模组沙箱没有 next(mods.lua:302)，用 pairs 探测非空
    local any = false
    for _ in pairs(inf.infesters) do any = true break end
    if not any then return end
    add(_L"寄生:", U.PrefabCountText(inf.infesters) or _L"生效中",
        "warn", "life", { order = 30 })
end

local function EmitLivingArtifact(c, add)
    local a = c.livingartifact
    if a == nil or type(a.time_left) ~= "number" then return end
    local total = type(a.total_time) == "number" and a.total_time or nil
    local text = FmtTime(a.time_left)
    if total ~= nil and total > 0 then
        text = text .. string.format(_L"（%.0f%%）",
            math.max(0, math.min(100, a.time_left / total * 100)))
    end
    --组件的 active 字段从未随 Activate 更新；真正状态只保存在 enabled 标签。
    if not (a.inst ~= nil and a.inst.HasTag ~= nil and a.inst:HasTag("enabled")) then
        text = text .. _L"（未激活）"
    end
    --行名不放目标名：面板标题里已经有物品名了，而且 "Iron Lord" 从来没进过模组的
    --STRINGS(只在 TUNING/状态机里出现)，自造译名。
    add(_L"能量:", text, "magic", "char", { order = 21 })
end

local function EmitBloomable(c, add)
    local b = c.bloomable
    if b == nil then return end
    local data = SafeSave(b) or {}
    local blooming = b.blooming == true or data.blooming == true
    local left = blooming and data.unbloomtask or data.bloomtask
    local text = blooming and _L"盛开中" or _L"未盛开"
    if type(left) == "number" then
        text = text .. _L"（" .. (blooming and _L"结束" or _L"盛开") .. _L"还需" .. FmtTime(left) .. _L"）"
    end
    add(_L"花期:", text, "farm", "produce", { order = 21 })
end

local function EmitConverter(c, add)
    local cv = c.converter
    if cv == nil or type(cv.convert_progress) ~= "number" then return end
    local text = string.format("%.0f%%", math.max(0, math.min(1, cv.convert_progress)) * 100)
    if cv.targetprefab ~= nil then text = text .. " → " .. PrefabName(cv.targetprefab) end
    add(_L"转化进度:", text, "farm", "produce", { order = 24 })
end

local function EmitMechAssembly(c, add)
    local m = c.mechassembly
    if m == nil or type(m.parts) ~= "table" then return end
    local defs = { {"HEAD", _L"头", 1}, {"RIBS", _L"躯干", 1}, {"CLAW", _L"爪", 2}, {"LEG", _L"腿", 2} }
    local parts, current, total = {}, 0, 0
    for _, def in ipairs(defs) do
        local n = type(m.parts[def[1]]) == "number" and m.parts[def[1]] or 0
        current = current + math.min(n, def[3])
        total = total + def[3]
        table.insert(parts, def[2] .. FmtNumber(n) .. "/" .. def[3])
    end
    add(_L"机械组装:", FmtNumber(current) .. "/" .. total .. _L"（" .. table.concat(parts, " ") .. _L"）",
        current >= total and "magic" or "resource", "craft", { order = 20 })
end

local function EmitMystery(c, player, add)
    local mystery = c.mystery
    if mystery == nil or player == nil or not (mystery.inst ~= nil
        and mystery.inst.HasTag ~= nil and mystery.inst:HasTag("mystery")) then return end
    --GetID() 在 uniqueid 为空时会分配新 ID；信息读取不得因悬停改写身份与存档。
    local identity = player.components ~= nil and player.components.uniqueidentity or nil
    local uid = identity ~= nil and identity.uniqueid or nil
    local attempts = uid ~= nil and type(mystery.investigaters) == "table"
        and mystery.investigaters[uid] or nil
    --【标签叫"搜索"不叫"遗迹调查"】mystery 只挂在爪棕榈/块茎树/茶树/雨林树四种树上
    --(pig_ruins.lua:196 是注释掉的)，玩家做的动作是对树"搜索"；成功率公式见
    --mystery.lua:74。用放大镜勘察(ACTIONS.SPY → Mystery:Investigate, :131)会把次数
    --写成 99999 当"已勘察"哨兵，不是真的搜了九万多次，得单独认出来。
    if type(attempts) == "number" and attempts >= 99999 then
        --放大镜那个动作模组自己叫"调查"(pl_chinese_s.po STRINGS.ACTIONS.SPY)
        add(_L"搜索:", _L"已调查（下次必定有发现）", "magic", "world", { order = 30 })
    elseif type(attempts) == "number" then
        local chance = math.min(1, attempts / 2000 + 1 / 500) * 100
        add(_L"搜索:", string.format(_L"已搜索%d次（当前成功率%.2f%%）", attempts, chance),
            "magic", "world", { order = 30 })
    else
        add(_L"搜索:", _L"尚未搜索", "neutral", "world", { order = 30 })
    end
    --奖励 prefab 是刻意隐藏的谜题答案，不在面板中泄露。
end

local function EmitHarvestables(c, add)
    local shear = c.shearable
    --遗迹的矛陷阱/入口/藤蔓挂了 shearable 却没 SetUp 产物(product=nil，
    --pig_ruins_spear_trap.lua:173 等)，PrefabName(nil) 会吐出"?"；没产物就不报。
    if shear ~= nil and shear.product ~= nil and SafeCall(shear, "CanShear") == true then
        local text = PrefabName(shear.product)
        if type(shear.product_num) == "number" and shear.product_num > 1 then
            text = text .. "x" .. FmtNumber(shear.product_num)
        end
        add(_L"可剪取:", text, "farm", "produce", { order = 28 })
    end

    local dislodge = c.dislodgeable
    if dislodge ~= nil and dislodge.caninteractwith ~= false
        and SafeCall(dislodge, "CanBeDislodged") == true then
        local text = PrefabName(dislodge.product)
        if type(dislodge.product_num) == "number" and dislodge.product_num > 1 then
            text = text .. "x" .. FmtNumber(dislodge.product_num)
        end
        --dislodgeable 对应的动作官方叫"凿"(STRINGS.ACTIONS.DISLODGE)
        add(_L"可凿取:", text, "resource", "produce", { order = 29 })
    end
end

local function EmitShop(target, c, add)
    local shop = c.shopped
    if shop == nil then return end
    local item = SafeCall(shop, "GetItemToSell")
    local text = item ~= nil and PrefabName(item.prefab) or _L"空"
    local cost = SafeCall(shop, "GetCost")
    local currency = SafeCall(shop, "GetCostPrefab")
    if type(cost) == "number" and currency ~= nil then
        text = text .. _L"（" .. PrefabName(currency) .. "x" .. FmtNumber(cost) .. _L"）"
    end
    if target:HasTag("robbed") then
        text = text .. _L"（已被抢）"
    elseif SafeCall(shop, "IsBeingWatched") == true then
        text = text .. _L"（有人看守）"
    end
    add(_L"商店:", text, target:HasTag("robbed") and "warn" or "resource", "trade", { order = 20 })
end

local function EmitRuinsState(target, c, add)
    local disarm = c.disarmable
    if disarm ~= nil then
        --动作官方叫"拆除"(STRINGS.ACTIONS.DISARM)
        local text = disarm.armed == true and _L"已武装" or _L"已拆除"
        if disarm.armed ~= true and target:HasTag("rearmable") then text = text .. _L"（可重新武装）" end
        add(_L"机关:", text, disarm.armed == true and "warn" or "defense", "world", { order = 22 })
    end

    local dart = c.autodartthrower
    if dart ~= nil and dart.on == true then
        add("", _L"飞镖机关正在转动", "warn", "world", { order = 22 })
    end

    local lock = c.lock
    if lock ~= nil and SafeCall(lock, "IsLocked") == true then
        add("", _L"已锁定", "warn", "world", { order = 22 })
    end

    local vine = c.vineable
    if vine ~= nil and vine.vined == true then
        local text = vine.vines_open == true and _L"已砍开" or _L"封锁中"
        local left = TaskRemaining(target.regrowtask)
        if left ~= nil then text = text .. _L"（再生" .. FmtTime(left) .. _L"）" end
        add(_L"遗迹藤蔓:", text, vine.vines_open == true and "farm" or "warn", "world", { order = 23 })
    end
end

local function EmitPrefabState(target, add)
    if type(target.reconstruction_stage) == "number"
        and type(target.reconstruction_stages) == "table"
        and #target.reconstruction_stages > 0 then
        add(_L"重建进度:", string.format(_L"阶段%d/%d",
            target.reconstruction_stage, #target.reconstruction_stages),
            "resource", "craft", { order = 21 })
    end

    if target.prefab == "sedimentpuddle" and type(target.stage) == "number" then
        local text = _L"阶段" .. FmtNumber(target.stage)
        if type(target.water_collected) == "number" and type(target.water_limit) == "number" then
            text = text .. _L"，雨水" .. FmtNumber(target.water_collected) .. "/" .. FmtNumber(target.water_limit)
        end
        --行名不放目标名：prefab 拼作 sedimentpuddle，但官方显示名是 Sparkling Pool，
        --"沉积水坑"是照拼写直译出来的自造名。
        add(_L"积水:", text, "farm", "produce", { order = 22 })
    elseif target.prefab == "ro_bin_gizzard_stone" then
        local alive = U.IsValid(target.ro_bin)
        if alive then
            add(_L"生物:", PrefabName("ro_bin") .. _L" 已召唤", "life", "char", { order = 22 })
        elseif type(target.respawntime) == "number" then
            add(_L"重生:", FmtTime(target.respawntime - U.GetTime()), "magic", "char", { order = 22 })
        end
    elseif target.prefab == "blunderbuss" then
        --给火枪上弹走的是 GIVE.LOAD，官方叫"装载"
        add("", target:HasTag("blunderbuss_loaded") and _L"已装载" or _L"未装载",
            target:HasTag("blunderbuss_loaded") and "attack" or "neutral", "gear", { order = 22 })
    elseif target.prefab == "aporkalypse_clock" then
        --netvar 一律走 U.NetValue：连"取 .value 这个字段"都得在 pcall 里，
        --字段实际是数字或无元表 userdata 时取字段本身就抛(见 ipdst_util.lua:222-232)
        local value = U.NetValue(target._timeuntilaporkalypse)
        if type(value) == "number" then
            add(_L"大灾变倒计时:", FmtTime(value), "magic", "world", { order = 20 })
        end
    end
end

local FOG_NAMES = { [1] = _L"起雾中", [2] = _L"浓雾", [3] = _L"消散中", [4] = _L"晴朗" }
--过渡态接下来会变成什么(constants.lua:20-25 SETTING=1/FOGGY=2/LIFTING=3/CLEAR=4)
local FOG_NEXT = { [1] = _L"浓雾", [3] = _L"晴朗" }

local function EmitAporkalypse(world, add)
    local netc = world.net ~= nil and world.net.components or nil
    local apork = netc ~= nil and netc.aporkalypse or nil
    local data = SafeSave(apork)
    if data == nil then return end
    --【已删除】吸血蝙蝠袭击 / 远古先驱袭击两条倒计时：bat_time 与 herald_time 就是
    --"下一波什么时候来"(aporkalypse.lua:80/84 置值、:316/327 归零即刷)，与本文件
    --上面删掉的洛克/巨型幼虫/野猪强盗三条、以及 worldinfo 删掉的猎犬来袭同类。
    --同一个文件里不能两套标准。"大灾变进行中"是当前状态，留下。
    if data.activeaporkalypse == true or world.state.isaporkalypse == true then
        add("", _L"大灾变进行中", "warn")
    elseif type(data.timeuntilaporkalypse) == "number" then
        local text = FmtTime(data.timeuntilaporkalypse)
        if data.isnearaporkalypse == true then text = text .. _L"（临近）" end
        add(_L"大灾变倒计时:", text, data.isnearaporkalypse == true and "warn" or "magic")
    end
    if data.activefiesta == true then add("", _L"猪人庆典进行中", "farm") end
end

local function EmitPlateauWeather(world, add)
    local st = world.state or {}
    if type(st.fogstate) == "number" and st.fogstate ~= 4 then
        local text = FOG_NAMES[st.fogstate] or (_L"状态" .. FmtNumber(st.fogstate))
        --fogtime 是"本次过渡还剩多久"(plateauweather.lua:858-869/880-891)：
        --只有起雾中/消散中两档非零，浓雾期间恒为 0。不写清数的是什么，
        --括号里就是个没头没尾的时间。
        if type(st.fogtime) == "number" and st.fogtime > 0 and FOG_NEXT[st.fogstate] ~= nil then
            text = text .. _L"（" .. FmtTime(st.fogtime) .. _L"后进入"
                .. FOG_NEXT[st.fogstate] .. _L"）"
        end
        add(_L"雾:", text, "warn")
    end
    --ishayfever 只在 season == "lush" 时为真(plateauweather.lua:454-457)，
    --那个季节模组自己叫"繁茂季"，没有"花粉季"这个说法。
    if st.ishayfever == true then add("", _L"繁茂季，花粉症环境生效", "warn") end

    local netc = world.net ~= nil and world.net.components or nil
    local weather = netc ~= nil and netc.plateauweather or nil
    local kind, seconds = U.PrecipitationTime(SafeSave(weather))
    if kind == "until" then
        add(_L"距降雨:", FmtTime(seconds), "resource")
    elseif kind == "remaining" then
        add(_L"降雨剩余:", FmtTime(seconds), "resource")
    elseif kind == "idle" then
        add("", _L"降雨目前不接近", "neutral")
    end

    local wind = netc ~= nil and netc.plateauwind or nil
    local speed = SafeCall(wind, "GetWindSpeed")
    if SafeCall(wind, "GetIsWindy") == true and type(speed) == "number" and speed > 0.01 then
        add(_L"强风:", _L"风速" .. FmtNumber(speed), "warn")
    end
end

local function EmitPlateauManagers(world, add)
    local c = world.components or {}
    --【已删除】洛克 / 巨型幼虫 / 野猪强盗的"刷新检查X"三条倒计时：与
    --ipdst_islandadventures 删掉的首领刷新表同类，都是藏起来的日程。
    --"正在活动"是当前世界状态，留下。
    if c.rocmanager ~= nil then
        local data = SafeSave(c.rocmanager) or {}
        if data.roc ~= nil then
            add(_L"生物:", PrefabName("roc") .. _L" 正在活动", "warn")
        end
    end
    if c.giantgrubspawner ~= nil then
        local data = SafeSave(c.giantgrubspawner) or {}
        local count = type(data.grubs) == "table" and #data.grubs or 0
        if count > 0 then
            add(_L"生物:", PrefabName("giantgrub") .. " " .. count .. _L"只", "magic")
        end
    end
    if c.banditmanager ~= nil then
        --GetIsBanditActive() 会把失效的私有 _bandit 写成 nil。OnSave 只拍快照，
        --再用 GUID 查 Ents，可得到相同当前状态而不让一次世界面板请求清理组件。
        local data = SafeSave(c.banditmanager) or {}
        local bandit = type(GLOBAL.Ents) == "table" and GLOBAL.Ents[data.bandit] or nil
        if U.IsValid(bandit) then
            add(_L"生物:", PrefabName("pigbandit") .. _L" 正在活动", "warn")
        end
    end
    --税收日不是刷新表：它是 cycles % 10 的日历位置(pigtaxmanager:IsTaxDay()
    --原样如此)，与"今天第几天"同级，玩家自己数得出来，不属于隐藏日程。
    if c.pigtaxmanager ~= nil and SafeCall(c.pigtaxmanager, "HasPlayerCityHall") == true then
        local cycles = type(world.state.cycles) == "number" and world.state.cycles or 0
        local mod = cycles % 10
        add(_L"税收日:", mod == 0 and _L"今天" or (tostring(10 - mod) .. _L"天后"),
            mod == 0 and "warn" or "resource")
    end
end

local function EntityInfo(target, player, add)
    if target == nil or target.HasTag == nil then return end
    local c = target.components or {}
    EmitHayfever(c, add)
    EmitInfestation(target, c, add)
    EmitLivingArtifact(c, add)
    EmitBloomable(c, add)
    EmitConverter(c, add)
    EmitMechAssembly(c, add)
    EmitMystery(c, player, add)
    EmitHarvestables(c, add)
    EmitShop(target, c, add)
    EmitRuinsState(target, c, add)
    EmitPrefabState(target, add)
end

local function WorldInfo(world, add)
    if world == nil or world.HasTag == nil or not world:HasTag("porkland") then return end
    EmitAporkalypse(world, add)
    EmitPlateauWeather(world, add)
    EmitPlateauManagers(world, add)
end

local function RegisterAdapter()
    if not CloudOn() then return end

    local ok, err = API.Register({
        id = "ipdst:abovetheclouds",
        entity = EntityInfo,
        world = WorldInfo,
    })

    if ok then
        DIAG.Notice(_L"云霄国度适配", _L"检测到云霄国度，已按需注册；IA Core共享状态不重复采集")
    else
        DIAG.Report(_L"云霄国度适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
