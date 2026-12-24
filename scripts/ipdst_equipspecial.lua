----------------------------------------------------------------
--- 装备的"特殊功能"表：prefab → 一条或多条说明
---
--- 【为什么必须有这张表】本面板的绝大多数行都是从组件字段读出来的，那条路
--- 天生读不到这一类东西：原版有相当一批装备，它的招牌功能既不是组件、也不是
--- 标签，而是写在 `equippable:SetOnEquip(fn)` 的闭包里——装备的那一刻去改
--- **持有者**的组件字段，脱下时改回来。物品躺在地上/背包里时，实体上一点痕迹
--- 都没有。典型例子是蜂王冠(hats.lua:2053-2059)：
---     owner.components.sanity.neg_aura_absorb = TUNING.ARMOR_HIVEHAT_SANITY_ABSORPTION
--- 这一句就是它最重要的功能(负理智光环按 50% 反转成正的)，而面板此前一个字
--- 都没有——玩家看到的只有护甲和防水，跟一顶普通头盔没区别。
---
--- 【能从实体读出来的一律不写在这里】凡是靠组件或 pristine 标签就能判定的
--- (免疫雷击 equippable.insulated、抗击退 heavyarmor、夜视 nightvision、
--- 划船推力 oar 组件…)，都在 ipdst_entityinfo 的 Sec_Gear 里做成通用规则，
--- 一条规则覆盖上百件装备，模组新增的同类装备也自动适用。这张表只收
--- "实体上确实无痕迹、只能按 prefab 认"的那一批。
---
--- 【数值为什么是写死的】这些数字全部来自 tuning.lua 的固定常量(不随世界设置
--- 变化，不像护甲吸收率那样带 multiplayer_armor_absorption_modifier)，而且
--- 它们躺在 TUNING 里的键名随版本变动过好几次。加载期去读 TUNING.X，键一旦
--- 改名就是 nil 拼进 string.format → 整个模组在加载时就崩。写死 + 注明出处，
--- 是与 TIMER_NAMES 相同的取舍：宁可某天数字过时，不可某天开不了游戏。
--- 每条后面都注了 prefab 文件与行号，改版时照着核。
--- 核对基准：DST 主分支 2026-09；蝙蝠棒/蝙蝠帽按 759671(2026-10-22)核过。
---
--- 【文案分寸】只说"它会做什么"，不替玩家做攻略判断(不写"很强""建议带")。
--- 数值能给就给，给不出准确数的宁可不写数(见蜘蛛帽)。
----------------------------------------------------------------

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头
local _L = require("ipdst_i18n").T

