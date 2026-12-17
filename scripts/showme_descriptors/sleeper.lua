local function Describe(self, context)
    if self:IsAsleep() then
        if self:IsInDeepSleep() and not self:IsHibernating() and self.waketestfn then
            local remaining = GetTaskRemaining(self.testtask)
            if remaining >= 0 then
                return { data_key = "sleep_wake_attempt", params = { math.ceil(remaining) } }
            end
        end
        return nil
    end

    local inventory = context.player.components.inventory
    local weapon = inventory and inventory:GetEquippedItem(EQUIPSLOTS.HANDS)
    if not weapon or weapon.prefab ~= "blowdart_sleep" then
        return nil
    end

    local resistance = self.resistance
    if self.sleepiness ~= 0 then
        local remaining = context.utils.round2(math.max(0, resistance - self.sleepiness), 1)
        resistance = remaining .. " / " .. resistance
    end
    return { data_key = "sleep_resist", params = { resistance } }
end

return { Describe = Describe }