--风铃，小穹，开放级code
--[[
授权级别:开放级
Copyright 2022 [FL]。此产品仅授权在 Steam 和WeGame平台指定账户下，
Steam平台：MySora 模组ID：workshop-1638724235
WeGame平台: 穹の空 模组ID：workshop-2199027653598519351
禁止一切搬运！二次发布！自用！尤其是自用!
禁止一切搬运！二次发布！自用！尤其是自用!
禁止一切搬运！二次发布！自用！尤其是自用!

基于本mod的patch包 补丁包等 在以下情况下被允许：
1，原则上允许patch和补丁，但是请最好和我打声招呼。
2, patch包 补丁包浏览权限 请优先选择成“不公开” 或者 “仅好友可见”
3，禁止修改经验、进食、皮肤、热更相关内容。
4，本人保留要求相关patch、补丁包下架和做出反制的权利 。
5，之后会有详细的说明放置于mod根目录下的 ReadMe.txt文件，会提供更详细的说明和示例。


声明：本MOD所有内容不用于盈利，且拒绝接受捐赠、红包等行为。

对moder:
授权声明：
1,本mod内源码会严格分为'参考级'和'开放级',我会在源码内标明。
其中'参考级'允许作为参考,可以按照我的思路自行编写其他逻辑,但是禁止直接复制粘贴.
'开放级'允许直接复制粘贴后使用,并允许根据自己的需要进行修改,
但是我期望尽量减少修改以保证兼容和后续更新带来的麻烦,如果有功能改动可以和我沟通进行合并。
未标明的文件，默认授权级别为'参考级'。
2,本mod内贴图、动画相关文件禁止挪用,毕竟这是我自己花钱买的.
3,严禁直接修改本mod内文件后二次发布。
4,从本mod内提前的源码请保留版权信息,并且禁止加密、混淆。
]]
-- local Tags = {}
-- local key = modname .. "fixtag" -- 默认用modname 做key 防止冲突

-- function RegTag(tag) -- 必须先注册 主客机一起注册 注册后的tag会被截留
--     Tags[tag] = string.lower(tag)
-- end

-- local function AddTag(inst, stag, ...)
--     if not inst or not stag then return end
--     tag = string.lower(stag)
--     if Tags[tag] then
--         if inst[key].Tags and inst[key].Tags[tag] then
--             inst[key].Tags[tag]:set_local(false)
--             inst[key].Tags[tag]:set(true)
--         end
--     else
--         return inst[key].AddTag(inst, stag, ...)
--     end
-- end

-- local function RemoveTag(inst, stag, ...)
--     if not inst or not stag then return end
--     tag = string.lower(stag)
--     if Tags[tag] then
--         if inst[key].Tags and inst[key].Tags[tag] then
--             inst[key].Tags[tag]:set_local(true)
--             inst[key].Tags[tag]:set(false)
--         end
--     else
--         return inst[key].RemoveTag(inst, stag, ...)
--     end
-- end

-- local function HasTag(inst, stag, ...)
--     if not inst or not stag then return end
--     tag = string.lower(stag)
--     if Tags[tag] and inst[key].Tags and inst[key].Tags[tag] then
--         return inst[key].Tags[tag]:value()
--     else
--         return inst[key].HasTag(inst, stag, ...)
--     end
-- end

-- function FixTag(inst) -- 传入实体 主客机一起调用
--     inst[key] = {
--         AddTag = inst.AddTag,
--         HasTag = inst.HasTag,
--         RemoveTag = inst.RemoveTag,
--         Tags = {}
--     }
--     inst.AddTag = AddTag
--     inst.HasTag = HasTag
--     inst.RemoveTag = RemoveTag
--     for k, v in pairs(Tags) do
--         inst[key].Tags[k] = net_bool(inst.GUID, key .. "." .. k, GUID,
--                                      key .. "." .. k .. "dirty")
--         if inst[key].HasTag(inst, k) then
--             inst[key].RemoveTag(inst, k)
--             inst[key].Tags[k]:set_local(false)
--             inst[key].Tags[k]:set(true)
--         else
--             inst[key].Tags[k]:set(false)
--         end
--     end

-- end

-- AddPlayerPostInit(function(inst) -- 默认只扩展人物的
--     FixTag(inst)
-- end)

