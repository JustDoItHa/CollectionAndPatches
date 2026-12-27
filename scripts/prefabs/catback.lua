--------------------------------------------------------------------------
require "prefabutil"
require "modutil"
--------------------
require "recipe"
--------------------
local cooking = require("cooking")
--------------------

local assets = {
    Asset("ANIM", "anim/catback.zip"),
    Asset("ANIM", "anim/swap_catback.zip"),
    --catbackym 默认外观（小地图图标也用其物品栏贴图）
    Asset("ANIM", "anim/catbackym.zip"),
    Asset("IMAGE", "images/inventoryimages/catbackym.tex"),
    Asset("ATLAS", "images/inventoryimages/catbackym.xml"),
    Asset("ATLAS", "images/inventoryimages/catback.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz0.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz0.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz1.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz1.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz2.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz2.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz3.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz3.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz4.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz4.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz5.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz5.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz6.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz6.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz7.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz7.xml"),
    Asset("IMAGE", "images/inventoryimages/cbdz8.tex"),
    Asset("ATLAS", "images/inventoryimages/cbdz8.xml"),
    Asset("ANIM", "anim/cbdz0.zip"),
    Asset("ANIM", "anim/ui_cbdz0.zip"),
    Asset("ANIM", "anim/cbdz1.zip"),
    Asset("ANIM", "anim/ui_cbdz1.zip"),
    Asset("ANIM", "anim/cbdz2.zip"),
    Asset("ANIM", "anim/ui_cbdz2.zip"),
    Asset("ANIM", "anim/cbdz3.zip"),
    Asset("ANIM", "anim/ui_cbdz3.zip"),
    Asset("ANIM", "anim/cbdz4.zip"),
    Asset("ANIM", "anim/ui_cbdz4.zip"),
    Asset("ANIM", "anim/cbdz5.zip"),
    Asset("ANIM", "anim/ui_cbdz5.zip"),
    Asset("ANIM", "anim/cbdz6.zip"),
    Asset("ANIM", "anim/ui_cbdz6.zip"),
    Asset("ANIM", "anim/cbdz7.zip"),
    Asset("ANIM", "anim/ui_cbdz7.zip"),
    Asset("ANIM", "anim/cbdz8.zip"),
    Asset("ANIM", "anim/ui_cbdz8.zip")
}

local function getitem_catback(inst, data)
    --读档恢复容器物品时 Container:OnLoad 也会经 GiveItem 触发 itemget，跳过避免重进世界即刷满物品
    if inst._skip_itemget_onload then
        return
    end
    if data and data.item ~= nil then
        if TUNING.ROOMCAR_BIGBAG_FRESH then
            local perishable = data.item.components.perishable
            if perishable ~= nil then
                if data.item:HasTag("spoiled") and perishable:GetPercent() < 1 then
                    perishable:SetPercent(1)
                    inst.SoundEmitter:PlaySound("dontstarve/common/cookingpot_finish")
                elseif data.item:HasTag("stale") and perishable:GetPercent() < 1 then
                    perishable:SetPercent(1)
                    inst.SoundEmitter:PlaySound("dontstarve/common/cookingpot_finish")
                elseif data.item:HasTag("fresh") and perishable:GetPercent() < 1 then
                    perishable:SetPercent(1)
                    inst.SoundEmitter:PlaySound("dontstarve/common/cookingpot_finish")
                end
            end
            if data.item.components.finiteuses and data.item.components.finiteuses:GetPercent() < 1 then
                data.item.components.finiteuses:SetPercent(1)
                inst.SoundEmitter:PlaySound("dontstarve/common/telebase_gemplace")
            end
            if data.item.components.fueled and data.item.components.fueled:GetPercent() < 1 then
                data.item.components.fueled:SetPercent(1)
                inst.SoundEmitter:PlaySound("dontstarve/common/telebase_gemplace")
            end
            if data.item.components.armor and data.item.components.armor:GetPercent() < 1 then
                data.item.components.armor:SetPercent(1)
                inst.SoundEmitter:PlaySound("dontstarve/common/telebase_gemplace")
            end
        end

        if data.item.components.stackable and not data.item.components.stackable:IsFull() and TUNING.ROOMCAR_BIGBAG_STACK and inst:HasTag("catback") then
            inst.SoundEmitter:PlaySound("dontstarve/wilson/plant_seeds")
            data.item.components.stackable:SetStackSize(data.item.components.stackable.maxsize)
        end

        if data.item.prefab == "heatrock" and data.item.components.temperature ~= nil then
            local currenttemp = data.item.components.temperature:GetCurrent()
            if TheWorld.state.iswinter and currenttemp <= 25 then
                data.item.components.temperature:SetTemperature(currenttemp + 40)
                inst.SoundEmitter:PlaySound("dontstarve/common/fireAddFuel")
            elseif TheWorld.state.issummer and currenttemp >= 30 then
                data.item.components.temperature:SetTemperature(currenttemp - 40)
                inst.SoundEmitter:PlaySound("dontstarve/common/gem_shatter")
            end
        end

    end
