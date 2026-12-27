--小猫包/猫咪包（catback/catbigbag）独立模块
--从 master 分支 bigbag 模块提取，仅保留小猫包、猫咪包及"2小猫包兑换1猫咪包"升级路线
--容器拖拽由「内置UI拖拽」模块(ui_button_badge_drag_main)按 prefab 自动接管，无需 master 的 dragtyp/RPC 体系
--prefab 内读取的 TUNING.ROOMCAR_BIGBAG_* 由 modmain 从 catback_* 配置项映射而来

local Ingredient = GLOBAL.Ingredient

table.insert(PrefabFiles, "catback")
table.insert(PrefabFiles, "catbigbag")
table.insert(PrefabFiles, "lifelight")

------资产
local asset_list = {
    Asset("ANIM", "anim/catback.zip"),
    Asset("ANIM", "anim/swap_catback.zip"),
    Asset("IMAGE", "images/inventoryimages/catback.tex"),
    Asset("ATLAS", "images/inventoryimages/catback.xml"),
    --catbackym 默认外观
    Asset("ANIM", "anim/catbackym.zip"),
    Asset("IMAGE", "images/inventoryimages/catbackym.tex"),
    Asset("ATLAS", "images/inventoryimages/catbackym.xml"),
    Asset("IMAGE", "images/minimap/catback.tex"),
    Asset("ATLAS", "images/minimap/catback.xml"),
    --猫咪包容器背景（四档尺寸）
    Asset("ANIM", "anim/ui_bigbag_3x8.zip"),
    Asset("ANIM", "anim/ui_bigbag_4x8.zip"),
    Asset("IMAGE", "images/bigbagbg_8x6.tex"),
    Asset("ATLAS", "images/bigbagbg_8x6.xml"),
    Asset("IMAGE", "images/bigbagbg_8x8.tex"),
    Asset("ATLAS", "images/bigbagbg_8x8.xml"),
}
--小猫包皮肤 cbdz0-8
for i = 0, 8 do
    table.insert(asset_list, Asset("IMAGE", "images/inventoryimages/cbdz" .. i .. ".tex"))
    table.insert(asset_list, Asset("ATLAS", "images/inventoryimages/cbdz" .. i .. ".xml"))
    table.insert(asset_list, Asset("ANIM", "anim/cbdz" .. i .. ".zip"))
    table.insert(asset_list, Asset("ANIM", "anim/ui_cbdz" .. i .. ".zip"))
end
for _, v in ipairs(asset_list) do
    table.insert(Assets, v)
end

AddMinimapAtlas("images/minimap/catback.xml")
--小猫包默认外观 catbackym 的小地图图标使用其物品栏贴图
AddMinimapAtlas("images/inventoryimages/catbackym.xml")

------字符串
if TUNING.ROOMCAR_BIGBAG_LANG == 1 then
    STRINGS.NAMES.CATBACK = "小猫包"
    STRINGS.CHARACTERS.GENERIC.DESCRIBE.CATBACK = "可爱的小猫包捏"
    STRINGS.RECIPE_DESC.CATBACK = "一个可爱的小猫包～"

    STRINGS.NAMES.CATBIGBAG = "猫咪"
    STRINGS.CHARACTERS.GENERIC.DESCRIBE.CATBIGBAG = "可爱捏"
    STRINGS.RECIPE_DESC.CATBIGBAG = "领养一只猫咪"
else
    STRINGS.NAMES.CATBACK = "Kitty Bag"
    STRINGS.CHARACTERS.GENERIC.DESCRIBE.CATBACK = "A cute kitty bag!"
    STRINGS.RECIPE_DESC.CATBACK = "A lovely little kitty bag~"

    STRINGS.NAMES.CATBIGBAG = "cat~~"
    STRINGS.CHARACTERS.GENERIC.DESCRIBE.CATBIGBAG = "cute!"
    STRINGS.RECIPE_DESC.CATBIGBAG = "get a cute cat~"
end

------容器 widget 定义（照抄 master bigbag_ui，去掉 dragtyp）
local params = {}
local gridsize = 66
local mis = 3.5 * gridsize

