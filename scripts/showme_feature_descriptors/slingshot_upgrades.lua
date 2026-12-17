-- slingshot_upgrades：弹弓升级件（特殊弹药变体与皮筋）
local Describe = function(context)
    local D = {}

    D.slingshotammo_slow = function()
        local mult = TUNING.SLINGSHOT_AMMO_MOVESPEED_MULT
        local dur  = TUNING.SLINGSHOT_AMMO_MOVESPEED_DURATION
        local percent = math.ceil((mult - 1) * 100)
        return { data_key = "sammo_slow", params = { percent, dur } }
    end

    D.slingshotammo_honey = function()
        local penalty = TUNING.BEEQUEEN_HONEYTRAIL_SPEED_PENALTY
        return { data_key = "sammo_honey", params = { math.ceil((penalty - 1) * 100) } }
    end

    D.slingshotammo_purebrilliance = function()
        local planar = TUNING.SLINGSHOT_BRILLIANCE_MARK_PLANAR_DAMAGE
        local timeout = TUNING.SLINGSHOT_BRILLIANCE_MARK_TIMEOUT
        return { data_key = "mpl_hit", params = { planar, timeout } }
    end

    D.slingshotammo_horrorfuel = function()
        local planar = TUNING.SLINGSHOT_HORROR_PLANAR_DAMAGE
        local ticks  = TUNING.SLINGSHOT_HORROR_TICKS
        return { data_key = "shf_hit", params = { planar, ticks } }
    end

    D.slingshotammo_stinger = function()
        local aoe = TUNING.SLINGSHOT_AMMO_DAMAGE_STINGER_AOE
        return { { data_key = "aoe", params = { aoe } } }
    end

    D.slingshotammo_moonglass = function()
        local aoe = TUNING.SLINGSHOT_AMMO_DAMAGE_MOONGLASS_AOE
        return { { data_key = "aoe", params = { aoe } } }
    end

    D.slingshot_band_pigskin = function()
        local range = TUNING.SLINGSHOT_MOD_BONUS_RANGE_1
        local speed = TUNING.SLINGSHOT_MOD_SPEED_MULT_1
        return {
            { data_key = "slingshot_range", params = { range } },
            { data_key = "ammo_speed", params = { speed } },
        }
    end

    D.slingshot_band_tentacle = function()
        local range = TUNING.SLINGSHOT_MOD_BONUS_RANGE_2
        local speed = TUNING.SLINGSHOT_MOD_SPEED_MULT_2
        return {
            { data_key = "slingshot_range", params = { range } },
            { data_key = "ammo_speed", params = { speed } },
        }
    end

    D.slingshot_band_mimic = function()
        local range = TUNING.SLINGSHOT_MOD_BONUS_RANGE_2
        local speed = TUNING.SLINGSHOT_MOD_SPEED_MULT_2
        local chance = TUNING.SLINGSHOT_MOD_FREE_AMMO_CHANCE
        return {
            { data_key = "slingshot_range", params = { range } },
            { data_key = "ammo_speed", params = { speed } },
            { data_key = "slingshot_speed", params = { chance * 100 } },
        }
    end

    local handler = D[context.entity.prefab]
    return handler and handler()
end

return {
    prefabs = {
        slingshotammo_slow = true, slingshotammo_honey = true, slingshotammo_purebrilliance = true,
        slingshotammo_horrorfuel = true, slingshotammo_stinger = true, slingshotammo_moonglass = true,
        slingshot_band_pigskin = true, slingshot_band_tentacle = true, slingshot_band_mimic = true,
    },
    Describe = Describe,
}