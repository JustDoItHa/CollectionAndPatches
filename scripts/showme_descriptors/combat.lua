-- combat 组件：增伤、攻击力（PVP 修正）、位面伤害/抵抗与 AoE
local is_PvP = TheNet:GetDefaultPvpSetting() --PVP

local Describe = function(self, context)
    local entity = context.entity
    local utils = context.utils
    local entries = {}

    local show_planar_resist = context.config.client.show_planar_resist and context.config.server.show_planar_resist

    if self.damagemultiplier and self.damagemultiplier ~= 1 then
        --伤害增加百分比。 例如，女武神 +25%
        table.insert(entries, { data_key = "dmg_character", params = { utils.round2((self.damagemultiplier - 1) * 100, 0) } })
    end

    if self.defaultdamage and self.defaultdamage > 0 then
        local dmg = self.defaultdamage
        local pvp_perc = tonumber(self.playerdamagepercent) --玩家 NPC 伤害修正，仅适用于无武器
        if pvp_perc then
            if pvp_perc == 1 or not is_PvP and entity.prefab == "abigail" then
                pvp_perc = nil
            else
                pvp_perc = utils.round2((pvp_perc - 1) * 100)
            end
        end
        table.insert(entries, { data_key = "strength", params = { tostring(utils.round2(dmg, 1)), pvp_perc } })

        if show_planar_resist and entity.components.planarentity then
            table.insert(entries, { data_key = "dmgresist" })
        end

        if self.areahitdamagepercent then --AoE
            table.insert(entries, { data_key = "aoe", params = { math.floor(dmg * self.areahitdamagepercent + 0.5) } })
        end
    end

    -- 位面伤害包含倍率和额外加成，独立于物理伤害显示
    local planardamage = entity.components.planardamage
    local planar = planardamage and planardamage:GetDamage()
    if planar and planar > 0 then
        table.insert(entries, { data_key = "basedmg", params = { math.floor(planar) } })
    end

    -- 攻击范围：原版范围链的 combat 兑底分支（纯 combat 物品），
    -- 生物/武器/投射物场景分别由 health、weapon、range 描述文件处理
    if (entity.components.health == nil or entity.grow_stage)
        and entity.components.weapon == nil
        and entity.components.projectile == nil
        and self.attackrange and type(self.attackrange) == "number" and self.attackrange > 2.5
    then
        table.insert(entries, { data_key = "range", params = { utils.round2(self.attackrange, 1) } })
    end

    if #entries == 0 then
        return nil
    end
    return entries
end

return {
    Describe = Describe
}