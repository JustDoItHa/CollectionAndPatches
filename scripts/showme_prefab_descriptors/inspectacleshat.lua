-- 检查专用镜：显示查看者的寻宝冷却
local Describe = function(context)
    local participant = context.player.components.inspectaclesparticipant
    if not participant then
        return nil
    end

    local remaining = GetTaskRemaining(participant.cooldowntask)
    if remaining > 0 then
        return { data_key = "cooldown", params = { math.ceil(remaining), 1 } }
    end
end

return {
    Describe = Describe,
}