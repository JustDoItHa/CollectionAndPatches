GLOBAL.setmetatable(env, { __index = function(t, k)
    return GLOBAL.rawget(GLOBAL, k)
end })
TUNING = TUNING or GLOBAL.TUNING
TheNet = TheNet or GLOBAL.TheNet
--检测服务器mod是否开启
local enablemods_cache = nil
local function get_enablemods()
    if enablemods_cache then
        return enablemods_cache
    end
    enablemods_cache = {}
    --遍历mod的加载列表
    for _, dir in pairs(KnownModIndex:GetModsToLoad(true)) do
        local info = KnownModIndex:GetModInfo(dir)
        local modname = info and info.name or "unknow"
        enablemods_cache[dir] = modname   --把mod名字存在表里
    end
    return enablemods_cache
end
local function modenable(name)
    local enablemods = get_enablemods()
    if type(name) == "table" then
        for _, s in pairs(name) do
            for k, v in pairs(enablemods) do
                if v and (k:match(s) or v:match(s)) then
                    return true
                end
            end
        end
    elseif type(name) == "string" then
        for k, v in pairs(enablemods) do
            if v and (k:match(name) or v:match(name)) then
                return true
            end
        end
    end

    return false
end

function keepNDecimalPlaces(decimal, n)
    -----------------------四舍五入保留n位小数的代码
    if type(decimal) ~= "number" then
        print('四舍五入错误', decimal)
        return
    end
    local h = math.pow(10, n or 0)
    return math.floor((decimal * h) + 0.5) / h
end
GLOBAL.keepNDecimalPlaces = keepNDecimalPlaces
TUNING.CAP_MOD_NAME = env.modname
PrefabFiles = {}
Assets = {}

TUNING.cap_skin_item_list = {} --有皮肤的item列表

TUNING.cap_skin_skin_list = {} --皮肤映射列表
------加载资源
--modimport("scripts/mod_assets.lua")

local max_player_num = GetModConfigData("max_player_num") or 0

-- 服务器人数
if max_player_num > 0 then
    TheNet:SetDefaultMaxPlayers(max_player_num)
end

