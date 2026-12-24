GLOBAL.setmetatable(env, { __index = function(t, k)
    return GLOBAL.rawget(GLOBAL, k)
end })
----------------------------------------------------------------------------------------尝试 解决玩家 跳世界 后 目标世界未保存 崩溃后 玩家丢档问题

-- 安全读取并解析 session/<session>/userdata，失败时回调空表
local function LoadUserData(userdata_path, callback)
    TheSim:GetPersistentString(userdata_path, function(get, user_table)
        local user = {}
        if get and user_table then
            local status, parsed = RunInSandbox(user_table)
            if status and parsed ~= nil and GetTableSize(parsed) > 0 then
                user = parsed
            end
        end
        callback(user)
    end)
end

AddShardModRPCHandler("null_migration", "session", function(shard_id, userid)
    TheWorld:DoTaskInTime(5, function()
        if TheWorld == nil or TheWorld.meta == nil or userid == nil then
            return
        end
        local sessid = TheWorld.meta.session_identifier
        local user_session = TheNet:GetUserSessionFile(sessid, userid)
        if user_session == nil then
            return
        end
        local start = string.find(user_session, "/", -15)
        if start == nil then
            return
        end
        local numstr = string.sub(user_session, start + 1, #user_session)
        local num = tonumber(numstr)
        if num == nil then
            return
        end
        if num == TheNet:GetCurrentSnapshot() and num - 1 > 1 then
            TheNet:DeserializeUserSession(user_session, function(success, str)
                if success and str ~= nil and #str > 0 then
                    TheSim:SetPersistentString(string.sub(user_session, 1, start) .. string.format("%0" .. #numstr .. "d", num - 1), str, false)
                    local userdata_path = "session/" .. sessid .. "/userdata"
                    LoadUserData(userdata_path, function(user)
                        if type(user[num - 1]) ~= "table" then
                            user[num - 1] = {}
                        end
                        table.insert(user[num - 1], userid)
                        TheSim:SetPersistentString(userdata_path, DataDumper(user, nil, true), false)
                    end)
                end
            end)
        end
    end)
end)

local old_StartMigration = TheShard.StartMigration
getmetatable(TheShard).__index["StartMigration"] = function(self, userid, worldid, ...)
    old_StartMigration(self, userid, worldid, ...)
    SendModRPCToShard(GetShardModRPC("null_migration", "session"), worldid, userid)
end

local old_TruncateSnapshots = TheNet.TruncateSnapshots
getmetatable(TheNet).__index["TruncateSnapshots"] = function(self, ...)
    old_TruncateSnapshots(self, ...)
    if TheWorld == nil or TheWorld.meta == nil then
        return
    end
    local sessid = TheWorld.meta.session_identifier
    local userdata_path = "session/" .. sessid .. "/userdata"
    LoadUserData(userdata_path, function(user)
        local snapshot = TheNet:GetCurrentSnapshot()
        if type(user[snapshot]) == "table" then
            for _, v in pairs(user[snapshot]) do
                local user_session_inner = TheNet:GetUserSessionFile(sessid, v)
                if user_session_inner ~= nil then
                    TheNet:DeserializeUserSession(user_session_inner, function(success, str)
                        if success and str ~= nil and #str > 0 and string.find(str, "KLEI") ~= nil and string.find(str, "KLEI") < 10 then
                            print("fix :" .. user_session_inner)
                            TheSim:GetPersistentString(user_session_inner, function(get, user_datastr)
                                if get and user_datastr then
                                    local status, user_data = RunInSandbox(user_datastr)
                                    if status and user_data ~= nil and GetTableSize(user_data) > 0 and user_data.prefab then
                                        TheNet:SerializeUserSession(v, user_datastr, false, nil, DataDumper({ character = user_data.prefab }, nil, BRANCH ~= "dev"))
                                        print("fix :2" .. user_session_inner)
                                    end
                                end
                            end)
                        end
                    end)
                end
            end
        end
        print("-----fixuser_session:" .. tostring(TheNet:GetCurrentSnapshot()))
        dumptable(user)
    end)
end)
