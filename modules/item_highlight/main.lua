-- 物品高亮显示

--[[
--致模组开发者: 你的模组容器可使用以下代码，实现与ShowMe联动容器高亮。    --源开发者 Star 留
    TUNING.MONITOR_CHESTS = TUNING.MONITOR_CHESTS or {}
    TUNING.MONITOR_CHESTS.chestprefab = true    -- chestprefab 即你的容器代码名称

--多容器模式, 优先级高低判断可同时加上
--优先级高于 ShowMe
    TUNING.MONITOR_CHESTS = TUNING.MONITOR_CHESTS or {}
    for _, v in ipairs(容器列表) do
        TUNING.MONITOR_CHESTS[v] = true
    end

--优先级低于 ShowMe
    for k, m in pairs(ModManager.mods) do
        if m and _G.rawget(m, "SHOWME_STRINGS") then
            if m.postinitfns and m.postinitfns.PrefabPostInit and m.postinitfns.PrefabPostInit.treasurechest then
                for _,v in ipairs(容器列表) do
                    m.postinitfns.PrefabPostInit[v] = m.postinitfns.PrefabPostInit.treasurechest
                end
            end
            break
        end
    end
--]]

local SERVER_SIDE = _G.TheNet:GetIsServer()
local CLIENT_SIDE = _G.TheNet:GetIsClient() or (SERVER_SIDE and not _G.TheNet:IsDedicated())

if _G.KnownModIndex:IsModEnabledAny("workshop-3363111676") then
    return
end

-- 读取客户端本地配置（主机与客户端取各自的本地设置，专用服务器取默认值）
local function GetLocalConfig(name, default)
    for _, option in ipairs(modinfo.configuration_options) do
        if option.name == name then
            local value = option.saved_client
            if value == nil then
                value = option.default
            end
            if value == nil then
                value = default
            end
            return value
        end
    end
    return default
end

local config = {
    highlight_containers = GetLocalConfig("highlight_containers", true),
    highlight_inventory = GetLocalConfig("highlight_inventory", true),
    highlight_ground = GetLocalConfig("highlight_ground", true),
    highlight_red = GetLocalConfig("highlight_red", 0.3),
    highlight_green = GetLocalConfig("highlight_green", 1),
    highlight_blue = GetLocalConfig("highlight_blue", 1),
}

local IsControllerMode = false -- 当前是否使用手柄输入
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

local MONITORED_CONTAINER_PREFABS = {
    -- 原版箱子、储物设施与携带容器
    treasurechest = true, dragonflychest = true, pandoraschest = true, minotaurchest = true,
    icebox = true, saltbox = true, cookpot = true, dragonflyfurnace = true,
    magician_chest = true, hutch = true, beargerfur_sack = true, bookstation = true, wardrobe = true,
    backpack = true, candybag = true, icepack = true, piggyback = true,
    krampus_sack = true, seedpouch = true, spicepack = true,
    wobybig = true, wobysmall = true, mushroom_light = true, mushroom_light2 = true,
    fish_box = true, supertacklecontainer = true, tacklecontainer = true, archive_cookpot = true,
    portablecookpot = true, portablespicer = true, sacred_chest = true, boat_ancient_container = true,

    -- 第三方模组
    safebox = true, safechest = true, safeicebox = true,
    red_treasure_chest = true, purple_treasure_chest = true,
    green_treasure_chest = true, blue_treasure_chest = true,
    venus_icebox = true, chesterchest = true,
    storeroom = true, alchmy_fur = true, myth_granary = true, hiddenmoonlight = true,
    coffin = true, grave = true, musha_rpice = true,
    musha_tallrrrrrice = true, musha_tallrrrrice = true, musha_tallrrrice = true,
    hiddenmoonlight_inf = true, chest_whitewood_inf = true, chest_whitewood_big_inf = true,

    -- 海难/猪镇容器
    ro_bin = true, roottrunk_child = true, corkchest = true, smelter = true,
    thatchpack = true, packim = true, cargoboat = true, piratepack = true,
}

