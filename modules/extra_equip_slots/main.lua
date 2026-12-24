local table_var = GLOBAL.table
local math = GLOBAL.math
local debug = GLOBAL.debug
local require = GLOBAL.require
local Inv = require "widgets/inventorybar"
local DST = GLOBAL.TheSim:GetGameID() == "DST"
local IsServer = DST and GLOBAL.TheNet:GetIsServer() or nil
require "componentactions"

--PrefabFiles = {}

local setting_maxitemslots = GetModConfigData("slots_num") or 0
local setting_slots_bg_length_adapter = GetModConfigData("slots_bg_length_adapter") or 0
local setting_slots_bg_length_adapter_no_bg = GetModConfigData("slots_bg_length_adapter_no_bg") or false
local setting_compass_slot = DST and GetModConfigData("compass_slot") or false
local setting_amulet_slot = GetModConfigData("amulet_slot") or false
local setting_backpack_slot = GetModConfigData("backpack_slot") or false
local setting_chesspiece_fix = GetModConfigData("chesspiece_fix") or false
local setting_drop_hand_item_when_heavy = GetModConfigData("drop_hand_item_when_heavy") or false
local setting_show_compass = GetModConfigData("show_compass") or false
local setting_drop_bp_if_heavy = false --GetModConfigData("drop_bp_if_heavy") or false

if setting_maxitemslots < -5 then
    GLOBAL.MAXITEMSLOTS = 10
else
    GLOBAL.MAXITEMSLOTS = GLOBAL.MAXITEMSLOTS + setting_maxitemslots
end

--Assets = {
--    Asset("IMAGE", "modules/extra_equip_slots/images/inv_new.tex"),
--    Asset("ATLAS", "modules/extra_equip_slots/images/inv_new.xml")
--}
local extra_equip_assets = {
    Asset("IMAGE", "modules/extra_equip_slots/images/back.tex"),
    Asset("ATLAS", "modules/extra_equip_slots/images/back.xml"),
    Asset("IMAGE", "modules/extra_equip_slots/images/neck.tex"),
    Asset("ATLAS", "modules/extra_equip_slots/images/neck.xml"),
    Asset("IMAGE", "modules/extra_equip_slots/images/inv_new.tex"),
    Asset("ATLAS", "modules/extra_equip_slots/images/inv_new.xml"),
}
for _, asset in ipairs(extra_equip_assets) do
    table.insert(Assets, asset)
end

GLOBAL.EQUIPSLOTS["HANDS"] = "hands"
GLOBAL.EQUIPSLOTS["HEAD"] = "head"
GLOBAL.EQUIPSLOTS["BEARD"] = "beard"
if setting_backpack_slot then
    GLOBAL.EQUIPSLOTS["BACK"] = "back"
end
if setting_amulet_slot then
    GLOBAL.EQUIPSLOTS["NECK"] = "neck"
end
if setting_compass_slot then
    GLOBAL.EQUIPSLOTS["WAIST"] = "waist"
end

local EQUIPSLOTS = GLOBAL.EQUIPSLOTS

local call_map = {}
if setting_amulet_slot then
    call_map[EQUIPSLOTS.BODY] = EQUIPSLOTS.NECK
    call_map[EQUIPSLOTS.NECK] = EQUIPSLOTS.BODY
end
if setting_compass_slot then
    call_map[EQUIPSLOTS.HANDS] = EQUIPSLOTS.WAIST
    call_map[EQUIPSLOTS.WAIST] = EQUIPSLOTS.HANDS
end

local body_symbol_onequip = {
    sculpture_rooknose = "swap_sculpture_rooknose",
    sculpture_knighthead = "swap_sculpture_knighthead",
    sculpture_bishophead = "swap_sculpture_bishophead",
    sunkenchest = "swap_sunken_treasurechest",
    armorsnurtleshell = "armor_slurtleshell",
    onemanband = "armor_onemanband",
    glassblock = "swap_glass_block",
    glassspike_short = "swap_glass_spike",
    glassspike_med = "swap_glass_spike",
    glassspike_tall = "swap_glass_spike",
    moon_altar_idol = "swap_altar_idolpiece",
    moon_altar_glass = "swap_altar_glasspiece",
    moon_altar_seed = "swap_altar_seedpiece",
    moon_altar_crown = "swap_altar_crownpiece",
    moon_altar_ward = "swap_altar_wardpiece",
    moon_altar_icon = "swap_altar_iconpiece",
}

local body_symbol_onunequip = {
    armorgrass = "armor_grass",
    armorwood = "armor_wood",
    armor_sanity = "armor_sanity",
    armormarble = "armor_marble",
    armorruins = "armor_ruins",
    armordragonfly = "torso_dragonfly",
    armor_bramble = "armor_bramble",
    armorskeleton = "armor_skeleton",
    armorslurper = "armor_slurper",
    armordreadstone = "armor_dreadstone",
    armorwagpunk = "armor_wagpunk_01",
    armor_voidcloth = "armor_voidcloth",
    armor_lunarplant = "armor_lunarplant",
    balloonvest = "balloonvest",
    raincoat = "torso_rain",
    reflectivevest = "torso_reflective",
    hawaiianshirt = "torso_hawaiian",
    beargervest = "torso_bearger",
    trunkvest_summer = "armor_trunkvest_summer",
    trunkvest_winter = "armor_trunkvest_winter",
    sweatervest = "armor_sweatervest",
    armor_snakeskin = "armor_snakeskin",
    amulet = "redamulet",
    blueamulet = "blueamulet",
    purpleamulet = "purpleamulet",
    orangeamulet = "orangeamulet",
    greenamulet = "greenamulet",
    yellowamulet = "yellowamulet",
}
for k, v in pairs(body_symbol_onequip) do
    body_symbol_onunequip[k] = v
