-- 原版狩猎辅助足迹
--
-- hunter 调查土堆时，会在调查点生成 animal_track，并在下一段生成新的 dirtpile。
-- 因此这里只在调查动作前后各做一次带标签的集合采样：普通段直接取得本次新土堆
-- 的精确坐标；最后一段没有土堆时，才用原版脚印的旋转角推算猎物终点。
-- 不读取 hunter 私有 upvalue，也不做周期扫描或持续目标追踪。
--
-- 服务器只把本次路径的起终点发给调查者。客户端在两点间一次性生成带随机游移、
-- 随机间距的本地足迹：内层保留半透明原画，外层是带 bloom 的暖金轮廓；它们没有
-- Network、Physics、inspectable 或鼠标碰撞，
-- 不可调查，也不会影响原版狩猎。新路径到来时直接替换；下一处线索消失、原版脚印
-- 消失或狩猎失效时，由一个共享任务渐隐后统一清除。

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")

local RPC_NS = "IPDST_PANEL"
local RPC_NAME = "hunt_trail"
--【单位是世界单位，2 = 0.5格，不是2格】原版 hunter.lua:550 用被调查土堆的
--坐标 pt 调 SpawnTrack，:448 里 track.Transform:SetPosition(spawn_pt:Get())
--就把主脚印放在 pt 原地——距离 0，半径再小也搜得到。
--留小半径是有意的：另一批 animal_track 是 SpawnClawTracksForDirt 的爪印
--(hunter.lua:175-190，radius = random()+i*2)，它们挂在**新土堆**身上，离调查
--点整整一个 HUNT_SPAWN_DIST；半径开大反而会把它们收进来当候选。
local TRACK_SEARCH_RADIUS = 2

----------------------------------------------------------------
-- 客户端应答。所有端都注册以保持 RPC 编号表一致；专服上的 CLIENT 是空表。
----------------------------------------------------------------
local CLIENT = {}

U.RegisterRPC(AddClientModRPCHandler, DIAG, RPC_NS, RPC_NAME,
    function(sequence, has_path, start_x, start_z, target_x, target_z)
        if CLIENT.SetPath ~= nil then
            local ok = DIAG.Guard("辅助足迹应答", CLIENT.SetPath,
                sequence, has_path == true or has_path == 1,
                start_x, start_z, target_x, target_z)
            --生成到一半出错时，已经建好的脚印没有挂上渐隐任务，会一直亮着；
            --失败就整条拆掉
            if not ok and CLIENT.Clear ~= nil then CLIENT.Clear() end
        end
    end)