-- 其它模组可通过 TUNING.MONITOR_CHESTS 扩展名单
for prefab in pairs(_G.TUNING.MONITOR_CHESTS or {}) do
    MONITORED_CONTAINER_PREFABS[prefab] = true
end

local entities, tiles = {}, {} -- entities：活动的物品、容器与制作站；tiles：现存物品图标
local active_item -- 手持实体，用于排除光标物品图标
local search_prefab, search_source, ingredient_timer -- 当前查找目标、触发来源与材料提示计时器
local missing_ingredients -- 手柄选中配方时缺少的物品类型

local function Matches(prefab)
    return prefab ~= nil and (prefab == search_prefab or (missing_ingredients and missing_ingredients[prefab]))
end

local function MatchesContents(contents)
    if search_prefab and contents[search_prefab] then
        return true
    end
    if missing_ingredients then
        for prefab in pairs(missing_ingredients) do
            if contents[prefab] then
                return true
            end
        end
    end
    return false
end

local function IsCraftingStation(inst)
    return _G.PROTOTYPER_DEFS[inst.prefab] ~= nil or inst:HasTag("prototyper")
end

-- 判断实体是否为可高亮的地面物品或展示料理
local function IsWorldItem(inst)
    if not _G.ThePlayer or not inst.replica.inventoryitem
        or not inst.entity:IsVisible() or inst:HasTag("INLIMBO") then
        return false
    end
    local parent = inst.entity:GetParent()
    if parent then
        -- 恶液储存箱料理有父实体；只允许 takeitem 指向的展示料理
        return config.highlight_containers ~= false
            and parent.prefab == "gelblob_storage" and parent.takeitem:value() == inst
    end
    return config.highlight_ground ~= false and not inst.replica.inventoryitem:IsHeld()
end

-- 设置或恢复实体颜色
---@param inst table 目标实体
---@param matches boolean 是否匹配查找条件
local function SetEntityHighlight(inst, matches)
    if not matches and not inst.b_ShowMe_changed_color then
        return
    end
    if inst.ShowMeColor then
        if not matches or not inst.b_ShowMe_changed_color then
            inst.ShowMeColor(not matches)
        end
    elseif inst.AnimState then
        if matches then
            inst.AnimState:SetMultColour(config.highlight_red, config.highlight_green, config.highlight_blue, 1)
        else
            inst.AnimState:SetMultColour(1, 1, 1, 1) -- 取消高亮时恢复默认颜色，不保存原色。
        end
        if inst.ShowMe_chest_table then
            inst.AnimState:SetLightOverride(matches and 0.5 or 0)
        end
    end
    inst.b_ShowMe_changed_color = matches and true or nil -- 沿用旧版高亮标记，仅重置本模组染色过的实体。
end

-- 根据当前查找目标重新判断实体的颜色
local function UpdateEntity(inst)
    if not entities[inst] or not inst:IsValid() then
        return
    end
    local contents = inst.ShowMe_chest_table -- 客户端解析后的容器内容集合，以 prefab 为键
    local matches_contents = config.highlight_containers ~= false and contents and MatchesContents(contents)
    local matches_world = Matches(inst.prefab) and IsWorldItem(inst)
    local matches_station = search_prefab ~= nil and inst.prefab == search_prefab
        and (search_source == "recipe" or search_source == "pin"
            or search_source == "controller_recipe" or search_source == "controller_pin")
        and config.highlight_ground ~= false and IsCraftingStation(inst)
        and inst.entity:IsVisible() and not inst:HasTag("INLIMBO")
    SetEntityHighlight(inst, matches_contents or matches_world or matches_station)
end

-- 登记实体，由事件维护活动集合，返回高亮刷新回调
local function TrackEntity(inst)
    local function Wake() -- 唤醒后重新登记，并更新高亮。
        entities[inst] = true
        UpdateEntity(inst)
    end
    local function Sleep()
        entities[inst] = nil
        SetEntityHighlight(inst, false)
    end
    -- 主机可能保留已休眠的实体；客机直接登记
    entities[inst] = (not SERVER_SIDE or inst.entity:IsAwake()) and true or nil
    inst:ListenForEvent("entitywake", Wake)
    inst:ListenForEvent("entitysleep", Sleep)
    inst:ListenForEvent("onremove", function() entities[inst] = nil end)
    return UpdateEntity
