-- 源码来自 Star 版本，感谢参与模组开发与维护的所有贡献者
-- 合并自 Show Me (New) 模组，模组环境已由主 modmain 设置 __index 回落到 GLOBAL
local _G = GLOBAL

if _G.KnownModIndex:IsModEnabledAny("workshop-2189004162") then
    print("[Show Me] 检测到有笨蛋同时开启了Show Me和Insight模组，已停止加载 Show Me！")
    return
end

print("[Show Me] 已加载：" .. modinfo.name .. " : v" .. modinfo.version)

function Import(modulename, env)
    local f = _G.kleiloadlua(modulename)
    if f and type(f) == "function" then
        _G.setfenv(f, env or _G)
        print("[Show Me] Import: " .. modulename)
        return f()
    else
        local info = debug.getinfo(2)
        local filename, line = info.source or "???", info.currentline or "???"
        print("[警告] Import文件失败，文件名: " .. modulename .. "\n本函数调用于 " .. tostring(filename) .. ":" .. tostring(line))
    end
end
Upvaluehelper = Import(MODROOT .. "modules/show_me/utils/bbgoat_upvaluehelper.lua")
MOD_util = Import(MODROOT .. "modules/show_me/utils/MOD_util.lua", env)

IsControllerMode = false -- 当前是否使用手柄输入
AddComponentPostInit("playercontroller", function(self, inst)
    if inst ~= _G.ThePlayer then
        return
    end
    local old_ToggleController = self.ToggleController
    self.ToggleController = function(controller, enabled)
        IsControllerMode = enabled
        old_ToggleController(controller, enabled)
    end
end)

-- 组件描述文件表
local showme_descriptors = _G.setmetatable({}, {
    __index = function(self, comp_name)
        local path = MODROOT .. "scripts/showme_descriptors/" .. comp_name .. ".lua"
        if not _G.kleifileexists(path) then
            _G.rawset(self, comp_name, false)
            return false
        end
        local descriptor = require("showme_descriptors/" .. comp_name)
        _G.rawset(self, comp_name, descriptor)
        return descriptor
    end,
})

local prefab_routes, tag_routes, field_routes = {}, {}, {} -- Prefab、Tag、字段

-- 第三方模组适配接口：注册额外的组件识别，请在 AddSimPostInit 等游戏启动后的时机调用，确保本模组已加载
-- descriptor 形如 { Describe = function(component, context) ... end }，context 结构见 GetTestString 内的 context
_G.ShowMe = {
    env = env, -- 本模组环境
    AddComponentDescriptor = function(comp_name, descriptor) -- 注册组件描述
        if type(comp_name) ~= "string" or type(descriptor) ~= "table" or type(descriptor.Describe) ~= "function" then
            print("[Show Me] AddComponentDescriptor 无效注册：需要 (string 组件名, 含 Describe 函数的 table)", comp_name)
            return
        end
        if showme_descriptors[comp_name] then
            print("[Show Me] 覆盖注册组件描述：", comp_name)
        end
        _G.rawset(showme_descriptors, comp_name, descriptor)
    end,
    AddPrefabDescriptor = function(prefab_name, descriptor) -- 注册单 prefab 描述
        if type(prefab_name) ~= "string" or type(descriptor) ~= "table" or type(descriptor.Describe) ~= "function" then
            print("[Show Me] AddPrefabDescriptor 无效注册：需要 (string prefab 名, 含 Describe 函数的 table)", prefab_name)
            return
        end
        if prefab_routes[prefab_name] then
            print("[Show Me] 覆盖注册 prefab 描述：", prefab_name)
        end
        prefab_routes[prefab_name] = descriptor
    end,
}

--处理浮点数
local round2=function(num, idp)    -- num处理的目标数字, idp保留的小数位数
    return _G.tonumber(string.format("%." .. (idp or 0) .. "f", num)) -- 例如：idp传入数字为2，则连接字符串是 %.2f
end

local TheNet = _G.TheNet
local SERVER_SIDE = TheNet:GetIsServer()    --服务器
local CLIENT_SIDE = TheNet:GetIsClient() or (SERVER_SIDE and not TheNet:IsDedicated())    --本地
local server_config = {}
local client_config = {}

local host_overrides
if SERVER_SIDE and CLIENT_SIDE then
    host_overrides = _G.KnownModIndex:LoadModOverides()[modname]
    host_overrides = host_overrides and host_overrides.configuration_options
end

