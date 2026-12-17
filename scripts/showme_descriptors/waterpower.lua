-- waterpower 组件：不灵水量（第三方模组信息）
local Describe = function(self)
    return { data_key = "waterpowerpower", params = { self.power, self.PowerMax } }
end

return {
    Describe = Describe,
}