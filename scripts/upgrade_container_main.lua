modimport("modules/upgrade_container/main/mods_change.lua")

ChestUpgradePreInit()

--KRAMPUS_ONLY 时 pre.KrampusOnly 会强改 BACKPACK 配置，这里兜底保证背包相关 TUNING 一致
local BACKPACK_ON = GetModConfigData("BACKPACK") or GetModConfigData("KRAMPUS_ONLY")

TUNING.CHESTUPGRADE = {	--add to tuning so that they can be easily tuned
	MAX_LV			= GetModConfigData("MAX_LV"),
	MAX_PAGE		= GetModConfigData("PAGEABLE") and 15 or 1,

	DEGRADE_RATIO	= .5,						--math.min(GetModConfigData("DEGRADE_RATIO"), 1)
	DEGRADE_USE		= 1,						--GetModConfigData("DEGRADE_USE")

	SCALE_FACTOR	= GetModConfigData("SCALE_FACTOR"),

	MAXPACKSIZE		= BACKPACK_ON and GetModConfigData("BACKPACKSIZE") or 0,
	MAXPACKPAGE 	= BACKPACK_ON and GetModConfigData("BACKPACKPAGE") or 1,
	--krampus_sack 蜡纸特殊翻页升级的页数上限，见 container_upgrade.lua
	MAXPACKPAGE_KS	= BACKPACK_ON and (GetModConfigData("BACKPACKPAGE") + 4) or 1,
}

AddReplicableComponent("chestupgrade")

GLOBAL.ChestUpgrade = {}
GLOBAL.ChestUpgrade.AllUpgradeRecipes = {}

env.ChestUpgrade = GLOBAL.ChestUpgrade
env.AllUpgradeRecipes = ChestUpgrade.AllUpgradeRecipes

AllUpgradeRecipes.GetParams = function(allrecipes, prefab)
	local recipe = allrecipes[prefab]
	if recipe ~= nil and recipe.GetParams ~= nil then
		return recipe:GetParams()
	end
end

local containers = require("containers")

local chestmaxlv = (TUNING.CHESTUPGRADE.MAX_LV + 1) * (TUNING.CHESTUPGRADE.MAX_LV + 2) * TUNING.CHESTUPGRADE.MAX_PAGE
--背包真实上限：普通升级 base+2*MAXPACKSIZE（背包基础最大 2x7）；行/列升级(UPG_MODE~=1)可达 MAX_LV；坎普斯特殊页可达 MAXPACKPAGE_KS
local packmaxx = TUNING.CHESTUPGRADE.MAXPACKSIZE * 2 + 2
local packmaxy = TUNING.CHESTUPGRADE.MAXPACKSIZE * 2 + 7
if GetModConfigData("UPG_MODE") ~= 1 then
	packmaxx = math.max(packmaxx, TUNING.CHESTUPGRADE.MAX_LV)
	packmaxy = math.max(packmaxy, TUNING.CHESTUPGRADE.MAX_LV)
end
local packmaxlv = packmaxx * packmaxy * TUNING.CHESTUPGRADE.MAXPACKPAGE_KS
containers.MAXITEMSLOTS = math.max(containers.MAXITEMSLOTS, chestmaxlv, BACKPACK_ON and packmaxlv or 0)

modimport("modules/upgrade_container/main/strings.lua")
modimport("modules/upgrade_container/main/setup.lua")
modimport("modules/upgrade_container/main/recipes.lua")
modimport("modules/upgrade_container/main/container_upgrade.lua")
modimport("modules/upgrade_container/main/rpcs.lua")

if GetModConfigData("ALLCANUPG") then
	modimport("modules/upgrade_container/main/allupgable.lua")
end

modimport("modules/upgrade_container/main/widgets/container.lua")
modimport("modules/upgrade_container/main/widgets/inventorybar.lua")

--custom change
GLOBAL.ChestUpgrade.DISABLERS = {
	INV = false,				--widgets/inventorybar
	CONTAINER = GetModConfigData("COMPATIBLE_MODE"),--false,			--components/container
	INVENTORY = GetModConfigData("COMPATIBLE_MODE"),--false,			--prefabs/inventory_classifier
}

modimport("modules/upgrade_container/main/modules/inventorybar.lua")
modimport("modules/upgrade_container/main/modules/container.lua")
--modimport("modules/upgrade_container/main/modules/container_classifier.lua")
modimport("modules/upgrade_container/main/modules/inventory_classifier.lua")


ChestUpgradePostInit()