-- dryer 组件：晾肉架的晾干/腐烂倒计时
local Describe = function(self, context)
    if self.IsDrying and self:IsDrying() and self.GetTimeToDry then
        return {
            data_key = "will_dry",
            params = { context.utils.round2(self:GetTimeToDry() / TUNING.TOTAL_DAY_TIME, 2) },
        }
    elseif self.IsDone and self:IsDone() and self.GetTimeToSpoil then
        if context.config.server.show_perish_estimate == 2 or context.config.client.show_perish_estimate ~= 1 then
            return nil
        end
        return {
            data_key = "perish",
            params = { context.utils.round2(self:GetTimeToSpoil() / TUNING.TOTAL_DAY_TIME, 2) },
        }
    end
    return nil
end

return {
    Describe = Describe,
}