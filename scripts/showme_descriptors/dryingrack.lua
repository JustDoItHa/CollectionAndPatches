-- dryingrack 组件：新晾肉架
local Describe = function(self, context)
    if not self.GetDryingInfoSnapshot then
        return nil
    end
    local snapshot = self:GetDryingInfoSnapshot()
    if not snapshot then
        return nil
    end

    local entries = {}
    for item, drying_time in pairs(snapshot) do
        if type(drying_time) == "number" then
            local prefab = item.prefab
            local named = item.components.named
            local prefab_name = STRINGS.NAMES[string.upper(prefab)] or "MISSING NAME"
            -- 物品自带的名称优先，普通预制体名称交给客户端查询
            local custom_name
            if (named and named.name ~= nil) or item.name ~= prefab_name then
                custom_name = item.name
            end
            table.insert(entries, {
                data_key = "dryingrack_item",
                params = { prefab, context.utils.round2(drying_time / TUNING.TOTAL_DAY_TIME, 2), custom_name },
            })
        end
    end

    if #entries == 0 then
        return nil
    end
    return entries
end

return {
    Describe = Describe,
}