for _, option in ipairs(modinfo.configuration_options) do
    local name = option.name
    if name ~= "" then
        if SERVER_SIDE and not option.client then
            local value
            if CLIENT_SIDE then
                -- 原版主机的两套存档共用 saved 字段，分别读取服务器存档和世界覆盖值
                value = host_overrides and host_overrides[name]
                if value == nil then
                    value = option.saved_server
                end
            else
                value = option.saved
            end
            if value == nil then
                value = option.default
            end
            server_config[name] = value
        end

        local local_value = option.saved_client
        if local_value == nil then
            local_value = option.default
        end
        if option.live_config then
            client_config[name] = local_value
        end
    end
end

local show_naughtiness
if SERVER_SIDE then
    show_naughtiness = server_config.Show_naughtiness -- 兼容主机环境，避免实时修改配置后依旧读取存档设置
else
    show_naughtiness = GetModConfigData("Show_naughtiness")
end

-- 定义语言表(定义在模组环境以便其它模组调用)
MY_DATA = {}
MY_STRINGS = {}              -- 字符串表
SHOWME_STRINGS = MY_STRINGS  -- 用于兼容其它模组（其它模组会读这个字段判断show me是否启用）

-- 加载语言
local language_data = Import(MODROOT .. "modules/show_me/main/language.lua", env)
language_data.SetupLanguage(client_config.language)
MY_DATA_BY_ID = language_data.HintKeys

-- 物品高亮
local highlight_data = Import(MODROOT .. "modules/show_me/main/item_highlight.lua", env)
highlight_data.SetConfigTable(client_config)

local InstallHintHoverer = Import(MODROOT .. "modules/show_me/main/hint_system.lua", env)

-- 游戏内实时修改配置
local SetupChangeModSettings = Import(MODROOT .. "modules/show_me/main/change_modsettings.lua", env)
local SendPlayerConfig = SetupChangeModSettings(client_config, server_config, {
    SetupLanguage = language_data.SetupLanguage,
    RefreshChests = highlight_data.Refresh,
})

local renderers_data = Import(MODROOT .. "modules/show_me/main/renderers.lua", env)
renderers_data.SetConfigTable(client_config)
InstallHintHoverer(renderers_data.FormatHoverHint)
local DataTimerFn = renderers_data.DataTimerFn
local GetPrefabFancyName = renderers_data.GetPrefabFancyName

-- 描述文件工具（容器腐烂/食物增益/debuff 计时/计时器黑名单）
local buffs_data = Import(MODROOT .. "modules/show_me/main/buffs_timers.lua", env)
local GetPerishTime = buffs_data.GetPerishTime
local KNOWN_BUFFS = buffs_data.KNOWN_BUFFS
local GetDebuffTime = buffs_data.GetDebuffTime
local IsUselessTimer = buffs_data.IsUselessTimer

local GetTileNutrientsAtPoint, GetTileMoistureAtPoint
if SERVER_SIDE then
    -- 新版农作物信息相关函数
    local tile_data = Import(MODROOT .. "modules/show_me/main/tile_utils.lua", env)
    GetTileNutrientsAtPoint = tile_data.GetTileNutrientsAtPoint
    GetTileMoistureAtPoint = tile_data.GetTileMoistureAtPoint

    -- 识别启用的其它模组
    local server_mods_data = Import(MODROOT .. "modules/show_me/main/check_mods.lua", env)
    server_config.is_HealthInfo = server_mods_data.is_HealthInfo -- 简易血条
end

-------------------------------------------------- CLIENT --------------------------------------------------

if CLIENT_SIDE then
    Import(MODROOT .. "modules/show_me/main/clock_hint.lua", env)

    MOD_util:AddPlayerPostInit(function(world, inst)
        if inst ~= _G.ThePlayer then
            return
        end
        if show_naughtiness and _G.KnownModIndex:IsModEnabledAny("workshop-376333686") then
            OnShowMeNaughtyAction() -- 初始化 综合状态显示 模组显示的淘气值默认信息
        end

        SendPlayerConfig()
    end)
end

-------------------------------------------------- HOST --------------------------------------------------

--只在主机上工作
if SERVER_SIDE then

