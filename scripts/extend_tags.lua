-- 对玩家标签的处理

-- 实现四步处理：
-- 1. 定义一个标签表tags存储标签
-- 2. 覆盖entityscript文件中标签相关方法
-- 3. 覆盖FindEntities
-- 4. 解决可装备组件的限制标签和可放置组件的限制标签的判断问题

-- 对于能力勋章扩展标签（风铃草写的那个）的兼容：
-- 调低优先级，让该mod晚于勋章加载，或者检测到勋章启用就不要再扩展标签了

--- 有些标签延迟一帧设置会有些问题，这里让原版经常设置的标签继续调用原方法
local EXCLUDE_TAGS = {
    moving = true,
    busy = true,
    idle = true,
    autopredict = true,
    pausepredict = true,
    attack = true,
    doing = true,
    notarget = true,
    spawnprotection = true
}

---函数装饰器，增强原有函数的时候可以使用
---@param beforeFn function|nil 先于fn执行，参数为fn参数，返回三个值：新返回值表、是否跳过旧函数执行，旧函数执行参数（要求是表，会用unpack解开）
---@param afterFn function|nil 晚于fn执行，第一个参数为前面执行后的返回值表，后续为fn的参数，返回值作为最终返回值（要求是表或nil，会用unpack解开）
---@param isUseBeforeReturn boolean|nil 在没有afterFn却有beforeFn的时候，是否采用beforeFn的返回值作为最终返回值，默认以原函数的返回值作为最终返回值
local function FnDecorator(obj, key, beforeFn, afterFn, isUseBeforeReturn)
    assert(type(obj) == "table")
    assert(beforeFn == nil or type(beforeFn) == "function", "beforeFn must be nil or a function")
    assert(afterFn == nil or type(afterFn) == "function", "afterFn must be nil or a function")

    local oldVal = obj[key]

    obj[key] = function(...)
        local retTab, isSkipOld, newParam, r
        if beforeFn then
            retTab, isSkipOld, newParam = beforeFn(...)
        end

        if type(oldVal) == "function" and not isSkipOld then
            if newParam ~= nil then
                r = { oldVal(unpack(newParam)) }
            else
                r = { oldVal(...) }
            end
            if not isUseBeforeReturn then
                retTab = r
            end
        end

        if afterFn then
            retTab = afterFn(retTab, ...)
        end

        if retTab == nil then
            return nil
        end
        return unpack(retTab)
    end
end

local KEY = "ttt" --key值

-- 被截留过的标签登记表(全局)，用于决定引擎搜索是否需要走Lua过滤
local diverted_tags = {}

local function UpdateTag(inst)
    inst[KEY .. "_tagUpdateTask"] = nil
    local data = inst[KEY .. "_tagData"]
    if data == nil then
        return
    end
    if next(data.cache) then
        -- print("推送", inst, json.encode(data.cache))
        data.tag_dirty:set(json.encode(data.cache)) --先不判断长度，如果长度溢出了再做缓冲处理
        data.cache = {}
    end
    if data.disablesleep then
        data.disablesleep = nil
        inst.entity:SetCanSleep(true)
    end
end

local function OnTagDirty(inst)
    local data = inst[KEY .. "_tagData"]
    local ok, tags = pcall(json.decode, data.tag_dirty:value())
    if not ok or type(tags) ~= "table" then
        return
    end
    -- print("处理", inst, data.tag_dirty:value())
    for tag, enable in pairs(tags) do
        data.tags[tag] = enable or nil
        if enable then
            diverted_tags[tag] = true
        end
    end
end

local function TagNeedUpdate(inst)
    if TheWorld.ismastersim then
        --如果该单位在休眠，则本地不会立刻调用监听回调，只会在进入加载范围后才进行，不过正常玩家用不到这一步，只有直接生成的玩家的对象才需要
        if inst:IsAsleep() then
            inst.entity:SetCanSleep(false)
            local data = inst[KEY .. "_tagData"]
            if data ~= nil then
                data.disablesleep = true
            end
        end

        local k = KEY .. "_tagUpdateTask"
        if not inst[k] then
            --本来写成0，但是加载时前后两帧推送的数据在客机还是只收最后一次的，这里延长推送时间，希望解决这个问题
            inst[k] = inst:DoTaskInTime(FRAMES * 2, UpdateTag)
        end
    end
end

local function AddTagBefore(inst, tag)
    tag = string.lower(tag)
    if EXCLUDE_TAGS[tag]              --不应该延迟
        or string.find(tag, "_") == 1 --主要用于组件副件的标签，跳过是因为好像和insight冲突
    then
        return
    end

    local data = inst[KEY .. "_tagData"]
    if not data.tags[tag] then --没有时才更新
        data.tags[tag] = true
        data.cache[tag] = true --缓存
        diverted_tags[tag] = true
        TagNeedUpdate(inst)
    end
    return nil, true
end

local function RemoveTagBefore(inst, tag)
    tag = string.lower(tag)
    local data = inst[KEY .. "_tagData"]
    if data.tags[tag] then
        data.tags[tag] = nil
        data.cache[tag] = false
        TagNeedUpdate(inst)
    end
end

local function AddOrRemoveTag(inst, tag, condition)
    if condition then
        inst:AddTag(tag)
    else
        inst:RemoveTag(tag)
    end
end

local function HasTagBefore(inst, tag)
    -- 与 AddTagBefore 的小写存储保持一致；引擎回落仍用原始大小写
    return { true }, inst[KEY .. "_tagData"].tags[string.lower(tag)]
end

