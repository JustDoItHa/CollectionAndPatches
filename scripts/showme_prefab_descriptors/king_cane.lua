-- king_cane：国王魔杖信息（宝石能力、腐化与恢复时间、技能冷却）
local Describe = function(context)
    local inst = context.entity
    local corruption = inst.components.corruption
    local utils = context.utils
    local current = corruption:GetCurrent()
    local entries = {
        { data_key = "king_cane_corruption", params = { utils.round2(current, 1), TUNING.KING_CANE_MAX_CORRUPTION } },
    }

    if current > 0 and not corruption:IsCorrupted() and TUNING.KING_CANE_CORRUPTION_DECAY_AMOUNT < 0 then
        local next_decay = math.max(0, corruption.timetodecay)
        local amount = -TUNING.KING_CANE_CORRUPTION_DECAY_AMOUNT
        -- 仅预测停止施法后的恢复，再次施法会重置衰减间隔
        local clear_time = next_decay + (math.ceil(current / amount) - 1) * TUNING.KING_CANE_CORRUPTION_DECAY_PERIOD
        table.insert(entries, {
            data_key = "king_cane_decay",
            params = { math.ceil(next_decay), math.ceil(clear_time) },
        })
    end

    if inst.gem then
        table.insert(entries, { data_key = "king_cane_gem", params = { inst.gem } })
    else
        table.insert(entries, { data_key = "king_cane_no_gem" })
    end

    local remaining = inst.components.rechargeable:GetTimeToCharge()
    if remaining > 0 then
        table.insert(entries, { data_key = "cooldown", params = { math.ceil(remaining), 1 } })
    end

    return entries
end

return {
    Describe = Describe,
}