-- 使用的mod名称：重生中文版 + 死亡复活按钮（合并为一个模块）
-- 重生中文版链接：https://steamcommunity.com/sharedfiles/filedetails/?id=2771698903
-- 死亡复活按钮链接：https://steamcommunity.com/sharedfiles/filedetails/?id=2753774601
-- 修改范围：去除部分设置；合并复活指令(#复活)与复活按钮(立即复活)功能，共用开关、冷却、复活血量与血量上限惩罚

--全局变量
GLOBAL.setmetatable(
    env,
    {__index = function(t, k)
            return GLOBAL.rawget(GLOBAL, k)
        end}
)

local _G = GLOBAL
local TheNet = _G.TheNet
local STRINGS = _G.STRINGS

local MODNAME = "modmain"

local function GetModData(name, default)
    local config = GetModConfigData(name)
    if config == nil or type(config) ~= type(default) then
        config = default
    end
    return config
end
-- 房主和管理员不受冷却时间限制MOD_RESTART_IGNORING_ADMIN
local ignoring_admin = true
-- 重生MOD_RESTART_ALLOW_RESTART
local allow_restart = GetModData("MOD_RESTART_ALLOW_RESTART", true)
-- 复活(#复活指令与立即复活按钮共用)MOD_RESTART_ALLOW_RESURRECT
local allow_resurrect = GetModData("MOD_RESTART_ALLOW_RESURRECT", true)
-- 自杀MOD_RESTART_ALLOW_KILL
local allow_kill = GetModData("MOD_RESTART_ALLOW_KILL", true)
local cd_restart = GetModData("MOD_RESTART_CD_RESTART", 5) * 60
local cd_resurrect = GetModData("MOD_RESTART_CD_RESURRECT", 7) * 60
local cd_kill = GetModData("MOD_RESTART_CD_KILL", 3) * 60
local cd_bonus = GetModData("MOD_RESTART_CD_BONUS", 0)
local cd_max = GetModData("MOD_RESTART_CD_MAX", 0) * 60
local force_drop_mode = GetModData("MOD_RESTART_FORCE_DROP_MODE", 0)
local map_save = GetModData("MOD_RESTART_MAP_SAVE", 2)
local resurrect_health = GetModData("MOD_RESTART_RESURRECT_HEALTH", 0)
local trigger_mode = GetModData("MOD_RESTART_TRIGGER_MODE", 1)
-- 复活按钮
local health_penalty = GetModData("Health_Penalty", 0)
local button_ui = GetModData("UI", "center_offset_down")
-- 帮助信息MOD_RESTART_WELCOME_TIPS
local restart_welcome_tips = true
-- 帮助信息时间MOD_RESTART_WELCOME_TIPS_TIME
local restart_welcome_tips_time = 10

local MY_STRINGS = {
    welcome_msg = {
        "按 Y(公聊) 或者 U(私聊) 输入指令:",
        "按 Y(公聊) 输入指令:",
        "按 U(私聊) 输入指令:",
    },
    allow_msg = {
        "#重生 (冷却: %d 秒, 重生换角色)",
        "##重生 (冷却: %d 秒, 重生并掉落物品)",
        "#复活 / 立即复活按钮 (冷却: %d 秒, 角色复活)",
        "#自杀 (冷却: %d 秒, 角色自杀)",
    },
    force_drop_msg = {
        "重生必定掉落道具",
        "重生不会掉落道具",
    },
    map_save_msg = {
        "重生将保留探索过的地图",
        "重生不会保留地图数据",
    },
    cd_max_msg = {
        "无",
        "%d 分",
    },
    cd_bonus_msg = "每次使用指令, 冷却时间都会增加(基础值的)%d%%. 上限: %s.",
    warning = "%s 冷却: %d 秒.",
    announce = "重新开始!",
    restart = "重生",
    resurrect = "复活",
    kill = "自杀",
    resurrect_from = "复活",
    kill_from = "自杀",
    resurrect_button = "立即复活",
    ghost_resurrect_tips = "死亡后可点击屏幕上的「立即复活」按钮复活",
}

local MSG_CHOOSE = {
    ["#重生"] = 1,
    ["##重生"] = 2,
    ["#复活"] = 3,
    ["#自杀"] = 4,
}

local welcome_tips = MY_STRINGS.welcome_msg[1]

-- Get Player var userid
local function GetPlayerById(playerid)
    for _, v in ipairs(_G.AllPlayers) do
        if v ~= nil and v.userid and v.userid == playerid then
            return v
        end
    end
    return nil
end

-- DropEverything for player
local function ItemDropAll(player)
    if player and player.components and player.components.inventory then
        player.components.inventory:DropEverything(false, false)
    end
end

-- Is Player Died
local function IsDied(player)
    if player and player:HasTag("player") and player:HasTag("playerghost") then
        return true
    end
end

-- 房主和管理员不受冷却时间限制
local function IsIgnoringCD(player)
    return ignoring_admin and player.Network and TheNet:GetIsServerAdmin() and player.Network:IsServerAdmin()
end

-- List Manage Function
local restartlist = {}

local function ListInsert(player)
    if player.userid and player.components and player.components.age then
        restartlist[player.userid] = {
            restart = 0,
            resurrect = 0,
            kill = 0,
            restart_count = 0,
            resurrect_count = 0,
            kill_count = 0,
        }
        local age = player.components.age:GetAge()
        local cd_record = restartlist[player.userid]
        if allow_restart and cd_restart ~= 0 and age >= cd_restart then
            cd_record.restart = age
        end
        if allow_resurrect and cd_resurrect ~= 0 and age >= cd_resurrect then
            cd_record.resurrect = age
        end
        if allow_kill and cd_kill ~= 0 and age >= cd_kill then
            cd_record.kill = age
        end
    end
end

-- Get player's command cooldown time
local function GetCD(player, tagnumber)
    local cd = 0
    if player.userid and restartlist[player.userid] and player.components and player.components.age then
        local age = player.components.age:GetAge()
        local cd_record = restartlist[player.userid]
        if tagnumber <= 2 and cd_restart ~= 0 then
            cd = cd_record.restart + cd_restart + cd_restart * cd_bonus * cd_record.restart_count - age
        elseif tagnumber == 3 and cd_resurrect ~= 0 then
            cd = cd_record.resurrect + cd_resurrect + cd_resurrect * cd_bonus * cd_record.resurrect_count - age
        elseif tagnumber == 4 and cd_kill ~= 0 then
            cd = cd_record.kill + cd_kill + cd_kill * cd_bonus * cd_record.kill_count - age
        end
        if cd ~= 0 and cd_max > 0 then
            cd = math.min(cd, cd_max)
        end
    end
    return cd
end

-- RecordMap Record map
local function RecordMap(player)
    if player and player.userid and player.player_classified and player.player_classified.MapExplorer then
        restartlist[player.userid].map = player.player_classified.MapExplorer:RecordMap()
    end
end

-- TeachMap Teach map
local function TeachMap(player)
    if player and player.userid and restartlist[player.userid].map and player.player_classified and player.player_classified.MapExplorer then
        if not player.player_classified.MapExplorer:LearnRecordedMap(restartlist[player.userid].map) then
            print("<Restart> TeachMap Error")
        end
        restartlist[player.userid].map = nil
    end
end

-- DodeSpawn Function
local function DodeSpawn(player)
    if allow_restart and player and player:IsValid() then
        if _G.TheWorld.ismastersim then
            local cd_record = restartlist[player.userid]
            local age = player.components.age:GetAge()
            if cd_restart ~= 0 then
                cd_record.restart = 0
            end
            if allow_resurrect and cd_resurrect ~= 0 then
                cd_record.resurrect = cd_record.resurrect - age
            end
            if allow_kill and cd_kill ~= 0 then
                cd_record.kill = cd_record.kill - age
            end
            cd_record.restart_count = cd_record.restart_count + 1
            _G.TheWorld:PushEvent("ms_playerdespawnanddelete", player)
        end
    end
end

-- 复活指令(#复活)与复活按钮(立即复活)共用的复活效果
local function DoResurrect(player)
    if not (allow_resurrect and player and player:IsValid() and IsDied(player)) then
        return
    end
    if not _G.TheWorld.ismastersim then
        return
    end

    local cd_record = restartlist[player.userid]
    if cd_record == nil then
        ListInsert(player)
        cd_record = restartlist[player.userid]
        if cd_record == nil then
            return
        end
    end

    if cd_resurrect ~= 0 then
        cd_record.resurrect = player.components.age:GetAge()
    end
    cd_record.resurrect_count = cd_record.resurrect_count + 1

    player.rezsource = MY_STRINGS.resurrect_from
    player:PushEvent("respawnfromghost")

    -- 血量上限惩罚（俗称黑血）
    if health_penalty > 0 and player.components.health then
        local health = player.components.health
        local new_penalty = health.penalty + health_penalty
        if new_penalty > 0.75 then
            new_penalty = 0.75
        end
        health.penalty = new_penalty
        health:ForceUpdateHUD(false)
    end

    -- 复活血量
    if resurrect_health > 0 and player.components.health then
        local health = resurrect_health
        if health == 1 then
            health = 100 - cd_record.resurrect_count * 5
            health = math.max(40, health)
        elseif health == 2 then
            health = math.random(10, 100)
        else
            health = math.max(10, health)
        end
        player.components.health:SetCurrentHealth(player.components.health.maxhealth * health * 0.01)
    end
end

-- 尝试复活：统一处理状态检查、冷却判断与效果应用
local function TryResurrect(player)
    if not (player and player:IsValid()) then
        return
    end
    if not allow_resurrect or not IsDied(player) then
        return
    end

    local cd = GetCD(player, 3)
    if cd > 0 and not IsIgnoringCD(player) then
        local msg = string.format(MY_STRINGS.warning, MY_STRINGS.resurrect, math.ceil(cd))
        player:DoTaskInTime(0.5, function()
            if player:IsValid() and player.components.talker then
                player.components.talker:Say(player:GetDisplayName() .. ", " .. msg)
            end
        end)
        return
    end

    DoResurrect(player)
end

local function KillSpawn(player)
    if allow_kill and player and player:IsValid() and not IsDied(player) then
        if _G.TheWorld.ismastersim then
            local cd_record = restartlist[player.userid]
            if cd_kill ~= 0 then
                cd_record.kill = player.components.age:GetAge()
            end
            cd_record.kill_count = cd_record.kill_count + 1
            player:PushEvent("death")
            player.deathpkname = MY_STRINGS.kill_from
        end
    end
end

-- When a player dies automatic counting
local function DeathRemove(player)
    if player.userid and restartlist[player.userid] and player.components and player.components.age then
        if player:IsValid() and IsDied(player) then

            local cd_record = restartlist[player.userid]
            if GetCD(player, 1) > 0 then
                cd_record.restart = cd_record.restart - 1
            end
            if GetCD(player, 3) > 0 then
                cd_record.resurrect = cd_record.resurrect - 1
            end
            if GetCD(player, 4) > 0 then
                cd_record.kill = cd_record.kill - 1
            end

            if GetCD(player, 1) > 0 or GetCD(player, 3) > 0 or GetCD(player, 4) > 0 then
                player:DoTaskInTime(1, DeathRemove)
            end
        end
    end
end

--[[ 客户端 RPC：显示/隐藏复活按钮 ]]
AddClientModRPCHandler(MODNAME, "ms_becameghost", function(inst)
    -- 玩家已经死亡，显示复活按钮
    if inst and inst.HUD and inst.HUD.reborn_button then
        inst.HUD.reborn_button:Show()
    end
end)
AddClientModRPCHandler(MODNAME, "respawnfromghost", function(inst)
    -- 玩家已经复活，隐藏复活按钮
    if inst and inst.HUD and inst.HUD.reborn_button then
        inst.HUD.reborn_button:Hide()
    end
end)

--[[ 服务端 RPC：点击复活按钮 ]]
AddModRPCHandler(MODNAME, "reborn", function(inst)
    TryResurrect(inst)
end)

--[[ 复活按钮（客户端 UI）]]
if allow_resurrect then
    local TEMPLATES = require "widgets/redux/templates"
    AddClassPostConstruct("screens/playerhud", function(self)
        local old_CreateOverlays = self.CreateOverlays
        function self:CreateOverlays(owner)
            old_CreateOverlays(self, owner)
            local size = {100, 50}
            self.reborn_button = self:AddChild(
                TEMPLATES.StandardButton(
                    function()
                        SendModRPCToServer(MOD_RPC[MODNAME]["reborn"])
                    end,
                    MY_STRINGS.resurrect_button,
                    size
                )
            )
            --设置按钮的位置和缩放
            --vertical 原点y坐标位置，0中、1上、2下
            --horizontal 原点x坐标位置，0中、1左、2右
            if button_ui == "center" then --中心点
                self.reborn_button:SetVAnchor(0)
                self.reborn_button:SetHAnchor(0)
            elseif button_ui == "center_offset_down" then --中心偏下
                self.reborn_button:SetVAnchor(0)
                self.reborn_button:SetHAnchor(0)
                self.reborn_button:SetPosition(0, -100, 0)
            elseif button_ui == "right_above" then --正上方
                self.reborn_button:SetVAnchor(1)
                self.reborn_button:SetHAnchor(0)
                self.reborn_button:SetPosition(0, -100, 0)
            elseif button_ui == "upper_left" then --左上角
                self.reborn_button:SetVAnchor(1)
                self.reborn_button:SetHAnchor(1)
                self.reborn_button:SetPosition(100, -100, 0)
            elseif button_ui == "lower_left" then --左下角
                self.reborn_button:SetVAnchor(2)
                self.reborn_button:SetHAnchor(1)
                self.reborn_button:SetPosition(100, 100, 0)
            else --保证安全性
                self.reborn_button:SetVAnchor(0)
                self.reborn_button:SetHAnchor(0)
            end

            self.reborn_button:SetScaleMode(SCALEMODE_PROPORTIONAL)
            self.reborn_button:SetMaxPropUpscale(MAX_HUD_SCALE)

            --重载游戏时显示UI需要等待prefab全部初始化完成
            self.owner:DoTaskInTime(0, function(inst)
                if self.owner:HasTag("playerghost") then --判断玩家有没有阿飘标签（playerghost）
                    self.reborn_button:Show() --显示
                else
                    self.reborn_button:Hide() --隐藏
                end
            end)
        end
    end)
end

-- 以下为服务端逻辑
if not (TheNet and TheNet:GetIsServer()) then return end

do
    AddPrefabPostInit("world", function(inst)
        welcome_tips = MY_STRINGS.welcome_msg[trigger_mode]
        local cd_list = { cd_restart, cd_restart, cd_resurrect, cd_kill }
        local allow_list = { allow_restart, allow_restart, allow_resurrect, allow_kill }
        for i = 1, #cd_list do
            MY_STRINGS.allow_msg[i] = string.format(MY_STRINGS.allow_msg[i], cd_list[i])
            if allow_list[i] then welcome_tips = welcome_tips .. "\n" .. MY_STRINGS.allow_msg[i] end
        end
        if allow_resurrect then
            welcome_tips = welcome_tips .. "\n" .. MY_STRINGS.ghost_resurrect_tips
        end
        if cd_bonus >= 0 then
            if cd_max > 0 then
                MY_STRINGS.cd_max_msg[2] = string.format(MY_STRINGS.cd_max_msg[2], cd_max / 60)
            end
            local cd_max_msg = cd_max == 0 and MY_STRINGS.cd_max_msg[1] or MY_STRINGS.cd_max_msg[2]
            welcome_tips = welcome_tips .. "\n" .. string.format(MY_STRINGS.cd_bonus_msg, cd_bonus * 100, cd_max_msg)
        end
        welcome_tips = welcome_tips .. "\n" .. MY_STRINGS.map_save_msg[map_save]
        if force_drop_mode > 0 then welcome_tips = welcome_tips .. "\n" .. MY_STRINGS.force_drop_msg[force_drop_mode] end
    end)
end

-- 玩家死亡/复活时通知客户端显示/隐藏复活按钮
if true then
    local ms_becameghost_fn = function(inst, data)
        SendModRPCToClient(CLIENT_MOD_RPC[MODNAME]["ms_becameghost"], inst.userid, inst)
    end
    local respawnfromghost_fn = function(inst, data)
        SendModRPCToClient(CLIENT_MOD_RPC[MODNAME]["respawnfromghost"], inst.userid, inst)
    end
    local AddPlayer_allplayers = function(inst)
        if not TheWorld.ismastersim then
            return inst
        end
        inst:ListenForEvent("ms_becameghost", ms_becameghost_fn) --监听玩家死亡
        inst:ListenForEvent("respawnfromghost", respawnfromghost_fn) --监听玩家复活
        return inst
    end
    AddPlayerPostInit(AddPlayer_allplayers)
end

-- Remove restart
AddComponentPostInit("playerspawner", function(OnPlayerSpawn, inst)
    inst:ListenForEvent("ms_playerjoined", function(self, player)

        if not (player and player.components) then return end

        if restart_welcome_tips and restartlist[player.userid] == nil and (allow_restart or allow_resurrect or allow_kill) then
            player:DoTaskInTime(3, function(target)
                if target.components and target.components.talker then
                    target.components.talker:Say(target:GetDisplayName() .. ", " .. welcome_tips, restart_welcome_tips_time)
                end
            end)
        end

        -- Save the command cooldown time when a player leaves the server side
        if restartlist[player.userid] == nil then
            ListInsert(player)
        end

        if allow_restart and cd_restart ~= 0 or allow_resurrect and cd_resurrect ~= 0 or allow_kill and cd_kill ~= 0 then
            if IsDied(player) then
                if GetCD(player, 1) > 0 or GetCD(player, 3) > 0 or GetCD(player, 4) > 0 then
                    player:DoTaskInTime(1, DeathRemove)
                end
            end

            player:ListenForEvent("death", function(target)
                -- Waiting for the player's status was changed to death.
                target:DoTaskInTime(2.5, DeathRemove)
            end)
        end

        if map_save == 1 and restartlist[player.userid].map then
            player:DoTaskInTime(1, TeachMap)
        end
    end)
end)

local function IsTrigger(whisper)
    if trigger_mode == 1 then
        return true
    elseif trigger_mode == 2 and not whisper then
        return true
    elseif trigger_mode == 3 and whisper then
        return true
    end
    return false
end

local function IsContinue(tag)
    if tag <= 2 and allow_restart then
        return true
    elseif tag == 3 and allow_resurrect then
        return true
    elseif tag == 4 and allow_kill then
        return true
    end
    return false
end

-- Main Function
local Old_Networking_Say = _G.Networking_Say
_G.Networking_Say = function(guid, userid, name, prefab, message, colour, whisper, isemote, ...)
    Old_Networking_Say(guid, userid, name, prefab, message, colour, whisper, isemote, ...)
    if IsTrigger(whisper) then
        local choose = MSG_CHOOSE[string.lower(message)]

        if choose and IsContinue(choose) then
            local player = GetPlayerById(userid)
            if player then

                if choose == 3 then
                    -- #复活 指令与立即复活按钮共用同一套复活逻辑
                    TryResurrect(player)
                    return
                end

                local cd = GetCD(player, choose)
                if cd > 0 then
                    if not IsIgnoringCD(player) then
                        local warning = choose == 4 and MY_STRINGS.kill or MY_STRINGS.restart
                        local msg = string.format(MY_STRINGS.warning, warning, math.ceil(cd))
                        player:DoTaskInTime(0.5, function()
                            if player:IsValid() and player.components.talker then
                                player.components.talker:Say(player:GetDisplayName() .. ", " .. msg)
                            end
                        end)
                        return
                    end
                end

                if choose == 4 then
                    player:DoTaskInTime(1, KillSpawn)
                elseif choose <= 2 then

                    -- Drop Everything
                    if force_drop_mode == 1 or force_drop_mode == 0 and choose == 2 then
                        ItemDropAll(player)
                    end

                    if map_save == 1 then
                        RecordMap(player)
                    end

                    -- Announce all Players who restart the Game
                    player:DoTaskInTime(0.5, function()
                        local charactername = STRINGS.CHARACTER_NAMES[prefab] or prefab
                        TheNet:Announce(player:GetDisplayName() .. " (" .. charactername .. ") " .. MY_STRINGS.announce)
                    end)

                    -- Restart the Game
                    player:DoTaskInTime(1, DodeSpawn)

                end
            end
        end
    end
end