local function HasTagsBefore(inst, ...)
    local tags = select(1, ...)
    local t = {}
    for _, v in ipairs(type(tags) == "table" and tags or { ... }) do
        if not inst:HasTag(v) then
            table.insert(t, v)
        end
    end

    if #t <= 0 then
        return { true }, true
    end

    return nil, false, { inst, t }
end

local function HasOneOfTagsBefore(inst, ...)
    local tags = select(1, ...)
    for _, v in ipairs(type(tags) == "table" and tags or { ... }) do
        if inst:HasTag(v) then
            return { true }, true
        end
    end
end

AddPlayerPostInit(function(inst)
    inst[KEY .. "_tagData"] = {
        tags = {},                                                                                --自己记录的标签
        tag_dirty = net_string(inst.GUID, "player." .. KEY .. "_tag_dirty", KEY .. "_tag_dirty"), --用来主客机标签同步
        cache = {},                                                                               --缓存，存储需要同步的数据
    }

    if not TheNet:IsDedicated() then
        inst:ListenForEvent(KEY .. "_tag_dirty", OnTagDirty) --只有客机需要监听
    end

    FnDecorator(inst, "AddTag", AddTagBefore)
    FnDecorator(inst, "RemoveTag", RemoveTagBefore)
    inst.AddOrRemoveTag = AddOrRemoveTag
    FnDecorator(inst, "HasTag", HasTagBefore)
    FnDecorator(inst, "HasTags", HasTagsBefore)
    inst.HasAllTags = inst.HasTags
    FnDecorator(inst, "HasOneOfTags", HasOneOfTagsBefore)
    inst.HasAnyTag = inst.HasOneOfTags
end)

----------------------------------------------------------------------------------------------------

-- 引擎搜索兼容：查询涉及被截留标签时走Lua过滤(玩家HasTag已装饰)，否则原样走引擎(零额外开销)
local simindex = getmetatable(TheSim).__index
local oldFindEntities = simindex["FindEntities"]
local oldCountEntities = simindex["CountEntities"]

local function QueryDiverted(mustTags, cantTags, oneOfTags)
    for _, tags in ipairs({ mustTags, cantTags, oneOfTags }) do
        if type(tags) == "table" then
            for _, t in ipairs(tags) do
                if diverted_tags[string.lower(t)] then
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
    if not QueryDiverted(mustTags, cantTags, oneOfTags) then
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
    if not QueryDiverted(mustTags, cantTags, oneOfTags) then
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

----------------------------------------------------------------------------------------------------

AddPrefabPostInit("inventoryitem_classified", function(inst)
    --新增一个网络变量来记录标签的字符串值
    inst[KEY .. "equiprestrictedtag"] = net_string(inst.GUID, "equippable." .. KEY .. "restrictedtag")
    inst[KEY .. "deployrestrictedtag"] = net_string(inst.GUID, "deployable." .. KEY .. "restrictedtag")
end)

AddClassPostConstruct("components/inventoryitem_replica", function(self)
    FnDecorator(self, "SetEquipRestrictedTag", function(self, restrictedtag)
        local var = self.classified[KEY .. "equiprestrictedtag"]
        if TheWorld.ismastersim then
            var:set(restrictedtag or "")
        else
            var:set_local(restrictedtag or "")
        end
    end)

    -- 修复: 原来误写成 SetEquipRestrictedTag，导致 SetDeployRestrictedTag 从未被装饰，纯放置物品的限制标签被绕过
    FnDecorator(self, "SetDeployRestrictedTag", function(self, restrictedtag)
        local var = self.classified[KEY .. "deployrestrictedtag"]
        if TheWorld.ismastersim then
            var:set(restrictedtag or "")
        else
            var:set_local(restrictedtag or "")
        end
    end)

    -- 构造期原版设置发生在装饰之前，这里用组件当前值补写一次字符串网络变量
    if TheWorld.ismastersim then
        if self.inst.components.equippable ~= nil then
            self:SetEquipRestrictedTag(self.inst.components.equippable.restrictedtag)
        end
        if self.inst.components.deployable ~= nil then
            self:SetDeployRestrictedTag(self.inst.components.deployable.restrictedtag)
        end
    end

    --- 把原来的散列值替换成字符串；服务端直接读组件字段(与原版一致)，客机读字符串网络变量
    function self:GetEquipRestrictedTag()
        if self.inst.components.equippable ~= nil then
            local tag = self.inst.components.equippable.restrictedtag
            return tag and tag:len() > 0 and tag or nil
        end
        -- ###
        return self.classified ~= nil
            and self.classified[KEY .. "equiprestrictedtag"]:value() ~= ""
            and self.classified[KEY .. "equiprestrictedtag"]:value()
            or nil
    end

    function self:IsDeployable(deployer)
        if self.inst.components.deployable ~= nil then
            return self.inst.components.deployable:IsDeployable(deployer)
        elseif self.classified == nil or self.classified.deploymode:value() == DEPLOYMODE.NONE then
            return false
        end
        -- ###
        local restrictedtag = self.classified[KEY .. "deployrestrictedtag"]:value()
        if restrictedtag and restrictedtag ~= "" and not (deployer and deployer:HasTag(restrictedtag)) then
            return false
        elseif deployer then
            local rider = deployer.replica.rider
            if rider and rider:IsRiding() then
                --can only deploy tossables while mounted
                return self.inst:HasTag("complexprojectile")
            end
            local inventory = deployer.replica.inventory
            if inventory and inventory:IsFloaterHeld() then
                --can only deploy boats while floating
                return self.inst:HasTag("boatbuilder")
            end
        end
        return true
    end
end)
