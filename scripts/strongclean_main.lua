local TheNet = GLOBAL.TheNet
local TheSim = GLOBAL.TheSim
local strfind = string.find
local floor = math.floor
local min = math.min
local next = next
local lang = TheNet:GetDefaultServerLanguage()
local io = GLOBAL.io

local checkingdays = GetModConfigData("checking_days")
if type(checkingdays) ~= "number" or checkingdays <= 0 then
    checkingdays = 2
end
local white_area = GetModConfigData("white_area")
local clean_mode = GetModConfigData("clean_mode")
local tumbleweed_maxnum = GetModConfigData("tumbleweed_maxnum")
local evergreen_maxnum = GetModConfigData("evergreen_maxnum")
local evergreen_sparse_maxnum = GetModConfigData("evergreen_sparse_maxnum")
local deciduoustree_maxnum = GetModConfigData("deciduoustree_maxnum")

local strong_clean_white_list_additional_l = GetModConfigData("strong_clean_white_list_additional_option")
local strong_clean_black_list_additional_l = GetModConfigData("strong_clean_black_list_additional_option")
local strong_clean_white_tag_list_additional_l = GetModConfigData("strong_clean_white_tag_list_additional_option")
--local strong_clean_black_tag_list_additional_l = GetModConfigData("strong_clean_black_tag_list_additional_option")
local strong_clean_half_white_list_additional_l = GetModConfigData("strong_clean_half_white_list_additional_option")
local strong_clean_strong_clean_list_additional_l = GetModConfigData("strong_clean_strong_clean_list_additional_option")

--local use_for_tumbleweed_l = GetModConfigData("use_for_tumbleweed") or false
local usage_scenario_l = GetModConfigData("usage_scenario") or false

if type(usage_scenario_l) ~= "number" then
    usage_scenario_l = 1
end
local whitelist = {}
local blacklist = {}
local whitetag = {}
local halfwhitelist = {}
local strongcleanlist = {}

local lightbulb = "󰀏"

------------白名单-------------------------
table.insert(whitelist, "book")--奶奶的书(关键词)
table.insert(whitelist, "mooneye") --月眼(关键词)
--table.insert(whitelist, "saddle") --鞍(关键词)
--table.insert(whitelist, "powcake") --芝士蛋糕(关键词)
table.insert(whitelist, "waxwelljournal") --老麦的书
--table.insert(whitelist, "fireflies") --萤火虫
table.insert(whitelist, "slurper") --啜食者
--table.insert(whitelist, "pumpkin_lantern") --南瓜灯
table.insert(whitelist, "bullkelp_beachedroot") --海带根
table.insert(whitelist, "driftwood_log")
---浮木桩
table.insert(whitelist, "panflute") --排箫
--table.insert(whitelist, "skeletonhat")  --骨盔
--table.insert(whitelist, "armorskeleton") --骨甲
--table.insert(whitelist, "thurible") --香炉
--table.insert(whitelist, "fossil_piece") --化石碎片
--table.insert(whitelist, "shadowheart") --心脏
--table.insert(whitelist, "amulet") --生命护符
--table.insert(whitelist, "reviver") --救赎之心
table.insert(whitelist, "heatrock") --暖石
--table.insert(whitelist, "dug_trap_starfish") --挖起的海星
table.insert(whitelist, "yellowstaff") --唤星法杖
table.insert(whitelist, "opalstaff") --喚月法杖
--table.insert(whitelist, "cane") --步行手杖
--table.insert(whitelist, "orangestaff") --瞬移手杖
table.insert(whitelist, "glommerfuel") --格罗姆燃料
table.insert(whitelist, "lureplantbulb") --食人花种子
--table.insert(whitelist, "tentaclespots") --触手皮
--table.insert(whitelist, "hivehat") --蜂王帽
--table.insert(whitelist, "tentaclespike") --狼牙棒
--table.insert(whitelist, "nightsword") --影刀
--table.insert(whitelist, "armor_sanity") --影甲
--table.insert(whitelist, "tacklecontainer") --钓具箱
--table.insert(whitelist, "supertacklecontainer") --超级钓具箱
table.insert(whitelist, "singingshell_octave") --贝壳钟(关键词 有3 4 5)
table.insert(whitelist, "atrium_light_moon") --阿比的灯柱
table.insert(whitelist, "nilxin_fox") --夜雨团子
table.insert(whitelist, "sora_pot")
table.insert(whitelist, "doydoy")
table.insert(whitelist, "doydoybaby")
table.insert(whitelist, "dubloon")
table.insert(whitelist, "ia_messagebottle")
table.insert(whitelist, "ia_messagebottleempty")

