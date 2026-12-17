-- unwrappable 组件：捆绑包内容清单（每样一条：名称由客户端渲染，含数量与保鲜剩余天数）
local Describe = function(self, context)
    if context.config.server.show_bundle_contents ~= 1 or context.config.client.show_bundle_contents ~= 1
        or type(self.itemdata) ~= "table" then
        return nil
    end

    local show_perish_estimate = context.config.server.show_perish_estimate ~= 2
        and context.config.client.show_perish_estimate == 1
    local entries = {}
    for _, v in ipairs(self.itemdata) do
        if v.prefab then
            --发送预制件的名称和天数。delta 可为 nil：第三参条件插入，避免 params 表尾 nil 让 unpack 展开数不确定
            local delta = v.data and v.data.perishable and v.data.perishable.time
            local count = v.data and v.data.stackable and v.data.stackable.stack
            local params = { v.prefab, count or 0 }
            if show_perish_estimate and delta then
                params[3] = context.utils.round2(delta / TUNING.TOTAL_DAY_TIME, 2)
            end
            table.insert(entries, { data_key = "perish_product", params = params })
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