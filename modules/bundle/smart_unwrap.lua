local AddPrefabPostInit = AddPrefabPostInit
GLOBAL.setfenv(1, GLOBAL)

-- Well, I really don't like overriding this much,
-- but I can't think of a better way ):

local Unwrappable = require("components/unwrappable")

local function NoHoles(pt)
    return not TheWorld.Map:IsPointNearHole(pt)
end

local Unwrap = Unwrappable.Unwrap
function Unwrappable:Unwrap(doer, nodelay)
    local inventoryitem = self.inst.components.inventoryitem
    local owner = inventoryitem and inventoryitem:GetGrandOwner()
    local doer_container = doer and (doer.components.container or doer.components.inventory)

    -- 延迟拆包（大型变异包裹的抖动动画）交回原版处理：
    -- 原版会落地包裹并安排 DoUnwrap，稍后以 nodelay=true 再次进入本函数走「进物品栏」分支。
    -- unwrapdelayfn 幂等（PlayAnimation 会重置动画队列），原版重算一次延迟无副作用。
    local delay = not nodelay and self.unwrapdelayfn and self.unwrapdelayfn(self.inst, doer) or nil
    if delay then
        return Unwrap(self, doer, nodelay)
    end
    -- 口袋维度代理等复杂归属交回原版。
    if owner ~= nil and owner ~= doer and owner:HasTag("pocketdimension_container") then
        return Unwrap(self, doer, nodelay)
    end
    -- 仅拦截「有内容物 + 拆包者有容器」的情形。
    if not (doer_container and self.itemdata) then
        return Unwrap(self, doer, nodelay)
    end
    -- 包裹在地上（owner==nil）时只处理延迟后的二次拆包，且要求拆包者在附近。
    if owner == nil and not (nodelay and self.inst:IsNear(doer, 3)) then
        return Unwrap(self, doer, nodelay)
    end

    local owner_container = inventoryitem and inventoryitem:GetContainer()
    local grandowner_container = (owner and (owner.components.container or owner.components.inventory)) or doer_container
    local removed_from_inv = false

    local pos = self.inst:GetPosition()
    pos.y = 0
    if owner == doer then
        local doerpos = doer:GetPosition()
        local offset = FindWalkableOffset(doerpos, doer.Transform:GetRotation() * DEGREES, 1, 8, false, true, NoHoles)
        if offset then
            pos.x = doerpos.x + offset.x
            pos.z = doerpos.z + offset.z
        else
            pos.x, pos.z = doerpos.x, doerpos.z
        end
    end

    if owner ~= nil then
        removed_from_inv = inventoryitem:RemoveFromOwner(true) ~= nil
    end

    local creator = self.origin and TheWorld.meta.session_identifier ~= self.origin and { sessionid = self.origin } or nil
    for i, v in ipairs(self.itemdata) do
        local item = SpawnPrefab(v.prefab, v.skinname, v.skin_id, creator)
        if item and item:IsValid() then
            if item.Physics then
                item.Physics:Teleport(pos:Get())
            else
                item.Transform:SetPosition(pos:Get())
            end
            item:SetPersistData(v.data)
            -- 与原版一致：先推送 unwrappeditem（礼物惊喜 giftsurprise 预制体监听此事件），再决定去向。
            item:PushEvent("unwrappeditem", { bundle = self.inst, doer = doer })
            -- Changed Part: 优先给归属容器，失败再给拆包者容器；容器满时不提前落地以免重复掉落。
            if item:IsValid() and item.components.inventoryitem then
                local given = grandowner_container and grandowner_container:GiveItem(item, nil, pos, false)
                if not given and grandowner_container ~= doer_container then
                    doer_container:GiveItem(item, nil, pos)
                end
            end
        end
    end
    self.itemdata = nil

    -- 与原版一致：推送 unwrapped（礼物惊喜 gift_surprise 场景监听此事件）。
    self.inst:PushEvent("unwrapped", { doer = doer })
    if self.onunwrappedfn then
        self.onunwrappedfn(self.inst, pos, doer, true, grandowner_container) -- Added two new params: should_give, grandowner_container
    end

    if removed_from_inv and self.inst:IsValid() and owner:IsValid() then
        (owner_container or doer_container):GiveItem(self.inst)
    end
end

AddPrefabPostInit("bundle", function(inst)
    if not TheWorld.ismastersim then return end

    local onunwrappedfn = inst.components.unwrappable.onunwrappedfn
    inst.components.unwrappable:SetOnUnwrappedFn(function(inst, pos, doer, should_give, grandowner_container) -- Last two params are from our overrided Unwrappable.Unwrap
        if not should_give then
            return onunwrappedfn(inst, pos, doer)
        end

        if inst.burnt then
            SpawnPrefab("ash").Transform:SetPosition(pos:Get())
        else
            local moisture = inst.components.inventoryitem:GetMoisture()
            local iswet = inst.components.inventoryitem:IsWet()
            local item = SpawnPrefab("waxpaper")
            if item then
                if not (grandowner_container and grandowner_container:GiveItem(item, nil, pos)) then
                    local doer_container = doer and (doer.components.container or doer.components.inventory)
                    if doer_container then
                        doer_container:GiveItem(item, nil, pos)
                    elseif item.Physics then
                        item.Physics:Teleport(pos:Get())
                    else
                        item.Transform:SetPosition(pos:Get())
                    end
                    if item.components.inventoryitem then
                        item.components.inventoryitem:InheritMoisture(moisture, iswet)
                    end
                end
            end
            SpawnPrefab("bundle_unwrap").Transform:SetPosition(pos:Get())
        end
        if doer and doer.SoundEmitter then
            doer.SoundEmitter:PlaySound("dontstarve/common/together/packaged")
        end
        inst:Remove()
    end)
end)