TUNING.OPTIMISE_ANNOUNCEMENT = GetModConfigData("optimiseAnnouncement")
TUNING.FUNCTIONAL_MEDAL_ENABLE = modenable({ "1909182187", "能力勋章", "Functional Medal" })
TUNING.YEYU_NILXIN_ENABLE = modenable({ "2736985627", "2626800998", "夜雨心空" })
TUNING.YEYU_NILXIN_XIUXIAN_ENABLE = modenable({ "2736985627", "2626800998", "夜雨心空" }) and modenable("修仙世界额外")
TUNING.ELAINA_ENABLE = modenable({ "2578692071", "魔女之旅" })
TUNING.SORA_ENABLE = modenable({ "1638724235", "小穹" })
TUNING.ARIA_CRYSTAL_ENABLE = modenable({ "2418617371", "Aria Crystal", "Aria Crystal", "Aria", "艾丽娅", "艾丽娅·克莉丝塔露" })
TUNING.UI_DRAGGABLE_ENABLE = modenable({ "2885137047", "UI拖拽缩放" })
TUNING.QIHUANJIANGLIN_ENABLE = modenable({ "2867435690", "2790273347", "奇幻降临：永恒终焉", "永恒终焉" }) or modenable({ "2898657309", "2958351483", "奇幻降临：第四人称", "第四人称" }) or modenable({ "2965155245", "第四人称：主线重载", "第四人称" }) or modenable({ "3288693628" })
TUNING.HEAP_OF_FOOD_ENABLE = modenable({ "2334209327", "Heap of Foods" })
TUNING.INTERESTING_TUMBLEWEED_ENABLE = modenable({ "1944492666", "Interesting Tumbleweed" }) or modenable({ "3009509015", "Interesting Tumbleweed" })
TUNING.MAUSER_RIFLE_BAYONET_ENABLE = modenable({ "955048205", "Mauser Rifle & Bayonet" })
TUNING.LEGION_ENABLE = modenable({ "1392778117", "legion", "Legion-棱镜" })
TUNING.SUCCULENT_PLANT_ENABLE = modenable({ "2441790846", "Succulent plant", "多肉植物" })
TUNING.NDNR_ENABLE = modenable({ "2823458540", "富贵险中求", "ndnr", "富贵险中求(No Danger No Rich)" })
TUNING.ARIA_ENABLE = modenable({ "2418617371", "艾丽娅·克莉丝塔露（重置版）" })
TUNING.SIMPLE_ECONOMY_FOR_RX = modenable({ "2846621983", "简单经济学(改专用)" }) or modenable({ "3534249670", "简单经济学(改专用)" })
TUNING.AOLAI_MYTH = modenable({ "3014738585", "神话：傲来神仙境" })
TUNING.CHERRY_FOREST_ENABLE = modenable({ "1289779251", "Cherry Forest" })
TUNING.CCS_MOD_ENABLE = modenable({ "3043439883", "魔卡少女小樱（百变小樱）", "魔卡少女小樱" })
TUNING.MCW_MOD_ENABLE = modenable({ "3152056502", "冰川镜华(万圣节)", "冰川镜华" })
TUNING.MYTH_THEME_ENABLE = modenable({ "1991746508", "Myth Words Theme-神话书说主题" })
TUNING.DENGXIAN_ENABLE = modenable({ "3235319974", "登仙" })
TUNING.ADDITIONAL_ITEM_PACKAGE_ENABLE = modenable({ "1085586145", "额外物品包" })
TUNING.MIAO_PACKBOX_ENABLE = modenable({ "1545370686", "Packbox(miao) (sua khoang cach )" })
--TUNING.TROPICAL_ENABLE = modenable({ "1505270912", "热带体验 | 海难哈姆雷特生态：来自域外" },{"2986194136","热带冒险：乘风破浪！"})
TUNING.TROPICAL_ENABLE = modenable({ "2986194136", "热带冒险：乘风破浪！" })
TUNING.LEGEND_AND_SEA_ENABLE = modenable({ "2979177306", "[DST]海洋传说-Legend and sea" })
TUNING.CHUANQIWUQI_MOD_ENABLE = modenable({ "3096210166", "传奇武器-附魔强化" })
TUNING.ZHIJIANGWANGSHI_MOD_ENABLE = modenable({ "2992200942", "枝江往事" })
TUNING.TONGHUASHIJIE_MOD_ENABLE = modenable({ "3288149713", "童话世界", "Fairy Tales" })
TUNING.JIANJIADANGKUANGXI_MOD_ENABLE = modenable({ "2928810007", "建家党狂喜" })
TUNING.DURIRUNIAN_MOD_ENABLE = modenable({ "2845206007", "如日如年" })
TUNING.TASTE_FUN_ENABLE = modenable({ "3347972161","趣味食物","食趣" })
-----------------------------
TUNING.DEATH_COUNTER_SHOW_TITLE = GetModConfigData("death_counter_show_title")
TUNING.ELAINA_START_MONV_FAVORITE_LIMIT = GetModConfigData("elaina_start_monv_favorite_limit") or 50
---限制打包物品
TUNING.CANT_PACK_ITEMS = {
    multiplayer_portal = true, --天体门
    pigking = true, --猪王
    antlion = true, --蚁狮
    crabking = true, --帝王蟹
    beequeenhivegrown = true, --蜂王窝-底座
    statueglommer = true, --格罗姆雕像
    oasislake = true, --绿洲
    archive_switch = true, --档案馆华丽的基座
    archive_portal = true, --档案馆传送门
    archive_lockbox_dispencer = true, --知识饮水器
    archive_centipede = true, --远古哨兵蜈蚣
    archive_centipede_husk = true, --远古哨兵壳
    atrium_gate = true, --远古大门
    monkeyqueen = true, --月亮码头女王
    monkeyisland_portal = true, --非自然传送门
    toadstool_cap = true, --毒菌蟾蜍蘑菇
    elecourmaline = true, --电器台
    elecourmaline_keystone = true, --
    moondungeon = true, --月的地下城
    siving_thetree = true, --子圭神木岩
    myth_rhino_desk = true, --三犀牛台
    myth_chang_e = true, --嫦娥
    myth_store = true, --小店
    myth_store_construction = true, --未完成的小店
    myth_shop = true, --小店
    myth_shop_animals = true,
    myth_shop_foods = true,
    myth_shop_ingredient = true,
    myth_shop_numerology = true,
    myth_shop_plants = true,
    myth_shop_rareitem = true,
    myth_shop_weapons = true,
    medal_spacetime_devourer = true, --时空吞噬者
    star_monv = true, --星辰魔女
    elaina_npc_qp = true, --星辰魔女对话框
    ntex_other_lz = true, --逆天而行修仙龙柱
    garden_entrance = true, --糖果屋
    garden_entrance1 = true, --糖果屋
    garden_exit = true, --糖果屋
    garden_exit1 = true, --糖果屋
    lg_shop_wanju = true, --海洋传说商店
    lg_shop_rain = true, --海洋传说商店
    lg_shop_thing = true, --海洋传说商店
    lg_shop_food = true, --海洋传说商店
    lg_shop_cloth = true, --海洋传说商店
    saddle_baggage = true,
    sora_pickhat = true,
    archive_pillar = true,
    tentacle_pillar = true,
    tentacle_pillar_hole = true, -- 大触手
    --beequeenhive= true,
    --klaus_sack= true,
    -- ancient_altar= true,
    -- ancient_altar_broken= true,
    cave_exit = true,
    cave_entrance = true,
    cave_entrance_ruins = true,
    cave_entrance_open = true,
    -- wormhole= true,
    -- minotaur_spawner= true,
    xd_llbx = true, --试炼宝箱
}

