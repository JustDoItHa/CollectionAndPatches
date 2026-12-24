GLOBAL.setmetatable(
        env,
        {
            __index = function(t, k)
                return GLOBAL.rawget(GLOBAL, k)
            end
        }
)

local _G = GLOBAL

-- 管理员旁路：cheat_admin_for_character 开启时，服务端进程保留完整角色列表
-- （主机/管理员客户端可选被禁角色，服务端生成校验不收紧）；
-- 纯客户端按自身管理员身份决定是否本地应用禁用。
-- 注意：此模式下禁用仅对客户端UI生效，修改过的客户端可绕过（原模块设计取舍）。
if GetModConfigData("cheat_admin_for_character") then
    if _G.TheNet and _G.TheNet:GetIsServer() then
        return
    end
    if _G.TheNet and (_G.TheNet:GetIsClient() and _G.TheNet:GetIsServerAdmin()) then
        return
    end
end

-- 当前可选的原版角色（动态取自游戏全局表，不再硬编码18人）：
-- 排除隐藏无缝换人角色（wonkey 等，SEAMLESSSWAP_CHARACTERLIST）与已被其他模组禁用的角色
-- （RemoveDefaultCharacter 实际是写入 MODCHARACTEREXCEPTIONS_DST 例外表，不改 DST_CHARACTERLIST 本体）
local function GetSelectableDefaults()
    local list = {}
    for _, name in ipairs(_G.DST_CHARACTERLIST) do
        if not table.contains(_G.SEAMLESSSWAP_CHARACTERLIST, name)
                and not table.contains(_G.MODCHARACTEREXCEPTIONS_DST, name) then
            list[#list + 1] = name
        end
    end
    return list
end

-- 禁用配置了的mod角色：单遍集合判定+倒序移除，保持剩余角色相对顺序
local banned_mod = {}
for _, name in ipairs(_G.MODCHARACTERLIST) do
    if GetModConfigData(name) then
        banned_mod[name] = true
    end
end
for i = #_G.MODCHARACTERLIST, 1, -1 do
    local name = _G.MODCHARACTERLIST[i]
    if banned_mod[name] then
        print("MOD人物禁用:", name)
        table.remove(_G.MODCHARACTERLIST, i)
    end
end

local selectable_defaults = GetSelectableDefaults()
local m_list_num = #_G.MODCHARACTERLIST
-- 可选总数 = 剩余mod角色 + 实际可选原版角色（其他模组已禁用的不再计入，避免计数虚高导致禁空）
local c_num_choose = m_list_num + #selectable_defaults

local allclosure = GetModConfigData("allclosure") == true
if allclosure then
    -- 禁用全部原版角色；若无任何mod角色剩余则保留一个兜底（优先wilson）
    local keep = nil
    if m_list_num == 0 and #selectable_defaults > 0 then
        keep = table.contains(selectable_defaults, "wilson") and "wilson" or selectable_defaults[#selectable_defaults]
    end
    for _, name in ipairs(selectable_defaults) do
        if name ~= keep then
            RemoveDefaultCharacter(name)
        end
    end
else
    -- 按配置逐个禁用；wilson 放最后处理，且仅剩一个可选角色时停手，
    -- 保证选人界面永远不会被禁空（服务端校验也会回退到首个合法角色）
    local ordered = {}
    for _, name in ipairs(selectable_defaults) do
        if name ~= "wilson" then
            ordered[#ordered + 1] = name
        end
    end
    if table.contains(selectable_defaults, "wilson") then
        ordered[#ordered + 1] = "wilson"
    end
    for _, name in ipairs(ordered) do
        if GetModConfigData(name) and c_num_choose > 1 then
            c_num_choose = c_num_choose - 1
            RemoveDefaultCharacter(name)
        end
    end
end