end

-- 客机完成实体初始反序列化后再检查物品 replica
local function InitWorldHighlight(inst)
    inst:DoTaskInTime(0, function()
        if not inst.replica.inventoryitem then
            TrackEntity(inst)
            UpdateEntity(inst)
        end
    end)
end

local function SyncContents(inst, container)
    local contents, prefabs = {}, {}
    for _, item in pairs(container.slots) do
        contents[item.prefab] = true
        local bundle = item.components and item.components.unwrappable -- 捆绑包的内容组件
        for _, saved in ipairs(bundle and bundle.itemdata or {}) do -- saved：包内单件物品的存档数据
            contents[saved.prefab] = true
        end
    end
    for prefab in pairs(contents) do
        prefabs[#prefabs + 1] = prefab
    end
    table.sort(prefabs) -- 调换槽位不应产生新的网络内容
    local serialized = table.concat(prefabs, " ")
    if inst.net_ShowMe_chest:value() ~= serialized then
        inst.net_ShowMe_chest:set(serialized)
    end
end

-- 读取容器的同步内容，并更新该容器高亮
local function ReadContents(inst)
    inst.ShowMe_chest_table = {}
    for prefab in inst.net_ShowMe_chest:value():gmatch("%S+") do
        inst.ShowMe_chest_table[prefab] = true
    end
    UpdateEntity(inst)
end

local CONTAINER_EVENTS = { "itemget", "itemlose", "onclose" } -- 容器数据刷新事件

-- 初始化容器同步与客户端高亮，返回服务器的刷新回调。
local function InitContainerHighlight(inst)
    inst.net_ShowMe_chest = _G.net_string(inst.GUID, "ShowMe_chestlq_.", "ShowMe_chest_dirty")
    if CLIENT_SIDE then
        inst.ShowMe_chest_table = {}
        InitWorldHighlight(inst)
        inst:ListenForEvent("ShowMe_chest_dirty", ReadContents)
    end
    if SERVER_SIDE then
        local proxy = inst.components.container_proxy -- 容器代理
        local master -- 当前监听的实际容器实体
        local function refresh() -- 普通容器读取自身；代理容器读取实际容器并维护监听
            local current = proxy and proxy:GetMaster() -- 代理此刻指向的实际容器
            if master ~= current then
                for _, event in ipairs(CONTAINER_EVENTS) do
                    if master then inst:RemoveEventCallback(event, refresh, master) end
                    if current then inst:ListenForEvent(event, refresh, current) end
                end
                master = current
            end
            local container = master and master.components.container or inst.components.container
            if container then
                SyncContents(inst, container)
            elseif inst.net_ShowMe_chest:value() ~= "" then
                inst.net_ShowMe_chest:set("") -- 代理解绑且入口无普通容器时，清除旧内容
            end
        end
        for _, event in ipairs(CONTAINER_EVENTS) do
            inst:ListenForEvent(event, refresh)
        end
        inst:DoTaskInTime(0, refresh) -- 等待读档后的代理绑定就绪
        return refresh
    end
end

for prefab in pairs(MONITORED_CONTAINER_PREFABS) do
    AddPrefabPostInit(prefab, InitContainerHighlight)
end

AddPrefabPostInit("chester", function(inst) -- 切斯特
    local refresh = InitContainerHighlight(inst) -- 共用容器初始化与刷新逻辑
    if SERVER_SIDE then
        inst:ListenForEvent("chesterstatedirty", refresh) -- 切斯特变身后需重新读取代理
    end
end)

-- 原版 takeitem 没有 dirty 事件，使用net_event替代持续查询
AddPrefabPostInit("gelblob_storage", function(storage) -- storage：恶液储存箱实体
    storage._showme_food_changed = _G.net_event(storage.GUID, "ShowMe_gelblob_food_changed") -- 料理变化通知
    if CLIENT_SIDE then
        local previous_food -- 上次展示的料理，用于料理更换后刷新旧实体
        local function refresh() -- 重新判断旧料理和当前展示料理的高亮
            if previous_food then
                UpdateEntity(previous_food)
            end
            previous_food = storage.takeitem:value()
            if previous_food then
                UpdateEntity(previous_food)
            end
        end
        -- 等本帧实体反序列化结束后再读取 takeitem
        storage:ListenForEvent("ShowMe_gelblob_food_changed", function()
            storage:DoTaskInTime(0, refresh)
        end)
        storage:DoTaskInTime(0, refresh)
    end
    if SERVER_SIDE then
        local holder = storage.components.inventoryitemholder -- 服务器端持物组件，恶液储存箱没有 container
        local function Notify(previous_food, ...) -- previous_food：原料理
            if storage.takeitem:value() ~= previous_food then
                storage._showme_food_changed:push() -- 部分取走堆叠时实体未变，不发送通知
            end
            return ...
        end
        for _, name in ipairs({ "onitemgivenfn", "onitemtakenfn" }) do -- name：待包装的取放回调字段名
            local previous = holder[name] -- 保存原回调，保持原有料理处理逻辑
            holder[name] = function(...)
                local food = storage.takeitem:value() -- 调用原回调前的展示料理
                return Notify(food, previous(...))
            end
        end
    end
end)

if not CLIENT_SIDE then -- 服务器止步于此
    return
end

-- 模组加载时登记制作站，容器和物品沿用已有入口
for prefab in pairs(_G.PROTOTYPER_DEFS) do
    if prefab ~= "none" and prefab ~= "chester" and not MONITORED_CONTAINER_PREFABS[prefab] then
        AddPrefabPostInit(prefab, InitWorldHighlight)
    end
end

-- 每张 Image 自己保存原色；图层销毁后没有额外引用需要清理
local function TintImage(image, matches) -- image：图标或附加图层；matches：是否需要高亮
    if matches then
        image._showme_original_tint = image._showme_original_tint or image.tint -- 高亮前的 RGBA 表
        local alpha, tint = image._showme_original_tint[4], image.tint -- 原透明度，当前图标颜色
        if tint[1] ~= config.highlight_red or tint[2] ~= config.highlight_green or tint[3] ~= config.highlight_blue or tint[4] ~= alpha then
            image:SetTint(config.highlight_red, config.highlight_green, config.highlight_blue, alpha)
        end
    elseif image._showme_original_tint then
        image:SetTint(unpack(image._showme_original_tint))
        image._showme_original_tint = nil
    end
end

-- 刷新 tile（ItemTile 控件）及其各层图片，排除鼠标光标上的物品
local function UpdateTile(tile)
    local item = tile.item -- 该图标展示的物品实体
    local matches = config.highlight_inventory ~= false and _G.ThePlayer ~= nil -- 图标是否需要高亮
        and item:IsValid() and item ~= active_item and not tile.isactivetile and Matches(item.prefab)
    TintImage(tile.image, matches)
    for _, image in ipairs(tile.image.layers or {}) do -- image：多层物品图标的附加图片
        TintImage(image, matches)
    end
end

AddClassPostConstruct("widgets/itemtile", function(tile) -- tile：刚完成构造的物品图标控件
    if not tile.image then
        return
    end
    tiles[tile] = true
    tile.inst:ListenForEvent("onremove", function() tiles[tile] = nil end)
    local function refresh() -- 在原版图标换层后更新颜色
        -- 原版监听器会重建图层；在它们执行完后染色
        tile.inst:DoTaskInTime(0, function() UpdateTile(tile) end)
    end
    tile.inst:ListenForEvent("imagechange", refresh, tile.item)
    if tile.item:HasClientSideInventoryImageOverrides() then
        tile.inst:ListenForEvent("clientsideinventoryflagschanged", refresh, _G.ThePlayer)
    end
    UpdateTile(tile)
end)
-- 查找目标变化时，更新所有现存物品图标
local function RefreshTiles()
    for tile in pairs(tiles) do -- tile：已登记的物品图标控件
        UpdateTile(tile)
    end
end
-- 查找目标或颜色配置变化时，更新所有活动实体和图标
local RefreshAll = function()
    for inst in pairs(entities) do -- inst：已登记且处于活动状态的世界实体
        UpdateEntity(inst)
    end
    RefreshTiles()
end

AddClassPostConstruct("components/inventoryitem_replica", function(replica) -- replica：物品的客户端可读接口
    local inst = replica.inst -- replica 所属的物品实体
    local refresh = TrackEntity(inst) -- 更新该物品高亮的回调
    for _, event in ipairs({ "enterlimbo", "exitlimbo", "onputininventory", "ondropped" }) do -- event：物品状态事件名
        inst:ListenForEvent(event, refresh)
    end
    if not SERVER_SIDE then
        -- 客机不执行服务器拾取事件；classified 挂接/解绑才是 IsHeld 的状态边界
        local function AfterChange(...) -- 状态改变后延迟刷新，并原样返回原方法的全部结果
            inst:DoTaskInTime(0, refresh)
            return ...
        end
        for _, name in ipairs({ "AttachClassified", "DetachClassified" }) do -- name：classified 挂接或解绑方法名
            local previous = replica[name] -- 保存原方法，保持原有挂接、解绑行为
            replica[name] = function(self, ...) -- self：当前 replica；其余参数原样传给原方法
                return AfterChange(previous(self, ...))
            end
        end
    end
    inst:DoTaskInTime(0, refresh) -- 返回构造函数后 replica 才写入 inst.replica
end)

local function SameIngredients(first, second)
    if first == nil or second == nil then
        return first == second
    end
    for prefab in pairs(first) do
        if not second[prefab] then
            return false
        end
    end
    for prefab in pairs(second) do
        if not first[prefab] then
            return false
        end
    end
    return true
end

-- 新的查找替换当前目标，同时取消旧的材料清除任务
local function SetSearchTarget(prefab, source, ingredients)
    if ingredient_timer then
        ingredient_timer:Cancel()
        ingredient_timer = nil
    end
    if search_prefab ~= prefab or search_source ~= source or not SameIngredients(missing_ingredients, ingredients) then
        search_prefab, search_source, missing_ingredients = prefab, source, ingredients
        RefreshAll()
        return true
    end
end

local function ClearSearchTarget(source)
    if search_source == source then
        return SetSearchTarget()
    end
end

local function SetActiveItem(item)
    active_item = item
    local refreshed
    if item then
        refreshed = SetSearchTarget(item.prefab, "active")
    else
        refreshed = ClearSearchTarget("active")
    end
    if not refreshed then
        RefreshTiles()
    end
end

AddPrefabPostInit("world", function(world)
    world:ListenForEvent("playeractivated", function(_, player)
        if player ~= _G.ThePlayer then return end
        RefreshAll()

        player:ListenForEvent("newactiveitem", function(_, data) SetActiveItem(data and data.item) end) -- data.item：新的手持物品
        local function ClearSearch()
            active_item = nil
            SetSearchTarget()
        end
        player:ListenForEvent("playerdeactivated", ClearSearch)
        player:ListenForEvent("onremove", ClearSearch)
    end)
end)

local IngredientUI = require("widgets/ingredientui") -- 原版配方材料控件类
local old_OnGainFocus = IngredientUI.OnGainFocus -- 原焦点方法，保留原版与先加载模组的行为
-- 鼠标聚焦材料时查找同类物品；self：材料控件；其余参数与返回值保持原样
function IngredientUI:OnGainFocus(...)
    local owner = self -- 沿父控件查找带有 owner（玩家）字段的控件
    while owner and not owner.owner do
        owner = owner.parent
    end
    local texture = self.ing and self.ing.texture -- 材料图标的纹理路径
    local prefab = type(texture) == "string" and texture:match("([^/]+)%.tex$") -- 从纹理文件名提取材料类型
    if owner and owner.owner == _G.ThePlayer and prefab and not IsControllerMode then
        SetSearchTarget(prefab, "ingredient")
        ingredient_timer = _G.ThePlayer:DoTaskInTime(5, function()
            ingredient_timer = nil
            ClearSearchTarget("ingredient")
        end)
    end
    if old_OnGainFocus then
        return old_OnGainFocus(self, ...)
    end
end

local function UpdateRecipeSearch(data, ...)
    if data then
        SetSearchTarget(data.recipe.product, "recipe")
    else
        ClearSearchTarget("recipe")
    end
    return ...
end

local function GetMissingIngredients(owner, recipe)
    local builder = owner.replica.builder
    local inventory = owner.replica.inventory
    if builder == nil or inventory == nil or builder:IsFreeBuildMode() or builder:IsBuildBuffered(recipe.name) then
        return nil
    end

    -- 沿用原版制作栏的数量、折扣和容器范围判定
    local modifier = builder:IngredientMod()
    local missing
    for _, ingredient in ipairs(recipe.ingredients) do
        local prefab = ingredient.type
        local amount = math.max(1, _G.RoundBiasedUp(ingredient.amount * modifier))
        if prefab ~= recipe.product and not inventory:Has(prefab, amount, true) then
            missing = missing or {}
            missing[prefab] = true
        end
    end
    return missing
end

local hovered_controller_pin
local selected_controller_recipe

local function SetControllerRecipeSearch(owner, recipe, source, refresh)
    if recipe == nil then
        ClearSearchTarget(source)
    elseif refresh or recipe ~= selected_controller_recipe or search_source ~= source then
        selected_controller_recipe = recipe
        SetSearchTarget(recipe.product, source, GetMissingIngredients(owner, recipe))
    end
end

local function ClearControllerSearch()
    hovered_controller_pin = nil
    ClearSearchTarget("controller_recipe")
    ClearSearchTarget("controller_pin")
end

local function GetControllerRecipe(hud, is_controller)
    if is_controller == nil then
        is_controller = IsControllerMode
    end
    if not is_controller or active_item or _G.TheFrontEnd:GetActiveScreen() ~= hud.owner.HUD then
        return nil
    end

    local pin = hud.pinbar:GetFocusSlot()
    if pin and pin.recipe_name then
        return _G.AllRecipes[pin.recipe_name], "controller_pin", pin
    end

    local grid = hud.craftingmenu.recipe_grid
    local cell = hud:IsCraftingOpen() and grid.focus and grid.widgets_to_update[grid.focused_widget_index]
    if cell and cell.focus and cell.data and cell.data.recipe then
        return cell.data.recipe, "controller_recipe"
    end
end

local function RefreshControllerSearch(hud, refresh, is_controller)
    if hud.owner ~= _G.ThePlayer then
        return
    end

    local recipe, source, pin = GetControllerRecipe(hud, is_controller)
    if recipe then
        hovered_controller_pin = pin
        SetControllerRecipeSearch(hud.owner, recipe, source, refresh)
    else
        ClearControllerSearch()
    end
end

local CraftingMenuDetails = require("widgets/redux/craftingmenu_details")
local PopulateRecipeDetailPanel = CraftingMenuDetails.PopulateRecipeDetailPanel
function CraftingMenuDetails:PopulateRecipeDetailPanel(data, ...)
    -- 打开制作栏自动恢复上次配方时，原版尚未将制作栏标为打开
    if not IsControllerMode and self.owner == _G.ThePlayer and self.crafting_hud:IsCraftingOpen() then
        local recipe = data and data.recipe
        local previous_recipe = self.data and self.data.recipe
        if recipe ~= previous_recipe then
            return UpdateRecipeSearch(data, PopulateRecipeDetailPanel(self, data, ...))
        end
    end
    return PopulateRecipeDetailPanel(self, data, ...)
end

local CraftingMenuWidget = require("widgets/redux/craftingmenu_widget")
local MakeRecipeList = CraftingMenuWidget.MakeRecipeList
function CraftingMenuWidget:MakeRecipeList(...)
    local grid = MakeRecipeList(self, ...)
    for _, cell in ipairs(grid:GetListWidgets()) do
        local button = cell.cell_root
        local onclick = button.onclick
        button:SetOnClick(function(...)
            -- 再次点击当前配方时，原版直接尝试制作，不会刷新详情面板
            if self.owner == _G.ThePlayer and not IsControllerMode and _G.TheFrontEnd.isprimary
                and self.crafting_hud:IsCraftingOpen() and cell.data and cell.data == self.details_root.data then
                UpdateRecipeSearch(cell.data)
            end
            return onclick(...)
        end)
    end
    local cells = grid.list_root.grid
    local SetFocusFromChild = cells.SetFocusFromChild
    cells.SetFocusFromChild = function(cells, child, ...)
        SetFocusFromChild(cells, child, ...)
        -- 父控件更新焦点后，才能读取新配方并排除之前选中的置顶槽
        if IsControllerMode then
            RefreshControllerSearch(self.crafting_hud, false)
        end
    end

    grid:SetOnLoseFocus(function()
        if IsControllerMode then
            ClearSearchTarget("controller_recipe")
        end
    end)

    local RefreshView = grid.RefreshView
    grid.RefreshView = function(grid, ...)
        RefreshView(grid, ...)
        -- 滚动可替换当前格子的配方，格子本身仍保留焦点
        if IsControllerMode and grid.focus then
            RefreshControllerSearch(self.crafting_hud, false)
        end
    end
    return grid
end

local Refresh = CraftingMenuWidget.Refresh
function CraftingMenuWidget:Refresh(...)
    Refresh(self, ...)
    if IsControllerMode then
        RefreshControllerSearch(self.crafting_hud, true)
    end
end

local PinSlot = require("widgets/redux/craftingmenu_pinslot")
local hovered_pin
local PinSlotOnGainFocus = PinSlot.OnGainFocus
function PinSlot:OnGainFocus(...)
    PinSlotOnGainFocus(self, ...)
    if self.focus and self.owner == _G.ThePlayer then
        local recipe = self.recipe_name and _G.AllRecipes[self.recipe_name]
        if IsControllerMode then
            if not active_item and _G.TheFrontEnd:GetActiveScreen() == self.owner.HUD then
                hovered_controller_pin = self
                SetControllerRecipeSearch(self.owner, recipe, "controller_pin", true)
            end
        elseif _G.TheFrontEnd.tracking_mouse then
            hovered_pin = self
            if recipe then
                SetSearchTarget(recipe.product, "pin")
            else
                ClearSearchTarget("pin")
            end
        end
    end
end

local PinSlotOnLoseFocus = PinSlot.OnLoseFocus
function PinSlot:OnLoseFocus(...)
    PinSlotOnLoseFocus(self, ...)
    -- 原版先聚焦新格子，再清除旧格子的焦点
    if hovered_pin == self then
        hovered_pin = nil
        ClearSearchTarget("pin")
    end
    if hovered_controller_pin == self then
        hovered_controller_pin = nil
        ClearSearchTarget("controller_pin")
    end
end

AddClassPostConstruct("widgets/redux/craftingmenu_hud", function(hud)
    local RefreshControllers = hud.RefreshControllers
    hud.RefreshControllers = function(self, is_controller, ...)
        RefreshControllers(self, is_controller, ...)
        RefreshControllerSearch(self, true, is_controller)
    end

    local Open = hud.Open
    hud.Open = function(self, ...)
        Open(self, ...)
        if IsControllerMode then
            RefreshControllerSearch(self, false)
        end
    end

    local Close = hud.Close
    hud.Close = function(self, ...)
        Close(self, ...)
        if self.owner == _G.ThePlayer and not self:IsCraftingOpen() then
            ClearSearchTarget("recipe")
            RefreshControllerSearch(self, false)
        end
    end
end)

AddClassPostConstruct("screens/playerhud", function(hud)
    local OnBecomeInactive = hud.OnBecomeInactive
    hud.OnBecomeInactive = function(self, ...)
        OnBecomeInactive(self, ...)
        ClearControllerSearch()
    end

    local OnBecomeActive = hud.OnBecomeActive
    hud.OnBecomeActive = function(self, ...)
        OnBecomeActive(self, ...)
        if IsControllerMode and self.controls then
            RefreshControllerSearch(self.controls.craftingmenu, false)
        end
    end
end)