------------黑名单-------------------------
table.insert(blacklist, "twigs")--树枝
table.insert(blacklist, "cutgrass") --割下的草
table.insert(blacklist, "spoiled_food") --腐烂食物
table.insert(blacklist, "houndstooth") --狗牙
table.insert(blacklist, "stinger") --蜂刺
table.insert(blacklist, "bookinfo_myth") --天书
table.insert(blacklist, "shyerrytree1")
table.insert(blacklist, "shyerrytree2")
table.insert(blacklist, "shyerrytree3")
table.insert(blacklist, "shyerrytree4")
table.insert(blacklist, "redpouch_yot_catcoon")
table.insert(blacklist, "dummytarget")

------------白名单标签-------------------------
--table.insert(whitetag, "smallcreature")--鸟、兔子、鼹鼠
table.insert(whitetag, "irreplaceable")--可疑的大理石、远古钥匙、眼骨、星空、天体灵球、格罗姆花
table.insert(whitetag, "heavy")--雕像
--table.insert(whitetag, "backpack")--背包、小猪包、小偷包
--table.insert(whitetag, "bundle")--包裹、礼物
table.insert(whitetag, "deerantler")--鹿角
--table.insert(whitetag, "trap")--陷阱、狗牙陷阱、海星
table.insert(whitetag, "personal_possession") --猴子宝藏

------------半白名单标签-------------------------
table.insert(halfwhitelist, "tentaclespike") --狼牙棒
table.insert(halfwhitelist, "nightsword") --影刀
table.insert(halfwhitelist, "armor_sanity") --影甲

------------强力清理名单：无视白名单，直接清理-------------------------
table.insert(strongcleanlist, "bookinfo_myth") --天书
table.insert(strongcleanlist, "redpouch_yot_catcoon") --猫年红包，太多卡服


if usage_scenario_l == 1 then
    ------------白名单-------------------------
    table.insert(whitelist, "saddle") --鞍(关键词)
    table.insert(whitelist, "powcake") --芝士蛋糕(关键词)
    table.insert(whitelist, "fireflies") --萤火虫
    table.insert(whitelist, "pumpkin_lantern") --南瓜灯
    table.insert(whitelist, "skeletonhat")  --骨盔
    table.insert(whitelist, "armorskeleton") --骨甲
    table.insert(whitelist, "thurible") --香炉
    table.insert(whitelist, "fossil_piece") --化石碎片
    table.insert(whitelist, "shadowheart") --心脏
    table.insert(whitelist, "amulet") --生命护符
    table.insert(whitelist, "reviver") --救赎之心
    table.insert(whitelist, "dug_trap_starfish") --挖起的海星
    table.insert(whitelist, "cane") --步行手杖
    table.insert(whitelist, "orangestaff") --瞬移手杖
    table.insert(whitelist, "tentaclespots") --触手皮
    table.insert(whitelist, "hivehat") --蜂王帽
    table.insert(whitelist, "tentaclespike") --狼牙棒
    table.insert(whitelist, "nightsword") --影刀
    table.insert(whitelist, "armor_sanity") --影甲
    table.insert(whitelist, "tacklecontainer") --钓具箱
    table.insert(whitelist, "supertacklecontainer") --超级钓具箱

    ------------黑名单-------------------------

    ------------白名单标签-------------------------
    table.insert(whitetag, "smallcreature")--鸟、兔子、鼹鼠
    table.insert(whitetag, "backpack")--背包、小猪包、小偷包
    table.insert(whitetag, "bundle")--包裹、礼物
    table.insert(whitetag, "trap")--陷阱、狗牙陷阱、海星

    ------------半白名单标签-------------------------


    ------------强力清理名单：无视白名单，直接清理-------------------------

end

