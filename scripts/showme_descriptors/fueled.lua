-- fueled 组件：建筑燃料（火堆/结构）与服饰、工具耐久
local SPICIAL_STRUCTURES = { campfire = true, coldfire = true } -- 非结构但也显示建筑燃料的火堆类

local function GetFuelTime(self)
    local rate = self.rate * self.rate_modifiers:Get()
    if rate > 0 and rate < math.huge then
        local time = self.currentfuel / rate
        if time >= 0 and time < math.huge then
            return time
        end
    end
end

local Describe = function(self, context)
    local entity = context.entity
    local prefab = entity.prefab
    local config = context.config.client
    local show_fuel = config.show_fuel and context.config.server.show_fuel
    local wear_style = config.show_equipment_fuel_time
    local percent = self:GetPercent()
    local show_structure = percent > 0 and (SPICIAL_STRUCTURES[prefab] or entity:HasTag("structure"))
    local fuel_type, secondary_type = self.fueltype, self.secondaryfueltype
    local show_wear = wear_style and context.config.server.show_equipment_fuel_time and not entity:HasTag("hide_percentage") and (
        (fuel_type == FUELTYPE.USAGE or secondary_type == FUELTYPE.USAGE) and not (self.no_sewing or entity:HasTag("heatrock"))
        or fuel_type == FUELTYPE.CAVE or secondary_type == FUELTYPE.CAVE
        or fuel_type == FUELTYPE.WORMLIGHT or secondary_type == FUELTYPE.WORMLIGHT
        or (fuel_type == FUELTYPE.NIGHTMARE or secondary_type == FUELTYPE.NIGHTMARE) and self.accepting
            and not (entity:HasTag("pocketwatch") or entity:HasTag("fossil") or entity:HasTag("structure") or entity:HasTag("book"))
        or (fuel_type == FUELTYPE.MAGIC or secondary_type == FUELTYPE.MAGIC) and not (entity:HasTag("structure") or prefab == "miniboatlantern")
        or prefab == "torch" or prefab == "lighter" or prefab == "nightstick" or prefab == "minifan" or prefab == "walking_stick"
    )
    if not (show_structure or show_wear) then
        return nil
    end

    -- 正速率的未使用物品仍预览恢复使用后的时长；零速率或回充时没有耗尽倒计时
    local fuel_time = GetFuelTime(self)
    local efficiency = show_structure and show_fuel and self.bonusmult ~= nil and self.bonusmult > 1 and self.bonusmult
    local wear_days = fuel_time and show_wear and wear_style ~= 1
        and context.utils.round2(fuel_time / TUNING.TOTAL_DAY_TIME, 2) or nil
    return {
        data_key = "fueled_details",
        params = {
            fuel_time or "",
            math.floor(percent * 100),
            fuel_time and not self.consuming and 1 or 0,
            show_structure and 1 or 0,
            efficiency or "",
            show_wear and wear_style or "",
            wear_days,
        },
    }
end

return {
    Describe = Describe
}