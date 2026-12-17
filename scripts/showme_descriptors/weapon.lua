-- weapon 组件：武器伤害（含增益与位面抵抗换算）、位面伤害与特殊伤害类型

local damage_target

local function GetWeaponDamage(weapon, viewer) -- 以普通拳击袋为目标查询武器伤害
    if not weapon then
        return nil
    end

    if not damage_target or not damage_target:IsValid() then
        damage_target = SpawnPrefab("punchingbag")
        damage_target.persists = false -- 不被游戏存档
        damage_target.components.health:StopRegen() -- 取消自带的回血任务
        damage_target:RemoveFromScene() -- 移出场景，隐藏模型、地图图标并关闭碰撞，保留组件供伤害查询
    end

    local success, damage, special_damage = pcall(weapon.GetDamage, weapon, viewer, damage_target)
    local planar_damage
    if success then
        planar_damage = type(special_damage) == "table" and special_damage.planar or nil
    else
        -- 查询失败时，仍保留原有的基础位面伤害提示
        local planar = weapon.inst.components.planardamage
        planar_damage = planar and planar.basedamage or nil
    end
    if not success or type(damage) ~= "number" then
        damage = weapon.inst.scrapbook_weapondamage -- 从图鉴获取数据
    end
    return type(damage) == "number" and damage or nil,
        type(planar_damage) == "number" and planar_damage or nil
end

local Describe = function(self, context)
    local entity = context.entity
    local utils = context.utils
    local c = entity.components
    local entries = {}
    local has_entity_damage = type(entity.damage) == "number" and entity.damage > 0
    local damage, planar_damage
    if not has_entity_damage then
        damage, planar_damage = GetWeaponDamage(self, context.player)
    end

    if has_entity_damage then
        table.insert(entries, { data_key = "dmg", params = { utils.round2(entity.damage, 1) } })
        if entity.basedamage and type(entity.basedamage) == "number" and entity.basedamage > 0 then
            table.insert(entries, { data_key = "basedmg", params = { utils.round2(entity.basedamage, 1) } })
        end
    elseif damage and damage > 0 then
        local show_planar_resist = context.config.client.show_planar_resist and context.config.server.show_planar_resist
        local r = damage
        local tm_buff = utils.GetDebuffTime(context.player, "buff_attack")
        if tm_buff then
            local power = TUNING[utils.KNOWN_BUFFS.buff_attack.power]
            if power then
                r = r * power
            end
        end
        local rounded_damage = utils.round2(r, 1)
        local buff_seconds = tm_buff and utils.round2(tm_buff)
        if show_planar_resist then
            -- 对位面抵抗生物产生的物理伤害
            local resist_damage = utils.round2((math.sqrt(r * 4 + 64) - 8) * 4, 1)
            table.insert(entries, { data_key = "dmg_with_resist", params = { rounded_damage, resist_damage, buff_seconds } })
        else
            table.insert(entries, { data_key = "dmg", params = { rounded_damage, buff_seconds } })
        end
    end

    -- 位面伤害独立于物理伤害，纯位面武器也需要显示；不吃物理攻击增益
    if planar_damage and planar_damage > 0 then
        table.insert(entries, { data_key = "basedmg", params = { utils.round2(math.floor(planar_damage)) } })
    end

    -- 射程与伤害独立：弹弓的 weapon.damage 为 0，伤害由弹药投射物提供
    if (c.health == nil or entity.grow_stage)
        and self.damage and type(self.attackrange) == "number" and self.attackrange > 0.3
    then
        table.insert(entries, { data_key = "range", params = { utils.round2(self.attackrange, 1) } })
    end
    return #entries > 0 and entries or nil
end

return {
    Describe = Describe,
}