----------------------------------------------------------------
-- 服务端：在调查瞬间做两次带 prefab/tag 限定的集合采样，集合差即本次新实体。
-- animal_track 只查调查点原地附近(主脚印就生成在那一点)；dirtpile 只查原版单段
-- 狩猎距离内，不遍历全世界。
----------------------------------------------------------------
local function FindNearbyTracks(pt)
    local tracks = {}
    for _, ent in ipairs(GLOBAL.TheSim:FindEntities(
        pt.x, pt.y or 0, pt.z, TRACK_SEARCH_RADIUS)) do
        if ent.prefab == "animal_track" then tracks[#tracks + 1] = ent end
    end
    return tracks
end

local function FindNearbyDirts(pt)
    local distance = GLOBAL.TUNING.HUNT_SPAWN_DIST
    if type(distance) ~= "number" or distance <= 0 then return {} end
    return GLOBAL.TheSim:FindEntities(
        pt.x, pt.y or 0, pt.z, distance + 3, { "dirtpile" })
end

local function Snapshot(pt)
    local seen = { tracks = {}, dirts = {} }
    for _, ent in ipairs(FindNearbyTracks(pt)) do seen.tracks[ent] = true end
    for _, ent in ipairs(FindNearbyDirts(pt)) do seen.dirts[ent] = true end
    return seen
end

local function NewTrack(pt, before)
    local best, best_distsq = nil, nil
    for _, ent in ipairs(FindNearbyTracks(pt)) do
        if not before[ent] and U.IsValid(ent) and ent.Transform ~= nil then
            local x, _, z = ent.Transform:GetWorldPosition()
            local dx, dz = x - pt.x, z - pt.z
            local distsq = dx * dx + dz * dz
            if best_distsq == nil or distsq < best_distsq then
                best, best_distsq = ent, distsq
            end
        end
    end
    return best
end

local function NewDirt(pt, before)
    local best, best_distsq = nil, nil
    for _, ent in ipairs(FindNearbyDirts(pt)) do
        if not before[ent] and ent.prefab == "dirtpile"
            and U.IsValid(ent) and ent.Transform ~= nil then
            local x, _, z = ent.Transform:GetWorldPosition()
            local dx, dz = x - pt.x, z - pt.z
            local distsq = dx * dx + dz * dz
            if best_distsq == nil or distsq < best_distsq then
                best, best_distsq = ent, distsq
            end
        end
    end
    return best
end

local function SendClear(player, sequence)
    if player == nil or player.userid == nil then return end
    local rpc = GetClientModRPC(RPC_NS, RPC_NAME)
    if rpc ~= nil then
        SendModRPCToClient(rpc, player.userid, sequence, 0, 0, 0, 0, 0)
    end
end

local function SendPath(player, sequence, pt, track, target)
    if player == nil or player.userid == nil then
        return false
    end

    local distance = GLOBAL.TUNING.HUNT_SPAWN_DIST
    if type(distance) ~= "number" or distance <= 0 then return false end

    local rpc = GetClientModRPC(RPC_NS, RPC_NAME)
    if rpc == nil then return false end

    local start_x, start_z = pt.x, pt.z
    if track ~= nil and U.IsValid(track) and track.Transform ~= nil then
        local x, _, z = track.Transform:GetWorldPosition()
        start_x, start_z = x, z
    end

    local target_x, target_z
    if target ~= nil and U.IsValid(target) and target.Transform ~= nil then
        local x, _, z = target.Transform:GetWorldPosition()
        target_x, target_z = x, z
    elseif track ~= nil and U.IsValid(track) and track.Transform ~= nil then
        --最终猎物段没有下一土堆，才退回原版脚印角度推算终点。
        local heading = (track.Transform:GetRotation() + 90) * GLOBAL.DEGREES
        target_x = start_x + math.cos(heading) * distance
        target_z = start_z - math.sin(heading) * distance
    else
        return false
    end
    SendModRPCToClient(rpc, player.userid, sequence, 1,
        start_x, start_z, target_x, target_z)
    return true, target
end

local function PublishPath(player, pt, before)
    if player == nil or not U.IsValid(player) or player:HasTag("player") ~= true then
        return
    end

    local track = NewTrack(pt, before.tracks or {})
    local target = NewDirt(pt, before.dirts or {})
    -- 控制台或其他模组可生成不属于 hunter 狩猎链的 dirtpile。原版对此会安全返回，
    -- 也不会生成 animal_track；这里同样直接忽略，避免误清除玩家已有的正常路径。
    -- 真正的生成失败会由原版 ResetHunt 推送 huntlosttrail，仍能走统一清理流程。
    if track == nil and target == nil then return end

    local sequence = (player._ipdst_hunt_trail_sequence or 0) + 1
    player._ipdst_hunt_trail_sequence = sequence

    local sent = SendPath(player, sequence, pt, track, target)
    if not sent then
        SendClear(player, sequence)
        return
    end

    -- 普通段跟随下一土堆的生命周期；最终猎物段没有 dirtpile，退回跟随原版脚印。
    local clear_source = target or track
    clear_source:ListenForEvent("onremove", function()
        if U.IsValid(player) and player._ipdst_hunt_trail_sequence == sequence then
            DIAG.Guard("辅助足迹清除", SendClear, player, sequence)
        end
    end)
end

AddComponentPostInit("hunter", function(component)
    if component == nil or component._ipdst_hunt_trail_wrapped
        or type(component.OnDirtInvestigated) ~= "function" then
        return
    end
    component._ipdst_hunt_trail_wrapped = true

    local original = component.OnDirtInvestigated
    component.OnDirtInvestigated = function(self, pt, doer, ...)
        -- 前置采样失败也必须正常执行原版调查；最多只是本次没有辅助足迹。
        local ok, before = DIAG.Guard("辅助足迹调查前", Snapshot, pt)
        local sequence_before = doer ~= nil
            and (doer._ipdst_hunt_trail_sequence or 0) or 0
        local result = original(self, pt, doer, ...)
        -- 原版若在本次生成过程中丢失了狩猎链，会同步触发 huntlosttrail 并推进序号；
        -- 此时不能再把刚生成、但已经失效的方向发布成路径。
        local hunt_still_valid = doer ~= nil
            and (doer._ipdst_hunt_trail_sequence or 0) == sequence_before
        if ok and type(before) == "table" and hunt_still_valid then
            DIAG.Guard("辅助足迹调查后", PublishPath, doer, pt, before)
        end
        return result
    end
end)

-- 雨水冲掉线索或 hunter 重置时，原版 animal_track 可能还会短暂残留；立即清除辅助路径。
AddPlayerPostInit(function(player)
    if GLOBAL.TheWorld == nil or not GLOBAL.TheWorld.ismastersim then return end
    player:ListenForEvent("huntlosttrail", function()
        local sequence = (player._ipdst_hunt_trail_sequence or 0) + 1
        player._ipdst_hunt_trail_sequence = sequence
        DIAG.Guard("辅助足迹丢失", SendClear, player, sequence)
    end)
end)

----------------------------------------------------------------
-- 客户端：只为调查者生成本地视觉路径。
----------------------------------------------------------------
if not GLOBAL.TheNet:IsDedicated() then
    local current_sequence = -1
    local trail = {}
    local natural_fade_task = nil
    local fade_task = nil
    local fade_started = nil

    local SHORT_PATH_DISTANCE = 25
    local SPACING_VARIATION = 0.20
    -- 每枚脚印先取得独立横向随机值，再与左右邻点做72/14/14轻度平滑。
    -- 最后按本段随机目标幅度归一化，保证至少有一次肉眼可见的横向游移；
    -- 1.8~2.8世界单位仍不到一格地皮，不会削弱下一线索的大方向。
    local WANDER_DISTANCE_MIN = 1.80
    local WANDER_DISTANCE_MAX = 2.80
    local WANDER_SELF_WEIGHT = 0.72
    local POINT_JITTER = 0.32
    local STAGGER_TIME = 0.08
    -- 与原版 animal_track 一致：完整显示30秒，再淡出15秒。
    local TRACK_FULL_TIME = 30
    local FADE_TIME = 15
    -- 淡出起点覆盖前65%的时间；每枚脚印各用余下35%平滑淡出。
    -- 第一枚先消失，最后一枚恰好在原版15秒淡出窗口结束时消失。
    local FADE_SEQUENCE_SPAN = 0.65
    local FADE_TICK = 0.1
    -- 星象探测仪的 archive_resonator_base 并非只开 bloom：它还有专门绘制的
    -- idle_marker 发光素材，以及半径.5/强度.5/衰减.7的小光源。原版脚印是暗棕素材，
    -- 单开 bloom 几乎没有可泛光的亮像素。因此这里以较亮的放大底层代替专用轮廓素材，
    -- 再采用同规格小光源；上层仍保留半透明原版脚印，不把内部洗成实心色块。
    local INNER_ALPHA = 0.68
    local INNER_LIGHT_OVERRIDE = 0.18
    local GLOW_SCALE = 1.22
    local GLOW_ALPHA = 0.78
    local GLOW_LIGHT_OVERRIDE = 1
    local GLOW_COLOUR = { 1.00, 0.78, 0.32 }
    local GLOW_ADD = { 0.34, 0.14, 0.015 }
    local TRACK_LIGHT_RADIUS = 0.5
    local TRACK_LIGHT_INTENSITY = 0.5
    local TRACK_LIGHT_FALLOFF = 0.7
    local TRACK_LIGHT_COLOUR = { 237 / 255, 222 / 255, 170 / 255 }
    local GROUND_OFFSETS = { 0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8 }
    local PI = math.pi

    local function RemoveTrail()
        if natural_fade_task ~= nil then
            natural_fade_task:Cancel()
            natural_fade_task = nil
        end
        if fade_task ~= nil then
            fade_task:Cancel()
            fade_task = nil
        end
        fade_started = nil
        for _, visual in ipairs(trail) do
            if U.IsValid(visual.inner) then visual.inner:Remove() end
            if U.IsValid(visual.glow) then visual.glow:Remove() end
        end
        trail = {}
    end

    -- 独立的确定性随机序列：既让间距自然变化，也不污染游戏的全局玩法随机数。
    local function MakeRandom(sequence, start_x, start_z, target_x, target_z)
        local seed = math.floor(math.abs(
            start_x * 73856093 + start_z * 19349663
            + target_x * 83492791 + target_z * 2654435761
            + sequence * 97531)) % 2147483647
        if seed == 0 then seed = 1 end
        return function()
            seed = (seed * 48271) % 2147483647
            return seed / 2147483647
        end
    end

    local function ApplyLook(visual, alpha)
        local inner = visual.inner
        if U.IsValid(inner) and inner.AnimState ~= nil then
            inner.AnimState:SetScale(
                visual.scale * visual.mirror, visual.scale)
            inner.AnimState:SetMultColour(1, 1, 1, INNER_ALPHA * alpha)
            inner.AnimState:SetAddColour(0, 0, 0, 0)
            inner.AnimState:SetLightOverride(INNER_LIGHT_OVERRIDE * alpha)
        end

        local glow = visual.glow
        if U.IsValid(glow) and glow.AnimState ~= nil then
            local glow_scale = visual.scale * GLOW_SCALE
            glow.AnimState:SetScale(glow_scale * visual.mirror, glow_scale)
            glow.AnimState:SetMultColour(
                GLOW_COLOUR[1], GLOW_COLOUR[2], GLOW_COLOUR[3],
                GLOW_ALPHA * alpha)
            glow.AnimState:SetAddColour(
                GLOW_ADD[1] * alpha, GLOW_ADD[2] * alpha,
                GLOW_ADD[3] * alpha, 0)
            glow.AnimState:SetLightOverride(GLOW_LIGHT_OVERRIDE * alpha)
            glow.Light:SetIntensity(TRACK_LIGHT_INTENSITY * alpha)
            glow.Light:Enable(alpha > 0)
        end
    end

    local function UpdateFade()
        if fade_started == nil then
            RemoveTrail()
            return
        end
        local progress = math.min(1, math.max(0,
            (GLOBAL.GetTime() - fade_started) / FADE_TIME))
        local count = #trail
        for i, visual in ipairs(trail) do
            local start = count > 1
                and (i - 1) / (count - 1) * FADE_SEQUENCE_SPAN or 0
            local alpha = math.min(1, math.max(0,
                1 - (progress - start) / (1 - FADE_SEQUENCE_SPAN)))
            ApplyLook(visual, alpha)
        end
        if progress >= 1 then RemoveTrail() end
    end

    --渐隐是 0.1 秒一次的周期任务：出错时不能每次都报一遍再照旧跑下去，
    --也不能留下一串永远不消失的发光脚印。一旦出错就先停任务、再逐个拆实体，
    --拆除本身也逐个 pcall，保证能拆的都拆掉
    local function ForceClear()
        if natural_fade_task ~= nil then
            GLOBAL.pcall(natural_fade_task.Cancel, natural_fade_task)
            natural_fade_task = nil
        end
        if fade_task ~= nil then
            GLOBAL.pcall(fade_task.Cancel, fade_task)
            fade_task = nil
        end
        fade_started = nil
        for _, visual in ipairs(trail) do
            --不用 ipairs({inner, glow})：inner 为 nil 时 ipairs 当场停下，glow 就漏拆了
            local inner, glow = visual.inner, visual.glow
            if U.IsValid(inner) then GLOBAL.pcall(inner.Remove, inner) end
            if U.IsValid(glow) then GLOBAL.pcall(glow.Remove, glow) end
        end
        trail = {}
    end
    CLIENT.Clear = ForceClear

    local function FadeTick()
        if not DIAG.Guard("辅助足迹渐隐", UpdateFade) then ForceClear() end
    end

    local function BeginFade(sequence)
        if #trail == 0 or fade_task ~= nil then return end
        local owner = GLOBAL.ThePlayer
        if sequence ~= current_sequence or not U.IsValid(owner) then
            RemoveTrail()
            return
        end
        if natural_fade_task ~= nil then
            natural_fade_task:Cancel()
            natural_fade_task = nil
        end
        fade_started = GLOBAL.GetTime()
        fade_task = owner:DoPeriodicTask(
            FADE_TICK, FadeTick, FADE_TICK)
    end

    local function CreateTrackLayer(point, rotation, sort_order, bloom)
        local inst = GLOBAL.CreateEntity()
        inst:AddTag("FX")
        inst:AddTag("NOCLICK")
        inst.persists = false
        inst.entity:SetCanSleep(false)
        inst.entity:AddTransform()
        inst.entity:AddAnimState()
        if bloom then inst.entity:AddLight() end
        inst.AnimState:SetBank("track")
        inst.AnimState:SetBuild("koalefant_tracks")
        inst.AnimState:PlayAnimation("idle")
        inst.AnimState:SetOrientation(GLOBAL.ANIM_ORIENTATION.OnGround)
        inst.AnimState:SetLayer(GLOBAL.LAYER_BACKGROUND)
        inst.AnimState:SetSortOrder(sort_order)
        inst.AnimState:SetRayTestOnBB(true)
        if bloom then
            inst.AnimState:SetBloomEffectHandle("shaders/anim.ksh")
            inst.Light:SetRadius(TRACK_LIGHT_RADIUS)
            inst.Light:SetIntensity(0)
            inst.Light:SetFalloff(TRACK_LIGHT_FALLOFF)
            inst.Light:SetColour(
                TRACK_LIGHT_COLOUR[1], TRACK_LIGHT_COLOUR[2],
                TRACK_LIGHT_COLOUR[3])
            inst.Light:Enable(false)
        end
        inst.Transform:SetPosition(point.x, 0, point.z)
        inst.Transform:SetRotation(rotation)
        return inst
    end

    local function CreateTrack(point, rotation, scale, mirror, delay)
        local visual = {
            -- glow 先绘制，略大的边缘才会从原画外侧露出来。
            glow = CreateTrackLayer(point, rotation, 2, true),
            inner = CreateTrackLayer(point, rotation, 3, false),
            scale = scale,
            mirror = mirror,
        }
        ApplyLook(visual, 0)
        visual.inner:DoTaskInTime(delay, function()
            DIAG.Guard("辅助足迹显现", ApplyLook, visual, 1)
        end)
        return visual
    end

    local function IsVisualGround(x, z)
        local world = GLOBAL.TheWorld
        local map = world ~= nil and world.Map or nil
        return map == nil or type(map.IsVisualGroundAtPoint) ~= "function"
            or map:IsVisualGroundAtPoint(x, 0, z)
    end

    -- 海岸和洞穴虚空边缘会把曲线上的个别采样点判成非地面。先退回中心线，
    -- 再沿路径法线向两侧小幅寻找最近地面，避免原计划的5-6枚突然只剩三四枚。
    local function ResolveGroundPoint(x, z, center_x, center_z, side_x, side_z)
        if IsVisualGround(x, z) then return x, z end
        for _, offset in ipairs(GROUND_OFFSETS) do
            local test_x = center_x + side_x * offset
            local test_z = center_z + side_z * offset
            if IsVisualGround(test_x, test_z) then return test_x, test_z end
        end
        return nil, nil
    end

    local function BuildPoints(sequence, start_x, start_z, target_x, target_z)
        local dx, dz = target_x - start_x, target_z - start_z
        local distance = math.sqrt(dx * dx + dz * dz)
        if distance < 1 then return nil end

        local random = MakeRandom(sequence, start_x, start_z, target_x, target_z)
        -- 原版距离随机4~6枚；被内容模组缩短的路径随机4~5枚，避免素材重叠。
        local count = 4 + math.floor(random()
            * (distance < SHORT_PATH_DISTANCE and 2 or 3))

        local gaps, total = {}, 0
        for i = 1, count + 1 do
            local gap = 1 + (random() * 2 - 1) * SPACING_VARIATION
            gaps[i], total = gap, total + gap
        end

        local dir_x, dir_z = dx / distance, dz / distance
        local side_x, side_z = -dir_z, dir_x
        local wander_distance = WANDER_DISTANCE_MIN
            + (WANDER_DISTANCE_MAX - WANDER_DISTANCE_MIN) * random()
        local neighbour_weight = (1 - WANDER_SELF_WEIGHT) * 0.5
        -- 两端的虚拟控制值固定为0，使第一枚和最后一枚自然接回原版起终点；
        -- 中间控制值全部独立抽取，因此每一段狩猎都具有不同的横向节奏。
        local raw_side = { [0] = 0 }
        for i = 1, count do raw_side[i] = random() * 2 - 1 end
        raw_side[count + 1] = 0
        local samples = {}
        local travelled = 0
        local max_shape = 0

        for i = 1, count do
            travelled = travelled + gaps[i]
            local t = travelled / total
            -- sin(pi*t) 只负责首尾收束；路径形状来自随机控制值而非周期函数。
            local envelope = math.sin(PI * t)
            local wander = raw_side[i] * WANDER_SELF_WEIGHT
                + (raw_side[i - 1] + raw_side[i + 1]) * neighbour_weight
            local shape = envelope * wander
            samples[i] = { t = t, envelope = envelope, shape = shape }
            max_shape = math.max(max_shape, math.abs(shape))
        end

        -- 随机控制值若恰好都靠近0，旧算法整段仍会近似直线。只归一化本段最大
        -- 偏移，不改变各点的随机相对关系，从根源上避免“随机了但看不出来”。
        local shape_scale = max_shape > 0.0001 and wander_distance / max_shape or 0
        local points = { { x = start_x, z = start_z } }
        for i, sample in ipairs(samples) do
            local side = sample.shape * shape_scale
                + sample.envelope * (random() * 2 - 1) * POINT_JITTER
            local center_x = start_x + dx * sample.t
            local center_z = start_z + dz * sample.t
            local x, z = ResolveGroundPoint(
                center_x + side_x * side, center_z + side_z * side,
                center_x, center_z, side_x, side_z)
            if x ~= nil then
                points[#points + 1] = {
                    x = x,
                    z = z,
                    -- 接近原版1倍尺寸才看得清掌垫轮廓；左右镜像形成自然的交替步态。
                    scale = 0.98 + random() * 0.10,
                    mirror = i % 2 == 0 and -1 or 1,
                    turn = (random() * 2 - 1) * 3.5,
                }
            end
        end

        points[#points + 1] = { x = target_x, z = target_z }
        return points
    end

    local function SpawnTrail(sequence, start_x, start_z, target_x, target_z)
        local points = BuildPoints(sequence, start_x, start_z, target_x, target_z)
        if points == nil or #points <= 2 then return end

        -- 起点和终点只作为曲线切线参考，不生成辅助实体：起点已有原版脚印，终点已有线索。
        for i = 2, #points - 1 do
            local previous, point, following = points[i - 1], points[i], points[i + 1]
            local tangent_x = following.x - previous.x
            local tangent_z = following.z - previous.z
            local rotation = -math.atan2(tangent_z, tangent_x) / GLOBAL.DEGREES - 90
                + point.turn
            trail[#trail + 1] = CreateTrack(
                point, rotation, point.scale, point.mirror,
                (i - 2) * STAGGER_TIME)
        end

        local owner = GLOBAL.ThePlayer
        if #trail > 0 and U.IsValid(owner) then
            natural_fade_task = owner:DoTaskInTime(TRACK_FULL_TIME, function()
                natural_fade_task = nil
                if not DIAG.Guard("辅助足迹渐隐", BeginFade, sequence) then ForceClear() end
            end)
        end
    end

    CLIENT.SetPath = function(sequence, has_path, start_x, start_z, target_x, target_z)
        if type(sequence) ~= "number" or sequence < current_sequence then return end
        current_sequence = sequence
        if has_path == true and type(start_x) == "number" and type(start_z) == "number"
            and type(target_x) == "number" and type(target_z) == "number" then
            RemoveTrail()
            SpawnTrail(sequence, start_x, start_z, target_x, target_z)
        else
            BeginFade(sequence)
        end
    end
end
