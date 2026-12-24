-- 小穹mod绑定物品权限兼容
-- 风铃花(sora_flh)/风铃草(sora_fl)等带有 sorabind 组件的物品，
-- 其真正主人是绑定玩家，而不是打包/放置它的玩家。
-- 别人打包后再放置时，权限系统若按放置者记主人，绑定玩家反而采不了自己的花。
-- 这里提供统一的绑定主人判定，供 protector 与 hexie 两个后端共用。

-- 记录 Bind 时的 userid，便于绑定玩家离线时也能取到
AddComponentPostInit("sorabind", function(self)
    local oldBind = self.Bind
    if type(oldBind) == "function" then
        self.Bind = function(self, userid, ...)
            if type(userid) == "string" and userid ~= "" then
                self.inst._cap_sora_bind_userid = userid
            end
            return oldBind(self, userid, ...)
        end
    end
end)

-- 获取绑定物品的绑定玩家userid，非绑定物品返回nil
function GetSoraBindUserId(inst)
    if inst == nil or inst.components == nil or inst.components.sorabind == nil then
        return nil
    end
    -- Bind 时记录过的id
    if type(inst._cap_sora_bind_userid) == "string" and inst._cap_sora_bind_userid ~= "" then
        return inst._cap_sora_bind_userid
    end
    -- sorabind 组件内常见的userid存储字段
    local bind = inst.components.sorabind
    for _, key in ipairs({ "userid", "binduserid", "bind_userid", "ownerid" }) do
        local v = bind[key]
        if type(v) == "string" and v ~= "" then
            return v
        end
    end
    -- 绑定后实体会带有绑定玩家userid的tag，将在线玩家逐个比对
    for _, player in ipairs(GLOBAL.AllPlayers) do
        if player.userid ~= nil and inst:HasTag(player.userid) then
            return player.userid
        end
    end
    return nil
end

-- 判断执行者是否为绑定物品的绑定玩家
function IsSoraBindOwner(inst, doer)
    if inst == nil or doer == nil or doer.userid == nil then
        return false
    end
    if inst.components == nil or inst.components.sorabind == nil then
        return false
    end
    if inst:HasTag(doer.userid) then
        return true
    end
    return GetSoraBindUserId(inst) == doer.userid
end