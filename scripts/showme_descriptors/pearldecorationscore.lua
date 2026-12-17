-- pearldecorationscore 组件：寄居蟹房子的装饰度评分
local Describe = function(self, context)
    if not self.GetScore then
        return nil
    end
    local score = context.utils.round2(self:GetScore(), 1)
    local disabled = self.IsEnabled and not self:IsEnabled()
    return { data_key = disabled and "decor_score_disabled" or "decor_score", params = { score } }
end

return {
    Describe = Describe,
}