-- healer 组件：物品的治疗量
local Describe = function(self, context)
    local heal = self.health
    if heal == 0 and context.entity.prefab == "spider_healer_item" then
        heal = TUNING.HEALING_MEDSMALL -- 治疗蛛巢切割器的治疗量未写入组件，取同档常量
    else
        local efficientuser = context.player.components.efficientuser
        heal = heal * (efficientuser and efficientuser:GetMultiplier(ACTIONS.HEAL) or 1)
    end
    heal = context.utils.round2(heal, 1)
    if heal and heal ~= 0 then
        return {
            data_key = "hp",
            params = { heal },
        }
    end
    return nil
end

return {
    Describe = Describe,
}