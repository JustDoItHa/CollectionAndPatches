-- fertilizer 组件：肥料值（作物三种养分含量，按 show_fertilizer_values 档位显示详细/简洁格式）
local Describe = function(self, context)
    local show_fertilizer_values = context.config.client.show_fertilizer_values
    if context.config.server.show_fertilizer_values == false or show_fertilizer_values == false then
        return nil
    end
    local n = self.nutrients
    if show_fertilizer_values == 1 then
        return { data_key = "fertilizer_nutrients_detailed", params = { n[1], n[2], n[3] } }
    elseif show_fertilizer_values == 2 then
        return { data_key = "fertilizer_nutrients", params = { n[1], n[2], n[3] } }
    end
    return nil
end

return {
    Describe = Describe
}