local cleanmaxnum = { --世界保留数量最大值 堆叠物判断懒得写了 目前按组判断 所以别加可堆叠和可以拿起来的物品

    tumbleweed = { max = checknumber(tumbleweed_maxnum) and tumbleweed_maxnum or -1 },
    evergreen = { max = checknumber(evergreen_maxnum) and evergreen_maxnum or -1 },
    evergreen_sparse = { max = checknumber(evergreen_sparse_maxnum) and evergreen_sparse_maxnum or -1 },
    deciduoustree = { max = checknumber(deciduoustree_maxnum) and deciduoustree_maxnum or -1 },
    shyerrytree1 = { max = 3 }, --颤栗树
    shyerrytree2 = { max = 2 }, --
    shyerrytree3 = { max = 2 }, --
    shyerrytree4 = { max = 3 }, --
    kyno_adai_spider_monkey = { max = 10 }, --
    kyno_adai_wargfant = { max = 10 }, --
    kyno_adai_merm = { max = 20 }, --
    moonrockseed = { max = 1 },
    atrium_key = { max = 1 },

}
if usage_scenario_l == 2 or usage_scenario_l == 3 or usage_scenario_l == 4 then
    -- table.insert(strongcleanlist, "tumbleweed")--风滚草
    --table.insert(strongcleanlist, "alterguardian_phase1")--天体英雄形态1
    --table.insert(strongcleanlist, "alterguardian_phase2")--天体英雄形态2
    --table.insert(strongcleanlist, "alterguardian_phase3")--天体英雄形态3
    table.insert(strongcleanlist, "alterguardian_phase3dead")--被击败的天体英雄
    table.insert(strongcleanlist, "dustmothden")--尘蛾的窝
    table.insert(strongcleanlist, "dustmoth")--尘蛾的窝
    table.insert(strongcleanlist, "minotaurchest") --华丽的箱子
    --table.insert(strongcleanlist, "moonrockseed") --天体宝珠
    table.insert(strongcleanlist, "moon_altar_glass") --天体祭坛底座
    table.insert(strongcleanlist, "moon_altar_seed") --天体祭坛宝珠
    table.insert(strongcleanlist, "moon_altar_idol") --天体祭坛雕像
    table.insert(strongcleanlist, "moon_altar_crown") --天体贡品
    table.insert(strongcleanlist, "moon_altar_icon") --天体圣殿象征
    table.insert(strongcleanlist, "moon_altar_ward") --天体圣殿卫戍
    table.insert(strongcleanlist, "resurrectionstone") --复活台
    --table.insert(strongcleanlist, "gift")
    table.insert(strongcleanlist, "mokuangshi")


    --
    --table.insert(strongcleanlist, "tacklecontainer")--钓具箱
    --table.insert(strongcleanlist, "supertacklecontainer")--超级钓具箱

    --table.insert(strongcleanlist, "killerbee")
    --table.insert(strongcleanlist, "robin")--红鸟
    table.insert(strongcleanlist, "crow")--乌鸦
    table.insert(strongcleanlist, "butterfly")--蝴蝶
    table.insert(strongcleanlist, "spider")--蜘蛛
    table.insert(strongcleanlist, "killerbee")--杀人蜂
    table.insert(strongcleanlist, "frog")--青蛙
    --table.insert(strongcleanlist, "bee")--蜜蜂
    table.insert(strongcleanlist, "mosquito")--蚊子
    table.insert(strongcleanlist, "rabbit")--兔子
    --table.insert(strongcleanlist, "mole")--鼹鼠
    table.insert(strongcleanlist, "perd")--火鸡
    table.insert(strongcleanlist, "grassgekko")--草蜥蜴
    table.insert(strongcleanlist, "buzzard")--秃鹫
    table.insert(strongcleanlist, "catcoon")--浣猫
    --table.insert(strongcleanlist, "fireflies")--萤火虫
    --table.insert(strongcleanlist, "carrat")--胡萝卜鼠
    table.insert(strongcleanlist, "pondfish")--淡水鱼
    table.insert(strongcleanlist, "moonbutterfly")-- 月蛾
    table.insert(strongcleanlist, "robin_winter")--雪雀
    table.insert(strongcleanlist, "lightflier")--荧光虫
    table.insert(strongcleanlist, "pondeel")--活鳗鱼
    table.insert(strongcleanlist, "canary")--金丝雀
    table.insert(strongcleanlist, "bird_mutant")--月盲乌鸦
    table.insert(strongcleanlist, "bird_mutant_spitter")--奇行鸟


    table.insert(strongcleanlist, "hound")--猎狗
    table.insert(strongcleanlist, "bat")--蝙蝠
    --table.insert(strongcleanlist, "pigman")--猪人
    table.insert(strongcleanlist, "crawlinghorror")--暗影爬行怪
    table.insert(strongcleanlist, "spider_moon")--月岛蜘蛛
    table.insert(strongcleanlist, "spider_hider")--洞穴蜘蛛
    table.insert(strongcleanlist, "spider_spitter")--喷吐蜘蛛
    table.insert(strongcleanlist, "spider_dropper")--悬挂蜘蛛
    table.insert(strongcleanlist, "firehound")--火狗
    table.insert(strongcleanlist, "fruitfly")--果蝇
    table.insert(strongcleanlist, "icehound")--冰狗
    table.insert(strongcleanlist, "spider_warrior")--蜘蛛战士
    table.insert(strongcleanlist, "merm")--鱼人
    table.insert(strongcleanlist, "terrorbeak")--尖嘴暗影怪
    table.insert(strongcleanlist, "slurtle")--尖壳蜗牛
    table.insert(strongcleanlist, "penguin")--企鹅
    table.insert(strongcleanlist, "pigguard")--猪人守卫
    table.insert(strongcleanlist, "mutatedhound")--僵尸狗
    table.insert(strongcleanlist, "koalefant_summer")--夏象
    table.insert(strongcleanlist, "squid")--鱿鱼
    table.insert(strongcleanlist, "molebat")--鼹鼠蝙蝠
    --table.insert(strongcleanlist, "beefalo")--牛
    table.insert(strongcleanlist, "bunnyman")--兔人
    table.insert(strongcleanlist, "tallbird")--高鸟
    --table.insert(strongcleanlist, "monkey")--猴子
    table.insert(strongcleanlist, "rocky")--石虾
    table.insert(strongcleanlist, "krampus")--坎普斯
    table.insert(strongcleanlist, "deer")--无眼鹿
    table.insert(strongcleanlist, "snurtle")--圆壳蜗牛
    table.insert(strongcleanlist, "tentacle")--触手
    table.insert(strongcleanlist, "worm")--洞穴蠕虫
    table.insert(strongcleanlist, "mutated_penguin")--月岛企鹅
    table.insert(strongcleanlist, "knight")--发条骑士
    table.insert(strongcleanlist, "bishop")--发条主教
    table.insert(strongcleanlist, "mushgnome")--蘑菇地精
    --table.insert(strongcleanlist, "lightninggoat")--闪电羊
    table.insert(strongcleanlist, "koalefant_winter")--冬象
    table.insert(strongcleanlist, "mermguard")--鱼人守卫
    table.insert(strongcleanlist, "fruitdragon")--沙拉蝾螈
    table.insert(strongcleanlist, "rook")--发条战车
    table.insert(strongcleanlist, "mossling")--小鸭
    table.insert(strongcleanlist, "walrus")--海象
    table.insert(strongcleanlist, "knight_nightmare")--破损的发条骑士
    table.insert(strongcleanlist, "bishop_nightmare")--破损的发条主教
    --table.insert(strongcleanlist, "oceanfish_medium_1_inv")--泥鱼
    --table.insert(strongcleanlist, "oceanfish_medium_2_inv")--斑鱼
    --table.insert(strongcleanlist, "oceanfish_medium_3_inv")--浮夸狮子鱼
    --table.insert(strongcleanlist, "oceanfish_medium_4_inv")--黑鲶鱼
    --table.insert(strongcleanlist, "oceanfish_small_2_inv")--针鼻喷墨鱼
    --table.insert(strongcleanlist, "oceanfish_small_1_inv")--小孔雀鱼
    --table.insert(strongcleanlist, "oceanfish_small_3_inv")--小饵鱼
    --table.insert(strongcleanlist, "oceanfish_small_4_inv")--三文鱼苗
    --table.insert(strongcleanlist, "oceanfish_medium_5_inv")--玉米鳕鱼
    --table.insert(strongcleanlist, "oceanfish_small_5_inv")--爆米花鱼
    --table.insert(strongcleanlist, "wobster_sheller_land")--龙虾
    table.insert(strongcleanlist, "little_walrus")--小海象
    table.insert(strongcleanlist, "rook_nightmare")--破损的发条战车
    --table.insert(strongcleanlist, "wobster_moonglass_land")--月光龙虾
    --table.insert(strongcleanlist, "oceanfish_medium_6_inv")--花锦鲤
    --table.insert(strongcleanlist, "oceanfish_medium_7_inv")--金锦鲤

    table.insert(strongcleanlist, "spiderqueen")--蜘蛛女王
    table.insert(strongcleanlist, "leif")--树精
    table.insert(strongcleanlist, "leif_sparse")--稀有树精
    table.insert(strongcleanlist, "lordfruitfly")--果蝇王
    table.insert(strongcleanlist, "warg")--座狼
    table.insert(strongcleanlist, "spat")--钢羊
    table.insert(strongcleanlist, "deer_red")--红宝石鹿
    table.insert(strongcleanlist, "deer_blue")--蓝宝石鹿
    table.insert(strongcleanlist, "moose")--鹿鸭
    table.insert(strongcleanlist, "deerclops")--巨鹿
    table.insert(strongcleanlist, "bearger")--熊大
    table.insert(strongcleanlist, "shadow_rook")--暗影战车
    table.insert(strongcleanlist, "shadow_knight")--暗影骑士
    table.insert(strongcleanlist, "shadow_bishop")--暗影主教
    --table.insert(strongcleanlist, "oceanfish_medium_8_inv")--冰鲷鱼
    --table.insert(strongcleanlist, "oceanfish_small_6_inv")--比目鱼
    --table.insert(strongcleanlist, "oceanfish_small_7_inv")--花朵金枪鱼
    --table.insert(strongcleanlist, "oceanfish_small_8_inv")--炽热太阳鱼
    --table.insert(strongcleanlist, "dragonfly")--龙蝇
    table.insert(strongcleanlist, "beequeen")--蜂后
    table.insert(strongcleanlist, "klaus")--克劳斯
    --table.insert(strongcleanlist, "antlion")--蚁狮
    table.insert(strongcleanlist, "malbatross")--邪天翁
    table.insert(strongcleanlist, "stalker")--召唤之骨
    table.insert(strongcleanlist, "stalker_forest")--森林召唤之骨
    table.insert(strongcleanlist, "minotaur")--远古守护者
    table.insert(strongcleanlist, "toadstool")--蘑菇蛤
    table.insert(strongcleanlist, "stalker_atrium")--暗影编制者

    table.insert(strongcleanlist, "twinofterror1_mini")--恐怖之眼
    table.insert(strongcleanlist, "eyeofterror")--恐怖之眼
    table.insert(strongcleanlist, "twinofterror1")--恐怖之眼
    table.insert(strongcleanlist, "twinofterror2")--恐怖之眼

    table.insert(strongcleanlist, "alterguardian_phase1")--天体英雄1阶段
    table.insert(strongcleanlist, "alterguardian_phase2")--天体英雄2阶段
    table.insert(strongcleanlist, "alterguardian_phase3")--天体英雄3阶段
    table.insert(strongcleanlist, "alterguardian_phase1_lunarrift")--天体仇灵
    table.insert(strongcleanlist, "alterguardian_phase4_lunarrift")--天体后裔


    table.insert(strongcleanlist, "fossil_stalker") --奇异的骨架
    table.insert(strongcleanlist, "daywalker") --梦魇疯猪
    table.insert(strongcleanlist, "daywalker2") --拾荒疯猪
    table.insert(strongcleanlist, "mutatedwarg") --附身座狼
    table.insert(strongcleanlist, "mutatedbearger") --装甲熊
    table.insert(strongcleanlist, "mutateddeerclops") --晶体独眼巨鹿
    table.insert(strongcleanlist, "prime_mate") --大副
    table.insert(strongcleanlist, "powder_monkey") --火药猴
    table.insert(strongcleanlist, "gelblob") --恶液
    table.insert(strongcleanlist, "lunarthrall_plant") --致命亮茄
    table.insert(strongcleanlist, "ruinsnightmare") --潜伏梦魇
    table.insert(strongcleanlist, "clayhound") --粘土猎犬
    table.insert(strongcleanlist, "claywarg") --粘土座狼
    table.insert(strongcleanlist, "eyeofterror_mini") --可疑窥视者
    table.insert(strongcleanlist, "sharkboi") --大霜鲨
    table.insert(strongcleanlist, "shadowthrall_hands") --墨荒之手
    table.insert(strongcleanlist, "shadowthrall_horns") --墨荒之角
    table.insert(strongcleanlist, "shadowthrall_wings") --墨荒之翼
    table.insert(strongcleanlist, "shadowthrall_mouth") --墨荒-狞笑
    table.insert(strongcleanlist, "crabking_mob") --蟹卫
    table.insert(strongcleanlist, "crabking_mob_knight") --蟹骑士
    table.insert(strongcleanlist, "warglet") --青年座狼
    table.insert(strongcleanlist, "myth_introduction_page") --
    table.insert(strongcleanlist, "skeleton_player") --骷髅