--小猫包：14格（7行2列），使用原版坎普斯背包UI资产
params.catback = {
    widget = {
        slotpos = {},
        animbank = "ui_krampusbag_2x8",
        animbuild = "ui_krampusbag_2x8",
        pos = Vector3(-5, -120, 0),
    },
    issidewidget = true,
    type = "pack",
    openlimit = 1,
}
for y = 0, 6 do
    table.insert(params.catback.widget.slotpos, Vector3(-162, -75 * y + 240, 0))
    table.insert(params.catback.widget.slotpos, Vector3(-162 + 75, -75 * y + 240, 0))
end
--禁止小猫包套小猫包
function params.catback.itemtestfn(container, item, slot)
    return item.prefab ~= "catback"
end

--猫咪包：按配置四档尺寸
if TUNING.CATBACK_BIGBAGSIZE == 1 then
    --8x3 24格
    params.catbigbag = {
        widget = {
            slotpos = {},
            animbank = "ui_krampusbag_2x8",
            animbuild = "ui_bigbag_3x8",
            pos = Vector3(-150, -120, 0),
        },
        issidewidget = true,
        type = "pack",
        openlimit = 1,
    }
    for y = 0, 7 do
        table.insert(params.catbigbag.widget.slotpos, Vector3(-131 - 75, -75 * y + 264, 0))
        table.insert(params.catbigbag.widget.slotpos, Vector3(-131, -75 * y + 264, 0))
        table.insert(params.catbigbag.widget.slotpos, Vector3(-131 + 75, -75 * y + 264, 0))
    end
elseif TUNING.CATBACK_BIGBAGSIZE == 3 then
    --8x6 48格
    params.catbigbag = {
        widget = {
            slotpos = {},
            bgatlas = "images/bigbagbg_8x6.xml",
            bgimage = "bigbagbg_8x6.tex",
            pos = Vector3(-150, -120, 0),
        },
        issidewidget = true,
        type = "pack",
        openlimit = 1,
    }
    for n = 0, 7 do
        for x = 1, 6 do
            table.insert(params.catbigbag.widget.slotpos, Vector3(x * gridsize - mis, 462 - mis - n * gridsize, 0))
        end
    end
elseif TUNING.CATBACK_BIGBAGSIZE == 4 then
    --8x8 64格
    params.catbigbag = {
        widget = {
            slotpos = {},
            bgatlas = "images/bigbagbg_8x8.xml",
            bgimage = "bigbagbg_8x8.tex",
            pos = Vector3(-150, -120, 0),
        },
        issidewidget = true,
        type = "pack",
        openlimit = 1,
    }
    for n = 0, 7 do
        for x = 0, 7 do
            table.insert(params.catbigbag.widget.slotpos, Vector3(x * gridsize - mis, 462 - mis - n * gridsize, 0))
        end
    end
else
    --默认 8x4 32格
    params.catbigbag = {
        widget = {
            slotpos = {},
            animbank = "ui_krampusbag_2x8",
            animbuild = "ui_bigbag_4x8",
            pos = Vector3(-150, -120, 0),
        },
        issidewidget = true,
        type = "pack",
        openlimit = 1,
    }
    for y = 0, 7 do
        table.insert(params.catbigbag.widget.slotpos, Vector3(-168 - 75, -75 * y + 266, 0))
        table.insert(params.catbigbag.widget.slotpos, Vector3(-168, -75 * y + 266, 0))
        table.insert(params.catbigbag.widget.slotpos, Vector3(-168 + 75, -75 * y + 266, 0))
        table.insert(params.catbigbag.widget.slotpos, Vector3(-168 + 150, -75 * y + 266, 0))
    end
end
--禁止猫咪包套猫咪包
function params.catbigbag.itemtestfn(container, item, slot)
    return item.prefab ~= "catbigbag"
end

