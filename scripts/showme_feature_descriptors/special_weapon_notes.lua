-- special_weapon_notes：蝙蝠杖/废墟蝙蝠杖/废墟帽/盐调料 的专属说明
local Describe = function(context)
    local D = {}

    D.batbat = function()
        local drain = TUNING.BATBAT_DRAIN
        local inventory = context.player.components.inventory
        local hat = inventory and inventory:GetEquippedItem(EQUIPSLOTS.HEAD)
        local mult = hat and hat:HasTag("bathat") and TUNING.BATBAT_SETBONUS_SANITY_DRAIN_MULT
            or TUNING.BATBAT_SANITY_DRAIN_MULT
        return { data_key = "batbat", params = { drain, -mult * drain } }
    end

    D.ruins_bat = function()
        local level = TUNING.RUINS_BAT_SHADOW_LEVEL
        return { data_key = "ruins_bat", params = { level * 10 } }
    end

    D.ruinshat = function()
        local level = TUNING.RUINSHAT_SHADOW_LEVEL -- 保证 (level+1.3) 非负
        return { data_key = "ruinshat", params = { (level + 1.3) * 10 } }
    end

    D.spice_salt = function()
        local health = TUNING.SPICE_MULTIPLIERS.SPICE_SALT.HEALTH
        return { data_key = "spice_salt", params = { health * 100 } }
    end

    local handler = D[context.entity.prefab]
    return handler and handler()
end

return {
    prefabs = { batbat = true, ruins_bat = true, ruinshat = true, spice_salt = true },
    Describe = Describe,
}