function testCantPackItem(target, forbidTable)
    local prefab = target.prefab
    if type(forbidTable) == "table" and next(forbidTable) then
        if target:HasTag("multiplayer_portal") or target:HasTag("garden_exit") or target:HasTag("myth_door") or target:HasTag("hua_door")
                or target.components.health or forbidTable[prefab]
        then
            return true
        end
    end
    return false
end

--隐藏管理员
if GetModConfigData("hide_admin_switch") then
    modimport("scripts/server_basic_setting/hide_admin.lua")
end

--投票限制
modimport("scripts/server_basic_setting/limit_vote.lua")

-- 一键挂机
if GetModConfigData("invincible_status_switch") then
    modimport("scripts/invincible_status_main.lua")
end

--宣告优化
if TUNING.OPTIMISE_ANNOUNCEMENT then
    modimport("scripts/server_basic_setting/optimise_announcement.lua")
end

--监控玩家行为
modimport("scripts/server_basic_setting/spy_player_action.lua")


--堆叠指令
if GetModConfigData("command_stack") == true then
    modimport("scripts/server_basic_setting/manager_players.lua")
end

--修复标签问题
if GetModConfigData("beta_function_switch") and GetModConfigData("fix_tags_overflow_switch") then

    if GetModConfigData("fix_tags_overflow_switch") == 1 then
        -- modimport("scripts/tags_for_additional.lua")
        --引用风铃code
        modimport("scripts/moretags.lua")
        -- for k, v in pairs(additional_tags_to_fix) do
        --     RegTag(v)
        -- end
    elseif GetModConfigData("fix_tags_overflow_switch") == 2 then
        modimport("scripts/extend_tags.lua")
    end

end

-- 鼠标滚轮控制拿起的物品的数量
if GetModConfigData("change_stack_num_by_mousewheel_switch") then
    modimport("scripts/change_stack_num_by_mousewheel.lua")
end

-- 死亡不掉落
if GetModConfigData("dont_drop") == true then
    modimport("scripts/dont_drop.lua")
end

-- 五格装备栏
if GetModConfigData("extra_equip_slots") == true then
    modimport("modules/extra_equip_slots/main.lua")
end

-- 二本垃圾清理
if GetModConfigData("clean_garbage") == true then
    modimport("scripts/clean_garbage.lua")
end

-- 掉落堆叠范围
if GetModConfigData("auto_stack_range") > 0 then
    modimport("scripts/drop_stack.lua")
end

-- 物品堆叠数量、更多物品可堆叠
if GetModConfigData("cap_stack_size_switch") then
    modimport("scripts/stack_size.lua")
end

-- 睡觉收益
if GetModConfigData("sleeping_buff_switch") then
    modimport("scripts/sleeping_buff_main.lua")
end

-- 死亡次数累计
if GetModConfigData("death_counter_switch") then
    modimport("scripts/death_counter_main.lua")
end