end

--- 不建家
if usage_scenario_l == 2 then
    table.insert(strongcleanlist, "asparagus_oversized")
    table.insert(strongcleanlist, "carrot_oversized")
    table.insert(strongcleanlist, "corn_oversized")
    table.insert(strongcleanlist, "eggplant_oversized")
    table.insert(strongcleanlist, "garlic_oversized")
    table.insert(strongcleanlist, "onion_oversized")
    table.insert(strongcleanlist, "pepper_oversized")
    table.insert(strongcleanlist, "potato_oversized")
    table.insert(strongcleanlist, "pumpkin_oversized")
    table.insert(strongcleanlist, "tomato_oversized")
    table.insert(strongcleanlist, "dragonfruit_oversized")
    table.insert(strongcleanlist, "durian_oversized")
    table.insert(strongcleanlist, "pomegranate_oversized")
    table.insert(strongcleanlist, "watermelon_oversized")

    table.insert(strongcleanlist, "asparagus_oversized_rotten")
    table.insert(strongcleanlist, "carrot_oversized_rotten")
    table.insert(strongcleanlist, "corn_oversized_rotten")
    table.insert(strongcleanlist, "eggplant_oversized_rotten")
    table.insert(strongcleanlist, "garlic_oversized_rotten")
    table.insert(strongcleanlist, "onion_oversized_rotten")
    table.insert(strongcleanlist, "pepper_oversized_rotten")
    table.insert(strongcleanlist, "potato_oversized_rotten")
    table.insert(strongcleanlist, "pumpkin_oversized_rotten")
    table.insert(strongcleanlist, "tomato_oversized_rotten")
    table.insert(strongcleanlist, "dragonfruit_oversized_rotten")
    table.insert(strongcleanlist, "durian_oversized_rotten")
    table.insert(strongcleanlist, "pomegranate_oversized_rotten")
    table.insert(strongcleanlist, "watermelon_oversized_rotten")
