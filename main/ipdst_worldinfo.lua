----
--- 世界信息 —— 服务端采集 + RPC/JSON 应答（架构参考 OMNI-DST 的 dst_server）
---
--- 为什么弃用 netvar 逐字段同步：世界信息有15+类且随版本增长，
--- 逐字段开 netvar 不可扩展。OMNI-DST 验证了正确做法——客户端悬停时钟时
--- 发请求，服务端从 TheWorld 组件现场采集(组件只在服务端存在)，JSON 回发。
---
--- 采集清单参考 OMNI-DST 的 CollectWorld (dst_extra_desc.lua:777)，但按下面
--- 这条边界做过一次删减。
---
--- 【v1.9.8 定案：事件倒计时一律不做，交给《全局事件计时器》】
--- 本模组是信息显示模组，世界面板回答的是"这个世界现在是什么状态"，
--- 不回答"下一次某件事什么时候发生"。后者是事件计时类模组的本职，
--- 那类模组为此维护着完整的事件表、跨分片同步与存档校准，而我们只能
--- 现场读几个组件字段——做出来的必然是个更差的替代品，还要跟人家抢版面。
---
--- 所以这里不再有"ET 在不在场"的分支(它以前靠 TUNING.GlobalEventsTimerEnabled
--- 判断，在场就把倒计时让出去)。让位机制本身就是个错误的设计：它意味着
--- 我们平时仍然在做这件事，只是碰见对手才收手。现在的做法是根本不做——
--- 猎犬来袭/梦魇疯猪/废料机器三类未来事件全部删除；月相保留当前周期内
--- 距离更近的满月/新月读数。
---
--- 【什么样的时长仍然保留】判据是"这个时长是不是当前状态自身的一部分"：
---   · 时段"白天 (2分30秒后黄昏)" —— 时钟轮盘本来就画着这个，它就是时钟读数
---   · 季节"秋 剩余12天" —— 官方 worldstate 自带的字段，是季节这个状态的读数
---   · 远古噩梦"平静 (3分后警告)" —— 洞穴时钟当前阶段的剩余读数
---   · 裂隙"2/3阶段 5天后进阶" —— 说的是当前那个裂隙实体自己的计时器
---   · 月相"凸月 距离满月2分30秒" —— 月亮当前周期的相位读数
---   · 海盗威胁"约3分后判定" —— 仅乘船且原版威胁值正在累积时显示；
---     它是当前航行风险的读数，不是离开海面后仍自行推进的世界事件
--- 被删掉的那些则相反，它们描述的是一件还没发生的事。
----

--文案的语言层(scripts/ipdst_i18n.lua)。源码里的中文字面量一律套 _L"…"：
--简中直接原样返回(cur == nil 那一路，不查表)，英文/其它语言查译表，
--查不到也原样返回中文——永远不会显示成空白。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtTime = U.FmtTime

local UPDATE_COOLDOWN = 0.4   -- 服务端对同一玩家的应答节流(秒)

----------------------------------------------------------------
-- 距最近满月/新月
--
-- 满月和新月是同一月相周期的两个端点。分别计算从当前格位向前到两者的
-- 时间，只显示更近的一个；目标日已到时显示“当前”，不写生硬的“0秒”。
-- 秒数把 worldstate.time（当天已过比例）也算进去，不再只有整数天。
--
-- 【取数方式与它的代价】MOON_PHASE_CYCLES 与 _mooomphasecycle 都是
-- clock.lua 里 OnLoad 闭包的上值，官方没有公开出口，只能 debug.getupvalue
-- 扒。这是月相读数对官方内部实现的硬依赖，所以配了一次性降级：提取失败
-- 就永久停用并打一行日志，不每帧重试、也不影响月相名那一行。
-- 只在主分片取值(洞穴分片没有这套上值)。
----------------------------------------------------------------
local function GetUpvalue(fn, name)
    if type(fn) ~= "function" then return nil end
    local i = 1
    while true do
        local n, v = GLOBAL.debug.getupvalue(fn, i)
        if n == nil then return nil end
        if n == name then return v end
        i = i + 1
    end
end

----------------------------------------------------------------
-- 原版猴子海盗威胁
--
-- piratespawner 没有公开读数接口；其 OnSave 虽会保存 nextpiratechance，却没有
-- 保存当前推进速度。推进速度由所有已在海上超过10秒的玩家中，距猴岛女王最近
-- 者所在区域决定（外/中/内圈分别为 1/2/6 倍）。直接把保存值当秒数，会在内圈
-- 每0.4秒跳掉约2.4秒，显示是错的。
--
-- 因此这里只在悬停时钟的按需请求里读取四个原版闭包值，按原版同一套规则换算
-- 当前实际剩余时间。函数身份和上值索引只解析一次；若其它模组改写组件结构，
-- 本行静默停用，不改组件、不包 OnUpdate，也不新增任务或网络通道。
----------------------------------------------------------------
local pirate_probe = { fn = nil, ready = false }