-- return {
    -- RegTag = RegTag, -- 用于注册tag   --需要主客机一起调用 注册后的tag会被截留
    -- FixTag = FixTag -- 用来扩展实体的tag槽位
-- }


local tagslist = {
    -- MakePlayerCharacter
    ["player"] = true,
    ["scarytoprey"] = true,
    ["character"] = true,
    ["lightningtarget"] = true,
    [UPGRADETYPES.WATERPLANT.."_upgradeuser"] = true,
    [UPGRADETYPES.MAST.."_upgradeuser"] = true,
    ["usesvegetarianequipment"] = true,

    ["trader"] = true,
    --debuffable (from debuffable component, added to pristine state for optimization
    ["debuffable"] = true,
    -- stageacotr (from stageactor component, added to pristine state for optimization
    ["stageactor"] = true,
    --Sneak these into pristine state for optimization
    ["_health"] = true,
    ["_hunger"] = true,
    ["_sanity"] = true,
    ["_builder"] = true,
    ["_combat"] = true,
    ["_moisture"] = true,
    ["_sheltered"] = true,
    ["_rider"] = true,
    -- wx78
    ["electricdamageimmune"] = true,
    --electricdamageimmune is for combat and not lightning strikes
    --also used in stategraph for not stomping custom light values
    
    ["batteryuser"] = true,          -- from batteryuser component
    ["chessfriend"] = true,
    ["HASHEATER"] = true,            -- from heater component
    ["soulless"] = true,
    ["upgrademoduleowner"] = true,   -- from upgrademoduleowner component
    -- wurt
    ["playermerm"] = true,
    ["merm"] = true,
    ["mermguard"] = true,
    ["mermfluent"] = true,
    ["merm_builder"] = true,
    ["wet"] = true,
    ["stronggrip"] = true,
    -- wortox
    ["playermonster"] = true,
    ["monster"] = true,
    ["soulstealer"] = true,

    ["souleater"] = true,
    -- walter
    ["expertchef"] = true,
    ["pebblemaker"] = true,
    ["pinetreepioneer"] = true,
    ["allergictobees"] = true,
    ["slingshot_sharpshooter"] = true,
    ["efficient_sleeper"] = true,
    ["dogrider"] = true,
    ["nowormholesanityloss"] = true,
    ["storyteller"] = true, -- for storyteller component
        ["quagmire_shopper"] = true,
    -- wanda
    ["clockmaker"] = true,
    ["pocketwatchcaster"] = true,
    ["health_as_oldage"] = true,
    ["slowbuilder"] = true,
    -- warly
    ["masterchef"] = true,
    ["professionalchef"] = true,
    -- wathgrithr
    ["valkyrie"] = true,
    ["battlesinger"] = true,
    ["usesvegetarianequipment"] = true,

        ["quagmire_butcher"] = true,

    -- waxwell
    ["shadowmagic"] = true,
    ["dappereffects"] = true,
    --magician (from magician component, added to pristine state for optimization
    ["magician"] = true,
    --reader (from reader component, added to pristine state for optimization
    ["reader"] = true,
    -- webber
    ["spiderwhisperer"] = true,
    ["dualsoul"] = true,
    [UPGRADETYPES.SPIDER.."_upgradeuser"] = true,

    ["fastpicker"] = true,
    ["quagmire_farmhand"] = true,

    ["bearded"] = true,
    -- wendy
    ["ghostlyfriend"] = true,
    ["elixirbrewer"] = true,
    ["quagmire_grillmaster"] = true,
    -- wes
    ["mime"] = true,
    ["balloonomancer"] = true,

    ["quagmire_cheapskate"] = true,
    -- wickerbottom
    ["insomniac"] = true,
    ["bookbuilder"] = true,
    ["quagmire_foodie"] = true,
    -- willow
    ["pyromaniac"] = true,
    ["bernieowner"] = true,
    
    ["heatresistant"] = true, --less overheat damage

    ["bernie_reviver"] = true,


    -- wilson
    ["quagmire_potmaster"] = true,
    -- winona
    ["handyperson"] = true,
    ["fastbuilder"] = true,
    ["hungrybuilder"] = true,
    ["quagmire_fasthands"] = true,
    -- wolfgang
    ["strongman"] = true,
    ["quagmire_ovenmaster"] = true,
    -- wonkey
    ["wonkey"] = true,
    ["monkey"] = true,
    -- woodie
    ["woodcutter"] = true,
    ["polite"] = true,
    ["werehuman"] = true,

    ["wereness"] = true,
    ["wereplayer"] = true,
    -- newmode == WEREMODES.BEAVER and "beaver" or ("were"..WEREMODE_NAMES[newmode],

    -- wormwood
    ["plantkin"] = true,
    ["self_fertilizable"] = true,
}
----以下代码来着小穹 修改了点(尝试兼容更多mod tag 但是写的很垃圾) 感谢风铃
----加固: 调用栈nil防护 / 移除标签及时清理 / net_string分块限长 / 客机set_local / 引擎搜索兼容
local key = modname .. "fixtag" -- 默认用modname 做key 防止冲突

-- 被截留过的标签登记表(全局)，用于决定引擎搜索是否需要走Lua过滤
local intercepted_tags = {}

-- net_string 引擎长度上限无法从Lua侧确认，按社区常见的255上限保守取200分块同步
local CHUNK_SIZE = 200
local CHUNK_COUNT = 8

local function SyncTags(inst)
    local data = inst[key]
    local tagsstr = json.encode(data.Tags)
    if #tagsstr > CHUNK_SIZE * CHUNK_COUNT then
        -- 超出容量(极端情况)：按完整条目裁剪，避免触发引擎字符串上限
        local slim = {}
        local used = 2
        for t, v in pairs(data.Tags) do
            local piece = json.encode({ [t] = v })
            used = used + #piece - 1
            if used > CHUNK_SIZE * CHUNK_COUNT then
                break
            end
            slim[t] = v
        end
        tagsstr = json.encode(slim)
        print("[CAP moretags] 玩家截留标签过多，同步内容被裁剪: " .. tostring(inst.userid))
    end
    for i = 1, CHUNK_COUNT do
        local chunk = tagsstr:sub((i - 1) * CHUNK_SIZE + 1, i * CHUNK_SIZE)
        if TheWorld.ismastersim then
            data.fixTags[i]:set(chunk)
        else
            data.fixTags[i]:set_local(chunk)
        end
    end
end

local function MergeFromNet(inst)
    local data = inst[key]
    local parts = {}
    for i = 1, CHUNK_COUNT do
        parts[i] = data.fixTags[i]:value()
    end
    local tagsstr = table.concat(parts)
    if tagsstr == "" then
        return
    end
    local ok, tagstb = pcall(json.decode, tagsstr)
    if not ok or type(tagstb) ~= "table" then
        return
    end
    for t, v in pairs(tagstb) do
        if v == 0 then
            data.Tags[t] = nil -- 墓碑值：服务端已移除该标签
        else
            data.Tags[t] = v
            intercepted_tags[t] = true
        end
    end
end

local function AddTag(inst, stag, ...)
    if not inst or not stag then return end
    local data = inst[key]
    local fninfo
    for i = 2, 8 do
        fninfo = debug.getinfo(i)
        if fninfo == nil or fninfo.source ~= "=(tail call)" then
            break
        end
    end
    -- fninfo 可能为 nil(调用栈耗尽)，此时保守走引擎原方法
    local fromworkshop = fninfo ~= nil and fninfo.source ~= nil
        and string.find(fninfo.source, "mods/workshop-", 1, true) ~= nil
    if not tagslist[stag] and (fromworkshop or data.Tags[stag] ~= nil) and not data.HasTag(inst, stag, ...) then
        data.Tags[stag] = 1
        intercepted_tags[stag] = true
        SyncTags(inst)
    else
        return data.AddTag(inst, stag, ...)
    end
end

local function RemoveTag(inst, stag, ...)
    if not inst or not stag then return end
    local data = inst[key]
    if data.Tags[stag] ~= nil then
        data.Tags[stag] = 0 -- 墓碑值，客机据此删除
        SyncTags(inst)
        data.Tags[stag] = nil -- 服务端及时清理，避免JSON无限增长
    end
    if data.HasTag(inst, stag, ...) then
        return data.RemoveTag(inst, stag, ...)
    end
end

local function HasTag(inst, stag, ...)
    if not inst or not stag then return end
    local data = inst[key]
    if data.Tags[stag] == 1 then return true end
    return data.HasTag(inst, stag, ...)
end

local function FixTag(inst) -- 传入实体 主客机一起调用
    if inst == nil or not inst:HasTag("player") then
        return
    end
    if type(inst.AddTag) == "function" then
        local addinfo = debug.getinfo(inst.AddTag)
        if addinfo ~= nil and addinfo.source ~= nil and string.find(addinfo.source, "mods/" .. modname, 1, true) ~= nil then
            return -- 已被本mod包装
        end
    end
    local data = {
        AddTag = inst.AddTag,
        HasTag = inst.HasTag,
        RemoveTag = inst.RemoveTag,
        Tags = {},
        fixTags = {},
    }
    inst[key] = data
    for i = 1, CHUNK_COUNT do
        data.fixTags[i] = net_string(inst.GUID, key .. ".fixtag" .. i, key .. ".fixtag" .. i .. "dirty")
    end
    inst.AddTag = AddTag
    inst.HasTag = HasTag
    inst.RemoveTag = RemoveTag
    if not TheWorld.ismastersim then
        for i = 1, CHUNK_COUNT do
            inst:ListenForEvent(key .. ".fixtag" .. i .. "dirty", function(inst)
                MergeFromNet(inst)
            end)
        end
        -- 初始值兜底：实体反序列化完成后主动合并一次
        inst:DoTaskInTime(0, function(inst)
            if inst:IsValid() then
                MergeFromNet(inst)
            end
        end)
    end
end

-- 引擎搜索兼容：查询涉及被截留标签时走Lua过滤(玩家HasTag已包装)，否则原样走引擎(零额外开销)
local simindex = getmetatable(TheSim).__index
local oldFindEntities = simindex["FindEntities"]
local oldCountEntities = simindex["CountEntities"]

local function QueryIntercepted(mustTags, cantTags, oneOfTags)
    for _, tags in ipairs({ mustTags, cantTags, oneOfTags }) do
        if type(tags) == "table" then
            for _, t in ipairs(tags) do
                if intercepted_tags[t] then
                    return true
                end
            end
        end
    end
    return false
end

local function MatchTags(v, mustTags, cantTags, oneOfTags)
    if mustTags ~= nil then
        for _, t in ipairs(mustTags) do
            if not v:HasTag(t) then
                return false
            end
        end
    end
    if cantTags ~= nil then
        for _, t in ipairs(cantTags) do
            if v:HasTag(t) then
                return false
            end
        end
    end
    if oneOfTags ~= nil then
        local found = false
        for _, t in ipairs(oneOfTags) do
            if v:HasTag(t) then
                found = true
                break
            end
        end
        if not found then
            return false
        end
    end
    return true
end

simindex["FindEntities"] = function(self, x, y, z, radius, mustTags, cantTags, oneOfTags)
    if not QueryIntercepted(mustTags, cantTags, oneOfTags) then
        return oldFindEntities(self, x, y, z, radius, mustTags, cantTags, oneOfTags)
    end
    local ents = {}
    for _, v in ipairs(oldFindEntities(self, x, y, z, radius)) do
        if MatchTags(v, mustTags, cantTags, oneOfTags) then
            table.insert(ents, v)
        end
    end
    return ents
end

simindex["CountEntities"] = function(self, x, y, z, radius, mustTags, cantTags, oneOfTags)
    if not QueryIntercepted(mustTags, cantTags, oneOfTags) then
        return oldCountEntities(self, x, y, z, radius, mustTags, cantTags, oneOfTags)
    end
    local n = 0
    for _, v in ipairs(oldFindEntities(self, x, y, z, radius)) do
        if MatchTags(v, mustTags, cantTags, oneOfTags) then
            n = n + 1
        end
    end
    return n
end

local upvaluehelper = require "utils/upvaluehelp_cap"
local runmodfn = upvaluehelper.Get(ModManager.GetPostInitFns,"runmodfn")
if runmodfn then
    local old_GetPostInitFns = ModManager.GetPostInitFns

    ModManager.GetPostInitFns = function(self, type, id, ...)
        if type == "PrefabPostInitAny" then
            local mod = self:GetMod(modname)
            local retfns = old_GetPostInitFns(self, type, id, ...)
            table.insert(retfns, 1, runmodfn(FixTag, mod, id and type..": "..id or type))
            return retfns
        end
        return old_GetPostInitFns(self, type, id, ...)
    end
end