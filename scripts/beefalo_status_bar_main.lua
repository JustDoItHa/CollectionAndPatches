
local TheStatusBar = nil


-- Utilities

-- prefabs/beefalo.lua -- The Eye of the Storm
local function CalculateBuckDelay(inst)
    local domesticatable = inst.components.domesticatable
    local domestication = domesticatable ~= nil and domesticatable:GetDomestication() or 0
    local moodmult = (inst.GetIsInMood ~= nil and inst:GetIsInMood()) and TUNING.BEEFALO_BUCK_TIME_MOOD_MULT or 1
    local beardmult = (inst.components.beard ~= nil and inst.components.beard.bits == 0) and TUNING.BEEFALO_BUCK_TIME_NUDE_MULT or 1
    local domesticmult = (domesticatable ~= nil and domesticatable:IsDomesticated()) and 1 or TUNING.BEEFALO_BUCK_TIME_UNDOMESTICATED_MULT
    local basedelay = GLOBAL.Remap(domestication, 0, 1, TUNING.BEEFALO_MIN_BUCK_TIME, TUNING.BEEFALO_MAX_BUCK_TIME)

    return basedelay * moodmult * beardmult * domesticmult
end

local function RGBA (R, G, B, A)
    return {R / 255, G / 255, B / 255, A or 1}
end


-- Server handlers


local function OnMount(rider, data)
    local mount = data ~= nil and data.target or nil
    if mount ~= nil and mount.prefab == "beefalo" then
        local domesticatable = mount.components.domesticatable
        local classified = rider.player_classified
        if domesticatable == nil or classified == nil or classified.beefaloData == nil then
            return
        end

        local saddleUses = nil
        local riderReplica = rider.replica ~= nil and rider.replica.rider or nil
        local saddle = riderReplica ~= nil and riderReplica:GetSaddle() or nil
        if saddle ~= nil and saddle.components ~= nil and saddle.components.finiteuses ~= nil then
            saddleUses = saddle.components.finiteuses:GetUses()
        end

        local mountData = {
            health = mount.replica.health:GetCurrent(),
            maxHealth = mount.replica.health:Max(),
            domestication = domesticatable:GetDomestication() * 100,
            tendency = mount.tendency,
            obedience = domesticatable:GetObedience() * 100,
            buckDelay = CalculateBuckDelay(mount),
            hunger = mount.replica.hunger:GetCurrent(),
            maxHunger = mount.replica.hunger:Max(),
            saddleUses = saddleUses
        }

        classified.beefaloData:set(GLOBAL.json.encode(mountData))
        rider:ListenForEvent("healthdelta", classified.OnBeefaloHealthDelta, mount)
        rider:ListenForEvent("domesticationdelta", classified.OnBeefaloDomesticationDelta, mount)
        rider:ListenForEvent("obediencedelta", classified.OnBeefaloObedienceDelta, mount)
        rider:ListenForEvent("hungerdelta", classified.OnBeefaloHungerDelta, mount)
    end
end

local function OnDismount(rider, data)
    local mount = data ~= nil and data.target or nil
    if mount ~= nil and mount.prefab == "beefalo" then
        local classified = rider.player_classified
        if classified == nil or classified.beefaloData == nil then
            return
        end

        classified.beefaloData:set("dismount")
        rider:RemoveEventCallback("healthdelta", classified.OnBeefaloHealthDelta, mount)
        rider:RemoveEventCallback("domesticationdelta", classified.OnBeefaloDomesticationDelta, mount)
        rider:RemoveEventCallback("obediencedelta", classified.OnBeefaloObedienceDelta, mount)
        rider:RemoveEventCallback("hungerdelta", classified.OnBeefaloHungerDelta, mount)
    end
end


-- Client handlers

local function OnDataDirty(inst)
    if TheStatusBar == nil or inst == nil or inst.beefaloData == nil then
        return
    end

    local rawData = inst.beefaloData:value()
    if rawData == nil or rawData == "" then
        return
    end

    if rawData == "dismount" then
        TheStatusBar:Deactivate()
    else
        local data = GLOBAL.json.decode(rawData)
        if data ~= nil then
            TheStatusBar:Activate(data)
        end
    end
end

local function OnHealthDeltaDirty(inst)
    if TheStatusBar == nil or inst == nil or inst.beefaloHealth == nil then
        return
    end
    TheStatusBar:UpdateHealth(inst.beefaloHealth:value())
end