local function PreparePirateProbe(fn)
    if pirate_probe.fn == fn then return pirate_probe.ready end

    pirate_probe = { fn = fn, ready = false }
    if type(fn) ~= "function" then return false end

    local wanted = {
        _nextpiratechance = "next",
        _lasttic_players = "players",
        zones = "zones",
        GRACETIME = "grace",
    }
    local i = 1
    while true do
        local name = GLOBAL.debug.getupvalue(fn, i)
        if name == nil then break end
        local key = wanted[name]
        if key ~= nil then pirate_probe[key] = i end
        i = i + 1
    end
    pirate_probe.ready = pirate_probe.next ~= nil
        and pirate_probe.players ~= nil
        and pirate_probe.zones ~= nil
        and pirate_probe.grace ~= nil
    return pirate_probe.ready
end

local function ReadPirateUpvalue(fn, index, expected)
    local name, value = GLOBAL.debug.getupvalue(fn, index)
    return name == expected and value or nil
end

--返回当前全局威胁值按实际推进倍率换算后的秒数；请求者未乘原版平台、尚在
--10秒海上宽限期、袭击关闭或组件结构不兼容时均返回 nil。
local function GetPirateThreatTime(player, world)
    if player == nil or world == nil or world:HasTag("cave")
        or GLOBAL.TUNING.PIRATE_RAIDS_ENABLED == false then return nil end

    local platform = U.SafeCall(player, "GetCurrentPlatform")
    if platform == nil then return nil end

    local spawner = world.components ~= nil and world.components.piratespawner or nil
    local queen = spawner ~= nil and spawner.queen or nil
    local fn = spawner ~= nil and spawner.OnUpdate or nil
    if queen == nil or queen.IsValid == nil or not queen:IsValid()
        or not PreparePirateProbe(fn) then return nil end

    local remaining = ReadPirateUpvalue(fn, pirate_probe.next, "_nextpiratechance")
    local players = ReadPirateUpvalue(fn, pirate_probe.players, "_lasttic_players")
    local zones = ReadPirateUpvalue(fn, pirate_probe.zones, "zones")
    local grace = ReadPirateUpvalue(fn, pirate_probe.grace, "GRACETIME")
    if type(remaining) ~= "number" or remaining <= 0
        or type(players) ~= "table" or type(zones) ~= "table"
        or type(grace) ~= "number" then return nil end

    --必须与原版已登记的海上状态一致；仅仅站到平台上的首个 tick 不提前显示。
    local own = players[player]
    if type(own) ~= "table" or type(own.time) ~= "number" or own.time <= grace then
        return nil
    end

    local mindist = math.huge
    for _, data in pairs(players) do
        if type(data) == "table" and type(data.time) == "number" and data.time > grace
            and type(data.dist) == "number" and data.dist < mindist then
            mindist = data.dist
        end
    end

    for _, zone in ipairs(zones) do
        if type(zone) == "table" and type(zone.max) == "number"
            and type(zone.weight) == "number" and zone.weight > 0
            and zone.max * zone.max > mindist then
            return remaining / zone.weight
        end
    end
    return nil
end

