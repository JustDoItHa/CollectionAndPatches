-- waterproofer 组件：防水率描述
local Describe = function(self, context)
    local utils = context.utils

    local effectiveness = tonumber(self.effectiveness) or 0
    if effectiveness ~= 0 then
        return { data_key = "waterproof", params = { utils.round2(effectiveness * 100, 0) } }
    end
    return nil
end

return {
    Describe = Describe,
}