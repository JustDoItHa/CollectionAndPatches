-- change_modsettings：游戏内实时修改模组设置
-- 通过 /showme 或服务器指令页面打开客户端配置，应用后立即生效

local TheNet = _G.TheNet
local CLIENT_SIDE = TheNet:GetIsClient() or (TheNet:GetIsServer() and not TheNet:IsDedicated())

local function printinvalid(rpcname, player)
    print(string.format("Invalid %s RPC from (%s) %s", rpcname, player.userid or "", player.name or ""))
    _G.TheWorld:PushEvent("invalidrpc", { player = player, rpcname = rpcname })
end

---@param client_config table
---@param server_config table
---@param deps table 由 modmain.lua 注入的本地语言和高亮更新函数
return function(client_config, server_config, deps)
    local function SendPlayerConfig()
        SendModRPCToServer(MOD_RPC.ShowMe.SendConfig, _G.ZipAndEncodeString(client_config))
    end

    --- 应用配置屏幕提交的客户端配置：覆盖内存配置表与本地效果，并同步给服务器
    ---@param keyed_settings table {配置名 = 新值}，来自配置屏幕“应用”时提交的数据
    local function ApplyLiveConfig(keyed_settings)
        if type(keyed_settings) ~= "table" then
            return
        end

        for config_name in pairs(client_config) do
            local new_value = keyed_settings[config_name]
            if new_value ~= nil then
                client_config[config_name] = new_value
            end
        end

        deps.RefreshChests()
        if keyed_settings.language ~= nil then
            deps.SetupLanguage(client_config.language)
        end

        if CLIENT_SIDE and _G.ThePlayer ~= nil then
            SendPlayerConfig()
        end
    end

    -- 移除不支持实时修改的配置项
    local function PushConfigScreenOnlyLive(construct_fn)
        local screen = construct_fn()
        if not screen then return end

        -- 只筛选屏幕自身的选项快照，不改动 KnownModIndex 的共享配置
        local live_options = {}
        for _, option in ipairs(screen.config or {}) do
            if option.live_config then
                live_options[option.name] = true
            end
        end

        -- 标记保留项：live_config 项及其前面的分隔行
        local keep, pending_headers = {}, {}
        for index, option in ipairs(screen.options) do
            if option.name == nil or option.name == "" then
                table.insert(pending_headers, index)
            else
                if live_options[option.name] then
                    keep[index] = true
                    for _, header_index in ipairs(pending_headers) do
                        keep[header_index] = true
                    end
                end
                pending_headers = {}
            end
        end
        for index = #screen.options, 1, -1 do
            if keep[index] then
                local option = screen.options[index]
                local value = client_config[option.name]
                if value ~= nil then
                    option.value = value
                    if screen.optionwidgets then
                        screen.optionwidgets[index].initial_value = value
                        screen.optionwidgets[index].selected_value = value
                    else
                        option.initial_value = value
                    end
                end
            else
                table.remove(screen.options, index)
                if screen.optionwidgets then
                    table.remove(screen.optionwidgets, index)
                end
            end
        end

        -- 原版列表使用独立的行数据；配置扩展直接使用选项表
        local dirty = screen:IsDirty()
        if screen.optionwidgets then
            screen.options_scroll_list:SetItemsData(screen.optionwidgets)
        else
            screen.split_options = screen.options
            screen.options_scroll_list:SetItemsData(screen.split_options)
        end
        screen:MakeDirty(dirty) -- 原版刷新 spinner 可能触发 OnChanged，保留刷新前的状态
        screen.started_default = screen:IsDefaultSettings()
        _G.TheFrontEnd:PushScreen(screen)
    end

    --- 打开 Show Me 的游戏内配置屏幕（客户端配置）
    local function OpenShowMeConfigScreen()
        local frontend = _G.TheFrontEnd
        if frontend == nil then
            return
        end
        -- 已打开配置屏幕时不重复压栈
        local active_screen = frontend:GetActiveScreen()
        if active_screen ~= nil and (active_screen.name == "ModConfigurationScreen" or active_screen.name == "RemiNewModConfigurationScreen") then
            return
        end
        -- 开启【配置扩展】模组时优先使用它的设置屏幕，手柄使用支持应用和重置快捷操作的原版配置屏幕
        if not IsControllerMode and _G.KnownModIndex:IsModEnabledAny("workshop-3317960157") then
            local ok, RemiConfigScreen = _G.pcall(_G.require, "widgets/remi_newmodconfigurationscreen")
            if ok and RemiConfigScreen ~= nil then
                PushConfigScreenOnlyLive(function()
                    return RemiConfigScreen(modname, true, ApplyLiveConfig)
                end)
                return
            end
        end
        PushConfigScreenOnlyLive(function()
            local ModConfigurationScreen = _G.require("screens/redux/modconfigurationscreen")
            return ModConfigurationScreen(modname, true)
        end)
    end

    -- 服务器：接收玩家发来的个性化配置
    AddModRPCHandler("ShowMe","SendConfig",function(player, config)
        if not _G.checkstring(config) then
            printinvalid("ShowMe.SendConfig", player)
            return
        end
        config = _G.DecodeAndUnzipString(config)
        if _G.type(config) ~= "table" then
            printinvalid("ShowMe.SendConfig", player)
            return
        end

        local valid_config = {}
        for name in pairs(client_config) do
            local value = config[name]
            local value_type = _G.type(value)
            if value_type == "number" or value_type == "boolean" or value_type == "string" then
                valid_config[name] = value
            else
                valid_config[name] = server_config[name]
            end
        end
        player._showme_client_config = valid_config
    end)

    -- 原版配置屏幕没有应用回调，hook 其 Apply：应用时把屏幕收集的新配置实时生效
    AddClassPostConstruct("screens/redux/modconfigurationscreen", function(self)
        local oldApply = self.Apply
        self.Apply = function(screen)
            if screen.modname == modname and screen.client_config then
                local settings = screen:CollectSettings()
                oldApply(screen)
                local keyed_settings = {}
                for _, option in ipairs(settings or {}) do
                    keyed_settings[option.name] = option.saved
                end
                ApplyLiveConfig(keyed_settings)
            else
                oldApply(screen)
            end
        end
    end)

    AddUserCommand("showme", {
        menusort = 1,
        prettyname = function() return MY_STRINGS.settings_command end,
        emote = true,
        permission = _G.COMMAND_PERMISSION.USER,
        slash = true,
        servermenu = true,
        params = {},
        localfn = OpenShowMeConfigScreen,
    })
    return SendPlayerConfig
end