local moon_failed = false
--返回最近目标("full"/"new")和秒数；目标已是当前相位时秒数为0。
--月相锁定、提取失败、非主分片一律返回 nil，让月相名本身继续正常显示。
local function GetNearestMoonEvent(state)
    local w = GLOBAL.TheWorld
    if w == nil or not w.ismastershard or moon_failed then return nil end
    local clock = w.net ~= nil and w.net.components ~= nil and w.net.components.clock or nil
    if clock == nil or clock.OnLoad == nil then return nil end
    local cycles = GetUpvalue(clock.OnLoad, "MOON_PHASE_CYCLES")
    local cycle = GetUpvalue(clock.OnLoad, "_mooomphasecycle")
    if type(cycles) ~= "table" or #cycles == 0 or type(cycle) ~= "number" then
        moon_failed = true
        DIAG.Notice(_L"月相提取", _L"月相内部结构提取失败(可能被其它模组改写)，满月/新月计时停用")
        return nil
    end
    local n = #cycles
    cycle = math.floor(cycle)
    if cycle < 1 or cycle > n then return nil end

    --表由新月开始，phase 数值按 new→…→full 递增；寻找最大值的首格，
    --比写死官方第11天更能容忍官方调整各阶段长度。
    local new_index, full_index, max_phase = 1, 1, nil
    for i, phase in ipairs(cycles) do
        if type(phase) == "number" and (max_phase == nil or phase > max_phase) then
            max_phase, full_index = phase, i
        end
    end
    if max_phase == nil then return nil end

    local to_new = (new_index - cycle) % n
    local to_full = (full_index - cycle) % n
    if to_new == 0 then return "new", 0 end
    if to_full == 0 then return "full", 0 end

    --锁定状态下格位不会随新的一天推进，不能给出虚假倒计时。
    if clock.OnUpdate ~= nil and GetUpvalue(clock.OnUpdate, "_moonphaselocked") == true then
        return nil
    end

    local target, days = to_full <= to_new and "full" or "new", math.min(to_full, to_new)
    local time = type(state) == "table" and state.time or nil
    time = type(time) == "number" and math.max(0, math.min(1, time)) or 0
    local day_time = GLOBAL.TUNING.TOTAL_DAY_TIME or 480
    return target, math.max(0, (days - time) * day_time)
end

----------------------------------------------------------------
-- 文案表
----------------------------------------------------------------
local PHASE_NAMES = { day = _L"白天", dusk = _L"黄昏", night = _L"夜晚" }
local NEXT_PHASE = { day = "dusk", dusk = "night", night = "day" }
--内容模组沿用同一套 world.state.season，但增加自己的季节键。把翻译放在
--通用映射里，适配器就无需再加一条重复的“季节”，原版世界行为不变。
local SEASON_NAMES = {
    autumn = _L"秋", winter = _L"冬", spring = _L"春", summer = _L"夏",
    mild = _L"温和季", wet = _L"飓风季", green = _L"雨季", dry = _L"旱季",
    temperate = _L"温和季", humid = _L"潮湿季", lush = _L"繁茂季",
    aporkalypse = _L"大灾变",
    --《深埋之下》的洞穴四季。该模组当前把 frost/umbral 的部分界面暂时
    --复用“冬/夏”，但其机制与配置原名分别仍是封冻季、影蚀季。
    tranquil = _L"稳定季", frost = _L"封冻季", verdant = _L"丰沃季", umbral = _L"影蚀季",
}
local BWB_COMPAT_SEASONS = {
    autumn = "tranquil", winter = "frost",
    spring = "verdant", summer = "umbral",
}
local function SeasonName(season)
    local key = tostring(season)
    if SEASON_NAMES[key] ~= nil then return SEASON_NAMES[key] end
    --内容模组通常也会把新增季节登记进服务器列表的本地化表。未知键先查
    --它自己的译名再退回内部键，使测试版后续增加季节时自然获得显示。
    local ui = GLOBAL.STRINGS ~= nil and GLOBAL.STRINGS.UI or nil
    local server = type(ui) == "table" and ui.SERVERLISTINGSCREEN or nil
    local seasons = type(server) == "table" and server.SEASONS or nil
    local localized = type(seasons) == "table" and seasons[string.upper(key)] or nil
    return type(localized) == "string" and localized ~= "" and localized or key
end

local function EffectiveSeason(world, state)
    --深埋之下为兼容原版和其他模组，会同时维护洞穴专属季节状态与
    --isautumn/iswinter 等原版状态。部分分片同步路径的 state.season 仍可能
    --暂时暴露为 autumn/winter；四个专属状态位才是玩法实际采用的季节。
    local bwb = type(GLOBAL.rawget(GLOBAL, "BWBAPI")) == "table"
    if bwb and world:HasTag("cave") then
        if state.istranquil == true then return "tranquil" end
        if state.isfrost == true then return "frost" end
        if state.isverdant == true then return "verdant" end
        if state.isumbral == true then return "umbral" end

        --测试版更新或旧存档刚载入时，专属状态位可能尚未完成第一次 tick。
        --此时才把兼容季节映射回深埋语义，避免短暂显示成秋/冬/春/夏。
        return BWB_COMPAT_SEASONS[state.season] or state.season
    end
    return state.season
end
local MOON_NAMES = {
    new = _L"新月", quarter = _L"弦月", half = _L"半月",
    threequarter = _L"凸月", full = _L"满月",
}
local NIGHTMARE_NAMES = { calm = _L"平静", warn = _L"警告", wild = _L"暴动", dawn = _L"黎明" }
local NIGHTMARE_NEXT = { calm = "warn", warn = "wild", wild = "dawn", dawn = "calm" }