-- 防止生物灭绝
if GetModConfigData("prevent_creature_extinction_switch") then
    modimport("scripts/prevent_creature_extinction_main.lua")
end

-- 生存天数奖励
if GetModConfigData('reward_for_survival') then
    modimport("scripts/widgets/reward_day")
end


-- 木牌传送
if GetModConfigData("fast_travel") == true then
    local locale_l = LOC.GetLocaleCode()
    if locale_l == "zht" or locale_l == "zh" then
        modimport("scripts/lang/nana_teleport_cn.lua")
    else
        modimport("scripts/lang/nana_teleport_en.lua")
    end

    modimport("scripts/fast_travel.lua")
end

-- 死亡复活重生（复活指令与复活按钮已合并为一个模块）
if GetModConfigData("restart_set") == true then
    modimport("scripts/restart_set.lua")
end

--冰箱返鲜
if GetModConfigData("smart_minisign_switch") == true then
    modimport("scripts/smart_minisign_main.lua")
end


--冰箱返鲜
if GetModConfigData("common_container_preserve") == true then
    modimport("scripts/common_container_preserve_main.lua")
end

--快速工作
if GetModConfigData("quick_work") == true then
    modimport("scripts/quick_work.lua")
end

--陷阱增强
if GetModConfigData("trap_enhance") == true then
    modimport("scripts/trap_enhance.lua")
end

--小穹补丁
if GetModConfigData("sora_patches_switch") and TUNING.SORA_ENABLE then
    modimport("scripts/sora_patches.lua")
end
--夜雨心空补丁
if GetModConfigData("yeyu_nilxin_patches_switch") and TUNING.YEYU_NILXIN_ENABLE then
    modimport("scripts/yeyu_nilxin_patches.lua")
end

--伊蕾娜
if GetModConfigData("elaina_patches_switch") and TUNING.ELAINA_ENABLE and GetModConfigData("elaina_additional_skin_switch") then
    modimport("scripts/elainaskin.lua")
end

if GetModConfigData("elaina_patches_switch") and TUNING.ELAINA_ENABLE then
    modimport("scripts/elaina_patches.lua")
end

--奇幻降临
if GetModConfigData("ab_patches_switch") and TUNING.QIHUANJIANGLIN_ENABLE then
    TUNING.AB_BOBBIN_C_CD_SETTING = GetModConfigData("ab_bobbin_c_cd_setting") or 1000
    modimport("scripts/ab_patches.lua")
end

--水晶领主
if GetModConfigData("aria_patches_switch") and TUNING.ARIA_ENABLE then
    modimport("scripts/aria_patches.lua")
end

--乃木园子
if GetModConfigData("yuanzi_patches_switch") then
    modimport("scripts/yuanzi_patches.lua")
end

-- 璇儿
if GetModConfigData("xuaner_patches_switch") then
    modimport("scripts/xuaner_patches.lua")
end
-- 士条怜
if modenable("士条怜") then
    modimport("scripts/rei_patches.lua")
end

--时崎狂三
if GetModConfigData("kurumi_patches_switch") then
    modimport("scripts/kurumi_patches.lua")
end
--魔法少女小樱
if TUNING.CCS_MOD_ENABLE and GetModConfigData("ccs_patches_switch") then
    modimport("scripts/ccs_patches.lua")
end

--冰川镜华
if TUNING.MCW_MOD_ENABLE and GetModConfigData("mcw_patches_switch") then
    modimport("scripts/mcw_patches.lua")
end

--蘑菇农场
if GetModConfigData("improve_mushroom_planters_switch") then
    modimport("scripts/improve_mushroom_planters.lua")
end

--月亮书籍
if GetModConfigData("add_moon_book_switch") then
    modimport("scripts/moon_book_main.lua")
end

--嫦娥mod物品
if GetModConfigData("mod_change_part_switch") then
    modimport("cn/mod_change_part_strings.lua")
    modimport("scripts/mod_change_part_main.lua")
end

--Show Me 信息显示（启用 Info Panel 信息面板时停用，避免两个悬停信息面板同时生效）
if GetModConfigData("show_me_switch") and (not GetModConfigData("ipdst_switch")) then
    modimport("modules/show_me/main.lua")
end

--物品查找高亮
if GetModConfigData("item_highlight_switch") then
    modimport("modules/item_highlight/main.lua")
