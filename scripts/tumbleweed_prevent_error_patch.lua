if TUNING.CAP_TUMBLEWEED_PREVENT_ERROR_PATCH_LOADED then
    return
end
TUNING.CAP_TUMBLEWEED_PREVENT_ERROR_PATCH_LOADED = true

local function TumbleweedPostinit(inst)
    if inst.loot == nil or IsTableEmpty(inst.loot) then
        inst.loot = {}
    end
    if inst.lootaggro == nil then
        inst.lootaggro = {}
    end
end

AddPrefabPostInit("tumbleweed", TumbleweedPostinit)

--防止自动化/分身类 mod（如 ccs_mirror）用没有 userid 的实体采集风滚草时，
--firstpickersave:DoFirst(userid) 以 nil 作为表索引报 table index is nil
AddComponentPostInit("firstpickersave", function(self)
    local old_Isfirst = self.Isfirst
    if old_Isfirst ~= nil then
        function self:Isfirst(userid, ...)
            if userid == nil then
                --视为已记录过首次，走普通掉落，避免每次都触发首次开启的幸运奖励
                return 1
            end
            return old_Isfirst(self, userid, ...)
        end
    end

    local old_DoFirst = self.DoFirst
    if old_DoFirst ~= nil then
        function self:DoFirst(userid, ...)
            if userid == nil then
                return
            end
            return old_DoFirst(self, userid, ...)
        end
    end
end)