end

local function insulatorstate(inst)
    local target = nil
    if TheWorld.state.iswinter then
        target = SEASONS.WINTER
    elseif TheWorld.state.issummer then
        target = SEASONS.SUMMER
    end

    local insulator = inst.components.insulator
    if target == nil then
        if insulator ~= nil then
            inst:RemoveComponent("insulator")
        end
        return
    end
    --状态已正确时不再重建组件，避免 isday 每天多次触发时反复 Remove/AddComponent
    if insulator ~= nil and insulator.type == target and insulator.insulation == 4800 then
        return
    end
    if insulator ~= nil then
        inst:RemoveComponent("insulator")
    end
    inst:AddComponent("insulator")
    if target == SEASONS.WINTER then
        inst.components.insulator:SetWinter()
    else
        inst.components.insulator:SetSummer()
    end
    inst.components.insulator:SetInsulation(4800)
end

---幸运玩家隐藏事件
---月圆时间 有概率
--- 大背包中的物品，回满耐久值/回满新鲜度
--- 有堆叠的物品变成两倍但不能超过最大堆叠数
local function doBenefit_catback(inst)
    if inst.last_do_cycle_day == nil then
        inst.last_do_cycle_day = TheWorld.state.cycles
    end

    if TheWorld.state.cycles <= inst.last_do_cycle_day + 32 then
        return
    end

    --if TheWorld.state.moonphase ~= "half" then
    --    return
    --end
    if not TheWorld.state.isfullmoon then
        return
    end

    --[[local random_num = math.random()
    if not (random_num < 0.01 or ((TheWorld.state.issummer or TheWorld.state.iswinter) and TheWorld.state.remainingdaysinseason%10 < 2 and random_num<0.51)) then
        return
    end]]
    --if math.random() > 0.1 then
    --    return
    --end
    if not (TheWorld.state.issummer or TheWorld.state.iswinter) then
        return
    end

    if TheWorld.state.remainingdaysinseason > 2 then
        return
    end
    if inst.components.container == nil or inst.components.container:IsEmpty() then
        return
    end

    local owner = inst.components.inventoryitem.owner
    if owner == nil or owner.components == nil or owner.components.inventory == nil then
        return
    end

    inst.components.container:Close()
    owner:DoTaskInTime(
            0.5,
            function()
                owner.components.inventory:DropItem(inst)
            end
    )
    inst.last_do_cycle_day = TheWorld.state.cycles
    inst:DoTaskInTime(3, function()
        for i = 1, inst.components.container.numslots do
            local item = inst.components.container.slots[i]
            if item ~= nil then
                local perishable = item.components.perishable
                if perishable ~= nil then
                    if item:HasTag("spoiled") then
                        perishable:SetPercent(1)
                    elseif item:HasTag("stale") then
                        perishable:SetPercent(1)
                    elseif item:HasTag("fresh") then
                        perishable:SetPercent(1)
                    end
                end
                if item.components.finiteuses then
                    item.components.finiteuses:SetPercent(1)
                end
                if item.components.fueled then
                    item.components.fueled:SetPercent(1)
                end
                if item.components.armor then
                    item.components.armor:SetPercent(1)
                end
            end
        end

        for i = 1, inst.components.container.numslots do
            local item = inst.components.container.slots[i]
            if item ~= nil then
                if item.components.stackable then
                    local itemnum = item.components.stackable:StackSize()
                    if itemnum <= item.components.stackable.maxsize / 2 then
                        item.components.stackable:SetStackSize(itemnum * 2)
                    else
                        item.components.stackable:SetStackSize(item.components.stackable.maxsize)
                    end
                end
            end
        end

        local fx = SpawnPrefab("chesterlight")
        fx.Transform:SetPosition(inst.Transform:GetWorldPosition())
        fx:TurnOn()
        inst.SoundEmitter:PlaySound("dontstarve/creatures/chester/raise")
        inst:DoTaskInTime(1, function()
            if fx ~= nil then
                fx:TurnOff()
            end
        end)
    end)

end