--注册容器
local containers = require("containers")
for _, v in pairs(params) do
    containers.MAXITEMSLOTS = math.max(containers.MAXITEMSLOTS, v.widget.slotpos ~= nil and #v.widget.slotpos or 0)
end
local oldwidgetsetup = containers.widgetsetup
function containers.widgetsetup(container, prefab, data, ...)
    local p = data or params[prefab or container.inst.prefab]
    if p ~= nil then
        for k, v in pairs(p) do
            container[k] = v
        end
        container:SetNumSlots(container.widget.slotpos ~= nil and #container.widget.slotpos or 0)
    else
        return oldwidgetsetup(container, prefab, data, ...)
    end
end

------制作配方（材料照抄 master，科技门槛按配置）
if GetModConfigData("catback_can_craft") then
    local tec = GLOBAL.TECH.MAGIC_TWO
    local RcpType = TUNING.ROOMCAR_BIGBAG_RECIPE
    if RcpType == 1 then
        tec = GLOBAL.TECH.NONE
    elseif RcpType == 2 then
        tec = GLOBAL.TECH.SCIENCE_ONE
    elseif RcpType == 3 then
        tec = GLOBAL.TECH.SCIENCE_TWO
    elseif RcpType == 4 then
        tec = GLOBAL.TECH.MAGIC_ONE
    end

    AddRecipe2("catback_n",
            { Ingredient("goldnugget", 20),
              Ingredient("pigskin", 10),
              Ingredient("nightmarefuel", 20),
              Ingredient("silk", 20),
              Ingredient("bearger_fur", 2),
              Ingredient("dragon_scales", 2),
              Ingredient("goose_feather", 3),
              Ingredient("minotaurhorn", 1) },
            tec,
            { atlas = "images/inventoryimages/catback.xml", image = "catback.tex", product = "catback" },
            { "CONTAINERS" })

    AddRecipe2("catbigbag_n",
            { Ingredient("goldnugget", 80),
              Ingredient("pigskin", 40),
              Ingredient("nightmarefuel", 80),
              Ingredient("silk", 80),
              Ingredient("bearger_fur", 10),
              Ingredient("dragon_scales", 10),
              Ingredient("goose_feather", 20),
              Ingredient("minotaurhorn", 2) },
            tec,
            { atlas = "images/inventoryimages/catback.xml", image = "catback.tex", product = "catbigbag" },
            { "CONTAINERS" })
end

--2个小猫包兑换1个猫咪包
if TUNING.CATBACK_TO_CATBIGBAG then
    AddRecipe2("catbigbag_n2",
            { Ingredient("catback", 2) },
            GLOBAL.TECH.MAGIC_TWO,
            { no_deconstruction = true, atlas = "images/inventoryimages/catback.xml", image = "catback.tex", product = "catbigbag" },
            { "CONTAINERS" })
end

------恒温：装备期间每帧把玩家体温维持在初始舒适温度，而不是只在装备瞬间触发一次
AddComponentPostInit("temperature", function(Temperature, inst)
    local old_OnUpdate = Temperature.OnUpdate
    if old_OnUpdate == nil then
        return
    end
    function Temperature:OnUpdate(dt, ...)
        old_OnUpdate(self, dt, ...)
        if (inst.catback_protect or inst.catbigbag_protect) and self.settemp == nil and self.current ~= nil then
            self:SetTemperature(TUNING.STARTING_TEMP)
        end
    end
end)

------包内物品免疫腐坏（含蘑菇云等特殊腐坏来源）
if GetModConfigData("catback_fresh_resist") then
    AddComponentPostInit("perishable", function(self)
        local OldReducePercent = self.ReducePercent
        function self:ReducePercent(amount, ...)
            local item = self.inst
            if item and item:IsInLimbo() then
                local owner = item.components.inventoryitem ~= nil and item.components.inventoryitem.owner or nil
                if owner and owner.components.container ~= nil and amount > 0 and
                        owner:HasOneOfTags({ "catback", "catbigbag" }) then
                    return
                end
            end
            return OldReducePercent(self, amount, ...)
        end
    end)
end

------皮肤注册（复用合集皮肤系统 cap_skin_load）
table.insert(TUNING.cap_skin_item_list, "catback")

--table.insert(TUNING.cap_skin_skin_list, { "catback", "catbackym", "小可爱", "idle" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz0", "恶魔之翼", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz1", "信仰之翼", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz2", "炎热之火", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz3", "电光飞驰", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz4", "湛蓝天空", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz5", "炎魔之翼", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz6", "魅惑之光", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz7", "阿波罗", "anim" })
table.insert(TUNING.cap_skin_skin_list, { "catback", "cbdz8", "紫蝶", "anim" })

------默认外观：未选择皮肤时小猫包显示 catbackym（若皮肤随后应用，皮肤系统会覆盖，互不冲突）
AddPrefabPostInit("catback", function(inst)
    if inst:GetSkinName() ~= nil then
        return
    end
    inst.AnimState:SetBank("catbackym")
    inst.AnimState:SetBuild("catbackym")
    inst.AnimState:PlayAnimation("idle")
    if inst.components.inventoryitem ~= nil then
        inst.components.inventoryitem.atlasname = "images/inventoryimages/catbackym.xml"
        inst.components.inventoryitem:ChangeImageName("catbackym")
    end
end)

------信息面板（Info Panel）：悬停时显示上次CD时间（last_do_cycle_day）
--自述契约见 modules/info_panel/main/ipdst_entityinfo.lua 的 Sec_External：
--inst.ipdst_describe = function(inst, player, add) add(前缀, 值, 颜色, 分组, opts) end
--仅在服务端采集实体信息时被调用，面板未启用时这里只是挂在实例上的一个字段。
local ipdst_lang = nil
local function IpdstL(s)
    if ipdst_lang == nil then
        local ok, i18n = GLOBAL.pcall(GLOBAL.require, "ipdst_i18n")
        ipdst_lang = (ok and type(i18n) == "table" and type(i18n.T) == "function") and i18n or false
    end
    return ipdst_lang and ipdst_lang.T(s) or s
end

local function CatbackDescribe(inst, player, add)
    if type(add) ~= "function" then
        return
    end
    local day = inst.last_do_cycle_day
    if type(day) ~= "number" or day ~= day or day == math.huge or day == -math.huge then
        add(IpdstL("上次CD:"), IpdstL("未触发"), "resource", "gear")
        return
    end
    add(IpdstL("上次CD:"), string.format(IpdstL("世界第%d天"), math.floor(day)), "resource", "gear")
end

AddPrefabPostInit("catback", function(inst)
    inst.ipdst_describe = CatbackDescribe
end)

AddPrefabPostInit("catbigbag", function(inst)
    inst.ipdst_describe = CatbackDescribe
end)

------风滚草掉落（复用「趣味风滚草」既有掉率/倍率配置）
if GetModConfigData("catback_tumbleweed_drop") then
    local tumbleweed_item_rates_l = GetModConfigData("tumbleweed_item_rates")
    local tumbleweed_item_multiple_l = GetModConfigData("tumbleweed_item_multiple")
    local cap_item_multiple_l = GetModConfigData("cap_item_multiple")
    if tumbleweed_item_multiple_l == nil or tumbleweed_item_multiple_l == false or tumbleweed_item_multiple_l < 0 then
        tumbleweed_item_multiple_l = 1
    end
    if cap_item_multiple_l == nil or cap_item_multiple_l == false or cap_item_multiple_l < 0 then
        cap_item_multiple_l = 1
    end

    if GetModConfigData("interesting_tumbleweed_switch") and type(tumbleweed_item_rates_l) == "number" and tumbleweed_item_rates_l > 0 and TUNING.INTERESTING_TUMBLEWEED_ENABLE then
        TUNING.TUMBLEWEED_RESOURCES_EXPAND = TUNING.TUMBLEWEED_RESOURCES_EXPAND or {}
        TUNING.TUMBLEWEED_RESOURCES_EXPAND.catback_resources = {
            resourcesList = {
                { chance = tumbleweed_item_rates_l * 0.0001 * cap_item_multiple_l, --权重
                  item = "catback",
                  aggro = false,
                  announce = true, --开出后全服公告
                  season = 15, --四季均有季节加成
                }
            },
            multiple = tumbleweed_item_multiple_l,
            weightClass = "goodMax", --稀有有益资源，掉率随幸运值浮动较大
        }
    end
end