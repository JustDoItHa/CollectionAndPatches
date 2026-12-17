return {
    settings_command = "Show Me Settings",
    hint = { -- 提示标签，由加载器写入 MY_DATA 对应条目的 desc
        -- 护甲与位面防御
        armor = "Dmg Absor: ",
        absorb = "Absorb: ",
        armor_character = "Armor: ",
        basearmor = "Planar Defense: ",

        -- 增益
        buff = "Buff",

        -- 巢穴生物数量
        children = "Creatures: ",

        -- 战斗属性
        resist = "Resistance: ",
        freeze_resist = "Freeze Resistance: ",
        sleep_resist = "Sleep Resistance: ",
        dmg_character = "Damage: ",
        strength = 'Strength: ',

        -- 驯化与顺从度
        obedience = "Obedience: ",
        domest = "Tamed: ",

        -- 食用效果
        food = "Food: ",
        food_temperature = "Food Temperature: ",
        food_memory = "Memory",

        -- 电力
        electric = "Electricity: ",

        -- 装备移速
        speed = "Speed: ",

        -- 农田养分、水分与作物压力
        nutrient = "Nutrient: ",
        moisture = "Moisture: ",
        stress_tag = " ",

        -- 工具使用次数
        uses_of = "Uses: ",

        -- 追随者与物品所有者
        loyal = "Loyalty: ",
        owner = "Owner: ",

        -- 烹煮食材单位
        units_of = "units of",

        -- 容器保鲜
        frigde = "frigde",

        -- 好感度
        friendlevels = "Friendship Level: ",

        -- 燃料和装备剩余时间
        fueled_details = "Durability: ",
        fuel = "Fuel: ",

        -- 生长阶段与时间
        crop = "",
        grow_in = "Grows in: ",
        growable = " ",

        -- 收获数量
        harvest = "Harvest: ",

        -- 生命与治疗量
        hp = "HP:",

        -- 饥饿值
        hunger = "Hunger:",

        -- 保暖与隔热
        warm = "Insulation: ",
        summer = "Summer: ",

        -- 克劳斯赃物袋
        klaus_sack_loot = "Notable loot:",

        -- 船桨划桨力
        force = "Force: ",

        -- 腐烂、死亡与晾晒倒计时
        perish = "Spoil in: ",
        will_die = "Will die in: ",
        will_dry = "Will die in: ",
        perish_product = "",
        fresh = "Fresh in",

        -- 池塘鱼类
        fishes = "Fishes: ",
        fish = "Fish: ",

        -- 修理量
        repairer = "Repair: ",

        -- 精神值和精神光环
        sanity = "Sanity: ",
        sanity_character = "Sanity:",
        sanityaura = "Sanity Aura: ",

        -- 季节与剩余天数
        S2 = "It's Summer,",
        S4 = "It's Autumn,",
        remaining_days = "Remaining days: ",
        S3 = "It's Spring,",
        S1 = "It's Winter,",

        -- 特殊物品说明
        other_tag = " ",

        -- 堆叠数量
        true_number = "True number: ",

        -- 烹饪锅产物与时间
        cookpot = "Cooking: ",
        sec = "Seconds: ",

        -- 护甲与支柱的耐久度及支柱加固
        durability = 'Durability: ',
        reinforce = "Reinforcement: ",

        -- 温度
        temperature = "t: ",

        -- 口渴值与饮品
        water = "Water: ",
        salt = "Salt: ",
        sip = "A Sip: ",
        watergainspeed = "Water gain speed: ",
        water_poisoned = "Is poisoned!",

        -- 计时器和冷却时间
        cooldown = "Cooldown: ",
        just_time = "",
        timer = "Timer: ",

        -- 工具效率
        effectiveness = "Effectiveness: ",

        -- 交易获得的物品
        trade_gold = 'Gold tribute: ',
        trade_rock = 'Rock tribute: ',

        -- 火山祭品与喷发
        trade_volcano = 'Volcano tribute: ',
        volcano_erupt = 'Eruption in: ',
        volcano_erupting = 'Volcano erupting',

        -- 防水系数
        waterproof = "Waterproof: ",

        -- 武器伤害、射程与特殊属性
        dmg = "Damage: ",
        range = "Range: ",
        power = "Power: ",
        dmg_bonus = "Damage bonus: ",
        aoe = "AoE: ",
        basedmg = "Planar Damage: ",

        -- 重量
        weight = "Weight:",

        -- 世界降雨量与潮湿度
        precipitationrate = "Global Rain: ",
        wetness = "Global Wetness: ",
    },

    templates = { -- 整句提示，客户端按提示键取模板并填入参数
        -- freezable.lua
        freeze_thaw_start = "Thawing starts in %s",
        freeze_thaw_complete = "Fully thawed in %s",

        -- sleeper.lua
        sleep_wake_attempt = "Wake-up attempt in %s",

        -- abigail_elixir.lua
        ghost_regen_seconds = "Health regen: +%s / sec, Duration%s sec",
        ghost_regen_days = "Health regen: +%s / sec, Duration%s days",
        ghost_atkf = "Shield damage: %s",
        ghost_atk = "Night damage for %s days",
        ghost_shd = "Shield duration extended to 1 sec for %s days",
        ghost_sd = "Speed +%s%% for %s days",

        -- battlesong_notes.lua
        bs_dy = "Weapon durability slowdown %s%%",
        bs_hp = "Health regen on attack +%s/hit (Wigfrid %s)",
        bs_san = "Sanity regen on attack +%s/hit",
        bs_desan = "Negative sanity effects -%s%%",
        bs_fire = "Fire damage reduction -%s%%",
        bs_it = "Taunts enemies in range",
        bs_ip = "Enemies in range panic %s sec",
        bs_shadow = "Damage to lunar creatures +%s%%",
        bs_shadow2 = "Damage taken from shadow creatures %s%%",
        bs_lunar = "Damage to shadow creatures +%s%%",
        bs_lunar2 = "Damage taken from lunar creatures %s%%",

        -- childspawner.lua
        children_named = "%s: %s / %s",

        -- combat.lua
        dmgresist = "Has planar resistance",

        -- charged_days.lua
        charged_days = "Remaining: %s days",

        -- hungerslow.lua 和 wx78_modules.lua
        hungerslow = "Hunger slowdown: %s%%",

        -- compostingbin.lua
        compost_capacity = "Capacity: %s / %s",

        -- dryingrack.lua
        dryingrack_item = "%s Remaining: %s days",

        -- fertilizer.lua
        fertilizer_nutrients = "Fertilizer: %s / %s / %s",
        fertilizer_nutrients_detailed = "Growth stimulant: %s / Compost: %s / Manure: %s",

        -- fuel.lua 和燃料效率渲染
        fuel_value = "Fuel value: %s",

        -- halloween_potion.lua
        hpotion_bravery = "Resist bat spawn from chopping and opening chests for %s days",

        -- king_cane.lua
        king_cane_corruption = "Corruption: %s/%s",
        king_cane_decay = "Corruption decay: %s ( %s )",
        king_cane_gem = "Gem: %s",
        king_cane_no_gem = "Gem: None",

        -- minionspawner.lua
        lureplant_progress = "Eyeplants: %s / %s",

        -- moonstorm_static.lua
        time_for_next_tool = "Another tool needed in %s",
        experiment_time = "Experiment completes in %s",

        -- nightmare_timepiece.lua
        nightmare_timepiece = "%s: %s",

        -- pearldecorationscore.lua
        decor_score = "Decor Score: %s",
        decor_score_disabled = "Decor Score: %s (Disabled)",

        -- perishable.lua
        critterhunger = "Hunger left: %s days",

        -- pickable.lua 和 hackable.lua
        pickable_cycles = "Pick count: %s / %s",

        -- beerpower.lua、waterpower.lua 和 gaspower.lua
        beerpowerpower = "Bulb power: < %s / %s >",
        waterpowerpower = "Water power: < %s / %s >",
        gaspowerpower = "Gas power: < %s / %s >",

        -- shadow_battleaxe.lua
        shadow_battleaxe = "Level: %s / %s",

        -- slingshot_upgrades.lua
        sammo_slow = "Target speed %s%%, lasts %s sec",
        sammo_honey = "Target speed %s%%",
        mpl_hit = "Planar deepen %s/hit, lasts %s sec",
        shf_hit = "Cluster terror %s/use, total %s uses",
        slingshot_range = "Slingshot range: +%s",
        ammo_speed = "Bullet speed: ×%s",
        slingshot_speed = "%s%% chance to not consume ammo",

        -- special_weapon_notes.lua
        spice_salt = "Food health +%s%%",
        batbat = "Lifesteal %s, sanity %s",
        ruins_bat = "Shadow tentacle chance: %s%%",
        ruinshat = "Shield chance: %s%%",

        -- weapon.lua
        dmg_with_resist = "%s %s ( Planar resistance: %s )",

        -- winter_tree.lua
        winter_gift_ready = "Gift can be opened",
        winter_gift_wait = "Gift can be opened in %s more days",

        -- world_gauge.lua
        rain_start = "Rain expected in: %s",
        rain_start_unknown = "Rain forecast: currently unavailable",
        rain_stop = "Rain ends in: %s",
        frog_moisture_enough = "Frog rain: sufficient moisture",
        frog_moisture_low = "Frog rain: insufficient moisture",
        frog_start = "Frog rain starts in: %s",
        frog_stop = "Frog rain stops in: %s",

        -- wx78_modules.lua
        wx78_healthpertick = "Health regen: +%s / %s sec",
        wx78_hot = "Food spoilage rate: +%s%%",
        maxhealth = "Max health +%s",
        maxsanity = "Max sanity +%s",
        maxhunger = "Max hunger +%s",
        wx78_hot_cold = "Food spoilage rate: %s%%",
        wx78_cold3 = "When wetness above %s%%, produce ice",
    },

    armor = { -- 位面防御提示使用的数值单位
        point = " points",
    },

    buffs = { -- 食物与香料增益提示使用的名称
        names = {
            xiaolv = "Efficiency",
            fangyu = "Absorb",
            gongji = "Damage",
            fangshui = "Waterproof",
            gandian = "Electrified attack",
            faguang = "light",
            huifu = "Health regen",
        },
    },

    combat = { -- 攻击力提示使用的对玩家伤害前缀
        pvp = "pvp: ",
    },

    common = { -- 计时、物品归属等提示共用的单位、状态和连接词
        of = " of ",
        days = " days",
        paused = "Paused",
        stopped = 'Stopped',
        _in = ' in ',
        chixu = " Duration",
    },

    crop = { -- 作物转化的状态词
        seednum = "Converting: ",
        fruitnum = "Converted: ",
    },

    edible = { -- 食物温度提示使用的标签
        temperature = "Temperature",
    },

    farmplantstress = { -- 农田养分格式和作物压力名称
        pressure = 'Pressure( %s )',
        categories = {
            nutrients = "Lack of nutrients",
            moisture = "Lack of moisture",
            killjoys = "Killjoys around",
            family = "No plant family",
            season = "Off Season",
            overcrowding = "Overcrowded plants",
            happiness = "Unhappy",
            withered = "Withered",
        },
        nutrients_format = "%d Water, %d GrowthFormula, %d Compost, %d Manure",
    },

    follower = { -- 追随者永久跟随时使用的文案
        loyal_forever = "forever",
    },

    food_units = { -- 食材单位渲染使用的数量后缀、标签译名和潮湿度文案
        units_1 = " unit of ",
        units_many = " units of ",
        tags = {
            veggie = "Vegetable", fruit = "Fruit", monster = "Monster Meat", sweetener = "Sweetener", meat = "Meat", fish = "Fish", magic = "Magic", egg = "Egg", decoration = "Wings", dairy = "Dairy", fat = "Fat", inedible = "Twigs", frozen = "Ice", ice = "Ice", seed = "Seed", mogu = "Mushroom", petals_legion = "Petal", foliage = "Foliage", rice = "Rice", insectoid = "Insect", gourd = "Gourd", gel = "Gel", jellyfish = "Jellyfish", odoy_salt = "Salt", ndnr_soybean = "Soybean",
            --Waiter 101
            fungus = "Fungus", mushrooms = "Mushrooms", poultry = "Poultry", wings = "Wings", seafood = "Seafood", nut = "Nut", cactus = "Cactus", starch = "Starch", grapes = "Grape", citrus = "Citrus", tuber = "Tuber", shellfish = "Shellfish",
            --BEEFALO MILK and CHEESE mod
            rawmilk = "Raw Milk",
            --Camp Cuisine: Re-Lunched
            bulb = "Light Bulb", spices = "Spices", challa = "Challah", flour = "Flour",
            --Chocolate
            cacao_cooked = "Cocoa",
            lily_legion = "lily", rose_legion = "rose", orchid_legion = "orchid", foliage_legion = "foliage", bat_legion = "bat",
        },
        moisture = "Moisture left: ",
    },

    fridge = { -- 保鲜提示使用的倍率与状态文案
        norot = "Permanent freshness",
        hot = "Spoil speed +",
        weak = "Spoil speed +",
        cold = "Freshness multiplier ",
        refresh = "Refresh speed +",
    },

    growable = { -- 生长提示使用的阶段名称和倒计时文字
        jieduan = "Stage",
        stages = {
            --all trees:
            short = "Small", normal = "Medium", tall = "Large", old = "Withered",
            --spiderden:
            small = "Small", med = "Medium", large = "Max", queen = "Separate",
            --rock_avocado_bush:
            stage_1 = "No Fruit", stage_2 = "Growing", stage_3 = "Ripe", stage_4 = "Cracked",
            --weed_plants:
            --small --duplicate
            --med --duplicate
            full = "Mature", bolting = "Bolting", empty = "Empty Branch",
            --farm_plants:
            seed = "Seed", sprout = "Sprout", rotten = "Reverse Growth",
            --smallbird
            --small --duplicate
            --tall  --duplicate
            --baby beefalo:
            baby = "Baby", toddler = "Calf", teen = "Teen", grown = "Adult",
            --mod
            blooming = "Blooming", fruitful = "Fruiting",
        },
        growth_title = "Grows in: ",
        grow_time = "@Growth time: ",
    },

    king_cane = { -- 国王魔杖宝石提示使用的效果说明
        gem_effects = {
            redgem = "Fire attack", bluegem = "Freeze attack", purplegem = "Teleport target",
            orangegem = "Blink", yellowgem = "Summon dwarf star", greengem = "Deconstruct target",
        },
    },

    minionspawner = { -- 食人花长根和叶肉倒计时文案
        lureplant_wake = "Wake in: ",
        lureplant_meat_soon = "plantmeat: ",
        lureplant_meat_est = "plantmeat in: ",
    },

    moonstorm_static = { -- 月亮风暴的能量时间文案
        energytime = "Energy left: ",
    },

    naughtiness = { -- 淘气值界面使用的标题
        naughty = "Naughty: ",
    },

    nightmare_timepiece = { -- 铥矿徽章提示使用的噩梦阶段名称
        nightmare_calm = "Calm",
        nightmare_warn = "Warn",
        nightmare_wild = "Wild",
        nightmare_dawn = "Dawn",
    },

    perishable = { -- 腐烂阶段、保鲜和返鲜提示使用的文案
        stale_in = "Stale in: ",
        spoiled_in = "Spoiled in: ",
        already_fresh = "Maximum freshness",
        cheat_fresh = "Cheat mod detected",
    },

    shadow_battleaxe = { -- 暗影槌提示使用的击杀统计和吸血文案
        kills = "KillsBOSS: %s / %s",
        life_stealing = "Life Stealing: %.2f (%s%.2f)",
    },

    special_item_notes = { -- 特殊物品固定效果说明
        siv_mask = "Store: ",
        siv_light = "Radiance: ",
        siv_health = "Health: ",
        lg_moon = "Inlay: ",
    },

    special_items = { -- 特殊物品的拾取效果和用途说明
        onpickup = " on pick up",
        notes = {
            onemanband = "Tends crops\nPlaying makes pigmen/bunnymen follow",
            amulet = "Haunt to revive",
            book_birds = "Summon birds",
            book_brimstone = "Summon lightning strikes",
            book_gardening = "Range: 30\nRipens plants within range",
            book_silviculture = "Range: 30\nGrows plants to max stage",
            book_sleep = "Range: 30\nPuts creatures to sleep",
            wx78_music = "Tends nearby crops",
            wx78_movespeed2 = "Each subsequent boost about 60%",
            wx78_heat = "Provides warmth and heat aura",
            wx78_moisture = "Dries faster: 10%",
            wx78_cold = "Provides cooling and cold aura",
            wx78module_taser = "Lightning protection\nElectrified attack buff",
            wx78module_nightvision = "Night vision",
            wx78module_light = "Light aura",
            slingshot_frame_bone = "Ammo slot +1",
            slingshot_frame_gems = "Ammo slot +1\nAOE splash range 3.5",
            slingshot_frame_wagpunk_0 = "Charge damage 1~2x\nCharge planar damage 1~2x\nCharge bullet speed 1~1.25x",
            slingshot_handle_voidcloth = "Enhances dreadstone and pure horror ammo\nDamage +10%\nPlanar damage +5\nCluster terror +2 uses",

            --Halloween
            halloweenpotion_health = "Health regen +1 every 2 sec, lasts 60 sec",
            halloweenpotion_sanity = "Sanity regen +1 every 2 sec, lasts 60 sec",
            --Wolfgang
            wolfgang_whistle = "Range: 6 tiles\nFollowers gain 9.5 sec double damage\nPlayer gains 5 sanity bonus",
            --Slingshot ammo
            slingshotammo_freeze = "Freeze target",
            slingshotammo_poop = "Target loses aggro",
            slingshotammo_thulecite = "Shadow tentacle spawn chance 50%",
            --Prism
            lileaves = "-30% enemy attack",
            rosorns = "Ignore enemy armor",
            --Shipwrecked
            shark_teethhat = "On boat sanity +6.6/min",
            brainjellyhat = "Craft without tech",
            gashat = "Gas protection",
            armorseashell = "Physical poison protection",
        },
        book_hlt = "Ripens %s crops",
    },

    timer = { -- 计时器渲染使用的内部名称译名和倒计时连接词
        names = {
            ChildSpawner_RegenPeriod = "Creature replenishment",
            showme_junkyard_restock = "Fence/machinery restock attempt",
            showme_itemmimic_reveal = "Mimic reveals in",
            --Antlion
            wall_cd = "Wall", rage = 'Rage', nextrepair = 'Next Repair', eat_cd = "Repair",
            --Squid
            ink_cooldown = "Ink", gobble_cooldown = "Gobble", --also: for shark
            --Atrium Gate
            destabilizing = "Destabilizing", destabilizedelay = "Destabilize Delay", cooldown = "Cooldown",
            --Bee Queen Hive
            hivegrowth1 = "Growth Stage 2", hivegrowth2 = "Growth Stage 3", hivegrowth = "Growth Stage 1", shorthivegrowth = "Short Growth", hiveregen = "Regen", firsthivegrowth = "First Growth",
            --Bee Queen
            spawnguards_cd = "Spawn Guards", focustarget_cd = "Focus Target",
            --Crab King
            spell_cooldown = "Spell", claw_regen_delay1 = "Claw 1", claw_regen_delay2 = "Claw 2", claw_regen_delay3 = "Claw 3", claw_regen_delay4 = "Claw 4", claw_regen_delay5 = "Claw 5", claw_regen_delay6 = "Claw 6", claw_regen_delay7 = "Claw 7", claw_regen_delay8 = "Claw 8", claw_regen_delay9 = "Claw 9", claw_regen_delay10 = "Claw 10", claw_regen_delay11 = "Claw 11", claw_regen_delay12 = "Claw 12", claw_regen_delay13 = "Claw 13", claw_regen_delay14 = "Claw 14", regen_crabking = "Regen", casting_timer = "Casting", gem_shine = "Gem Shine", clawsummon_cooldown = "Claw Summon Cooldown", claw_regen_timer = "Call Claw", seastacksummon_cooldown = "seastack summon", fix_timer = "fix", heal_cooldown = "Heal",
            --Trees, ghostly_elixirs.lua
            decay = "Decay",
            --Grass Gekko
            morphing = "Morphing", growTail = "Grow Tail",
            --Lightflier Flower, Flower Cave
            recharge = "Recharge", turnoff = "Turn Off", Pickable_RegenTime = "Regen",
            --Merm King
            hungrytalk_increase_cooldown = "Hungry Talk Increase", hungrytalk_cooldown = "Hungry Talk",
            --Mole Bat
            resetnap = "Reset Nap", cleannest_timer = "Clean Nest", resetallysummon = "Reset Ally Summon", rememberinitiallocation = "Remember Initial Location",
            --Walrus Camp
            walrus = "MacTusk", little_walrus = "Wee MacTusk", icehound = "Blue Hound",
            --Hermit Crab
            bottledelay = "Bottle", fishingtime = "Fishing",
            --hermit_grannied plus GUID -- dynamic GUID, cannot translate
            --Maxwell Shadow Clone
            obliviate = "Contract", -- will disappear after this time, better defined as contract
            --Wanda, Ocean Whirlportal
            closeportal = "Portal Close", closewhirlportal = "Portal Close",
            --Malbatross
            sleeping_relocate = "Sleeping Relocate", divetask = "Dive", disengage = "Disengage", satiated = "Satiated", splashdelay = "Splash",
            --Toadstool
            sporebomb_cd = "Sporebomb", mushroombomb_cd = "Mushroom Bomb", mushroomsprout_cd = "Mushroom Sprout", pound_cd = "Pound", channeltick = "Cast Wait", channel = "Cast",
            --Toadstool Cap
            darktimer = "Dark", respawndark = "Respawn Dark", respawn = "Respawn",
            --Water Plant
            resetcloud = "Reset Cloud", equipweapon = "Equip Weapon",
            --Wavey Jones
            laughter = "Laughter", reactiondelay = "Reaction", respawndelay = "Respawn", trappedtimer = "Trapped",
            --Bearger
            GroundPound = "Ground Pound", Yawn = "Yawn",
            --Klaus
            chomp_cd = "Chomp", command_cd = "Command",
            --Shark, Shark Boi
            getdistance = "Get Distance", minleaptime = "Leap", calmtime = "Calm", targetboatdelay = "Target Boat", standing_dive_cd = "Leap Dive", torpedo_cd = "Torpedo Spin",
            --Sacred Chest
            localoffering = "Offering", localoffering_pst = "Offer (pst)",
            --Stalker (Resurrected Skeleton)
            snare_cd = "Snare", spikes_cd = "Spikes", channelers_cd = "Channelers", minions_cd = "Minions", mindcontrol_cd = "Mind Control",
            --Deer (No-eyed)
            growantler = "Grow Antler", deercast_cd = "Cast",
            --Fruit Dragon (Salad)
            fire_cd = "Fire", panicing = "Panic",
            --Moon Base
            moonchargepre = "Precharge", mooncharge = "charge(1)", mooncharge2 = "charge(2)", mooncharge3 = "charge(3)", fullmoonstartdelay = "Full Moon",
            --Dragonfly
            regen_dragonfly = "Regen", groundpound_cd = "Ground Pound",
            --Celestial Champion
            hitsound_cd = "Hitsound", roll_cooldown = "Roll", summon_cooldown = "Summon", summon_cd = "summon", spin_cd = "Spin", spike_cd = "Spike", traps_cd = "Trap", finish_pulse = "Finish Pulse", trap_lifetime = "Trap Lifetime", pulse = "Pulse", runaway_blocker = "Escape",
            --Ancient Guardian
            forceleapattack = "Leap", forcebelch = "Ink Spray", rammed = "Ram", endstun = "End Stun", leapattack_cooldown = "Leap Attack",
            --Others
            repair = "Repair", -- Dust Moth Den
            dontfacetime = "Don't Face", -- Merm
            growth = "Growth", -- Salt Stack
            lordfruitfly_spawntime = "Lord Fruit Fly", -- Farm Manager
            facetime = "Face", -- Merm Brain
            regenover = "Recover", -- Salve, Compost Wrap, etc.
            make_debris = "Make Debris", -- Weed Defs
            spread = "Spread", -- Weed Plants
            expire = "Expire", -- Archive Resonator
            drilling = "Drilling", -- Farm Plow
            composting = "Composting", -- Composting Bin
            HatchTimer = "Hatch", -- Moose Egg
            lifespan = "Lifespan", -- Ocean Fish
            offeringcooldown = "Offering", -- Perd (Turkey)
            rock_ice_change = "Melting", -- Ice Rock
            lifetime = "Lifetime", -- School Herd
            disperse = "Disperse", -- Sleep Cloud, Spore Cloud, etc.
            extinguish = "Extinguish", -- Star Caller Staff Light
            transform_cd = "Transform", -- Bernie
            taunt_cd = "Taunt",
            buffover = "Buff", -- Food Buffs (Winter's Feast, etc.)
            resettoss = "Reset Toss", -- Gnarwail
            revive = "Revive", -- Hound Corpse
            toot = "Toot", -- Moon Fissure
            training = "Training", -- Gym (component)
            salt = "Salt", -- Salt Licker (component)
            foodspoil = "Food Spoil", -- Trap (component)
            --Deerclops
            laserbeam_cd = "Lazarbeam", auratime = "Auratime", uppercuttime = "Uppercut", Freeze = "Freeze",
            --Moose
            DisarmCooldown = "Disarm", SuperHop = "SuperHop", WantsToLayEgg = "Lay Egg", TornadoAttack = "Summon Tornado",
            explode = "Explode", -- Spore Bomb
            selfdestruct = "Self Destruct", -- Stalker Minions, Lavae
            self_combustion = "Self Combustion", -- Mini Boat Lantern
            despawn_timer = "Despawn", -- Pig Elite Fighter
            rotting = "Rotting", -- Plant Normal
            grow = "Grow", -- Planted Tree, Rock Avocado Fruit
            remove = "Remove", -- Fish School Spawn Blocker
            Spawner_SpawnDelay = "Spawner Spawn", -- Pig House
            blink = "Blink", flamethrower_cd = "Extreme Cold Flame", ash = "Ash",
            infest_cd = "Infest",
            disappear = "Disappear", errode = "errode",
            --WX-78 Scanner
            toplightflash_tick = "Scanning", onsucceeded_flashtick = "Capture Complete", onsucceeded_timeout = "Capture Cooldown", chargeregenupdate = "Charge Increase", ANNOUNCE_WX_SCANNER_NEW_FOUND = "Announce New Discovery",
            --Wormwood Contract
            finish_transformed_life = "Contract",
            --Water Tree Community
            lookforfish = "Patrol", eat_cooldown = "Eat", investigating = "Inspecting", enriched_cooldown = "Enriched", shed = "Shed", facetarget = "Stare", flotsamgenerator_sink = "Sink", cocoon_regrow_check = "Cocoon Regen", regrow_oceantreenut = "Fig Seed Regen",
            --Moon Dock
            startportalevent = "Event Start", fireportalevent = "Event Ongoing", spawnportalloot_tick = "Spawn Item", right_of_passage = "Passport Active", hit = "Hit", refreshwares = "Refresh Wares",
            --Terra
            summon_delay = "Summoning", warning = "Warning", spawneyes_cd = "Spawn Eye", leash_cd = "Leash", charge_cd = "Charge",
            --Shadow and Moon Factions
            targetswitched = "Target Switch", attack_cooldown = "Attack", idletimer = "Idle Time", try_crystals = "Try Crystals", trynextstage = "Next Stage", seedmiasma = "Merge Shadow", close = "Rift Close", jump_cooldown = "Jump Attack", chase_tick = "Split", finish_spawn = "Finish Spawn", start_explosion = "Explosion", spawn_delay = "Spawn Delay", start_ball_growing = "Expand", stalk_cd = "Stalk", roar_cd = "Roar",
            push_sleep_anim = "Push Sleep", expiretime = "Expire Time", quickjump_cd = "Quickjump", stunned = "Stunned", active_time = "Active", supernova_cd = "Supernova", erode_timer = "Erode", teleportcd = "Teleport", opticblastcd = "Optic Blast", portalcd = "Portal", bouldercd = "Boulder", dashcd = "Dash", chompcd = "Chomp", missiles_cd = "Missiles", orbitalstrike_cd = "Orbital strike", tantrum_cd = "Tantrum", hackdrones_cd = "Hack drones",
            --Myth
            growup = "Grow", light = "Light Left", peach = "Peach Left", blackbear = "Black Wind Respawn", despawn = "Disappear", flyaway = "Fly Away", goaway = "Leave", cd = "Cooldown", myth_nian_timer = "Nian Beast", nian_leave = "Nian Occupies", bomb_cd = "Corruption Cloud", bombboom = "Corruption Cloud Explode", nian_noclose = "Always Open", nian_killed = "Discount", timeover = "Contract", yj_spear_elec = "Charge",
            TreeDance = "Tree Dance",
            --Shipwrecked
            startsink = "Sink", go_home_delay = "Go Home", SPIKE = "Grow Spike", Run = "Bite",
            --Uncompromising
            regrow = "Regrow", passedby = "Passed", infest = "Borers", vomit_time = "Vomit", unelectrify = "Discharge", electrify = "Charging", scoutingparty = "Scout Party", stumptime = "Mutate in", pounce = "Pounce", mortar = "Spit Web", RockThrow = "Throw", glassshards = "Shard Attack", summoncrystals = "Summon Crystal", defusetime = "Break", natural_death = "Death in", remoss = "Aphids", podreset = "Pod Reset", refill = "Refill", SpitCooldown = "Throw", --Walrus, Spider Queen
            --Prism
            axeuppercut_cd = "Axe Uppercut", heavyhack_cd = "Heavy Hack", callforlightning_cd = "Call Lightning", rangesplash_cd = "Electric Charge/Jump", flashwhirl_cd = "Spin Strike", dehydration = "Dehydration Spoil", birddeath = "Bird Rebirth", birth = "Hatch", state1 = "Hatch Stage 1", state2 = "Hatch Stage 2", state3 = "Hatch Stage 3", taunt = "Enchanting Sound", caw = "Flower Message", flap = "Feather Dance", flap_pre = "Feather Dance pre", eye = "Same Eye", revolt = "Revolt Heat", moonsurge = "Moon Surge", fallenleaf = "Drop", swallow = "Swallow", lure = "Lure",
            --Fu Gui (timers too long, skipped)
            evergreenpluckabletimer = "Pick Cooldown", beehivepluckabletimer = "Honey Regen", beequeenhivegrownpluckabletimer = "Blueprint Steal Cooldown",
        },
        _in = " approx. ",
        spawn_in = "Spawn in: ",
    },
    clock_hint = { -- 时钟悬停提示当前阶段剩余时间
        day = "Day",
        dusk = "Dusk",
        night = "Night",
    },
}