local function GetCatbackSkinBuild(inst)
    --清掉 EntityScript:GetSkinBuild 的缓存，避免换肤后仍拿到旧皮肤的 build
    inst.skin_build_name = nil
    local skinname = inst:GetSkinName()
    if skinname == nil then
        return nil
    end
    --只接受 catback 已注册的皮肤（skinsapi 会登记到 PREFAB_SKINS），
    --避免非皮肤名（如 prefab 名 catback）覆盖到不含 swap_body 符号的 build 导致不可见
    local skinlist = PREFAB_SKINS ~= nil and PREFAB_SKINS[inst.prefab] or nil
    if skinlist == nil or not table.contains(skinlist, skinname) then
        return nil
    end
    --皮肤通过 skinsapi 注册（非官方 skinid），GetSkinBuild 在拿不到官方皮肤数据时回退为皮肤名
    return inst:GetSkinBuild() or skinname
end

--按当前皮肤刷新穿在身上的外观：直接覆盖 swap_body，不走 OverrideItemSkinSymbol
--（mod 皮肤不是官方皮肤数据，OverrideItemSkinSymbol 会回退到 oldbuild 显示原版背包/旧图）
local function ApplyCatbackVisual(inst, owner)
    if owner == nil or owner.AnimState == nil then
        return
    end
    local skin_build = GetCatbackSkinBuild(inst)
    if skin_build ~= nil then
        owner:PushEvent("equipskinneditem", inst:GetSkinName())
        owner.AnimState:OverrideSymbol("swap_body", skin_build, "swap_body")
    else
        --默认外观为 catbackym（其 build 内含 swap_body 符号）
        owner.AnimState:OverrideSymbol("swap_body", "catbackym", "swap_body")
    end
end

local function onequip(inst, owner)
    --owner.AnimState:OverrideSymbol("backpack", "swap_catback", "backpack")
    --owner.AnimState:OverrideSymbol("swap_body", "swap_catback", "swap_body")

    ApplyCatbackVisual(inst, owner)

    inst.components.container:Open(owner)
    if owner.components.health ~= nil then
        owner.components.health.externalabsorbmodifiers:SetModifier(inst, .98)
    end
    if owner.components.temperature ~= nil then
        owner.components.temperature:SetTemperature(TUNING.STARTING_TEMP)
        owner.catback_protect = true
    end
    inst.light = SpawnPrefab("lifelight")
    inst.light.entity:SetParent(owner.entity)

    if owner.components.hunger ~= nil then
        owner.components.hunger.burnratemodifiers:SetModifier(inst, 0.5)
    end
end

local function onunequip(inst, owner)
    if GetCatbackSkinBuild(inst) ~= nil then
        owner:PushEvent("unequipskinneditem", inst:GetSkinName())
    end
    owner.AnimState:ClearOverrideSymbol("swap_body")
    owner.AnimState:ClearOverrideSymbol("backpack")
    inst.components.container:Close(owner)
    if owner.components.health ~= nil then
        owner.components.health.externalabsorbmodifiers:RemoveModifier(inst)
    end
    if owner.components.temperature ~= nil then
        owner.catback_protect = nil
    end
    if inst.light ~= nil then
        inst.light:Remove()
        inst.light = nil
    end
    if owner.components.hunger ~= nil then
        owner.components.hunger.burnratemodifiers:RemoveModifier(inst)
    end
end
local function ondropped(inst)
    if inst.components.container ~= nil then
        inst.components.container:Close()
    end
end
local function onequiptomodel(inst, owner)
    inst.components.container:Close(owner)
end

local function OnHaunt(inst, haunter)
    --返回 true 时由原版 hauntable 在 HAUNT_INSTANT_REZ 下代为推送 respawnfromghost
    return haunter ~= nil and haunter:HasTag("playerghost")
end
local function onsave(inst, data)
    if inst.last_do_cycle_day ~= nil then
        data.last_do_cycle_day = inst.last_do_cycle_day
    else
        data.last_do_cycle_day = TheWorld.state.cycles
    end
end

local function onpreload(inst, data)
    --读档时组件 OnLoad（Container:OnLoad -> GiveItem -> itemget）先于 inst.OnLoad 执行，先打上跳过标记
    inst._skip_itemget_onload = true
end

local function onload(inst, data)
    inst._skip_itemget_onload = nil
    if data ~= nil and data.last_do_cycle_day ~= nil then
        inst.last_do_cycle_day = data.last_do_cycle_day
        --inst.components.named:SetName(STRINGS.NAMES.CATBIGBAG .. ":已激活")
    else
        inst.last_do_cycle_day = 1
    end
    --inst.components.named:SetName(STRINGS.NAMES.CATBACK .. "\n" .. "上次CD时间: 世界第" .. inst.last_do_cycle_day .. "天")
