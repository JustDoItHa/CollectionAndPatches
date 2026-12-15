GLOBAL.setmetatable(
        env,
        {
            __index = function(t, k)
                return GLOBAL.rawget(GLOBAL, k)
            end
        }
)

local _G = GLOBAL

--如果是管理员，则不执行本mod
if GetModConfigData("cheat_admin_for_character") then
    if _G.TheNet and _G.TheNet:GetIsServer() then
        return
    end
    if _G.TheNet and (_G.TheNet:GetIsClient() and _G.TheNet:GetIsServerAdmin()) then
        return
    end

    --if not(_G.TheNet and ((_G.TheNet:GetIsServer() and _G.TheNet:GetServerIsDedicated()) or (_G.TheNet:GetIsClient() and not _G.TheNet:GetIsServerAdmin()))) then
    --    return
    --end
end

--总
local MODLIST = {}
--禁用角色组
local NOTMODCHARA = {}

for k, character in pairs(_G.MODCHARACTERLIST) do
    --遍历角色列表
    print("MOD人物组:", character)
    table.insert(MODLIST, character)
end

--循环总MOD人物组，插入需要禁用的MOD人物
for i, v in ipairs(MODLIST) do
    if GetModConfigData(v) ~= nil and GetModConfigData(v) then
        print("MOD人物禁用:", v)
        table.insert(NOTMODCHARA, v)
    end
end

--自定义角色禁用循环
for i, v in pairs(NOTMODCHARA) do
    --遍历要移除的角色列表
    for k, character in pairs(_G.MODCHARACTERLIST) do
        --遍历角色列表
        if character == v then
            table.remove(_G.MODCHARACTERLIST, k) --移除角色
            break
        end
    end
end
local m_list = _G.MODCHARACTERLIST
local m_list_num = #m_list
local d_list_num = 18

-- 全部禁用时的默认角色列表，wilson 单独作为最后一个候选
local DEFAULT_CHARACTERS = {
    "wilson",
    "willow",
    "wolfgang",
    "wendy",
    "wx78",
    "wickerbottom",
    "woodie",
    "wes",
    "waxwell",
    "wathgrithr",
    "webber",
    "winona",
    "warly",
    "wortox",
    "wormwood",
    "wurt",
    "walter",
    "wanda",
}

local function RemoveDefaultCharacters(start_index)
    for i = start_index, #DEFAULT_CHARACTERS do
        RemoveDefaultCharacter(DEFAULT_CHARACTERS[i])
    end
end

local allclosure = GetModConfigData("allclosure")
if allclosure == true then
    if m_list_num > 0 then
        RemoveDefaultCharacters(1)
        d_list_num = 1
    else
        RemoveDefaultCharacters(2)
        d_list_num = 0
    end
end

local c_num_choose = m_list_num + d_list_num

-- 威尔逊放最后 无人物可选时候选威尔逊
local CLOSURE_CHARACTERS = {
    "willow",
    "wolfgang",
    "wendy",
    "wx78",
    "wickerbottom",
    "woodie",
    "wes",
    "waxwell",
    "wathgrithr",
    "webber",
    "winona",
    "warly",
    "wortox",
    "wormwood",
    "wurt",
    "walter",
    "wanda",
    "wilson",
}

for _, name in ipairs(CLOSURE_CHARACTERS) do
    local closure = GetModConfigData(name)
    if allclosure == false and closure == true and c_num_choose > 1 then
        c_num_choose = c_num_choose - 1
        RemoveDefaultCharacter(name)
    end
end