return {
    ----------------------------------------------------------------
    -- 头部
    ----------------------------------------------------------------
    --hats.lua:2053-2059 装备时 sanity.neg_aura_absorb = 0.5
    --(ARMOR_HIVEHAT_SANITY_ABSORPTION)。sanity.lua:570 的算式是
    --aura_val = neg_aura_absorb * -aura_val —— 负光环不是被削弱，是被**反号**，
    --所以站在暗影生物旁边反而回理智。这一点不写清楚会被当成"减伤50%"。
    hivehat = { _L"负理智光环转为原强度50%的正光环" },

    --hats.lua:1890-1892 hunger.burnratemodifiers 0.75(MUSHROOMHAT_SLOW_HUNGER)
    --hats.lua:1882 给持有者加 spoiler 标签 → perishable.lua:93-95 背包里的食物
    --按 PERISH_GROUND_MULT=1.5 腐烂。这是负面效果，必须跟正面一起说。
    red_mushroomhat   = { _L"饥饿速度-25%", _L"随身食物腐烂+50%" },
    green_mushroomhat = { _L"饥饿速度-25%", _L"随身食物腐烂+50%" },
    blue_mushroomhat  = { _L"饥饿速度-25%", _L"随身食物腐烂+50%" },
    moon_mushroomhat  = { _L"饥饿速度-25%", _L"随身食物腐烂+50%",
                          _L"受击喷出3枚月亮孢子" },

    --hats.lua:454-483 监听持有者 attacked：33%(ARMOR_RUINSHAT_PROC_CHANCE)触发
    --力场，4秒(DURATION)内完全免伤，期间伤害按5%(DMG_AS_SANITY)转成理智损失，
    --结束后冷却5秒(COOLDOWN)。
    ruinshat = { _L"受击33%触发力场 4秒内伤害全免 伤害的5%转为理智损失 冷却5秒" },

    --hats.lua:838-846 给持有者加 monster + spiderdisguise。
    --spider.lua:209 蜘蛛不再把你当目标；但 monster 会让猪人/兔人转为敌对。
    --收编的范围/上限(12格/10只，SPIDERHAT_RANGE)写在 hats.lua:790-822。
    spiderhat = { _L"蜘蛛不敌对 3格内收编上限10只", _L"猪人、兔人转为敌对" },

    --hats.lua:2932-2953 加 merm + mermdisguise 并临时移除 monster
    mermhat = { _L"鱼人不敌对 可送礼", _L"驱散已有猪人随从" },

    --hats.lua:5272-5281 加 rabbitdisguise；rabbitbrain.lua:49 兔子不再逃跑
    rabbithat = { _L"兔子不逃跑 可徒手抓" },

    --hats.lua:606-619 加 beefalo 标签；beefalo.lua:313 发情期不把你当目标
    beefalohat = { _L"发情期的牛不攻击" },

    --hats.lua:3818-3820 grue:AddImmunity → 完全免疫黑暗中的查理
    lunarplanthat = { _L"免疫黑暗中的查理" },

    --hats.lua:1623-1625 _sanity_damage_protection 0.5
    --(WALTERHAT_SANITY_DAMAGE_PROTECTION)；天赋后 0.25。只对沃尔特有意义。
    walterhat = { _L"沃尔特受伤的理智损失-50% 天赋后-75%" },

    --hats.lua:2852-2864 sanity:SetInducedInsanity → 强制进入疯狂阵营
    skeletonhat = { _L"强制疯狂状态 不改理智数值" },

    --hats.lua:2772-2780 加 master_crewman；MASTER_CREWMAN_MULT(tuning.lua:6737-6743)
    monkey_smallhat = { _L"船上 起锚x2 转舵x1.5 桨耐久消耗x0.5 降帆加速x2" },

    --hats.lua:2812-2825 加 boat_health_buffer；hullhealth.lua:60
    monkey_mediumhat = { _L"在船上时 船受碰撞伤害x0.5 磨损伤害x2" },

    --hats.lua:558-585 改 birdattractor.spawnmodifier
    --(BIRD_SPAWN_MAXDELTA_FEATHERHAT / DELAYDELTA)
    featherhat = { _L"鸟生成上限+3 刷新间隔-3~5秒" },

    --hats.lua:4657-4679 AddCameraExtraDistance 20(SCRAP_MONOCLE_EXTRA_VIEW_DIST)
    scrap_monoclehat = { _L"镜头拉远20" },

    --【v759671 新装备】蝙蝠帽 MakeHat("bat_bosscorpse")，hats.lua:6510-6600：
    --  onhitother：受伤时近战命中回 6.8 生命(BAT_BOSS_CORPSEHAT_LIFESTEAL)，
    --    远程武器、骑牛时不算，目标须 IsLifeDrainable
    --  戴上：AddRegenSource 每 0.6 秒 -3 生命(TICK_RATE/TICK_VALUE)，并立刻受 10 点
    --    伤害(DAMAGE_ON_EQUIP)；同时停止腐烂、每秒回 0.1% 新鲜度
    --  标签：monster(猪人敌对、遣散猪人随从) + batdisguise(bat.lua:52 蝙蝠不锁定你)
    bat_bosscorpsehat = { _L"受伤时近战命中回6.8生命 骑乘时无效",
                          _L"佩戴时每0.6秒-3生命 戴上时受10点伤害",
                          _L"佩戴时不腐烂 新鲜度缓慢恢复",
                          _L"蝙蝠不敌对", _L"猪人转为敌对" },

    ----------------------------------------------------------------
    -- 身体
    ----------------------------------------------------------------
    --armor_slurper.lua:8-13 hunger.burnratemodifiers 0.6(ARMORSLURPER_SLOW_HUNGER)
    armorslurper = { _L"饥饿速度-40%" },

    --beargervest.lua:15-17 0.75(ARMORBEARGER_SLOW_HUNGER)
    beargervest = { _L"饥饿速度-25%" },

    --armor_dragonfly.lua:6-16 externalfiredamagemultipliers 归零
    --(ARMORDRAGONFLY_FIRE_RESIST=1)；:30-32 被近战击中时点燃攻击者
    armordragonfly = { _L"免疫火焰伤害", _L"受近战攻击时点燃对方" },

    --armor_voidcloth.lua:33-35 sanity.neg_aura_modifiers 归零
    armor_voidcloth = { _L"负理智光环归零" },

    --armor_sanity.lua:32-41 吸收的伤害按10%(ARMOR_SANITY_DMG_AS_SANITY)扣理智
    armor_sanity = { _L"吸收伤害的10%转为理智损失" },

    --armor_snurtleshell.lua:10-20 缩进壳里时 armor:SetAbsorption(1)；
    --:22-48 进壳5秒后清除20码内所有把你当目标的仇恨
    armorsnurtleshell = { _L"缩壳时吸收率100%", _L"缩壳5秒后清除5格内仇恨" },

    ----------------------------------------------------------------
    -- 护符
    ----------------------------------------------------------------
    --amulet.lua:11-30 死亡复活；:425 每30秒(REDAMULET_CONVERSION_TIME)把
    --5点饥饿转5点生命(REDAMULET_CONVERSION)并耗1次，共20次(REDAMULET_USES)
    amulet = { _L"死亡时复活", _L"受伤时每30秒 5饥饿转5生命" },

    --amulet.lua:65-79 被攻击时给攻击者上冰冻，每次耗3%燃料
    blueamulet = { _L"受击时冰冻对方" },

    --amulet.lua:105-119 SetInducedInsanity
    purpleamulet = { _L"强制疯狂状态 不改理智数值" },

    --amulet.lua:146-166 builder.ingredientmod 0.5(GREENAMULET_INGREDIENTMOD)
    greenamulet = { _L"建造材料-50%" },

    --amulet.lua:188-231 每0.33秒(ORANGEAMULET_ICD)自动拾取4格
    --(ORANGEAMULET_RANGE)内一件物品，每次耗1点耐久
    orangeamulet = { _L"自动拾取1格内物品 每件耗1耐久" },

    ----------------------------------------------------------------
    -- 手部
    ----------------------------------------------------------------
    --batbat.lua:47-55 命中回 6.8 生命(BATBAT_DRAIN)，同时扣一半理智
    --(BATBAT_SANITY_DRAIN_MULT=0.5)；【v759671】戴着蝙蝠帽(bathat 标签)只扣四分之一
    --(BATBAT_SETBONUS_SANITY_DRAIN_MULT=0.25)。吸不吸得到看 IsLifeDrainable
    --(componentutil.lua)：非生命体(墙、建筑、暗影、发条等)不回血。
    batbat = { _L"受伤时命中回6.8生命 -3.4理智", _L"戴蝙蝠帽时理智消耗减半", _L"对非生命体不吸血" },

    --ruins_bat.lua:37-58 攻击时20%(SHADOW_TENTACLE_RUINS_BAT_CHANCE)召唤暗影触手
    ruins_bat = { _L"攻击20%召唤暗影触手" },

    --glasscutter.lua:64-69 打纯暗影目标时 attackwear 0.5(GLASSCUTTER.SHADOW_WEAR)
    glasscutter = { _L"对暗影目标 伤害x1.25 耐久消耗-50%" },

    --whip.lua:31-90 甩响：Boss 5% / 怪物 20% / 普通生物 25%
    --(WHIP_SUPERCRACK_*_CHANCE)，触发后14格内的生物丢失仇恨
    whip = { _L"命中概率甩响 3.5格内生物丢失仇恨 Boss 5% 怪物20% 其余25%" },

    --rabbitkingspear.lua:27-41 对兔系目标x1.4；:56-58 每次攻击-5理智
    rabbitkingspear = { _L"对兔类目标伤害x1.4", _L"每次攻击-5理智" },

    --nightstick.lua:22-45 装备即自燃发光，只在装备时烧燃料；放进背包会熄灭
    nightstick = { _L"装备时自燃发光 入包熄灭" },

    --compass.lua:88-95 用它打人一次扣30%总燃料(COMPASS_ATTACK_DECAY_PERCENT)
    compass = { _L"每次攻击耗30%总燃料" },

    --minifan.lua:39-66 只在"往前走"时才制冷，停下立刻失效。
    --面板上面那行"隔热/降温"会照常显示，不写这条就是误导。
    minifan = { _L"仅移动时制冷 停下失效" },

    --torch.lua:130-140 fueled.rate = 1 + 1.5 x 降水强度(TORCH_RAIN_RATE)
    torch = { _L"雨中消耗最高x2.5" },

    --staff.lua:826-828 / 866-867 每次攻击 -1 理智(SANITY_SUPERTINY)
    firestaff = { _L"每次攻击-1理智" },
    icestaff  = { _L"每次攻击-1理智" },
    --staff.lua:897-903 -50 理智(SANITY_HUGE)
    telestaff = { _L"每次传送-50理智" },
    --staff.lua:1003-1005 -15 理智(SANITY_MED)
    orangestaff = { _L"每次闪现-15理智" },
    --staff.lua:967-968 / 936-937 / 1038-1039 -20 理智(SANITY_MEDLARGE)
    greenstaff  = { _L"每次拆解-20理智" },
    yellowstaff = { _L"每次召唤-20理智" },
    opalstaff   = { _L"每次召唤-20理智" },
}
