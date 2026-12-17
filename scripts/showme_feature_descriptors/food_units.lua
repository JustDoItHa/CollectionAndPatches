-- food_units：食材的填充单位
local ing = require("cooking").ingredients

local Describe = function(context)
    local food = ing[context.entity.prefab]
    if not food or not food.tags then
        return nil
    end

    if context.config.server.show_food_ingredient_units == 2 or context.config.client.show_food_ingredient_units ~= 1 then
        return nil
    end

    local entries = {}
    for k, v in pairs(food.tags) do
        if k ~= "precook" and k ~= "dried" then
            table.insert(entries, { data_key = "units_of", params = { v, k } })
        end
    end
    if #entries == 0 then
        return nil
    end
    return entries
end

return {
    MatchPrefab = function(prefab)
        return ing[prefab] ~= nil
    end,
    Describe = Describe,
}