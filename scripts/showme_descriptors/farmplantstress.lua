-- farmplantstress 组件：耕地农作物的压力点与压力原因（新版农场系统）

--- 判断查看者能否查看耕地农作物状态（需装备耕作先驱帽或园艺帽，沃姆伍德可直接查看）
---@param viewer table 玩家
---@return boolean can_view
local function CanViewCropStress(viewer)
    if viewer == nil then
        return false
    end
    if viewer.prefab == "wormwood" then
        return true
    end
    local inv = viewer.components and viewer.components.inventory
    local hat = inv and inv:GetEquippedItem(EQUIPSLOTS.HEAD)
    return hat and (hat.prefab == "plantregistryhat" or hat.prefab == "nutrientsgoggleshat") or false
end

local Describe = function(self, context)
    local mode = context.config.client.show_crop_stress
    if context.config.server.show_crop_stress == 3 or (mode ~= 1 and mode ~= 2) or not self.stress_points then
        return nil
    end
    -- 帽子档：需装备耕作先驱帽或园艺帽，沃姆伍德可直接查看
    if mode == 1 and not CanViewCropStress(context.player) then
        return nil
    end

    local entity = context.entity
    local utils = context.utils
    local x, y, z = entity.Transform:GetWorldPosition()
    local g = utils.GetTileNutrientsAtPoint(x, y, z)
    local m = utils.GetTileMoistureAtPoint(x, y, z)
    local entries = {
        { data_key = "nutrient", params = { m, g.formula, g.compost, g.manure } },
    }

    -- 压力原因
    local reason = { self.stress_points }
    if self.stressors_testfns then
        for k, fn in pairs(self.stressors_testfns) do
            if k == 'happiness' then
                if self.stressors and self.stressors.happiness then
                    table.insert(reason, k)
                end
            else
                local bool = fn(entity, k, false)
                if bool then
                    table.insert(reason, k)
                end
            end
        end
    end

    table.insert(entries, { data_key = "stress_tag", params = reason })

    return entries
end

return {
    Describe = Describe,
}