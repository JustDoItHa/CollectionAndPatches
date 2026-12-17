local Describe = function(self)
    return {
        data_key = "compost_capacity",
        params = { self:GetMaterialTotal(), self.max_materials },
    }
end

return {
	Describe = Describe
}