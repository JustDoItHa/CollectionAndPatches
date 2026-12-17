-- battlesong_notes：薇格弗德各类战歌的增益或即时效果
local song_tunings = require("prefabs/battlesongdefs").song_defs

local SONG_HANDLERS = {}
SONG_HANDLERS[song_tunings.battlesong_durability] = function()
    local mod = TUNING.BATTLESONG_DURABILITY_MOD
    return { data_key = "bs_dy", params = { (1 - mod) * 100 } }
end

SONG_HANDLERS[song_tunings.battlesong_healthgain] = function()
    local delta = TUNING.BATTLESONG_HEALTHGAIN_DELTA
    local singer = TUNING.BATTLESONG_HEALTHGAIN_DELTA_SINGER
    return { data_key = "bs_hp", params = { delta, singer } }
end

SONG_HANDLERS[song_tunings.battlesong_sanitygain] = function()
    local delta = TUNING.BATTLESONG_SANITYGAIN_DELTA
    return { data_key = "bs_san", params = { delta } }
end

SONG_HANDLERS[song_tunings.battlesong_sanityaura] = function()
    local mod = TUNING.BATTLESONG_NEG_SANITY_AURA_MOD
    return { data_key = "bs_desan", params = { (1 - mod) * 100 } }
end

SONG_HANDLERS[song_tunings.battlesong_fireresistance] = function()
    local mod = TUNING.BATTLESONG_FIRE_RESIST_MOD
    return { data_key = "bs_fire", params = { (1 - mod) * 100 } }
end

SONG_HANDLERS[song_tunings.battlesong_instant_taunt] = function()
    return { data_key = "bs_it" }
end

SONG_HANDLERS[song_tunings.battlesong_instant_panic] = function()
    local panic = TUNING.BATTLESONG_PANIC_TIME
    return { data_key = "bs_ip", params = { panic } }
end

SONG_HANDLERS[song_tunings.battlesong_shadowaligned] = function()
    local bonus = TUNING.BATTLESONG_SHADOWALIGNED_VS_LUNAR_BONUS
    local resist = TUNING.BATTLESONG_SHADOWALIGNED_SHADOW_RESIST
    return {
        { data_key = "bs_shadow", params = { (bonus - 1) * 100 } },
        { data_key = "bs_shadow2", params = { (resist - 1) * 100 } },
    }
end

SONG_HANDLERS[song_tunings.battlesong_lunaraligned] = function()
    local bonus = TUNING.BATTLESONG_LUNARALIGNED_VS_SHADOW_BONUS
    local resist = TUNING.BATTLESONG_LUNARALIGNED_LUNAR_RESIST
    return {
        { data_key = "bs_lunar", params = { (bonus - 1) * 100 } },
        { data_key = "bs_lunar2", params = { (resist - 1) * 100 } },
    }
end

local Describe = function(context)
    local handler = SONG_HANDLERS[context.entity.songdata]
    if not handler then
        return nil
    end
    return handler()
end

return {
    fields = { songdata = true },
    Describe = Describe,
}