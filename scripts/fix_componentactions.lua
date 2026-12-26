local upvaluehelper = require "utils/upvaluehelp_cap"

-- 组件动作表不同步容错（对照 build 768999 scripts/componentactions.lua）
-- 原因：服务器 mod 若只在服务端调用 AddComponentAction，客机 MOD_ACTION_COMPONENT_IDS 中就没有该 mod 的条目；
-- 但网络同步仍会把该 mod 的 modactioncomponents 写入实体的 self.modactioncomponents，
-- 原版 CheckModComponentIds 在表缺失时返回 nil，UnregisterComponentActions/HasActionComponent 直接索引 nil 崩溃
-- （componentactions.lua:3231 / 3314），CollectActions/IsActionValid 则反复打印大段 ModComponentWarning 刷屏。
-- 修复：调用相关方法前，剔除本机动作定义里不存在的 modname 条目（只清理本地解码缓存，不动 actionreplica 网络变量）。

local function GetComponentActionsUpvalue(name)
    local funcs = {
        EntityScript.RegisterComponentActions,
        EntityScript.UnregisterComponentActions,
        EntityScript.HasActionComponent,
        EntityScript.CollectActions,
        EntityScript.IsActionValid,
    }
    for _, fn in ipairs(funcs) do
        if type(fn) == "function" then
            local upvalue = upvaluehelper.Get(fn, name, "scripts/componentactions.lua")
            if type(upvalue) == "table" then
                return upvalue
            end
        end
    end
end

-- AddComponentAction 中 MOD_ACTION_COMPONENT_IDS 与 MOD_COMPONENT_ACTIONS 同时创建，键集合一致，取到任意一张表即可
local known_mod_actions = GetComponentActionsUpvalue("MOD_ACTION_COMPONENT_IDS")
    or GetComponentActionsUpvalue("MOD_COMPONENT_ACTIONS")

if known_mod_actions ~= nil then
    local reported_mods = {}

    local function ClearUnknownModActions(inst)
        local modactioncomponents = inst.modactioncomponents
        if type(modactioncomponents) ~= "table" then
            return
        end
        for modname in pairs(modactioncomponents) do
            if known_mod_actions[modname] == nil then
                modactioncomponents[modname] = nil
                if not reported_mods[modname] then
                    reported_mods[modname] = true
                    print("[fix_componentactions] 忽略客机未注册动作定义的mod: "..tostring(modname))
                end
            end
        end
    end

    local function HookMethod(method_name)
        local old_method = EntityScript[method_name]
        if type(old_method) ~= "function" then
            return
        end
        EntityScript[method_name] = function(self, ...)
            ClearUnknownModActions(self)
            return old_method(self, ...)
        end
    end

    HookMethod("UnregisterComponentActions")
    HookMethod("HasActionComponent")
    HookMethod("CollectActions")
    HookMethod("IsActionValid")
else
    print("[fix_componentactions] 未能获取 MOD_ACTION_COMPONENT_IDS，跳过组件动作表容错补丁")
end
