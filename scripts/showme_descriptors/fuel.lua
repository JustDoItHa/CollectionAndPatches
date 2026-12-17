-- fuel 组件：建筑/物品的燃料燃烧总时长
local Describe = function(self, context)
    if not context.config.server.show_fuel or not context.config.client.show_fuel or not self.fuelvalue then
        return nil
    end

    return { data_key = "fuel_value", params = { self.fuelvalue } }
end

return {
    Describe = Describe,
}