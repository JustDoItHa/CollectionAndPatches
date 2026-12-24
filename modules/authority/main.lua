-- 权限模块统一入口
-- 整合自"玩家物品权限/防熊"(protector)与"河蟹防熊锁"(hexie)
-- 两套方案的动作钩子互斥，通过 authority_mode 二选一

-- 小穹绑定物品(风铃花/风铃草)权限兼容，需在两个后端之前加载
modimport("modules/authority/sora_compat.lua")

local authority_mode = GetModConfigData("authority_mode")
if authority_mode == "hexie" then
    modimport("modules/authority/hexie/main.lua")
else
    modimport("modules/authority/protector/main.lua")
end