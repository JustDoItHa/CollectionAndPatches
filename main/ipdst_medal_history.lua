----
--- 能力勋章“女武神的考验”完整历史记录
---
--- 显示适配在 SimPostInit 检测到能力勋章后才按需载入，但 prefab postinit
--- 必须提前登记，所以只把这一小段钩子留在启动阶段。能力勋章未启用时对应
--- prefab 不会生成，本文件除一条注册记录外没有运行时开销。
----

local HISTORY_FIELD = "_ipdst_valkyrie_history"
local HISTORY_SAVE = "ipdst_valkyrie_history_v1"

local function RestoreHistory(inst, saved)
    local list, seen = {}, {}
    if type(saved) == "table" then
        for _, prefab in ipairs(saved) do
            if type(prefab) == "string" and prefab ~= "" and not seen[prefab] then
                seen[prefab] = true
                table.insert(list, prefab)
            end
        end
    end
    --旧存档没有本名单，只能可靠恢复原模组本来就保存的上一个目标。
    if type(inst.lasttarget) == "string" and inst.lasttarget ~= "" and not seen[inst.lasttarget] then
        seen[inst.lasttarget] = true
        table.insert(list, inst.lasttarget)
    end
    inst[HISTORY_FIELD] = list
end

local function RecordTarget(inst, prefab)
    if type(prefab) ~= "string" or prefab == "" then return end
    local list = inst[HISTORY_FIELD]
    if type(list) ~= "table" then
        RestoreHistory(inst, list)
        list = inst[HISTORY_FIELD]
    end
    --考验总耐久只有 20，线性去重比给每枚勋章常驻第二张哈希表更省内存。
    for _, recorded in ipairs(list) do
        if recorded == prefab then return end
    end
    table.insert(list, prefab)
end

local function TrackHistory(inst)
    if inst._ipdst_valkyrie_history_hooked then return end
    inst._ipdst_valkyrie_history_hooked = true
    RestoreHistory(inst)

    local old_killed = inst.medalKilled
    if type(old_killed) == "function" then
        inst.medalKilled = function(owner, data)
            local before = inst.lasttarget
            old_killed(owner, data)
            local victim = data ~= nil and data.victim or nil
            local prefab = victim ~= nil and victim.prefab or nil
            if prefab ~= nil and prefab ~= before and inst.lasttarget == prefab then
                RecordTarget(inst, prefab)
            end
        end
    end

    local old_save = inst.OnSave
    inst.OnSave = function(self, data)
        local result = old_save ~= nil and old_save(self, data) or nil
        local list = self[HISTORY_FIELD]
        if type(data) == "table" and type(list) == "table" and #list > 0 then
            local copy = {}
            for i, prefab in ipairs(list) do copy[i] = prefab end
            data[HISTORY_SAVE] = copy
        end
        return result
    end

    local old_load = inst.OnLoad
    inst.OnLoad = function(self, data)
        if old_load ~= nil then old_load(self, data) end
        RestoreHistory(self, type(data) == "table" and data[HISTORY_SAVE] or nil)
    end
end

AddPrefabPostInit("valkyrie_test_certificate", TrackHistory)