end
if usage_scenario_l == 4 then
    --table.insert(strongcleanlist, "watermelon_oversized_rotten")
end

if strong_clean_white_list_additional_l and type(strong_clean_white_list_additional_l) == "table" then
    for k, v in pairs(strong_clean_white_list_additional_l) do
        table.insert(whitelist, v)
    end
end

if strong_clean_black_list_additional_l and type(strong_clean_black_list_additional_l) == "table" then
    for k, v in pairs(strong_clean_black_list_additional_l) do
        table.insert(blacklist, v)
    end
end
if strong_clean_white_tag_list_additional_l and type(strong_clean_white_tag_list_additional_l) == "table" then
    for k, v in pairs(strong_clean_white_tag_list_additional_l) do
        table.insert(whitetag, v)
    end
end
--if strong_clean_black_tag_list_additional_l and type(strong_clean_black_tag_list_additional_l) == "table" then
--    for k, v in pairs(strong_clean_black_tag_list_additional_l) do
--        table.insert(blacktag, v)
--    end
--end
if strong_clean_half_white_list_additional_l and type(strong_clean_half_white_list_additional_l) == "table" then
    for k, v in pairs(strong_clean_half_white_list_additional_l) do
        table.insert(halfwhitelist, v)
    end
end
if strong_clean_strong_clean_list_additional_l and type(strong_clean_strong_clean_list_additional_l) == "table" then
    for k, v in pairs(strong_clean_strong_clean_list_additional_l) do
        table.insert(strongcleanlist, v)
    end
