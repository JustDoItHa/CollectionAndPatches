local _save_data = {}

local function notdrop(self,player)
    if player.Network:IsServerAdmin() then
        return true
    end
    return  self.budiaoluo
end

-- 角色专属保护清单按配方 builder_tag 动态生成：
-- 最新版 CRAFTING_FILTERS.CHARACTER.recipes 头部插入了威尔逊转化配方，旧硬编码索引已全部错位；
-- builder_tag 是角色特性标签（pyromaniac/masterchef/ghostlyfriend 等），同时也能覆盖 mod 角色。
local function GetCharacterProtectedItems(player)
    local protected = {
        -- 灯不丢弃
        ["lantern"] = true, ["minerhat"] = true
    }
    for name, recipe in pairs(AllRecipes) do
        if recipe.builder_tag ~= nil and player:HasTag(recipe.builder_tag) then
            protected[recipe.product or name] = true
        end
    end
    return protected
end

local function MyDropEverything(self, pt, player)
    local character_recipes = GetCharacterProtectedItems(player)
    local dropped = 0
    ------丢弃物品------------
    if self.activeitem ~= nil and not character_recipes[self.activeitem.prefab] then
        self:DropItem(self.activeitem, true, true, pt)
        self:SetActiveItem(nil)
        dropped = dropped + 1
    end

    for k = 1, self.maxslots do
        local v = self.itemslots[k]
        if v ~= nil and not character_recipes[v.prefab] then
            self:DropItem(v, true, true, pt)
            dropped = dropped + 1
        end
    end

    for k, v in pairs(self.equipslots) do
        if v:HasTag("backpack") then
            for i = 1, v.components.container.numslots do
                local u = v.components.container.slots[i]
                if u ~= nil and not character_recipes[u.prefab] then
                    v.components.container:DropItemBySlot(i, pt)
                    dropped = dropped + 1
                end
            end
        end
        if not character_recipes[v.prefab] then
            self:DropItem(v, true, true, pt)
            dropped = dropped + 1
        end
    end
    return dropped
end

local function dodrop(player)
    local pt = nil
    if type(TUNING.DIAOLUO_TARGET)=="table" --[[and TUNING.DIAOLUO_TARGET:IsValid()]] then
        pt = TUNING.DIAOLUO_TARGET
    end
    local inplace = TUNING.DIAOLUO_TARGET=="none" or pt==nil
    if inplace then
        pt = player:GetPosition()
    end
    if player.components.inventory then
        local dropped = MyDropEverything(player.components.inventory, pt, player)
        -- 仅在原地真正掉落了物品时才立牌；幽灵/尸体不立牌（原 or 条件恒真）
        if inplace and dropped > 0 and not player:HasTag("playerghost") and not player:HasTag("corpse") then
            local sign = SpawnPrefab("homesign")
            sign.Transform:SetPosition(player.Transform:GetWorldPosition())
            sign.components.writeable:SetText(player.name .. "的掉落物")
        end
    end
end

local tianshu = TUNING.VISITOR_TIME


local diaoluo = Class(function(self, inst)
    self.inst = inst
    self.budiaoluo = false
    self.banned = false

    self.inst:ListenForEvent("ms_playerjoined", function(inst, player, cb)
        if  player and player == self.inst then
            self:OnLoad(_save_data[player.userid])
        end
    end,TheWorld)

    -- 重生（重置用户数据和重生门重生）
    self.inst:ListenForEvent("ms_playerdespawnanddelete", function(inst, player)
        if player and player == self.inst then
            _save_data[player.userid] = self:OnSave()
        end
    end, TheWorld)

    self.inst:ListenForEvent("ms_playerdespawn", function(inst, player, cb)
        if  player and player == self.inst then
            if not notdrop(self,self.inst)  then
                dodrop(self.inst)
            end
        end
    end,TheWorld)

    self.inst:WatchWorldState("cycles", function()
        local days = self.inst.components.age:GetDisplayAgeInDays()

        if self.inst.Network:IsServerAdmin() then
            return
        end

        if days >= tianshu and not self.banned and not self.budiaoluo then
            self.budiaoluo = true
            self.inst.components.talker:Say("恭喜你升级为成员")
            self.inst:PushEvent("mem_vis")
        end
    end)

    self.inst:PushEvent("mem_vis")
end)


function diaoluo:TiSheng(doer)
    if self.inst.Network:IsServerAdmin() then
        return
    end
    self.budiaoluo = true
    self.banned = false
    self.inst.components.talker:Say("恭喜你被提升成为成员")
    self.inst:PushEvent("mem_vis")
    if doer ~= nil and doer.components.talker ~= nil then
        doer.components.talker:Say("成功将"..self.inst.name.."升级为成员")
    end
end

function diaoluo:Ban(doer)
    if self.inst.Network:IsServerAdmin() then
        return
    end
    self.budiaoluo = false
    self.banned = true
    self.inst.components.talker:Say("很遗憾你被降级为了访客")
    self.inst:PushEvent("mem_vis")
    doer.components.talker:Say("成功将"..self.inst.name.."降级为访客")
end

function diaoluo:OnSave()
    return { budiaoluo =  self.budiaoluo, banned = self.banned}
end

function diaoluo:OnLoad(data)
    if data then
        self.budiaoluo = data.budiaoluo
        self.banned = data.banned
        _save_data[self.inst.userid] = nil
    end
end

return diaoluo