end

--容器内容高亮二
if GetModConfigData("container_high_light_switch_2") and (not GetModConfigData("item_highlight_switch")) then
    modimport("modules/item_highlight/container_highlight_2.lua")
end

--Info Panel 信息面板(合并自 Info Panel DST 模组)
if GetModConfigData("ipdst_switch") then
    modimport("modules/info_panel/main.lua")
end

--神话书说补丁
if GetModConfigData("myth_patches_switch") then
    modimport("scripts/myth_patches.lua")
end

--怠惰科技补丁
if GetModConfigData("lazy_technology_patches_switch") then
    modimport("scripts/lazyTechnology.lua")
end

--小房子可种植补丁
if GetModConfigData("sweet_house_patches_switch") then
    modimport("scripts/sweet_house.lua")
end

--红锅补丁
if GetModConfigData("red_pot_for_everyone_switch") then
    modimport("scripts/redpot_patches.lua")
end

--风滚草补丁-通用（检测到花样风滚草 mod 或开启总开关时，只要防错补丁开启即加载）
if (TUNING.INTERESTING_TUMBLEWEED_ENABLE or GetModConfigData("interesting_tumbleweed_switch")) and GetModConfigData("tumbleweed_prevent_error_patch_switch") then
    modimport("scripts/tumbleweed_prevent_error_patch.lua")
end
--风滚草补丁-祝福
if GetModConfigData("interesting_tumbleweed_switch") and GetModConfigData("tumbleweed_add_more_easter_egg_switch") then
    modimport("scripts/tumbleweed_add_more_easter_egg.lua")
end
--风滚草补丁-模组物品
if GetModConfigData("interesting_tumbleweed_switch") and GetModConfigData("tumbleweed_add_more_item_switch") then
    modimport("scripts/tumbleweed_more_item_patch.lua")
end
--风滚草补丁-地图刷新位置
if GetModConfigData("interesting_tumbleweed_switch") and GetModConfigData("interesting_tumbleweed_refresh_switch") then
    modimport("scripts/tumbleweed_refresh_patch.lua")
end

--能力勋章补丁
if TUNING.FUNCTIONAL_MEDAL_ENABLE and GetModConfigData("medal_patch_switch") then
    modimport("scripts/tumbleweed_prevent_error_patch.lua")
    modimport("scripts/medal_patches.lua")
end

--码头套装增强
if GetModConfigData("dock_kit_enhance_switch") then
    modimport("scripts/dock_kit_main.lua")
end

--龙鳞冰炉
modimport("scripts/ice_furnace.lua")

--独立物品扩展模块（黑色法杖/霓庭灯虹庭灯/兔子喷泉/萝卜冰箱，从内容PLUS提取）
if GetModConfigData("cap_modified_item_extro_switch") then
    modimport("modules/cap_modified_item_extro/main.lua")
end

--移除某些东西
if GetModConfigData("remove_something") then
    modimport("scripts/remove_something.lua")
end
--填海造海道具
if GetModConfigData("canal_plow") then
    modimport("scripts/canal_plow_main.lua")
end
--发光的瓶子
if GetModConfigData("light_bottle_switch") then
    modimport("scripts/light_bottle_main.lua")
end

--移除boss间仇恨
if GetModConfigData("remove_boss_taunted") then
    modimport("scripts/remove_boss_taunted.lua")
end

--boss掉落增多
if GetModConfigData("boss_prop_more_drop_switch") then
    modimport("scripts/boss_prop_more_drop_main.lua")
end

--自定义开局
if GetModConfigData("self_define_start_switch") then
    modimport("modules/self_define_start/self_define_start_main.lua")
end

--随机蓝图掉落
if GetModConfigData("random_blueprint_drop") then
    modimport("scripts/random_blueprint_drop_main.lua")
end

