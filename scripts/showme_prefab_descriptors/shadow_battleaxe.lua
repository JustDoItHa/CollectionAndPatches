-- shadow_battleaxe：暗影槌
local Describe = function(context)
    local inst = context.entity
    local max_level = #TUNING.SHADOW_BATTLEAXE.LEVEL_THRESHOLDS

    -- 统计当前等级已击败和升级所需的首领数量
    local this_level_boss_kills = 0
    local boss_kills_for_next_level = 0
    if inst.level < max_level then
        this_level_boss_kills = inst.epic_kill_count - TUNING.SHADOW_BATTLEAXE.LEVEL_THRESHOLDS[inst.level]
        boss_kills_for_next_level = TUNING.SHADOW_BATTLEAXE.LEVEL_THRESHOLDS[inst.level + 1] - TUNING.SHADOW_BATTLEAXE.LEVEL_THRESHOLDS[inst.level]
    end

    local lifesteal = inst._lifesteal
    local sanity_loss = lifesteal > 0 and -lifesteal * TUNING.SHADOW_BATTLEAXE.LIFE_STEAL_SANITY_LOSS_SCALE or 0
    return {
        data_key = "shadow_battleaxe",
        params = { inst.level, max_level, this_level_boss_kills, boss_kills_for_next_level, lifesteal, sanity_loss },
    }
end

return {
    Describe = Describe,
}