local function OnDomesticationDeltaDirty(inst)
    if TheStatusBar == nil or inst == nil or inst.beefaloDomestication == nil then
        return
    end

    local data = GLOBAL.json.decode(inst.beefaloDomestication:value())
    if data ~= nil then
        TheStatusBar:UpdateDomestication(data.domestication, data.tendency)
    end
end

local function OnObedienceDeltaDirty(inst)
    if TheStatusBar == nil or inst == nil or inst.beefaloObedience == nil then
        return
    end
    TheStatusBar:UpdateObedience(inst.beefaloObedience:value())
end

local function OnHungerDeltaDirty(inst)
    if TheStatusBar == nil or inst == nil or inst.beefaloHunger == nil then
        return
    end
    TheStatusBar:UpdateHunger(inst.beefaloHunger:value())
end

local function RegisterClientNetListeners(owner)
    if owner == nil or owner.player_classified == nil then
        return
    end

    local classified = owner.player_classified
    classified:ListenForEvent("beefaloDataDirty", OnDataDirty)
    classified:ListenForEvent("beefaloHealthDirty", OnHealthDeltaDirty)
    classified:ListenForEvent("beefaloDomesticationDirty", OnDomesticationDeltaDirty)
    classified:ListenForEvent("beefaloObedienceDirty", OnObedienceDeltaDirty)
    classified:ListenForEvent("beefaloHungerDirty", OnHungerDeltaDirty)
end


-- Network setup

AddPrefabPostInit("player_classified", function(inst)
    inst.beefaloData = GLOBAL.net_string(inst.GUID, "beefaloData", "beefaloDataDirty")
    inst.beefaloHealth = GLOBAL.net_ushortint(inst.GUID, "beefaloHealth", "beefaloHealthDirty")
    inst.beefaloDomestication = GLOBAL.net_string(inst.GUID, "beefaloDomestication", "beefaloDomesticationDirty")
    inst.beefaloObedience = GLOBAL.net_byte(inst.GUID, "beefaloObedience", "beefaloObedienceDirty")
    inst.beefaloHunger = GLOBAL.net_ushortint(inst.GUID, "beefaloHunger", "beefaloHungerDirty")

    if GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.ismastersim then

        inst.OnBeefaloHealthDelta = function(beefalo, data)
            if beefalo ~= nil and beefalo.replica ~= nil and beefalo.replica.health ~= nil then
                inst.beefaloHealth:set(beefalo.replica.health:GetCurrent())
            end
        end

        inst.OnBeefaloDomesticationDelta = function(beefalo, data)
            local domesticatable = beefalo ~= nil and beefalo.components ~= nil and beefalo.components.domesticatable or nil
            if domesticatable ~= nil then
                local domestData = {domestication = domesticatable:GetDomestication() * 100, tendency = beefalo.tendency}
                inst.beefaloDomestication:set(GLOBAL.json.encode(domestData))
            end
        end

        inst.OnBeefaloObedienceDelta = function(beefalo, data)
            local domesticatable = beefalo ~= nil and beefalo.components ~= nil and beefalo.components.domesticatable or nil
            if domesticatable ~= nil then
                inst.beefaloObedience:set(domesticatable:GetObedience() * 100)
            end
        end

        inst.OnBeefaloHungerDelta = function(beefalo, data)
            if beefalo ~= nil and beefalo.replica ~= nil and beefalo.replica.hunger ~= nil then
                inst.beefaloHunger:set(beefalo.replica.hunger:GetCurrent())
            end
        end


        inst:DoTaskInTime(0.1, function()
            local parent = inst.entity:GetParent()
            if parent ~= nil then
                -- Events from components/rider.lua
                inst:ListenForEvent("mounted", OnMount, parent)
                inst:ListenForEvent("dismounted", OnDismount, parent)
            end
        end)

    end
end)


-- Configuration and settings

local colors = {
    ORANGE = RGBA(145, 55, 30),
    ORANGE_ALT = RGBA(186, 72, 41),
    BLUE = RGBA(33, 69, 69),
    BLUE_ALT = RGBA(15, 120, 120),
    PURPLE = RGBA(100, 40, 80),
    PURPLE_ALT = RGBA(115, 30, 80),
    RED = RGBA(115, 30, 30),
    RED_ALT = RGBA(150, 25, 25),
    GREEN = RGBA(33, 69, 48),
    GREEN_ALT = RGBA(20, 125, 65),
    WHITE = RGBA(180, 180, 180),
    YELLOW = RGBA(195, 165, 15)
}

