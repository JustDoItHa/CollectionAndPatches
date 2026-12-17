-- winter_tree：冬季盛宴树的礼物冷却
local Describe = function(context)
    local giftable = context.player.components.wintertreegiftable
    if not (giftable and giftable.GetDaysSinceLastGift) then
        return nil
    end
    local days = giftable:GetDaysSinceLastGift()
    if type(days) ~= "number" then
        return nil
    end

    if days >= 4 then
        return { data_key = "winter_gift_ready" }
    end
    return { data_key = "winter_gift_wait", params = { math.ceil(4 - days) } }
end

return {
    tags = { winter_tree = true },
    Describe = Describe,
}