-- abigail_elixir：阿比盖尔的药水效果
local Describe = function(context)
    local g_pt = context.entity.potion_tunings
    if not g_pt then
        return nil
    end

    local day_time = TUNING.TOTAL_DAY_TIME or 480  -- 默认值
    local f_duration = TUNING.GHOSTLYELIXIR_FASTREGEN_DURATION or 0

    local entries = {}
    if g_pt.TICK_FN then
        if g_pt.DURATION == f_duration then
            local heal = TUNING.GHOSTLYELIXIR_FASTREGEN_HEALING
            table.insert(entries, { data_key = "ghost_regen_seconds", params = { heal, g_pt.DURATION } })
        else
            local heal = TUNING.GHOSTLYELIXIR_SLOWREGEN_HEALING
            table.insert(entries, { data_key = "ghost_regen_days", params = { heal, g_pt.DURATION / day_time } })
        end
    elseif context.entity.prefab == "ghostlyelixir_attack" then
        table.insert(entries, { data_key = "ghost_atk", params = { g_pt.DURATION / day_time } })
    elseif g_pt.speed_hauntable == true then
        local speed_mult = TUNING.GHOSTLYELIXIR_SPEED_LOCO_MULT
        table.insert(entries, { data_key = "ghost_sd", params = { (speed_mult - 1) * 100, g_pt.DURATION / day_time } })
    elseif g_pt.shield_prefab then
        if g_pt.shield_prefab == "abigailforcefieldretaliation" then
            local retaliation = TUNING.GHOSTLYELIXIR_RETALIATION_DAMAGE
            table.insert(entries, { data_key = "ghost_atkf", params = { retaliation } })
        end
        table.insert(entries, { data_key = "ghost_shd", params = { g_pt.DURATION / day_time } })
    end
    return entries
end

return {
    fields = { potion_tunings = true },
    Describe = Describe,
}