end

local bag_symbol = {
    krampus_sack = "swap_krampus_sack",
    backpack = "swap_backpack",
    icepack = "swap_icepack",
    piggyback = "swap_piggyback",
    candybag = "candybag",
    piratepack = "swap_pirate_booty_bag",
    seasack = "swap_seasack",
    thatchpack = "swap_thatchpack",
    spicepack = "swap_chefpack",
    scaledpack = "swap_scaledpack",
    giantsfoot = "giantsfoot",
    backcub = "swap_backcub",
    boltwingout = "swap_boltwingout",
    wool_sack = "swap_wool_sack",
    equip_pack = "swap_equip_pack",
    blubber_rucksack = "blubber_rucksack",
    seedpouch = "seedpouch"
}

local function apply_body_symbol(inst, equipment, eslot, symbol_map)
    local skin_build = equipment:GetSkinBuild()
    if skin_build ~= nil then
        if eslot == EQUIPSLOTS.BODY then
            inst.AnimState:OverrideItemSkinSymbol("swap_body", skin_build, "swap_body", equipment.GUID, symbol_map[equipment.prefab])
        elseif setting_amulet_slot and eslot == EQUIPSLOTS.NECK then
            inst.AnimState:OverrideItemSkinSymbol("swap_body", skin_build, "swap_body", equipment.GUID, "torso_amulets")
        end
    elseif eslot == EQUIPSLOTS.BODY then
        if equipment.prefab == "armorsnurtleshell" or equipment.prefab == "onemanband" then
            inst.AnimState:OverrideSymbol("swap_body_tall", symbol_map[equipment.prefab], "swap_body_tall")
        elseif string.match(equipment.prefab, "chesspiece_") and equipment.pieceid and equipment.materialid and
                equipment.components.symbolswapdata and equipment.components.symbolswapdata.build then
            inst.AnimState:OverrideSymbol("swap_body", equipment.components.symbolswapdata.build, "swap_body")
        elseif string.match(equipment.prefab, "glassspike_") and equipment.animname then
            inst.AnimState:OverrideSymbol("swap_body", "swap_glass_spike", "swap_body_" .. equipment.animname)
        elseif symbol_map[equipment.prefab] then
            inst.AnimState:OverrideSymbol("swap_body", symbol_map[equipment.prefab], "swap_body")
        end
    elseif setting_amulet_slot and eslot == EQUIPSLOTS.NECK then
        inst.AnimState:OverrideSymbol("swap_body", "torso_amulets", symbol_map[equipment.prefab])
    end
end

local function apply_back_symbol(inst, equipment)
    local symbol = bag_symbol[equipment.prefab]
    if symbol == nil then
        return
    end
    local skin_build = equipment:GetSkinBuild()
    if skin_build ~= nil then
        inst.AnimState:OverrideItemSkinSymbol("backpack", skin_build, "backpack", equipment.GUID, symbol)
        inst.AnimState:OverrideItemSkinSymbol("swap_body_tall", skin_build, "swap_body", equipment.GUID, symbol)
    else
        inst.AnimState:OverrideSymbol("backpack", symbol, "backpack")
        inst.AnimState:OverrideSymbol("swap_body_tall", symbol, "swap_body")
    end
end

---BEGIN No idea why this is necessary but okay
if not table_var.invert then
    table_var.invert = function(t)
        local r = {}
        for k, v in pairs(t) do
            r[v] = k
        end
        return r
    end
end

local function find_upvalue(val, name)
    local i = 1
    while true do
        local upname, value = debug.getupvalue(val, i)
        if upname == name then
            return i, value
        elseif upname == nil then
            return nil
        end
        i = i + 1
    end
end

local function getval(fn, path)
    local val = fn
    for entry in path:gmatch("[^%.]+") do
        local i, value = find_upvalue(val, entry)
        if i == nil then
            return
        end
        val = value
    end
    return val
end

local function setval(fn, path, new)
    local val = fn
    local prev
    local i
    for entry in path:gmatch("[^%.]+") do
        prev = val
        i, val = find_upvalue(val, entry)
        if i == nil then
            return
        end
    end
    debug.setupvalue(prev, i, new)
end

---END No idea why this is necessary but okay