--小猫包/猫咪包（从 master 分支 bigbag 模块提取的独立版本）
if GetModConfigData("catback_switch") then
    --prefab 内沿用 master 的 TUNING.ROOMCAR_BIGBAG_* 命名，这里由 catback_* 配置项映射
    TUNING.ROOMCAR_BIGBAG_LANG = GetModConfigData("catback_lang")
    TUNING.ROOMCAR_BIGBAG_RECIPE = GetModConfigData("catback_recipe")
    TUNING.ROOMCAR_BIGBAG_FRESH = GetModConfigData("catback_fresh")
    TUNING.ROOMCAR_BIGBAG_STACK = GetModConfigData("catback_stack")
    TUNING.ROOMCAR_BIGBAG_WATER = GetModConfigData("catback_water")
    TUNING.ROOMCAR_BIGBAG_KEEPFRESH = GetModConfigData("catback_keepfresh")
    TUNING.CATBACK_BIGBAGSIZE = GetModConfigData("catbigbag_size")
    TUNING.CATBACK_TO_CATBIGBAG = GetModConfigData("catback_to_catbigbag")
    TUNING.CANT_PACK_ITEMS.catbigbag = true --猫咪包禁止打包
    modimport("scripts/catback_main.lua")
end

--强力清理
if GetModConfigData("strong_leaner_switch") then
    modimport("modules/strongclean/main.lua")
end

--反作弊
if GetModConfigData("anti_cheat_switch") then
    modimport("scripts/anti_cheat.lua")
end

--自定义禁用角色
if GetModConfigData("remove_character_switch") then
    modimport("scripts/remove_character.lua")
end

--权限模块（权限/防熊 与 河蟹防熊锁 整合，authority_mode 二选一）
if GetModConfigData("authority_switch") then
    modimport("modules/authority/main.lua")
end

TUNING.RIPENING_PLANT_FREQUENCY = GetModConfigData("ripening_plant_frequency")

-- 微小游戏体验提升
if GetModConfigData("little_modify_for_pure_switch") then
    if GetModConfigData("show_bundle_content_switch") then
        modimport("modules/bundle/show_bundle.lua")
    end
    if GetModConfigData("smart_unwrap_bundle_switch") then
        modimport("modules/bundle/smart_unwrap.lua")
    end
    if GetModConfigData("combinable_equipment_switch") then
        modimport("modules/equipment/repairable_equipment.lua")
    end
    if GetModConfigData("naming_for_watches_switch") then
        modimport("modules/naming/nameable_watches.lua")
    end
    if GetModConfigData("glommer_statue_repairable_switch") then
        modimport("modules/creature/repairable_statueglommer.lua")
    end
    if GetModConfigData("block_pooping_switch") then
        modimport("modules/creature/blockable_pooping.lua")
    end
    if GetModConfigData("faster_trading_switch") then
        modimport("modules/actions/faster_trading_main.lua")
    end
    --- 猪王、鸟笼、蚁狮都可快速交易
    if GetModConfigData("faster_trading_for_multi_switch") and GetModConfigData("faster_trading_switch") ~= true then
        modimport("modules/actions/faster_trading_main2.lua")
    end

    if GetModConfigData("limit_ripening_plant_switch") then
        modimport("scripts/limit_ripening_plant.lua")
    end
    -- 亮茄定期死亡
    if GetModConfigData("CREATURE_DIE_TIME") then
        modimport("scripts/creature_die_time_patches.lua")
    end

    if GetModConfigData("beefalo_storage_switch") then
        modimport("scripts/beefalo_storage_main.lua")
    end

end

--驯牛状态
if GetModConfigData("beefalo_status_bar_switch") then
    modimport("scripts/beefalo_status_bar_main.lua")
end


