local function Describe(self, context)
    local target = context.entity
    if target.prefab == "lunarthrall_plant_vine_end" and target.parentplant and target.parentplant:IsValid() then
        -- 亮茄触手收到的寒冷由本体的组件处理
        self = target.parentplant.components.freezable
    end

    local timer_key
    if self:IsThawing() then
        timer_key = "freeze_thaw_complete"
    elseif self:IsFrozen() then
        timer_key = "freeze_thaw_start"
    end

    if timer_key then
        local remaining = self:GetTimeToWearOff()
        if remaining and remaining >= 0 then
            return { data_key = timer_key, params = { math.ceil(remaining) } }
        end
        return nil
    end

    local inventory = context.player.components.inventory
    local weapon = inventory and inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not weapon or not weapon:HasTag("icestaff") then
        return nil
    end

    local resistance = self.resistance
    local total = self:ResolveResistance()
    local round2 = context.utils.round2
    if total ~= resistance then
        resistance = resistance .. "+" .. round2(math.abs(total - resistance), 1)
    end
    if self.coldness > 0 then
        resistance = round2(math.max(0, total - self.coldness), 1) .. " / " .. resistance
    end
    return { data_key = "freeze_resist", params = { resistance } }
end

return { Describe = Describe }