end

local function LoadListFromFile(path, list, label)
    local file, err = io.open(path, "r")
    if err or file == nil then
        return
    end

    for line in file:lines() do
        line = line:gsub("[\r\n]+$", "")
        if line ~= "" then
            table.insert(list, line)
            print(label, line)
        end
    end
    file:close()
end

local strongcleanconfig = MODROOT .. "modules/strongclean/" -- MODROOT 本身以 "/" 结尾，避免拼出 "//" 被 [Mods] 沙箱拒绝
if clean_mode == 0 then
    LoadListFromFile(strongcleanconfig .. "whitelist.txt", whitelist, 'Whitelist Add:')
else
    LoadListFromFile(strongcleanconfig .. "blacklist.txt", blacklist, 'Blacklist Add:')
end

LoadListFromFile(strongcleanconfig .. "strongcleanlist.txt", strongcleanlist, 'Strongcleanlist Add:')

local strongcleanset = {}
for _, v in ipairs(strongcleanlist) do
    if type(v) == "string" then
        strongcleanset[v] = true
    end
end

local function isWhitelist(name)
    if type(name) ~= "string" then
        return false
    end
    for _, v in ipairs(whitelist) do
        if strfind(name, v, 1, true) then
            return true
        end
    end
    return false
end

--是否是X判定
local function isX(name, X)
    return type(name) == "string" and name == X
end

--是否在强力清理名单中
local function isStrongcleanlist(name)
    return type(name) == "string" and strongcleanset[name] == true
end

local function isBlacklist(name)
    if type(name) ~= "string" then
        return false
    end
    for _, v in ipairs(blacklist) do
        if strfind(name, v, 1, true) then
            return true
        end
    end
    return false
end

local function isWhiteTag(fabs)
    if fabs == nil or fabs.HasTag == nil then
        return false
    end
    for _, v in ipairs(whitetag) do
        if fabs:HasTag(v) then
            return true
        end
    end
    return false
end

local function isHalfWhitelist(fabs)
    if fabs == nil or fabs.prefab == nil then
        return false
    end
    local finiteuses = fabs.components ~= nil and fabs.components.finiteuses or nil
    for _, v in ipairs(halfwhitelist) do
        if strfind(fabs.prefab, v, 1, true) then
            if finiteuses ~= nil and finiteuses:GetPercent() < 1 then
                return true
            end
        end
    end
    return false
end

local function isFloat(fabs)
    local floater = fabs ~= nil and fabs.components ~= nil and fabs.components.floater or nil
    return floater ~= nil and floater:IsFloating() and fabs.prefab ~= "driftwood_log"
end

local function WhiteArea(inst)
    local x, y, z = inst.Transform:GetWorldPosition()
    local entity_list = TheSim:FindEntities(x, y, z, 4)
    for _, entity in ipairs(entity_list) do
        local prefab = entity.prefab
        if prefab == "pirate_stash" or (white_area and prefab == "endtable") then
            -- 茶几 猴子宝藏
            return false
        end
    end
    return true
end

local Removesign = {}