--[[
新增授权码流程：
管理员聊天发送 生成授权码 → 服务器生成 8 位随机数字码，仅打印到服务器控制台/日志（不走公屏聊天、不走头顶气泡，附近玩家看不到），管理员头顶只提示"请查看服务器控制台/日志"
授权码 5 分钟有效、全服仅一枚、成功使用一次即作废；重复生成会覆盖旧码
玩家收到管理员私下转发的码后，聊天发送 激活 12345678 即升级为成员，并全服公告
已是成员/管理员使用不消耗码；码错误/过期只提示本人"授权码无效或已过期"
精确匹配 ^激活 %d+$ 才拦截，普通聊天（如"激活一下冰箱"）照常放行，不吞聊天
管理员指令用法一览（聊天框输入）
指令
权限
作用
生成授权码
仅管理员
生成一次性随机授权码（8位数字），显示在服务器控制台/日志中，5分钟内有效。将码私聊发给目标玩家
激活 <授权码>
任何玩家
例：激活 48291736。验证通过即升级为成员（一次性，用完作废）
add <序号>
仅管理员
直接提升指定玩家为成员。序号为玩家列表编号（按 Tab 计分板顺序，从 1 开始），如 add 3
del <序号>
仅管理员
将指定玩家降级为访客（并禁止其自动到期升级），如 del 3
find <物品> / 查找 <物品>
仅管理员
统计当前世界所有玩家身上（含背包、打包袋内）指定物品数量并公告。可用中文名或 prefab 名，如 查找 红宝石、find redgem
补充说明：
非管理员发送 生成授权码、add/del/find 等指令会被当作普通聊天放行（不拦截、不提示），与之前修复的"不吞聊天"策略一致
玩家仍有两条正常升级途径不受影响：存活满 visitortime 天自动升级、管理员白名单（whitelist.txt 服务端原生白名单）进服自动升级
授权码存于内存，服务器重启后自然失效，无残留风险
]]
--访客掉落
if GetModConfigData("passer_by_switch") then
    modimport("modules/passerby/passer_by_main.lua")
end

--UI拖拽缩放
if not TUNING.UI_DRAGGABLE_ENABLE and GetModConfigData("ui_button_badge_draggable_switch") then
    modimport("scripts/ui_button_badge_drag_main.lua")
end
--98K补丁
if GetModConfigData("m_98K_patches_switch") and TUNING.MAUSER_RIFLE_BAYONET_ENABLE then
    GLOBAL.MAUSER_PARAMS.RIFLE_DMG_R = GetModConfigData("m_98k_RIFLE_DMG_R_multi") or 1
    GLOBAL.MAUSER_PARAMS.RIFLE_DMG_M = GetModConfigData("m_98k_RIFLE_DMG_M_multi") or 1
    GLOBAL.MAUSER_PARAMS.BAYONET_DMG_2 = GetModConfigData("m_98k_BAYONET_DMG_2_multi") or 1
    GLOBAL.MAUSER_PARAMS.BAYONET_DMG_1 = GetModConfigData("m_98k_BAYONET_DMG_1_multi") or 1
end

modimport("scripts/mod_conflict_fix.lua")
modimport("scripts/blance_bug_fix.lua")

--修复组件动作表不同步导致的崩溃(componentactions.lua:3231)
modimport("scripts/fix_componentactions.lua")

--修复月台错误
modimport("scripts/fix_moon_beast_error.lua")

--跳世界数据同步及保护
if GetModConfigData("word_migrate_drop_sync_switch") or GetModConfigData("character_word_forbidden_option") then
    modimport("scripts/word_migrate_drop.lua")
end

--神秘强化炉
if GetModConfigData("wb_strengthen_switch") then
    modimport("scripts/wb_strengthenstove.lua")
end

--可升级容器/箱子
if GetModConfigData("upgrade_container_switch") then
    TUNING.CAP_DEGRADABLE = GetModConfigData("DEGRADABLE")
    TUNING.CAP_UPG_MODE = GetModConfigData("UPG_MODE")
    TUNING.CAP_PAGEABLE = GetModConfigData("PAGEABLE")
    TUNING.CAP_BACKPACKMODE = GetModConfigData("BACKPACKMODE")
    TUNING.CAP_EXPENSIVE_BACKPACK = GetModConfigData("EXPENSIVE_BACKPACK")
    modimport("scripts/upgrade_container_main.lua")
end

