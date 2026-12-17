-- beerpower 组件：不灵电力（第三方模组信息）
local Describe = function(self)
    return { data_key = "beerpowerpower", params = { self.power, self.PowerMax } }
end

return {
    Describe = Describe,
}