---http://lua-users.org/wiki/StringRecipes
local function starts_with(str, start)
    return str:sub(1, #start) == start
end
---NEWNEW---

AddComponentPostInit("inventory", function(self, _)
    local OldEquip = self.Equip
    local function removeitem(self_inner, item)
        if item then
            local inventoryitem = item.components ~= nil and item.components.inventoryitem or nil
            if inventoryitem ~= nil and inventoryitem.cangoincontainer then
                self_inner.silentfull = true
                self_inner:GiveItem(item)
                self_inner.silentfull = false
            else
                self_inner:DropItem(item, true, true)
            end
        end
    end
    self.Equip = function(self_inner, item, old_to_active, ...)
        if item == nil or item.components == nil or item.components.equippable == nil or not item:IsValid() then
            return false
        end
        local eslot = item.components.equippable.equipslot
        local handitem = self_inner:GetEquippedItem(EQUIPSLOTS.HANDS)
        local neckitem = EQUIPSLOTS.NECK ~= nil and self_inner:GetEquippedItem(EQUIPSLOTS.NECK) or nil
        local bodyitem = self_inner:GetEquippedItem(EQUIPSLOTS.BODY)
        if eslot == EQUIPSLOTS.HANDS or eslot == EQUIPSLOTS.WAIST or eslot == EQUIPSLOTS.BODY or eslot == EQUIPSLOTS.NECK then
            local backitem
            if setting_backpack_slot then
                backitem = self_inner:GetEquippedItem(EQUIPSLOTS.BACK)
            else
                backitem = self_inner:GetEquippedItem(EQUIPSLOTS.BODY)
            end
            if backitem ~= nil then
                if backitem:HasTag("heavy") then
                    if not setting_drop_bp_if_heavy then
                        self_inner:DropItem(backitem, true, true)
                    end
                elseif backitem.prefab == "onemanband" and eslot == EQUIPSLOTS.HANDS then
                    if not setting_drop_bp_if_heavy then
                        self_inner:GiveItem(backitem)
                    end
                end
            end
        elseif eslot == EQUIPSLOTS.BACK then
            if setting_chesspiece_fix and item:HasTag("heavy") then
                removeitem(self_inner, bodyitem)
                removeitem(self_inner, neckitem)
                if setting_drop_hand_item_when_heavy then
                    removeitem(self_inner, handitem)
                end
            elseif item.prefab == "onemanband" or item:HasTag("heavy") then
                removeitem(self_inner, handitem)
            end
        elseif eslot == EQUIPSLOTS.BODY and item.prefab == "onemanband" then
            removeitem(self_inner, handitem)
        end

        if OldEquip(self_inner, item, old_to_active, ...) then
            if eslot == EQUIPSLOTS.BACK then
                if item.components.container ~= nil then
                    self_inner.inst:PushEvent("setoverflow", { overflow = item })
                end
                self_inner.heavylifting = item:HasTag("heavy")
            end
            return true
        end
        return false
    end

    local OldUnequip = self.Unequip
    self.Unequip = function(self_inner, equipslot, slip, ...)
        local item = OldUnequip(self_inner, equipslot, slip, ...)
        if item ~= nil and EQUIPSLOTS.BACK ~= nil and equipslot == EQUIPSLOTS.BACK then
            self_inner.heavylifting = false
        end
        return item
    end

    if setting_backpack_slot then
        self.GetOverflowContainer = function()
            if self.ignoreoverflow then
                return
            end
            local function testopen(doer, inst)
                local inventory = doer ~= nil and doer.components ~= nil and doer.components.inventory or nil
                return inventory ~= nil and inventory.opencontainers ~= nil and inventory.opencontainers[inst] ~= nil
            end
            if self.inst == nil then
                return
            end
            local backitem = self:GetEquippedItem(EQUIPSLOTS.BACK)
            local bodyitem = self:GetEquippedItem(EQUIPSLOTS.BODY)
            if backitem ~= nil and backitem.components.container ~= nil and testopen(self.inst, backitem) then
                return backitem.components.container
            elseif bodyitem ~= nil and bodyitem.components.container ~= nil and testopen(self.inst, bodyitem) then
                return bodyitem.components.container
            end
        end
    end

    self.inst:ListenForEvent("equip", function(inst, data)
        if data == nil or not inst:HasTag("player") then
            return
        end
        local eslot = data.eslot ~= nil and call_map[data.eslot] or nil
        if eslot == nil then
            return
        end
        local inventory = inst.replica.inventory or inst.components.inventory
        if inventory == nil then
            return
        end
        local equipment = inventory:GetEquippedItem(eslot)
        local equippable = equipment ~= nil and equipment.components ~= nil and equipment.components.equippable or nil
        if equippable ~= nil and equippable.onequipfn ~= nil and
                (body_symbol_onequip[equipment.prefab] ~= nil or string.match(equipment.prefab, "chesspiece_") ~= nil) then
            apply_body_symbol(inst, equipment, eslot, body_symbol_onequip)
        end
    end)

    self.inst:ListenForEvent("unequip", function(inst, data)
        if data == nil or not inst:HasTag("player") then
            return
        end
        local eslot = data.eslot ~= nil and call_map[data.eslot] or nil
        if eslot == nil then
            return
        end
        local inventory = inst.replica.inventory or inst.components.inventory
        if inventory == nil then
            return
        end
        local equipment = inventory:GetEquippedItem(eslot)
        local equippable = equipment ~= nil and equipment.components ~= nil and equipment.components.equippable or nil
        if equippable == nil or equippable.onequipfn == nil then
            return
        end
        if setting_backpack_slot and eslot == EQUIPSLOTS.BACK then
            apply_back_symbol(inst, equipment)
        elseif body_symbol_onunequip[equipment.prefab] ~= nil or string.match(equipment.prefab, "chesspiece_") ~= nil then
            apply_body_symbol(inst, equipment, eslot, body_symbol_onunequip)
        end
    end)
end
)

local inventorybar_patched = false

AddClassPostConstruct("widgets/inventorybar", function(inst)
    if checkentity(inst.equipslotinfo) then
        -- 勋章栏 排序置后
        for k, v in ipairs(inst.equipslotinfo) do
            if v.slot == "medal" then
                inst.equipslotinfo[k]["sortkey"] = 10
            end
        end
    end

    if setting_backpack_slot then
        inst:AddEquipSlot(EQUIPSLOTS.BACK, "modules/extra_equip_slots/images/inv_new.xml", "back.tex")
    end
    if setting_amulet_slot then
        inst:AddEquipSlot(EQUIPSLOTS.NECK, "modules/extra_equip_slots/images/inv_new.xml", "neck.tex")
    end
    if setting_compass_slot then
        inst:AddEquipSlot(EQUIPSLOTS.WAIST, "modules/extra_equip_slots/images/inv_new.xml", "waist.tex")
    end

    if not inventorybar_patched then
        inventorybar_patched = true
        local Inv_Refresh_base = Inv.Refresh or function() return "" end
        local Inv_Rebuild_base = Inv.Rebuild or function() return "" end

        function Inv.RebuildExtraSlots(self)
            local W = 68 -- 格子宽度
            local SEP = 12 -- 格子间隙
            local INTERSEP = 28 -- 组格子间隙 5个一组

            local function CalcTotalWidth(num_slots, num_equip, num_buttons)
                local slot_group = math.ceil(num_slots / 5)
                local num_equipintersep = num_buttons > 0 and 1 or 0
                local inventory_w = num_slots * W + (num_slots * SEP) + (slot_group - 1) * (INTERSEP - SEP) -- 物品栏宽度
                local equip_w = num_equip * W + (num_equip - 1) * SEP -- 装备栏宽度
                local buttons_w = num_equipintersep * W -- 最后的按钮宽度
                local offset_x = inventory_w + equip_w + buttons_w -- 总宽度
                return offset_x
            end

            local owner = self.owner
            local inventory = owner ~= nil and owner.replica ~= nil and owner.replica.inventory or nil
            if inventory == nil then
                return
            end
            local num_slots = inventory:GetNumSlots() -- 物品栏个数
            if num_slots == nil then
                return
            end
            local num_equip = self.equipslotinfo ~= nil and #self.equipslotinfo or 0 -- 装备栏个数
            local no_avatar_popup = GLOBAL.GetGameModeProperty ~= nil and GLOBAL.GetGameModeProperty("no_avatar_popup")
            local do_self_inspect = not (self.controller_build or no_avatar_popup)
            local scale_default = 1.22 -- 原始缩放值
            local total_w_default = CalcTotalWidth(num_slots, 3, 1) -- 默认宽度
            local total_w_real = CalcTotalWidth(num_slots, num_equip, do_self_inspect and 1 or 0) -- 现在的宽度
            if total_w_default == 0 or total_w_real == 0 then
                return
            end
            local scale_real = scale_default / (total_w_default / total_w_real)

            --自定义背景调整
            local bar_bg_length = scale_real + setting_slots_bg_length_adapter * 0.06
            if bar_bg_length < 0 or setting_slots_bg_length_adapter_no_bg then
                bar_bg_length = 0
            end

            --更新物品栏背景长度
            if self.bg ~= nil then
                self.bg:SetScale(bar_bg_length, 1, 1)
            end
            if self.bgcover ~= nil then
                self.bgcover:SetScale(bar_bg_length, 1, 1)
            end
        end

        function Inv:Rebuild()
            Inv_Rebuild_base(self)
            self:RebuildExtraSlots()
        end

        function Inv:Refresh()
            Inv_Refresh_base(self)
            self:RebuildExtraSlots()
        end
    end
end
)

local funclist = {
    "Has",
    "UseItemFromInvTile",
    "ControllerUseItemOnItemFromInvTile",
    "ControllerUseItemOnSelfFromInvTile",
    "ControllerUseItemOnSceneFromInvTile",
    "ReceiveItem",
    "RemoveIngredients"
}

if setting_backpack_slot then
    AddPrefabPostInit("inventory_classified", function(inst)
        local function GetOverflowContainer(inst_inner)
            if inst_inner == nil or inst_inner.GetEquippedItem == nil then
                return
            end
            local backitem = inst_inner.GetEquippedItem(inst_inner, EQUIPSLOTS.BACK)
            local bodyitem = inst_inner.GetEquippedItem(inst_inner, EQUIPSLOTS.BODY)
            if backitem ~= nil and backitem.replica ~= nil and backitem.replica.container ~= nil and backitem.replica.container.opener then
                return backitem.replica.container
            elseif bodyitem ~= nil and bodyitem.replica ~= nil and bodyitem.replica.container ~= nil and bodyitem.replica.container.opener then
                return bodyitem.replica.container
            end
        end

        for _, v in ipairs(funclist) do
            if inst[v] and type(inst[v]) == "function" then
                setval(inst[v], "GetOverflowContainer", GetOverflowContainer)
            end
        end

        if not IsServer then
            inst.GetOverflowContainer = GetOverflowContainer
        end
    end)

    local entityscript = GLOBAL.EntityScript
    local collect_actions = entityscript ~= nil and entityscript.CollectActions or nil
    local t = collect_actions ~= nil and getval(collect_actions, "COMPONENT_ACTIONS") or nil
    if t ~= nil and t.SCENE ~= nil then
        t.SCENE.heavyobstacleusetarget = function(inst, doer, actions, right)
            local inventory = doer ~= nil and doer.replica ~= nil and doer.replica.inventory or nil
            local item = inventory ~= nil and inventory:GetEquippedItem(EQUIPSLOTS.BODY) or nil
            if right and item ~= nil and item:HasTag("heavy") and inst:HasTag("can_use_heavy")
                    and (inst.use_heavy_obstacle_action_filter == nil or inst.use_heavy_obstacle_action_filter(inst, doer, item))
                    and GLOBAL.ACTIONS ~= nil and GLOBAL.ACTIONS.USE_HEAVY_OBSTACLE ~= nil then

                table_var.insert(actions, GLOBAL.ACTIONS.USE_HEAVY_OBSTACLE)
            end
        end
    end
    if GLOBAL.ACTIONS ~= nil and GLOBAL.ACTIONS.USE_HEAVY_OBSTACLE ~= nil then
        GLOBAL.ACTIONS.USE_HEAVY_OBSTACLE.fn = function(act)
            local heavy_item = act.doer.replica.inventory:GetEquippedItem(EQUIPSLOTS.BODY)

            if heavy_item == nil or act.target == nil or not act.target:HasTag("can_use_heavy")
                    or (act.target.use_heavy_obstacle_action_filter ~= nil and not act.target.use_heavy_obstacle_action_filter(act.target, act.doer, heavy_item)) then

                return false
            end

            if act.target.components ~= nil and act.target.components.heavyobstacleusetarget ~= nil then
                return act.target.components.heavyobstacleusetarget:UseHeavyObstacle(act.doer, heavy_item)
            end
        end
    end
end

local statelist = {
    "powerup",
    "powerdown",
    "transform_werebeaver",
    "electrocute",
    "death",
    "opengift",
    "knockout",
    "hit",
    "hit_darkness",
    "hit_spike",
    "hit_push",
    "startle",
    "repelled",
    "knockback",
    "knockbacklanded",
    "mindcontrolled",
    "armorbroke",
    "frozen",
    "pinned_pre",
    "yawn",
    "falloff",
    "bucked"
}
statelist = table_var.invert(statelist)

AddStategraphPostInit("wilson", function(self)
    for key, value in pairs(self.states) do
        local state = self.states[key]
        if value.name == "amulet_rebirth" and setting_amulet_slot then
            local OldOnexit = state.onexit
            state.onexit = function(inst)
                local inventory = inst.components.inventory
                if inventory ~= nil then
                    local item = inventory:GetEquippedItem(EQUIPSLOTS.NECK)
                    if item and item.prefab == "amulet" then
                        item = inventory:RemoveItem(item)
                        if item then
                            item:Remove()
                            item.persists = false
                        end
                    end
                end
                if OldOnexit then
                    OldOnexit(inst)
                end
            end
        end
        if setting_backpack_slot then
            if value.name == "idle" then
                local OldOnenter = state.onenter
                state.onenter = function(inst, pushanim)
                    local locomotor = inst.components.locomotor
                    if locomotor ~= nil then
                        locomotor:Stop()
                        locomotor:Clear()
                    end
                    if DST then
                        if inst.sg ~= nil then
                            inst.sg.statemem.ignoresandstorm = true
                        end
                        local rider = inst.components.rider
                        if rider ~= nil and rider:IsRiding() then
                            inst.sg:GoToState("mounted_idle", pushanim)
                            return
                        end
                    end
                    local inventory = inst.components.inventory
                    local equippedArmor = inventory ~= nil and inventory:GetEquippedItem(EQUIPSLOTS.BACK) or nil
                    if equippedArmor ~= nil and equippedArmor:HasTag("band") then
                        inst.sg:GoToState("enter_onemanband", pushanim)
                        return
                    end

                    if OldOnenter then
                        OldOnenter(inst, pushanim)
                    end
                end
            elseif value.name == "mounted_idle" then
                local OldOnenter = state.onenter
                state.onenter = function(inst, pushanim)
                    local inventory = inst.components.inventory
                    local equippedArmor = inventory ~= nil and inventory:GetEquippedItem(EQUIPSLOTS.BACK) or nil
                    if equippedArmor ~= nil and equippedArmor:HasTag("band") then
                        inst.sg:GoToState("enter_onemanband", pushanim)
                        return
                    end

                    if OldOnenter then
                        OldOnenter(inst, pushanim)
                    end
                end
            elseif DST and statelist[value.name] and state.onenter ~= nil then
                setval(state.onenter, "ForceStopHeavyLifting", function(inst)
                    local inventory = inst.components.inventory
                    if inventory ~= nil and inventory:IsHeavyLifting() then
                        local slot = setting_drop_bp_if_heavy and EQUIPSLOTS.BACK or EQUIPSLOTS.BODY
                        if slot ~= nil then
                            local item = inventory:Unequip(slot)
                            if item ~= nil then
                                inventory:DropItem(item, true, true)
                            end
                        end
                    end
                end)
            end
        end
    end
    if DST then
        for k, v in pairs(self.events) do
            if v.name == "equip" then
                local oldfn = v.fn
                self.events[k].fn = function(inst, data)
                    if data ~= nil and data.eslot == EQUIPSLOTS.BODY and data.item ~= nil and data.item:HasTag("heavy") then
                        inst.sg:GoToState("heavylifting_start")
                        return
                    end
                    if oldfn then
                        oldfn(inst, data)
                    end
                end
            elseif v.name == "unequip" then
                local oldfn = v.fn
                self.events[k].fn = function(inst, data)
                    if data ~= nil and data.eslot == EQUIPSLOTS.BODY and data.item ~= nil and data.item:HasTag("heavy") then
                        if not inst.sg:HasStateTag("busy") then
                            inst.sg:GoToState("heavylifting_stop")
                        end
                        return
                    end
                    if oldfn then
                        oldfn(inst, data)
                    end
                end
            end
        end
    end
end)

if setting_amulet_slot and (not DST or IsServer) then
    local function amuletpostinit(inst)
        local equippable = inst.components.equippable
        if equippable ~= nil then
            equippable.equipslot = EQUIPSLOTS.NECK or EQUIPSLOTS.BODY
        end
    end
    local amulet_prefabs = {
        "amulet",
        "blueamulet",
        "purpleamulet",
        "orangeamulet",
        "greenamulet",
        "yellowamulet",
        "ancient_amulet_red",
        "klaus_amulet",
    }
    for _, prefab in ipairs(amulet_prefabs) do
        AddPrefabPostInit(prefab, amuletpostinit)
    end
end

local function bagonequip(inst, owner)
    if owner ~= nil and owner:HasTag("player") then
        local symbol = bag_symbol[inst.prefab]
        if symbol ~= nil then
            local skin_build = inst:GetSkinBuild()
            if skin_build ~= nil then
                owner:PushEvent("equipskinneditem", inst:GetSkinName())
                owner.AnimState:OverrideItemSkinSymbol("backpack", skin_build, "backpack", inst.GUID, symbol)
                owner.AnimState:OverrideItemSkinSymbol("swap_body_tall", skin_build, "swap_body", inst.GUID, symbol)
            else
                owner.AnimState:OverrideSymbol("backpack", symbol, "backpack")
                owner.AnimState:OverrideSymbol("swap_body_tall", symbol, "swap_body")
            end
        end

        if inst.components.container ~= nil then
            inst.components.container:Open(owner)
        end
    elseif inst.components.equippable ~= nil and inst.components.equippable.orig_onequipfn ~= nil then
        inst.components.equippable.orig_onequipfn(inst, owner)
    end
end

local function bagonunequip(inst, owner)
    if owner ~= nil and owner:HasTag("player") then
        local skin_build = inst:GetSkinBuild()
        if skin_build ~= nil then
            owner:PushEvent("unequipskinneditem", inst:GetSkinName())
        end
        owner.AnimState:ClearOverrideSymbol("swap_body_tall")
        owner.AnimState:ClearOverrideSymbol("backpack")

        if inst.components.container ~= nil then
            inst.components.container:Close(owner)
        end
    elseif inst.components.equippable ~= nil and inst.components.equippable.orig_onunequipfn ~= nil then
        inst.components.equippable.orig_onunequipfn(inst, owner)
    end
end

if setting_backpack_slot and (IsServer or not DST) then
    local function bagpostinit(inst)
        local equippable = inst.components.equippable
        if equippable == nil then
            return
        end
        equippable.equipslot = GLOBAL.EQUIPSLOTS.BACK or GLOBAL.EQUIPSLOTS.BODY
        equippable.orig_onequipfn = equippable.onequipfn
        equippable.orig_onunequipfn = equippable.onunequipfn
        equippable:SetOnEquip(bagonequip)
        equippable:SetOnUnequip(bagonunequip)
    end

    local bag_prefabs = {
        "backpack",
        "krampus_sack",
        "icepack",
        "piggyback",
        "candybag",
        "seasack",
        "spicepack",
        "thatchpack",
        "scaledpack",
        "giantsfoot",
        "wool_sack",
        "equip_pack",
        "blubber_rucksack",
        "seedpouch", -- 08122020 Big seed fix
    }
    --AddPrefabPostInit("backcub", bagpostinit)
    --AddPrefabPostInit("boltwingout", bagpostinit)
    for _, prefab in ipairs(bag_prefabs) do
        AddPrefabPostInit(prefab, bagpostinit)
    end

    local function bandonequip(inst, owner, fn)
        if owner ~= nil and owner.AnimState ~= nil then
            owner.AnimState:OverrideSymbol("swap_body_tall", "swap_one_man_band", "swap_body_tall")
        end
        local fueled = inst.components.fueled
        if fueled ~= nil then
            fueled:StartConsuming()
        end
        if fn then
            fn(inst)
        end
    end

    local function bandonunequip(inst, owner, fn)
        if owner ~= nil and owner.AnimState ~= nil then
            owner.AnimState:ClearOverrideSymbol("swap_body_tall")
        end
        local fueled = inst.components.fueled
        if fueled ~= nil then
            fueled:StopConsuming()
        end
        if fn then
            fn(inst)
        end
    end

    local function onemanbandpostinit(inst)
        local equippable = inst.components.equippable
        if equippable == nil then
            return
        end
        equippable.equipslot = EQUIPSLOTS.BODY
        if DST then
            local band_enable = equippable.onequipfn ~= nil and getval(equippable.onequipfn, "band_enable") or nil
            local band_disable = equippable.onunequipfn ~= nil and getval(equippable.onunequipfn, "band_disable") or nil
            equippable:SetOnEquip(function(inst_inner, owner)
                bandonequip(inst_inner, owner, band_enable)
            end)
            equippable:SetOnUnequip(function(inst_inner, owner)
                bandonunequip(inst_inner, owner, band_disable)
            end)
        end
    end

    AddPrefabPostInit("onemanband", onemanbandpostinit)

    if setting_drop_bp_if_heavy then
        local function heavypostinit(inst)
            --Special Fix     --CROP BETA FIX 08122020
            if inst.components.equippable ~= nil and inst:HasTag("heavy") and not inst:HasTag("weighable_OVERSIZEDVEGGIES") then
                inst.components.equippable.equipslot = EQUIPSLOTS.BACK or EQUIPSLOTS.BODY
            end
        end

        AddPrefabPostInitAny(heavypostinit)
    end

end

if setting_compass_slot then

    local function clear_lamp_compass_overlay(owner)
        if owner ~= nil and owner.AnimState ~= nil then
            owner.AnimState:ClearOverrideSymbol("lantern_overlay")
        end
    end

    local function apply_lantern_skin(inst, owner)
        if owner == nil or owner.AnimState == nil then
            return
        end
        local skin_build = inst:GetSkinBuild()
        if skin_build ~= nil then
            owner:PushEvent("equipskinneditem", inst:GetSkinName())
            owner.AnimState:OverrideItemSkinSymbol("lantern_overlay", skin_build, "lantern_overlay", inst.GUID, "swap_lantern")
        else
            owner.AnimState:OverrideSymbol("lantern_overlay", "swap_lantern", "lantern_overlay")
        end
    end

    local function testlantern(inst, owner)
        if owner == nil or owner.replica == nil or owner.replica.inventory == nil then
            return
        end
        if owner.replica.inventory:GetEquippedItem(EQUIPSLOTS.WAIST) ~= nil then
            local fueled = inst.components.fueled
            if fueled ~= nil then
                if fueled:IsEmpty() then
                    clear_lamp_compass_overlay(owner)
                elseif inst.prefab == "lantern" then
                    apply_lantern_skin(inst, owner)
                    owner.AnimState:Show("LANTERN_OVERLAY")
                else
                    owner.AnimState:OverrideSymbol("lantern_overlay", "swap_redlantern", "redlantern_overlay")
                    owner.AnimState:Show("LANTERN_OVERLAY")
                end
            end
        end
    end

    local function lanternpostinit(self)
        local equippable = self.components.equippable
        local fueled = self.components.fueled
        if equippable == nil then
            return
        end
        local oldonequip = equippable.onequipfn
        local oldonunequip = equippable.onunequipfn
        if oldonequip then
            equippable:SetOnEquip(
                    function(inst, owner)
                        oldonequip(inst, owner)
                        testlantern(inst, owner)
                    end
            )
        end
        if oldonunequip then
            equippable:SetOnUnequip(
                    function(inst, owner)
                        oldonunequip(inst, owner)
                        testlantern(inst, owner)
                    end
            )
        end
        if fueled ~= nil then
            local olddepleted = fueled.depleted
            local oldtakefuel = fueled.ontakefuelfn
            if olddepleted then
                fueled:SetDepletedFn(
                        function(inst)
                            olddepleted(inst)
                            if inst.components.equippable ~= nil and inst.components.equippable:IsEquipped() then
                                testlantern(inst, inst.components.inventoryitem ~= nil and inst.components.inventoryitem.owner or nil)
                            end
                        end
                )
            end
            if oldtakefuel then
                fueled:SetTakeFuelFn(
                        function(inst)
                            oldtakefuel(inst)
                            if inst.components.equippable ~= nil and inst.components.equippable:IsEquipped() then
                                testlantern(inst, inst.components.inventoryitem ~= nil and inst.components.inventoryitem.owner or nil)
                            end
                        end
                )
            end
        end
    end
    local function compassonequip(inst, owner)
        if owner == nil then
            return
        end
        if setting_show_compass and owner.AnimState ~= nil then
            owner.AnimState:Show("ARM_carry")
            owner.AnimState:Hide("ARM_normal")
        end
        if owner.replica ~= nil and owner.replica.inventory ~= nil and owner.AnimState ~= nil then
            local equipment = owner.replica.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
            if equipment == nil then
                owner.AnimState:ClearOverrideSymbol("swap_object")
            end
            if not (equipment ~= nil and starts_with(equipment.prefab, "lantern")) then
                if setting_show_compass then
                    owner.AnimState:OverrideSymbol("lantern_overlay", "swap_compass", "swap_compass")
                    owner.AnimState:Show("LANTERN_OVERLAY")
                else
                    clear_lamp_compass_overlay(owner)
                end
            end
        end

        if inst.components.fueled ~= nil then
            inst.components.fueled:StartConsuming()
        end

        if owner.components ~= nil and owner.components.maprevealable ~= nil then
            owner.components.maprevealable:AddRevealSource(inst, "compassbearer")
        end
        owner:AddTag("compassbearer")
    end

    local function compassonunequip(inst, owner)
        if owner == nil then
            return
        end
        if owner.AnimState ~= nil then
            owner.AnimState:Hide("ARM_carry")
            owner.AnimState:Show("ARM_normal")
        end
        if owner.replica ~= nil and owner.replica.inventory ~= nil then
            local equipment = owner.replica.inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
            if not (equipment ~= nil and starts_with(equipment.prefab, "lantern")) then
                clear_lamp_compass_overlay(owner)
            end
        end

        if inst.components.fueled ~= nil then
            inst.components.fueled:StopConsuming()
        end

        if owner.components ~= nil and owner.components.maprevealable ~= nil then
            owner.components.maprevealable:RemoveRevealSource(inst)
        end
        owner:RemoveTag("compassbearer")
    end

    local function compasspostinit(inst)
        local equippable = inst.components.equippable
        if equippable == nil then
            return
        end
        equippable.equipslot = EQUIPSLOTS.WAIST or EQUIPSLOTS.HANDS
        equippable:SetOnEquip(compassonequip)
        equippable:SetOnUnequip(compassonunequip)
    end

    local function TryCompass(self)
        local owner = self.owner
        if owner ~= nil and owner.replica ~= nil and owner.replica.inventory ~= nil then
            local equipment = owner.replica.inventory:GetEquippedItem(EQUIPSLOTS.WAIST or EQUIPSLOTS.HANDS)
            if equipment ~= nil and equipment:HasTag("compass") then
                self:OpenCompass()
                return true
            end
        end
        self:CloseCompass()
        return false
    end

    local function replacelistener(source, target, event, func)
        local event_listeners = target ~= nil and target.event_listeners or nil
        local by_source = event_listeners ~= nil and event_listeners[event] or nil
        local listeners = by_source ~= nil and by_source[source] or nil
        if listeners ~= nil and #listeners > 0 then
            source:RemoveEventCallback(event, listeners[#listeners], target)
        end
        source:ListenForEvent(event, func, target)
    end

    local function hudcompasspostconstruct(self)
        if self.inst == nil or self.owner == nil then
            return
        end
        replacelistener(
                self.inst,
                self.owner,
                "refreshinventory",
                function(_)
                    TryCompass(self)
                end
        )
        replacelistener(
                self.inst,
                self.owner,
                "unequip",
                function(_, data)
                    if data ~= nil and data.eslot == EQUIPSLOTS.WAIST then
                        self:CloseCompass()
                    end
                end
        )
        TryCompass(self)
    end

    if IsServer then
        AddPrefabPostInit("compass", compasspostinit)
        for _, prefab in ipairs({ "lantern", "redlantern" }) do
            AddPrefabPostInit(prefab, lanternpostinit)
        end
    end
    AddClassPostConstruct("widgets/hudcompass", hudcompasspostconstruct)
end

---BEGIN This code adds stuff to the "resurrectable"-component
AddComponentPostInit("resurrectable", function(self, _)
    local OldFindClosestResurrector = self.FindClosestResurrector
    local OldCanResurrect = self.CanResurrect
    local OldDoResurrect = self.DoResurrect

    local function findamulet(self_inner)
        if setting_amulet_slot and self_inner.inst ~= nil and self_inner.inst.components.inventory then
            local item = self_inner.inst.components.inventory:GetEquippedItem(EQUIPSLOTS.NECK)
            if item and item.prefab == "amulet" then
                return item
            end
        end
    end

    self.FindClosestResurrector = function(self_inner, cause)
        local item = findamulet(self_inner)
        if cause == "drowning" and item then
            self_inner.shouldwashuponbeach = true
        end
        local source = OldFindClosestResurrector(self_inner, cause)
        if source and (source.components == nil or not source.components.resurrector) then
            return source
        end
        if item and not self_inner.shouldwashuponbeach then
            return item
        end
    end

    self.CanResurrect = function(self_inner, cause)
        local result = OldCanResurrect(self_inner, cause)
        if findamulet(self_inner) and not result or self_inner.resurrectionmethod == "resurrector" or self_inner.resurrectionmethod == "other" then
            self_inner.resurrectionmethod = "amulet"
            return true
        end
        return result
    end

    self.DoResurrect = function(self_inner, res, cause)
        if not res and findamulet(self_inner) then
            self_inner.inst:PushEvent("resurrect")
            if self_inner.inst.sg ~= nil then
                self_inner.inst.sg:GoToState("amulet_rebirth")
            end
            return true
        end
        return OldDoResurrect(self_inner, res, cause)
    end
end
)

---END This code adds stuff to the "resurrectable"-component

--复活后重新打开已装备的背包容器，避免复活后背包界面默认关闭
local function ReopenEquippedContainers(inst)
    if inst:HasTag("playerghost") or inst.components.inventory == nil then
        return false
    end
    for _, item in pairs(inst.components.inventory.equipslots) do
        if item ~= nil and item:IsValid() and item.components.container ~= nil then
            item.components.container:Close()
            item.components.container:Open(inst)
        end
    end
    return true
end

local function OnPlayerRevive(inst)
    inst:DoTaskInTime(0, function()
        if not ReopenEquippedContainers(inst) and inst:IsValid() then
            --复活状态可能晚一帧才移除 playerghost，再尝试一次
            inst:DoTaskInTime(0.5, ReopenEquippedContainers)
        end
    end)
end

AddPlayerPostInit(function(inst)
    if not GLOBAL.TheWorld.ismastersim then
        return inst
    end
    inst:ListenForEvent("respawnfromghost", OnPlayerRevive)
    inst:ListenForEvent("resurrect", OnPlayerRevive)
end)