end
local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddSoundEmitter()
    inst.entity:AddMiniMapEntity()
    inst.entity:AddNetwork()

    MakeInventoryPhysics(inst)
    inst.MiniMapEntity:SetIcon("catbackym.tex")

    inst.AnimState:SetBank("catbackym")
    inst.AnimState:SetBuild("catbackym")
    inst.AnimState:PlayAnimation("idle")

    -- 默认外观 catbackym 的地面帧(200x200)比旧版小猫包(173x165)偏大，缩放后与旧版地面大小一致
    local GROUND_SCALE = 0.85
    inst.Transform:SetScale(GROUND_SCALE, GROUND_SCALE, GROUND_SCALE)

    inst:AddTag("backpack")
    inst:AddTag("fridge")
    inst:AddTag("nocool")
    if TUNING.ROOMCAR_BIGBAG_WATER then
        inst:AddTag("umbrella")
        inst:AddTag("waterproofer")
    end
    inst:AddTag("catback")
    inst:AddTag("special_benefit_cd_days")
    --inst:AddTag("gemsocket")
    --inst:AddTag("trader")
    --inst:AddTag("give_dolongaction")

    if TUNING.ROOMCAR_BIGBAG_KEEPFRESH then
        inst:AddTag("keepfresh")
    end

    --waterproofer (from waterproofer component) added to pristine state for optimization
    --inst:AddTag("waterproofer")

    local swap_data = { bank = "backpack1", anim = "anim" }
    MakeInventoryFloatable(inst, "med", 0.1, 0.65, nil, nil, swap_data)

    --供皮肤切换后刷新已装备外观使用（见 modmain 中 catback_switch 的皮肤钩子），客户端也需要
    inst.ApplyCatbackVisual = ApplyCatbackVisual

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    --if inst.components.preserver == nil then
    --    inst:AddComponent("preserver")
    --    inst.components.preserver:SetPerishRateMultiplier(0)---TUNING.PERISH_SALTBOX_MULT
    --end
    --inst.components.preserver:SetPerishRateMultiplier(function(inst, item)
    --    return (item ~= nil) and 0 or nil
    --end)

    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    inst.components.inventoryitem.atlasname = "images/inventoryimages/catbackym.xml"
    inst.components.inventoryitem.imagename = "catbackym"
    inst.components.inventoryitem:SetOnDroppedFn(ondropped)
    inst.components.inventoryitem.cangoincontainer = true -- [[can be carried]]!!!!!!!!!!!!!!!!!!!!
    inst.components.inventoryitem.foleysound = "dontstarve/movement/foley/marblearmour"

    --[[
    inst:AddComponent("insulator")
    inst.components.insulator:SetInsulation(TUNING.INSULATION_LARGE)
    ]]
    if TUNING.ROOMCAR_BIGBAG_KEEPFRESH then
        if inst.components.preserver==nil then
            inst:AddComponent("preserver")
        end
        inst.components.preserver:SetPerishRateMultiplier(function(inst, item)
            return (item ~= nil) and 0 or nil
        end)
    end

    inst:AddComponent("named")

    inst:AddComponent("equippable")
    inst.components.equippable.equipslot = EQUIPSLOTS.BACK or EQUIPSLOTS.BODY
    inst.components.equippable.dapperness = 6.0
    inst.components.equippable.walkspeedmult = 1.5
    inst.components.equippable:SetOnEquip(onequip)
    inst.components.equippable:SetOnUnequip(onunequip)
    inst.components.equippable:SetOnEquipToModel(onequiptomodel)

    inst:AddComponent("waterproofer")
    inst.components.waterproofer:SetEffectiveness(1)

    inst:AddComponent("container")
    inst.components.container:WidgetSetup("catback")--krampus_sack
    inst.components.container.skipclosesnd = true
    inst.components.container.skipopensnd = true

    inst:AddComponent("hauntable")
    inst.components.hauntable:SetHauntValue(TUNING.HAUNT_INSTANT_REZ)
    inst.components.hauntable:SetOnHauntFn(OnHaunt)

    inst:ListenForEvent("itemget", getitem_catback)

    inst:WatchWorldState("isfullmoon", doBenefit_catback)
    --inst:WatchWorldState("moonphase",doBenefit_catback)
    inst:WatchWorldState("isday", insulatorstate)
    inst:WatchWorldState("season", insulatorstate)

    inst.OnPreLoad = onpreload
    inst.OnSave = onsave
    inst.OnLoad = onload

    return inst
end

return Prefab("catback", fn, assets)