----------------------------------------------------------------
-- 采集。行格式 {p=前缀, s=内容, c=配色键("world"状态/"threat"倒计时)}
----------------------------------------------------------------
local function Collect(player)
    local rows = {}
    local w = GLOBAL.TheWorld
    if w == nil then return rows end
    local st = w.state or {}
    local c = w.components or {}

    --【v1.8.1 改】这里原来只用 "world"/"threat" 两个历史别名，它们经
    --SUP.ResolveColor 分别落到 neutral 与 warn——也就是整张世界面板只有
    --两个颜色，九档语义色在这块等于没启用；更要命的是同一类信息在两张
    --面板上颜色不一样(实体面板的「体温」是 life 红，世界面板的「温度」
    --却是中性灰)。现在按调色板自己的分桶定义逐条指派：
    --  时段=neutral(基础时钟)  月相/裂隙/噩梦周期=magic(月能与位面)
    --  季节=farm(物候)         温度/天气=life(与体温、潮湿同桶)
    --  兔王激怒=life(与玩家面板的淘气值同一指派)  墨荒数量=attack
    --  一切"倒计时/正在发生的危险"=warn
    --两个别名在 SUP.ResolveColor 里继续保留，对外接口的老调用方不受影响。
    local function add(p, s, colorkey)
        if s ~= nil and s ~= "" then
            table.insert(rows, { p = p, s = tostring(s), c = colorkey or "world" })
        end
    end

    --时段 + 下一时段倒计时 (clock:GetTimeUntilPhase, clock.lua:100)
    --洞穴世界 worldstate.lua:214 只更新 cavephase，state.phase 永远停在初值"day"，
    --所以洞穴要读 cavephase。clock 挂在 world.net 上(forest_network.lua)，不在
    --world.components 里。
    local dayphase = w:HasTag("cave") and st.cavephase or st.phase
    if dayphase ~= nil then
        local pn = PHASE_NAMES[dayphase] or tostring(dayphase)
        local clock = w.net ~= nil and w.net.components ~= nil and w.net.components.clock or nil
        local nxt = NEXT_PHASE[dayphase]
        local left = nil
        if clock ~= nil and clock.GetTimeUntilPhase ~= nil and nxt ~= nil then
            local ok, t = GLOBAL.pcall(clock.GetTimeUntilPhase, clock, nxt)
            if ok and type(t) == "number" and t > 0 then left = t end
        end
        if left ~= nil then
            add(_L"时段:", string.format(_L"%s (%s后%s)", pn, FmtTime(left),
                PHASE_NAMES[nxt] or nxt), "neutral")
        else
            add(_L"时段:", pn, "neutral")
        end
    end

    --月相。附带当前周期内距离更近的满月/新月精确读数。
    local moonphase = w:HasTag("cave") and st.cavemoonphase or st.moonphase
    if moonphase ~= nil then
        local mn = MOON_NAMES[moonphase] or tostring(moonphase)
        local event, left = GetNearestMoonEvent(st)
        if event ~= nil and left == 0 then
            add(_L"月相:", mn .. _L"（当前）", "magic")
        elseif event ~= nil and type(left) == "number" then
            add(_L"月相:", string.format(_L"%s 距离%s%s", mn,
                event == "full" and _L"满月" or _L"新月", FmtTime(left)), "magic")
        else
            add(_L"月相:", mn, "magic")
        end
    end

    --季节 + 剩余
    local effective_season = EffectiveSeason(w, st)
    if effective_season ~= nil then
        local sn = SeasonName(effective_season)
        --seasons.lua:45/246 "永久季节"用 10000 天作哨兵值，不当真实天数显示。
        if type(st.remainingdaysinseason) == "number" and st.remainingdaysinseason >= 10000 then
            add(_L"季节:", sn .. _L" 永久", "farm")
        elseif type(st.remainingdaysinseason) == "number" then
            --第几天/共几天(worldstate.lua:122 elapseddaysinseason)：只报"剩余"
            --看不出这季有多长。elapsed 从 0 起算，显示时 +1 变成"第 N 天"。
            local rem = math.floor(st.remainingdaysinseason)
            local el = type(st.elapseddaysinseason) == "number" and math.floor(st.elapseddaysinseason) or nil
            if el ~= nil then
                add(_L"季节:", string.format(_L"%s 第%d/%d天 剩余%d天", sn, el + 1, el + rem, rem), "farm")
            else
                add(_L"季节:", string.format(_L"%s 剩余%d天", sn, rem), "farm")
            end
        else
            add(_L"季节:", sn, "farm")
        end
    end

    --世界温度 / 天气 / 地面湿度。weather._wetness 的官方范围是
    --0~TUNING.MAX_WETNESS(原版为100)，这里显示的就是百分数，不是0~1比例。
    if type(st.temperature) == "number" then
        add(_L"温度:", string.format("%.1f°", st.temperature), "life")
    end
    --酸雨使用独立 worldstate；只看 israining 会把洞穴酸雨误报成普通下雨。
    --islunarhailing(worldstate.lua:156)：月熠冰雹是独立降水类型。
    local weather = st.isacidraining and _L"酸雨" or st.islunarhailing and _L"月熠冰雹"
        or st.issnowing and _L"下雪" or st.israining and _L"下雨" or _L"晴朗"
    if type(st.wetness) == "number" and st.wetness > 0 then
        weather = weather .. string.format(_L" 地面湿度%.0f%%", st.wetness)
    end
    add(_L"天气:", weather, "life")

    --猴岛海盗：原版计数归零后只进行一次概率判定，失败会重新抽取威胁值，
    --所以不能写成“袭击倒计时”。仅在当前乘船玩家已经让计数实际推进时显示。
    local pirate_time = GetPirateThreatTime(player, w)
    if pirate_time ~= nil then
        add(_L"猴子海盗:", _L"约" .. FmtTime(pirate_time) .. _L"后判定", "warn")
    end

    --远古噩梦周期是洞穴时钟自身的当前阶段，和白天/黄昏倒计时同类。
    --官方组件没有 getter；服务端 OnSave 只复制四个段长和几个标量，不改状态。
    --读取失败时仍退回 worldstate 的阶段名，不影响其余世界信息。
    if w:HasTag("cave") then
        local net_components = w.net ~= nil and w.net.components or nil
        local nightmare = net_components ~= nil and net_components.nightmareclock or nil
        local data = nil
        if nightmare ~= nil and type(nightmare.OnSave) == "function" then
            local ok, saved = GLOBAL.pcall(nightmare.OnSave, nightmare)
            if ok and type(saved) == "table" then data = saved end
        end
        local phase = data ~= nil and data.phase or st.nightmarephase
        if phase ~= nil and phase ~= "none" then
            local text = NIGHTMARE_NAMES[phase] or tostring(phase)
            local left = data ~= nil and data.remainingtimeinphase or nil
            if data ~= nil and data.lockedphase ~= nil then
                text = text .. _L"（已锁定）"
            elseif type(left) == "number" and left > 0 then
                local next_name = NIGHTMARE_NAMES[NIGHTMARE_NEXT[phase]]
                text = text .. _L"（" .. FmtTime(left)
                    .. (next_name ~= nil and (_L"后进入" .. next_name) or _L"后变化") .. _L"）"
            end
            add(_L"远古噩梦:", text, phase == "wild" and "warn" or "magic")
        end
    end

    ----------------------------------------------------------------
    -- 裂隙(v0.24 修正)。两个必须分清的概念：
    --   A. 裂隙玩法是否解锁 —— lunar/shadow_rifts_enabled，是世界层面的
    --      阶段标志(打完对应BOSS或世界设置开启)，与"当前有没有裂隙"无关
    --   B. 当前是否真的存在裂隙实体 —— riftspawner:GetRifts()
    --   故文案用「未解锁/已解锁」表 A，用阶段行表 B，不再混为"已开启"。
    -- 关闭机制(实测源码，两系不对称)：
    --   · 暗影裂隙：生成即启动 close 计时器(shadowrift_portal.lua:425,
    --     RIFT_SHADOW1_CLOSE_TIME=15天) → 报精确关闭倒计时
    --   · 月亮裂隙：波次驱动关闭——满阶段后 lunarthrall_plantspawner 放完
    --     3+random(1,3) 波亮茄侵蚀即关闭(其:58/524) → 报剩余波次
    -- 分片：地上分片(forest.lua:703)只有月亮裂隙，洞穴分片(cave.lua:523)
    --   只有暗影裂隙，各报各的。
    ----------------------------------------------------------------
    if c.riftspawner ~= nil then
        local is_cave = w:HasTag("cave")
        local label = is_cave and _L"暗影裂隙:" or _L"月亮裂隙:"
        local getter = is_cave and "GetShadowRiftsEnabled" or "GetLunarRiftsEnabled"
        local maxstage = (is_cave and GLOBAL.TUNING.RIFT_SHADOW1_MAXSTAGE
            or GLOBAL.TUNING.RIFT_LUNAR1_MAXSTAGE) or 3

        local unlocked = false
        if c.riftspawner[getter] ~= nil then
            local ok, on = GLOBAL.pcall(c.riftspawner[getter], c.riftspawner)
            unlocked = ok and on == true
        end

        if not unlocked then
            add(label, _L"未解锁", "magic")
        else
            local rift = nil
            if c.riftspawner.GetRifts ~= nil then
                local ok, rifts = GLOBAL.pcall(c.riftspawner.GetRifts, c.riftspawner)
                if ok and type(rifts) == "table" then
                    for r in pairs(rifts) do
                        if r ~= nil and r.IsValid ~= nil and r:IsValid() then
                            rift = r
                            break
                        end
                    end
                end
            end

            if rift ~= nil then
                local stage = type(rift._stage) == "number" and rift._stage or 1
                local s = string.format(_L"%d/%d阶段", stage, maxstage)
                local rt = rift.components ~= nil and rift.components.timer or nil
                local function TLeft(name)
                    if rt == nil or rt.GetTimeLeft == nil then return nil end
                    local ok, v = GLOBAL.pcall(rt.GetTimeLeft, rt, name)
                    if ok and type(v) == "number" and v > 0 then return v end
                    return nil
                end
                local close = TLeft("close")
                if close ~= nil then
                    --暗影裂隙：生成即带15天close计时器(shadowrift_portal.lua:425)
                    s = s .. " " .. FmtTime(close) .. _L"后关闭"
                else
                    local nextstage = stage < maxstage and TLeft("trynextstage") or nil
                    if nextstage ~= nil then
                        s = s .. " " .. FmtTime(nextstage) .. _L"后进阶"
                    elseif stage >= maxstage then
                        --月亮裂隙满阶段后按波次关闭：lunarthrall_plantspawner
                        --放完 3+random(1,3) 波月魔植物，10秒后推 finish_rift
                        --(lunarthrall_plantspawner.lua:58/524)。无预设时间，报剩余波次
                        local ps = c.lunarthrall_plantspawner
                        local waves = nil
                        if ps ~= nil and ps.currentrift == rift
                            and type(ps.waves_to_release) == "number" then
                            waves = ps.waves_to_release
                        end
                        local endrift = nil
                        if c.timer ~= nil and c.timer.GetTimeLeft ~= nil then
                            local okE, vE = GLOBAL.pcall(c.timer.GetTimeLeft, c.timer, "endrift")
                            if okE and type(vE) == "number" and vE > 0 then endrift = vE end
                        end
                        if endrift ~= nil then
                            s = s .. _L" 即将关闭"
                        elseif waves ~= nil and waves > 0 then
                            --亮茄=LUNARTHRALL_PLANT 官方中文名"致命亮茄"(chinese_s.po)
                            s = s .. string.format(_L" 剩%d波亮茄后关闭", waves)
                        end
                    end
                end
                add(label, s, "warn")
            else
                --已解锁但当前无裂隙。
                --【不报 rift_spawn_timer】那是挂在 worldsettingstimer 上的
                --"下次生成倒计时"，而 worldsettingstimer 那一整张表正是事件
                --计时类模组的总览对象，逐条抄过来就是在跟人家抢同一件事。
                add(label, _L"已解锁 暂无裂隙", "magic")
            end
        end
    end

    --月亮风暴 (moonstormmanager.lua:220 stormdays; 存续≥MOONSTORM_MOVE_TIME天
    --后每天按概率换区,至MOONSTORM_MOVE_MAX天必换; 活跃判定同官方:
    --net.components.moonstorms 节点表非空)
    if c.moonstormmanager ~= nil then
        local storms = w.net ~= nil and w.net.components ~= nil
            and w.net.components.moonstorms or nil
        local active = false
        if storms ~= nil and storms.GetMoonstormNodes ~= nil then
            local ok, nodes = GLOBAL.pcall(storms.GetMoonstormNodes, storms)
            --注意：mod环境白名单没有 next(mods.lua:302)，用 pairs 探测非空
            if ok and type(nodes) == "table" then
                for _ in pairs(nodes) do
                    active = true
                    break
                end
            end
        end
        if active then
            local d = type(c.moonstormmanager.stormdays) == "number"
                and c.moonstormmanager.stormdays or 0
            local t1 = GLOBAL.TUNING.MOONSTORM_MOVE_TIME or 4
            local t2 = GLOBAL.TUNING.MOONSTORM_MOVE_MAX or 6
            add(_L"月亮风暴:", --显示的天数是 1 基(stormdays 起风暴当天为 0，moonstormmanager.lua:389)，
        --换区阈值是拿 0 基的 stormdays 比的(:220-222 先 +1 再判)，所以窗口也要 +1
        --才跟前面那个"第N天"同一把尺子。
        string.format(_L"进行中 第%d天 (第%d~%d天换区)", d + 1, t1 + 1, t2 + 1), "warn")
        end
    end

    --兔王 (rabbitkingmanager.lua:31-34)
    if c.rabbitkingmanager ~= nil then
        local rk = c.rabbitkingmanager
        local parts = {}
        if type(rk.carrots_fed) == "number" and type(rk.carrots_fed_max) == "number" then
            table.insert(parts, string.format(_L"胡萝卜%d/%d", rk.carrots_fed, rk.carrots_fed_max))
        end
        --【为什么这条留在世界面板，而坎普斯淘气值在玩家面板】
        --两者都叫"淘气"但结构完全不同：
        --  坎普斯是**每个玩家一份**——kramped 的 _activeplayers[player] 里各存
        --    自己的 actions 与 threshold(kramped.lua:120-127)，所以归玩家；
        --  兔王是**全世界一个数**——naughtiness 就是组件上的单个字段
        --    (rabbitkingmanager.lua:33)，任何人杀兔子都往同一个计数器上加
        --    (:389-395 AddNaughtinessFromPlayer 直接 self.naughtiness + n)，
        --    存档也存在世界组件里(:513-525 OnSave)。攒满时兔王只是"生成在
        --    补最后一刀的那个人身边"，计数本身是共享的，所以归世界。
        --名字也分开：这条叫「激怒」，玩家那条叫「淘气值」，免得看着像重复。
        if type(rk.naughtiness) == "number" and type(rk.naughtiness_max) == "number" then
            table.insert(parts, string.format(_L"激怒%d/%d", rk.naughtiness, rk.naughtiness_max))
        end
        if #parts > 0 then
            add(_L"兔王:", table.concat(parts, " "), "life")
        end
    end

    --暗影随从(洞穴)
    if c.shadowthrallmanager ~= nil and c.shadowthrallmanager.GetThrallCount ~= nil then
        local ok, n = GLOBAL.pcall(c.shadowthrallmanager.GetThrallCount, c.shadowthrallmanager)
        if ok and type(n) == "number" and n > 0 then
            --官方名"墨荒"(STRINGS.NAMES.SHADOWTHRALL_HANDS = Ink Blight)
            add(_L"墨荒:", string.format(_L"%d个", n), "attack")
        end
    end

    --【已删除】猎犬来袭 / 梦魇疯猪 / 被丢弃的垃圾(废料机器)：这些都是
    --"下一次事件何时发生"，见本文件顶部的边界说明。远古噩梦则是当前时钟阶段，
    --和昼夜时段相同，保留其阶段剩余读数。
    --删掉不是因为读不到，而是因为不该由信息显示模组来答。

    --对外接口：第三方注册的世界行提供者(pcall 隔离)
    local api = GLOBAL.IPDST_API
    if api ~= nil and type(api._world) == "table" then
        --与实体接口同一套签名：add(前缀, 内容, 颜色, 分组, opts)。
        --世界面板的行不受分组开关管(它就那么几行)，分组参数收下但忽略，
        --保留位置是为了三个回调的写法完全一致。
        --opts 四个标志与实体行同样全收：head/tail/order 在世界面板的 SortRows
        --里同样生效(核心世界行不带 order，按默认档 50 排，第三方给 10~40 就能
        --排到前面)；late 世界面板没有"附魔词条之后"这一段，收下只是为了
        --同一份 opts 表在三类回调间可以原样复用，不会因为多传而报错或丢行。
        local function ext_add(prefix, str, color, _, opts)
            if str == nil or str == "" then return end
            local row = { p = tostring(prefix or ""), s = tostring(str),
                          c = color or "world" }
            if type(opts) == "table" then
                row.h = opts.head == true or nil
                row.t = opts.tail == true or nil
                row.l = opts.late == true or nil
                row.o = type(opts.order) == "number" and opts.order or nil
            end
            table.insert(rows, row)
        end
        for _, provider in ipairs(api._world) do
            provider.guard(provider.fn, w, ext_add)
        end
    end

    return rows