local function Positioncheck(v)
    local x, y, z = v.Transform:GetWorldPosition()
    local sign = Removesign[v]
    if sign ~= nil and sign.x == floor(x) and sign.y == floor(y) then
        return true
    end
    v:RemoveTag("RemoveCountOne")
    return false
end

local function announce_clean_start()
    if not GLOBAL.TheShard:IsSecondary() then
        if lang == "zh" then
            TheNet:Announce(lightbulb .. "开始清理" .. lightbulb)
        else
            TheNet:Announce(lightbulb .. "Server Cleaning begin" .. lightbulb)
        end
    end
end

local function add_wiped(list, key)
    list[key] = (list[key] or 0) + 1
end

local function announce_wiped(list, zh_text)
    --如果list为空就不宣告
    if next(list) ~= nil then
        for k, v in pairs(list) do
            print("wiped", v, k)
            if not GLOBAL.TheShard:IsSecondary() then
                if lang == "zh" then
                    TheNet:Announce(lightbulb .. zh_text .. v .. " 组/个 " .. k .. lightbulb)
                else
                    TheNet:Announce(lightbulb .. "find " .. v .. k .. lightbulb)
                end
            end
        end
        print("Wiping Done!")
        if not GLOBAL.TheShard:IsSecondary() then
            if lang == "zh" then
                TheNet:Announce(lightbulb .. "服务器清理完毕" .. lightbulb)
            else
                TheNet:Announce(lightbulb .. "Server Cleaning Done" .. lightbulb)
            end
        end
    end
end

local function DoRemoveX(X)
    local list = {}
    announce_clean_start()
    for _, v in pairs(GLOBAL.Ents) do
        local prefab = v.prefab
        if type(prefab) == "string" and isX(prefab, X) then
            local displayname = v.name or ""
            v:Remove()
            add_wiped(list, displayname .. "  " .. prefab)
        end
    end

    announce_wiped(list, "清理发现 ")
end

local function DoRemove()
    local list = {}
    local Removesign_c = {}
    announce_clean_start()
    for _, v in pairs(GLOBAL.Ents) do
        local prefab = v.prefab
        local components = v.components
        if type(prefab) == "string" and components ~= nil and components.inventoryitem ~= nil and components.inventoryitem.owner == nil then
            if (clean_mode == 0 and not isWhitelist(prefab) and not isWhiteTag(v))
                    or (clean_mode == 1 and isBlacklist(prefab))
                    or isHalfWhitelist(v) or isFloat(v) then
                if WhiteArea(v) then
                    if v:HasTag("RemoveCountOne") and Positioncheck(v) then
                        local displayname = v.name or ""
                        v:Remove()
                        add_wiped(list, displayname .. "  " .. prefab)
                    else
                        v:AddTag("RemoveCountOne")
                        local x, y, z = v.Transform:GetWorldPosition()
                        Removesign_c[v] = { x = floor(x), y = floor(y) }
                    end
                end
            end
        end
    end
    Removesign = Removesign_c
    announce_wiped(list, "清理发现 ")
end

local function DoStrongRemove()
    local list = {}
    for _, v in pairs(GLOBAL.Ents) do
        local prefab = v.prefab
        if type(prefab) == "string" and isStrongcleanlist(prefab) then
            local inventoryitem = v.components ~= nil and v.components.inventoryitem or nil
            if inventoryitem == nil or inventoryitem.owner == nil then
                if v:HasTag("RemoveCountOne") then
                    local displayname = v.name or ""
                    v:Remove()
                    add_wiped(list, displayname .. "  " .. prefab)
                else
                    v:AddTag("RemoveCountOne")
                end
            end
        end
    end

    announce_wiped(list, "强力清理了 ")
end

local function AutoDoRemove()
    local list = {}
    local countList = {}
    local Removesign_c = {}
    announce_clean_start()
    local ents_copy = {}
    local ents_num = 0
    for _, v in pairs(GLOBAL.Ents) do
        ents_num = ents_num + 1
        ents_copy[ents_num] = v
    end
    if ents_num < 1 then
        return
    end

    local sleep_time = min(0.01, 60 / ents_num)
    for _, v in ipairs(ents_copy) do
        local max_clean = false
        local prefab = v.prefab
        if type(prefab) == "string" then
            local max_entry = cleanmaxnum[prefab]
            if max_entry ~= nil then
                local count = (countList[prefab] or 0) + 1
                countList[prefab] = count
                if max_entry.max >= 0 and count > max_entry.max then
                    max_clean = true
                end
            end

            local strong_clean = isStrongcleanlist(prefab)
            local components = v.components
            local inventoryitem_v = components ~= nil and components.inventoryitem ~= nil and components.inventoryitem.owner == nil
            if v:IsValid() and (inventoryitem_v or strong_clean or max_clean) then
                local should_clean = strong_clean or max_clean
                        or (clean_mode == 0 and not isWhitelist(prefab) and not isWhiteTag(v))
                        or (clean_mode == 1 and isBlacklist(prefab))
                        or isHalfWhitelist(v)
                        or isFloat(v)
                if should_clean and WhiteArea(v) then
                    if max_clean or (v:HasTag("RemoveCountOne") and (strong_clean or Positioncheck(v))) then
                        local displayname = v.name or ""
                        v:Remove()
                        add_wiped(list, displayname .. "  " .. prefab)
                        Sleep(sleep_time)
                    else
                        v:AddTag("RemoveCountOne")
                        if not strong_clean then
                            local x, y, z = v.Transform:GetWorldPosition()
                            Removesign_c[v] = { x = floor(x), y = floor(y) }
                        end
                    end
                end
            end
        end
    end
    Removesign = Removesign_c
    announce_wiped(list, "清理发现 ")