--- 生活质量
if GetModConfigData("beta_function_switch") then
    modimport("scripts/sgdeath.lua")

    if GetModConfigData("container_open_dont_drop_switch") then
        modimport("scripts/container_open_dont_drop.lua")
    end

    if GetModConfigData("container_sort_switch") then
        modimport("scripts/container_sort.lua")
    end
    if GetModConfigData("container_organize_preference") then
        modimport("scripts/container_organize.lua")
    end
    if GetModConfigData("give_item_optimize_switch") then
        modimport("scripts/giveitem_main.lua")
    end
    if GetModConfigData("fix_heap_of_food_switch") then
        TUNING.KYNO_BREWINGRECIPECARD_CHANCE = -1
        modimport("scripts/heap_of_food_fix.lua")
    end

    --Heap Of food 汉化
    if GetModConfigData("heap_of_food_chs_language_switch") then
        modimport("cn/hof_strings")
    end
    if GetModConfigData("vtf_chs_language_switch") then
        modimport("cn/vtf_strings_chs")
    end

    if GetModConfigData("htf_chs_language_switch") then
        modimport("cn/htf_strings_chs")
    end

    -- 新饮水系统汉化
    if GetModConfigData("dont_starve_dehydrated_chs_language_switch") then
        modimport("cn/hydration_strings")
    end

    --the lamb 汉化
    if GetModConfigData("the_lamb_chs_language_switch") then
        modimport("cn/the_lamb_strings")
    end

    ---世界时间流速自动归位（世界流速防篡改 所有世界都要判断）
    if GetModConfigData("world_time_speed_to_normal") then
        AddPrefabPostInit("world", function(inst)
            --if not TheWorld.ismastersim then
            --    return inst
            --end
            inst:DoPeriodicTask(60, function()
                TheSim:SetTimeScale(1)
            end, 0)
        end)
    end
    ---寻路补丁
    if GetModConfigData("smarter_find_road_switch") then
        modimport("scripts/smarter_find_road.lua")
    end


end

---取消从世界与主世界部分同步
if GetModConfigData("cancel_sync_cycles_with_master_switch") then
    modimport("scripts/sync_cycles_with_master_main.lua")
end

---单世界特殊设置
if GetModConfigData("fix_migration_data_lost_switch") then
    modimport("scripts/fix_migration_data_lost.lua")
end

---小众容器修改
if GetModConfigData("niche_container_modification_switch") then
    modimport("scripts/niche_container_modification_main.lua")
end

---制作配方的修改
modimport("scripts/items_recipe_modification.lua")

---皮肤加载
modimport("scripts/skin/cap_skin_load.lua")

--小猫包默认外观为 catbackym：覆盖 cap_skin_load 注册的默认数据，切回默认皮肤时恢复 catbackym
if GetModConfigData("catback_switch") then
    MakeItemSkinDefaultData("catback",
            { atlas = "images/inventoryimages/catbackym.xml", image = "catbackym" },
            { bank = "catbackym", build = "catbackym", anim = "idle", animloop = false })

    --已装备的小猫包换肤后即时刷新身上外观（skinsapi 的 ReskinEntity 只刷新物品本体）
    local function refresh_catback_equipped(inst)
        if inst == nil or inst.prefab ~= "catback" or inst.ApplyCatbackVisual == nil then
            return
        end
        if inst.components.equippable == nil or not inst.components.equippable:IsEquipped() then
            return
        end
        local owner = inst.components.inventoryitem ~= nil and inst.components.inventoryitem.owner or nil
        if owner == nil or owner.AnimState == nil then
            return
        end
        owner.AnimState:ClearOverrideSymbol("swap_body")
        inst.ApplyCatbackVisual(inst, owner)
    end
    local catback_skins = { "catbackym" }
    for i = 0, 8 do
        table.insert(catback_skins, "cbdz" .. i)
    end
    for _, skinname in ipairs(catback_skins) do
        local skin = GetSkin(skinname)
        if skin ~= nil then
            local old_init = skin.skininit_fn
            skin.skininit_fn = function(inst, name)
                if old_init ~= nil then
                    old_init(inst, name)
                end
                --ReskinEntity 在 init_fn 之后才写入新 skinname，延后一帧再刷新
                if inst ~= nil and inst.DoTaskInTime ~= nil then
                    inst:DoTaskInTime(0, refresh_catback_equipped)
                end
            end
            local old_clear = skin.skinclear_fn
            skin.skinclear_fn = function(inst, name)
                if old_clear ~= nil then
                    old_clear(inst, name)
                end
                if inst ~= nil and inst.DoTaskInTime ~= nil then
                    inst:DoTaskInTime(0, refresh_catback_equipped)
                end
            end
        end
    end
end

----处理下重复加组件的问题 不知道放哪里 先写这里
AddGlobalClassPostConstruct("entityscript", "EntityScript", function(self)
    local oldcap_add = self.AddComponent
    function self:AddComponent(name, ...)
        local lower_name = string.lower(name)
        if self.lower_components_shadow[lower_name] ~= nil then
            return self.components[name]
        end

        local cmp = oldcap_add(self, name, ...)

        return cmp
    end
end)