local clientConfig = GetModConfigData("ClientConfig", true)

local function GetBadgeColor(option, fallback)
    return colors[GetModConfigData(option, clientConfig)] or fallback
end

local badgeColors = {
    ORNERY = GetBadgeColor("COLOR_DOMESTICATION_ORNERY", colors.ORANGE),
    RIDER = GetBadgeColor("COLOR_DOMESTICATION_RIDER", colors.BLUE),
    PUDGY = GetBadgeColor("COLOR_DOMESTICATION_PUDGY", colors.PURPLE),
    DEFAULT = GetBadgeColor("COLOR_DOMESTICATION_DEFAULT", colors.WHITE),
    OBEDIENCE = GetBadgeColor("COLOR_OBEDIENCE", colors.RED),
    TIMER = GetBadgeColor("COLOR_TIMER", colors.GREEN)
}

local offsets = {
    -- Offsets X
    offsetX = GetModConfigData("OffsetX", clientConfig),
    offsetXMult = GetModConfigData("OffsetXMult", clientConfig),
    offsetXFine = GetModConfigData("OffsetXFine", clientConfig),
    -- Offsets Y
    offsetY = GetModConfigData("OffsetY", clientConfig),
    offsetYMult = GetModConfigData("OffsetYMult", clientConfig),
    offsetYFine = GetModConfigData("OffsetYFine", clientConfig)
}

local scale = GetModConfigData("Scale", clientConfig)
local scaleOffset = 1 + (scale - 1) / 3


local config = {
    showByDefault = GetModConfigData("ShowByDefault", clientConfig),
    enableSounds = GetModConfigData("EnableSounds", clientConfig),

    theme = GetModConfigData("Theme", clientConfig),
    hungerThreshold = GetModConfigData("HungerThreshold", clientConfig),
    healthClearBG = GetModConfigData("HEALTH_BADGE_CLEAR_BG", clientConfig),
    bgBrightness = GetModConfigData("BADGE_BG_BRIGHTNESS", clientConfig) / 100,
    bgOpacity = GetModConfigData("BADGE_BG_OPACITY", clientConfig) / 100,
    gapModifier = GetModConfigData("GapModifier", clientConfig),
    scale = scale,
    colors = colors,
    badgeColors = badgeColors,

    basePositionX = (offsets.offsetX * offsets.offsetXMult) + offsets.offsetXFine,
    basePositionY = (95 * scaleOffset) + (offsets.offsetY * offsets.offsetYMult) + offsets.offsetYFine,

    rootPositionX = 0,
    rootPositionY = 0,
    rootPositionYHidden = -130 / scaleOffset
}


-- Widget setup

AddClassPostConstruct("widgets/controls", function (self, owner)
    if self.bottom_root == nil then
        return
    end

    local BeefaloStatusBar = require "widgets/beefaloStatusBar"
    self.BeefaloStatusBar = self.bottom_root:AddChild(BeefaloStatusBar(owner, config))
    self.BeefaloStatusBar:MoveToBack()
    TheStatusBar = self.BeefaloStatusBar

    if self.owner ~= nil then
        self.owner:DoTaskInTime(0.1, RegisterClientNetListeners)
    end
end)

-- Reposition for integrated backpack
local InventoryBar = require "widgets/inventorybar"
local DefaultRebuild = InventoryBar.Rebuild
function InventoryBar:Rebuild(...)
    -- This also runs once when you load in, even with separated backpack (probably triggered from Inventory:AttachClassified()).
    DefaultRebuild(self, ...)
    if TheStatusBar ~= nil then
        TheStatusBar:Reposition()
    end
end


local toggleKeyName = GetModConfigData("ToggleKey", clientConfig)
local toggleKey = toggleKeyName ~= nil and GLOBAL[toggleKeyName] or nil
if GLOBAL.TheInput ~= nil and toggleKey ~= nil then
    GLOBAL.TheInput:AddKeyDownHandler(toggleKey, function ()
        local activeScreen = GLOBAL.TheFrontEnd ~= nil and GLOBAL.TheFrontEnd:GetActiveScreen() or nil
        if GLOBAL.ThePlayer and activeScreen and activeScreen.name == "HUD" and TheStatusBar and TheStatusBar.mounted then
            if TheStatusBar.isHidden then
                TheStatusBar.config.showByDefault = true
                TheStatusBar:SlideIn(0.3)
            else
                TheStatusBar.config.showByDefault = false
                TheStatusBar:SlideOut()
            end
        end
    end)
end