end

----------------------------------------------------------------
-- RPC：客户端悬停时钟时请求，服务端采集后 JSON 回发
----------------------------------------------------------------
U.RegisterRPC(AddModRPCHandler, DIAG, "IPDST_PANEL", "world_req", function(player)
    --【TheWorld 必须判空】世界实体被移除的那几帧(c_regenerateworld / c_rollback /
    --分片重置)TheWorld 已经是 nil(world.lua:357-361 OnRemoveEntity)，而 RPC 队列
    --跑在墙钟更新里、跟 sim 无关(update.lua:32-42)，先前排队的请求照样派发进来，
    --`GLOBAL.TheWorld.ismastersim` 当场抛。本文件的 Collect 与 hunttrail
    --都判了，只有这个入口漏了。
    local world = GLOBAL.TheWorld
    if world == nil or not world.ismastersim
        or player == nil or player.IsValid == nil or not player:IsValid() then
        return
    end
    local now = GLOBAL.GetTime()
    if player._ipdst_world_last ~= nil and now - player._ipdst_world_last < UPDATE_COOLDOWN then
        return
    end
    player._ipdst_world_last = now

    --【边界】RPC handler 由引擎调用，抛出去会带崩服务端
    local ok, rows = DIAG.Guard(_L"世界采集", Collect, player)
    if not ok or type(rows) ~= "table" then
        rows = {}
    end
    --一次请求只采集玩家当前分片的 TheWorld，不会混合岛屿与云霄两个世界。
    --但单个复杂世界本身也可能很长：核心状态加岛屿的潮汐、飓风、火山等
    --同时出现时可达约20行，UTF-8 JSON 已超过一千字节。沿用既有
    --world_resp 通道按完整行分包，避免增加网络通道；700 字节预算与实体
    --应答一致，并为 JSON 外壳预留空间。客户端攒齐后仍是一块世界面板。
    local batches = U.BatchEncodedRows(rows, 700, 56)

    player._ipdst_world_seq = ((player._ipdst_world_seq or 0) % 1000000) + 1
    local sequence, total = player._ipdst_world_seq, #batches
    for i, batch in ipairs(batches) do
        --同实体侧：行在切分时已经编好，这里只拼外壳(见 U.BatchEncodedRows)
        local payload = U.JoinBatch(
            '{"q":' .. tostring(sequence) .. ',"i":' .. i .. ',"n":' .. total .. ',"r":[', batch)
        if payload ~= nil then
            SendModRPCToClient(GetClientModRPC("IPDST_PANEL", "world_resp"),
                player.userid, payload)
        else
            DIAG.Report(_L"世界应答编码", string.format(
                _L"第%d/%d批(%d行)无法编码为 JSON: %s",
                i, total, #batch,
                string.format(_L"第%d行编不出来", U.BadRow(batch) or 0)))
        end
    end
end)

