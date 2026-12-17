-- gaspower 组件：不灵气体（第三方模组信息）
local Describe = function(self)
    return { data_key = "gaspowerpower", params = { self.power, self.PowerMax } }
end

return {
    Describe = Describe,
}