end

-- local function WorldPeriodicRemove(inst)
--  if not GLOBAL.TheWorld:HasTag("cave") and GLOBAL.TheWorld.ismastersim then
--         inst:DoTaskInTime(.5, function(inst)
--          inst:ListenForEvent("cycleschanged", function()
--              local count_days = GLOBAL.TheWorld.state.cycles / checkingdays
--              if math.floor(count_days) == count_days then --默认每20天检查一次
--                     local do_remove = StartThread(function() DoRemove() end)
--                     local do_sremove = StartThread(function() DoStrongRemove() end)
--              end
--          end)
--         end)
--  end
-- end

-- local function CavePeriodicRemove(inst)
--  if GLOBAL.TheWorld:HasTag("cave") and GLOBAL.TheWorld.ismastersim then
--         inst:DoTaskInTime(.5, function(inst)
--          inst:ListenForEvent("cycleschanged", function()
--              local count_days = GLOBAL.TheWorld.state.cycles / checkingdays
--              if math.floor(count_days) == count_days then --默认每20天检查一次
--                     local do_remove = StartThread(function() DoRemove() end)
--                     local do_sremove = StartThread(function() DoStrongRemove() end)
--              end
--          end)
--         end)
--  end
-- end

-- AddPrefabPostInit("forest", WorldPeriodicRemove)
-- AddPrefabPostInit("cave", CavePeriodicRemove)

local function WorldRemove(inst)
    if GLOBAL.TheWorld ~= nil and GLOBAL.TheWorld.ismastersim then
        inst:DoTaskInTime(0.5, function()
            inst:ListenForEvent("cycleschanged", function()
                local count_days = GLOBAL.TheWorld.state.cycles / checkingdays
                if floor(count_days) == count_days then
                    --默认每20天检查一次
                    StartThread(AutoDoRemove)
                end
            end)
        end)
    end
end

AddPrefabPostInit("world", WorldRemove)

--添加手动清理的功能
GLOBAL.DoRemove = DoRemove
GLOBAL.CLX = DoRemoveX
GLOBAL.DoStrongRemove = DoStrongRemove

--For Boat

if GetModConfigData("boat_clean") then

    local boat_delete_time = GetModConfigData("boat_clean") * 480

    local function GetPlayersOnBoat(inst)
        local platform = inst.components ~= nil and inst.components.walkableplatform or nil
        if platform == nil then
            return nil
        end
        return platform:GetEntitiesOnPlatform({ "player" }, nil)
    end

    local function starttimer(inst)
        local players = GetPlayersOnBoat(inst)
        local timer = inst.components ~= nil and inst.components.timer or nil
        if players ~= nil and #players == 0 and timer ~= nil then
            timer:StartTimer("boatRemoval", boat_delete_time)
            --print("计时器：开始")
        end
    end

    local function stoptimer(inst, obj)
        if obj ~= nil and obj:HasTag("player") then
            local timer = inst.components ~= nil and inst.components.timer or nil
            if timer ~= nil then
                timer:StopTimer("boatRemoval")
            end
            --print("计时器：结束")
        end
    end

    local function ontimerdone(inst)
        local players = GetPlayersOnBoat(inst)
        if players ~= nil and #players == 0 then
            inst:Remove()
            print("计时器：删除船")
        end
    end

    local function BoatAutoRemove(inst)
        if not GLOBAL.TheWorld.ismastersim then
            return inst
        end
        if inst.components.timer == nil then
            inst:AddComponent("timer")
        end
        inst:ListenForEvent("obj_got_on_platform", stoptimer)
        inst:ListenForEvent("obj_got_off_platform", starttimer)
        inst.components.timer:StartTimer("boatRemoval", boat_delete_time)
        inst:ListenForEvent("timerdone", ontimerdone)
    end

    AddPrefabPostInit("boat", BoatAutoRemove)

end