U.RegisterRPC(AddClientModRPCHandler, DIAG, "IPDST_PANEL", "world_resp", function(payload)
    if type(payload) ~= "string" or GLOBAL.ThePlayer == nil then return end
    local ok, data = GLOBAL.pcall(function() return GLOBAL.json.decode(payload) end)
    if not (ok and type(data) == "table" and type(data.r) == "table") then return end

    local total = type(data.n) == "number" and data.n or 1
    local idx = type(data.i) == "number" and data.i or 1
    if total < 1 or total > 64 or idx < 1 or idx > total
        or idx ~= math.floor(idx) or total ~= math.floor(total) then return end

    local me = GLOBAL.ThePlayer
    --用行数组本身作为稳定指纹；请求序号每轮都会变化，不能把整个外壳 payload
    --拿来去重，否则静态世界数据也会让面板每0.5秒重建。
    local oks, part_sig = GLOBAL.pcall(function() return GLOBAL.json.encode(data.r) end)
    part_sig = oks and part_sig or payload
    if total == 1 then
        if me._ipdst_world_payload ~= part_sig then
            me._ipdst_world_payload = part_sig
            me.ipdst_world_rows = data.r
        end
        me._ipdst_world_buf = nil
        return
    end

    if type(data.q) ~= "number" or data.q ~= math.floor(data.q) then return end
    local buf = me._ipdst_world_buf
    if buf == nil or buf.q ~= data.q or buf.n ~= total then
        buf = { q = data.q, n = total, got = 0, parts = {}, sigs = {} }
        me._ipdst_world_buf = buf
    end
    if buf.parts[idx] == nil then buf.got = buf.got + 1 end
    buf.parts[idx], buf.sigs[idx] = data.r, part_sig
    if buf.got < total then return end

    local merged = {}
    for i = 1, total do
        for _, row in ipairs(buf.parts[i] or {}) do table.insert(merged, row) end
    end
    local signature = table.concat(buf.sigs, "\30", 1, total)
    if me._ipdst_world_payload ~= signature then
        me._ipdst_world_payload = signature
        me.ipdst_world_rows = merged
    end
    me._ipdst_world_buf = nil
end)