local select = _G.select
local desc_table
local function cn(key, ...)
    local data = MY_DATA[key]
    if data == nil then
        return
    end
    local parts = {}
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v ~= nil then
            parts[#parts + 1] = tostring(v)
        end
    end
    table.insert(desc_table, data.sym .. table.concat(parts, ","))
end

-- prefab/feature 描述路由：单 prefab 文件按文件名注册，feature 文件自声明负责的 prefabs/tags
local PREFAB_DESCRIPTOR_FILES = {
    "nightmare_timepiece", -- 铥矿奖章：显示洞穴当前噩梦阶段及预计剩余时间
    "moon_fissure", -- 天体裂隙：显示对查看者的精神光环效能百分比
    "flower_evil", -- 恶魔花：显示靠近时的精神损失
    "cannonball_rock_item", -- 炮弹：显示固定伤害
    "orchitwigs", -- 兰草穗：显示挥击的群体伤害
    "shadow_battleaxe", -- 暗影槌：显示等级、升级所需 BOSS 击杀进度及吸血效果
    "volcano_altar", -- 火山祭坛：显示喷发状态或距离下次喷发的天数
    "junk_pile_big", -- 垃圾堆：显示机械残骸、栅栏及科学笔记的补货倒计时
    "king_cane", -- 国王魔杖：显示宝石能力、腐化值与恢复时间、技能冷却
    "inspectacleshat", -- 检查专用镜：显示查看者的寻宝冷却
    "klaus_sack", -- 赃物袋：读取已生成的重要战利品，由客户端决定是否显示
}
local FEATURE_DESCRIPTOR_FILES = {
    "moonstorm_static", -- 约束静电：显示下一次工具需求及实验完成倒计时
    "pond_fish", -- 池塘与绿洲湖：显示剩余鱼数
    "fridge", -- 冰箱类容器：保鲜倍率偏离原版默认值时显示倍率
    "slingshot_ammo", -- 弹弓弹药：显示普通伤害与位面伤害
    "world_gauge", -- 雨量计与温度计：显示世界降雨速率、潮湿度或温度
    "support_pillar", -- 支柱脚手架与支柱：显示加固/耐久度
    "spice", -- 蒜粉、辣椒粉与糖粉：预览食用增益效果
    "hungerslow", -- 减缓饥饿的装备：显示饥饿消耗降低百分比
    "winter_tree", -- 冬季盛宴树：显示查看者领取礼物的冷却天数或可领取状态
    "boat_parts", -- 船及船部件：设置查看者的 120 秒标记，供修理材料显示修理值
    "halloween_potion", -- 万圣节药水：显示生命、理智药水效果及勇气药水持续时间
    "special_item_notes", -- 特定物品：显示书籍、装备、弹弓部件及模块等的专属说明词条
    "rebirth_amulet", -- 重生护符：显示可用于重生的说明
    "charged_days", -- 带 chargeleft 字段的充能物品：显示剩余可用天数
    "worm_health", -- 巨大洞穴蠕虫身体：读取 worm 字段关联的共享血量
    "special_weapon_notes", -- 蝙蝠棒、铥矿棒、铥矿皇冠与盐粉：显示吸血、暗影触手或治疗加成说明
    "slingshot_upgrades", -- 特殊弹药与弹弓皮筋：显示附加效果、群体伤害、射程及弹速等
    "wx78_modules", -- WX-78 电路模块：显示属性提升、回复及其他模块效果
    "battlesong_notes", -- 薇格弗德战歌：显示各类战歌的增益或即时效果
    "abigail_elixir", -- 阿比盖尔药水：显示回血、攻击、移速或护盾效果及持续时间
    "food_units", -- 烹饪食材：显示肉度、菜度等食材单位
    "season_rocks", -- 岩石与金矿：未启用综合状态显示时，显示季节、剩余天数及世界温度
}

local dynamic_prefab_modules = {} -- 动态匹配
AddSimPostInit(function()
    for _, path in ipairs(PREFAB_DESCRIPTOR_FILES) do
        if not prefab_routes[path] then -- 保留第三方通过 API 提前注册的描述。
            prefab_routes[path] = require("showme_prefab_descriptors/" .. path)
        end
    end
    for _, path in ipairs(FEATURE_DESCRIPTOR_FILES) do
        local mod = require("showme_feature_descriptors/" .. path)
        if mod.MatchPrefab then
            table.insert(dynamic_prefab_modules, mod)
        end
        for name in pairs(mod.prefabs or {}) do
            if prefab_routes[name] == nil then prefab_routes[name] = mod end -- 不覆盖既有注册（第三方 ShowMe API 优先）
        end
        for name in pairs(mod.tags or {}) do
            if tag_routes[name] == nil then tag_routes[name] = mod end
        end
        for name in pairs(mod.fields or {}) do
            if field_routes[name] == nil then field_routes[name] = mod end
        end
    end
end)

local descriptor_utils = {
    round2 = round2,
    KNOWN_BUFFS = KNOWN_BUFFS, -- 食物增益注册表（TUNING 键名与显示名）
    DataTimerFn = DataTimerFn,
    GetPerishTime = GetPerishTime,
    GetPrefabFancyName = GetPrefabFancyName,
    GetDebuffTime = GetDebuffTime,
    IsUselessTimer = IsUselessTimer,
    Upvaluehelper = Upvaluehelper,
    GetTileNutrientsAtPoint = GetTileNutrientsAtPoint,
    GetTileMoistureAtPoint = GetTileMoistureAtPoint,
}

--- 内置条目发送 data_key 和 params，由客户端渲染；description 兼容第三方旧文本
---@param entry table 条目 { priority, data_key, params } 或 { priority, description }
local function EncodeEntry(entry)
    if entry.data_key then
        cn(entry.data_key, _G.unpack(entry.params or {})) -- cn 内部容错无效 key
    elseif entry.description then
        table.insert(desc_table, "@" .. entry.description)
    end
end

--- 主人识别
---@param item table 被查看的实体
---@return table|nil entries 协议条目数组：owner 词条；无主人时为 nil
local function GetOwnerEntries(item)
    local entries = {}
    local mine = item.components.mine
    if mine and mine.nick then
        table.insert(entries, { data_key = "owner", params = { mine.nick } })
        return entries
    end
    if item.stealable and item.stealable.owner and item.stealable.owner ~= "_?\1" then
        table.insert(entries, { data_key = "owner", params = { item.stealable.owner } })
        return entries
    elseif item.owner and type(item.owner) == "string" and string.sub(item.owner, 1, 3) ~= "KU_" then
        --不知道名字是什么，但这就是“主人”，所以需要取出来，而且这绝对不是user_id。
        table.insert(entries, { data_key = "owner", params = { item.owner } })
        return entries
    end
end

--获取物品信息
function GetTestString(item, viewer)
    desc_table = {} --旧的 desc 将被取消
    local prefab = item.prefab
    local item_descriptors = {}
    local context = {
            player = viewer, -- 获取此信息的玩家
            entity = item, -- 对应实体
            utils = descriptor_utils, -- 共享工具函数
            modenv = env, -- 模组环境
            config = {
                server = server_config, -- 服务器端配置
                client = viewer._showme_client_config or server_config, -- 客户端配置
            },

            str = MY_STRINGS, -- 当前语言表
    }
    local function CollectEntries(result)
        if not result then
            return
        end
        -- 单条目对象靠 data_key/description 识别，数组则直接展开
        if result[1] == nil and (result.data_key or result.description) then
            result = { result }
        end
        for _, entry in ipairs(result) do
            entry.order = #item_descriptors -- 插入序号，供同优先级排序保持来源代码顺序
            table.insert(item_descriptors, entry)
        end
    end

    -- 按组件获取信息
    for components_name, component in pairs(item.components or {}) do
        local descriptor = showme_descriptors[components_name]
        if descriptor and descriptor.Describe then
            CollectEntries(descriptor.Describe(component, context))
        end
    end

    -- 按Prefab名获取信息
    local pdesc = prefab_routes[prefab]
    if pdesc == nil then
        -- 静态路由未命中时交给动态匹配模块
        for _, mod in ipairs(dynamic_prefab_modules) do
            if mod.MatchPrefab(prefab) then
                pdesc = mod
                break
            end
        end
    end
    if pdesc and pdesc.Describe then
        CollectEntries(pdesc.Describe(context))
    end

    -- 按Tag获取信息
    for tag_name, tdesc in pairs(tag_routes) do
        if item:HasTag(tag_name) and tdesc.Describe then
            CollectEntries(tdesc.Describe(context))
        end
    end

    -- 按字段获取信息
    for field_name, fdesc in pairs(field_routes) do
        if item[field_name] and fdesc.Describe then
            CollectEntries(fdesc.Describe(context))
        end
    end

    table.sort(item_descriptors, function(a, b)
        local pa, pb = a.priority or 0, b.priority or 0
        if pa ~= pb then
            return pa > pb -- 优先级高的信息放前面
        end
        return a.order < b.order -- Lua 排序不稳定，同优先级按插入顺序
    end)

    -- 条目写入 desc_table
    for _, entry in ipairs(item_descriptors) do
        EncodeEntry(entry)
    end


    -- 主人识别
    local owner_entries = GetOwnerEntries(item)
    if owner_entries then
        for _, entry in ipairs(owner_entries) do
            EncodeEntry(entry)
        end
    end

    --Mod support:
    if item.GetShowItemInfo then
        local custom1, custom2, custom3 = item:GetShowItemInfo(viewer)
        if custom1 then table.insert(desc_table, "@"..tostring(custom1)) end
        if custom2 then table.insert(desc_table, "@"..tostring(custom2)) end
        if custom3 then table.insert(desc_table, "@"..tostring(custom3)) end
    end

    return table.concat(desc_table,"\2") --an error with no info
end    -- 函数GetTestString END

-- 服务器处理end
end

-------------------------------------------------- HOST & CLIENT AGAIN --------------------------------------------------

table.insert(PrefabFiles, "showme_range") --加载prefab文件
if server_config.Show_range then --范围显示功能
    modimport("modules/show_me/main/showme_range_indicators.lua")
end

if show_naughtiness then
    modimport("modules/show_me/main/showme_naughtiness.lua")
end