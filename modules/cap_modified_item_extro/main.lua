-- cap_modified_item_extro 独立物品扩展模块
-- 从「内容PLUS」提取的四个自定义物品/建筑：
--   黑色法杖(blackstaff)、霓庭灯/虹庭灯(baka_lamp)、兔子喷泉(change_fountain)、萝卜冰箱(venus_icebox)
-- 由 modmain 通过总开关 cap_modified_item_extro_switch 统一加载；
-- 各子功能仍保留自身的配置门控，prefab 文件依旧位于 scripts/prefabs/（DST 按固定路径加载 PrefabFiles）。

-- 黑色法杖：prefab 与 postinit 始终注册，制作配方由 blackstaff_make 控制
modimport("modules/cap_modified_item_extro/blackstaff_main.lua")

-- 萝卜冰箱：整体由 venus_icebox_switches 控制
if GetModConfigData("venus_icebox_switches") then
    modimport("modules/cap_modified_item_extro/venus_icebox_main.lua")
end

-- 霓庭灯/虹庭灯(baka_lamp) 与 兔子喷泉(rabbit_house)：各自在文件内部门控
modimport("modules/cap_modified_item_extro/lamp_fountain_main.lua")
