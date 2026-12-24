----
--- 客户端补充信息层
---
--- 这一层只放"联机版客户端本来就拿得到、不需要服务端配合"的信息：
---   · replica 组件（DST 客户端唯一合法的数据通道）
---   · 标签 HasTag（DYC 也是用固定标签表逐个 HasTag，见其 localization 的 tags_*）
---   · AllRecipes 全局配方表（客户端同样存在，recipe.lua:40）
--- 需要真实组件才能算的一律走服务端采集(main/ipdst_entityinfo.lua)，
--- 两边的行结构完全一致(name/str/color/group)，面板不区分来源。
----

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头
local _L = require("ipdst_i18n").T

local IPDST = require("ipdst_style")
local U = require("ipdst_util")
local PrefabName = U.PrefabName

local SUP = {}

local function cfg()
    return TUNING.IPDST or {}
end

----------------------------------------------------------------
-- 装备槽（replica.equippable:EquipSlot()，components/equippable_replica.lua:18）
----------------------------------------------------------------
local EQUIPSLOT_NAMES = {
    hands = _L"手部", head = _L"头部", body = _L"身体", back = _L"背部",
    neck = _L"脖子", pack = _L"背包", necklace = _L"项链", backpack = _L"背包",
    amulet = _L"护符", chest = _L"胸部", waist = _L"腰部", feet = _L"脚部",
    sail = _L"船帆", lamp = _L"船灯", beard = _L"胡子",
    --《能力勋章》新开的槽位(其 medal_ui.lua:103 往 EQUIPSLOTS 里塞的
    --MEDAL="medal"；玩家在设置里关掉勋章栏时该槽位不存在，此条也就用不上)
    medal = _L"勋章",
}

--IA 船帆/船灯把普通 equipslot 留空，replica 的 EquipSlot() 因而按其补丁返回
--"INVALID"；真正槽位在 BoatEquipSlot()。普通槽优先，取不到再读船体槽，
--两边都无效就不显示，绝不能把协议哨兵当成玩家可读的槽位名。
local function ReplicaEquipSlot(equippable)
    local ok, slot = pcall(equippable.EquipSlot, equippable)
    if not ok or slot == "INVALID" then slot = nil end
    if slot ~= nil then return slot end
    if type(equippable.BoatEquipSlot) == "function" then
        local boat_ok, boat_slot = pcall(equippable.BoatEquipSlot, equippable)
        if boat_ok and boat_slot ~= nil and boat_slot ~= "INVALID" then
            return boat_slot
        end
    end
    return nil
end

----------------------------------------------------------------
-- 生物/物体标签总览（DYC localization 的 tags_* 全表）
--
-- 【这一行说的是"属于哪一类"，不是"会怎么样"】标签是官方给实体分的类，
-- 后果是下游的事，写在这里只会越写越长。所以译名照类别取，不按效果取。
-- 两处 v2.0.29 改的译名，理由见下：
--   · companion —— 原作"伴侣"。它指的是切斯特、格罗姆、小木头、眼球塔、
--     维诺娜的投石器、储物机器人这一类我方单位(官方只在
--     combat_replica.lua:358 的友方判定里读它：投石器/艾比盖尔/薇格弗德的
--     范围伤害不误伤)，中文是"伙伴"。也不能叫"随从"——那是 follower/leader
--     的译名，本模组"主人:"与"随从数量:"两行已经在用；两边成员还正好错开：
--     跟着你的猪人有 follower 没有 companion，眼球塔有 companion 却不跟人走。
--   · pig —— 原作"猪"。带这个标签的不只是猪：兔人、蓬松兔人、兔王也带
--     (bunnyman.lua/rabbitking.lua 明写 AddTag("pig"))，因为它们套用猪的
--     阵营判定——猪之间共享仇恨(pigman.lua:195)、鱼人挑目标时排除它们
--     (merm.lua:119)、所有角色的危险探测都认它(player_common.lua:15/39)、
--     摘帽解散猪随从(hats.lua:827)、沃特的敌视名单(wurt.lua:396)。
--     写"猪"会让兔人身上出现一句假话，"猪人类生物"才是它真正划的那一类。
----------------------------------------------------------------
local INFO_TAGS = {
    { tag = "player",         name = _L"玩家" },
    { tag = "character",      name = _L"角色" },
    { tag = "companion",      name = _L"伙伴" },
    { tag = "epic",           name = _L"史诗" },
    { tag = "hostile",        name = _L"敌对" },
    { tag = "monster",        name = _L"怪物" },
    { tag = "prey",           name = _L"猎物" },
    { tag = "largecreature",  name = _L"大型生物" },
    { tag = "smallcreature",  name = _L"小型生物" },
    { tag = "seacreature",    name = _L"海洋生物" },
    { tag = "shadowcreature", name = _L"暗影生物" },
    { tag = "animal",         name = _L"动物" },
    { tag = "flying",         name = _L"飞行" },
    { tag = "amphibious",     name = _L"两栖" },
    { tag = "pet",            name = _L"宠物" },
    { tag = "insect",         name = _L"昆虫" },
    { tag = "bee",            name = _L"蜜蜂" },
    { tag = "spider",         name = _L"蜘蛛" },
    { tag = "hound",          name = _L"猎犬" },
    { tag = "beefalo",        name = _L"皮弗娄牛" },
    { tag = "pig",            name = _L"猪人类生物" },
    { tag = "manrabbit",      name = _L"兔人" },
    { tag = "merm",           name = _L"鱼人" },
    { tag = "snake",          name = _L"蛇" },
    { tag = "ghost",          name = _L"幽灵" },
    { tag = "structure",      name = _L"建筑" },
    --sheltered.lua:63 SHELTERED_MUST_TAGS={"shelter"}——站在它下面不淋雨。
    --挂这个标签的是棕榈锥树/冬季树/猴子女王小屋这类(palmconetree.lua:295 等)。
    --写"可避雨"而不是"遮蔽物"：玩家关心的是站过去有什么用。
    { tag = "shelter",        name = _L"可避雨" },
    { tag = "prototyper",     name = _L"原型机" },
    { tag = "fridge",         name = _L"冰箱" },
    { tag = "plant",          name = _L"植物" },
    { tag = "tree",           name = _L"树" },
    { tag = "molebait",       name = _L"鼹鼠诱饵" },
    { tag = "irreplaceable",  name = _L"唯一" },
    --官方简中就叫"暖石"(chinese_s.po 里 STRINGS.NAMES.HEATROCK = 暖石)
    { tag = "heatrock",       name = _L"暖石" },
    { tag = "wet",            name = _L"潮湿" },
}
--【v2.0.28 删掉 waterproofer "防水"】这个标签不是谁按语义加的，是官方
--waterproofer 组件在构造函数里无条件加的(waterproofer.lua:7)，而那个组件
--挂上去有两个不同的用途：给玩家防雨，以及 EnableMoisture(false)——让物品
--自己不会变湿。于是标签同时罩住了两拨完全不同的东西：
--  · 35 顶帽子(hats.lua)确实有防水，多数是 WATERPROOFNESS_SMALL=0.2，
--    但它们本来就有一行"防水: 20%"(见 ipdst_entityinfo 的 waterproofer 行)，
--    标签再写一次"防水"是同一件事说两遍，白占概览行的宽度；
--  · 猪皮包/坎普斯背包/船桨/漂流木/瓶中信/冷却剂/噩梦燃料/恐怖燃料/
--    沃拓克斯的灵魂与灵魂罐这 10 个官方 prefab 是 SetEffectiveness(0)，
--    挂组件只为让自己不吃潮湿，给玩家的防水是 0。它们不会有"防水:"那一行，
--    标签却照写"防水"——这才是真的骗人。
--两种情况删掉同一条就一起解决：有防水的看带百分比的那一行，没有的不冤枉。

----------------------------------------------------------------
-- 配色（与主面板同一套柔化流程）
----------------------------------------------------------------
--客户端补充层的语义键(颜色由 ipdst_style 的 PALETTE 按当前配色档解析)。
--旧的一张硬编码 RGBA 表已退休——颜色不再由"谁产出这一行"决定，
--而是由"这一行讲的是什么"决定，两档配色才能整体切换。
local C = {
    equip   = "resource",
    tags    = "neutral",
    recipe  = "farm",
    world   = "neutral",
    threat  = "warn",
}

----------------------------------------------------------------
-- 反查配方缓存：某物品是哪些配方的原料 / 本身的配方原料
-- AllRecipes 在客户端同样存在（recipe.lua:40）
----------------------------------------------------------------
--【v2.0.39 重做：以前按配方名查，是错的】
--AllRecipes 的键是**配方名**，不是产物名。DST 的
--Recipe2(name, ingredients, tech, config) 里 product = config.product or name，
--两者只有在"没显式指定 product"时才相等。模组里同一件东西常有多个配方
--(不同工作台、不同解锁条件)，名字必须错开，于是 AllRecipes[prefab]：
--  · 轻则取不到 —— 该显示的"配方:"整行消失；
--  · 重则取到另一个恰好叫这个名字、却产出别的东西的配方 —— 把别人的原料
--    当成这件东西的配方显示出来。后者是面板上最不该出现的那类错误：
--    不是少说，是说反。
--改成一次遍历同时建两张表：产物→配方(正查)、原料→产物集合(反查)。
local recipe_index = nil

local function BuildRecipeIndex()
    if recipe_index ~= nil then return recipe_index end
    --【先判可用性再落缓存】反过来写的话，只要有一次在 AllRecipes 还没成表时
    --被调到，一张空索引就被永久钉死，本局之后所有「配方/可制作」行会静默消失。
    --当前唯一的调用点外面有守卫，所以不可达；但那是靠外部不变量维持的，
    --将来多一个调用点就会踩上。失败时返回临时空表，不写缓存。
    if type(AllRecipes) ~= "table" then
        return { byproduct = {}, uses = {} }
    end
    --【v2.2.1 改成"每个产物存全部配方"】原来一个产物只留一条，是在建表时选的；
    --而"这条配方这名玩家做不做得了"要到显示时才知道(见 CanCharacterBuild)。
    --只留一条的话，产物同时有通用配方与角色配方时，可能恰好留下了做不了的那条，
    --显示层一过滤就整行消失，而通用的那条明明能做。
    local byproduct, uses = {}, {}
    recipe_index = { byproduct = byproduct, uses = uses }

    for rname, recipe in pairs(AllRecipes) do
        --【拆解配方不入索引】recipe.lua:174/241 隐士温泉、旅人祭坛等只有
        --DeconstructRecipe(供拆解杖返还材料)，它们也在 AllRecipes 里，但玩家
        --造不出来；收进来会给这些建筑凭空报出一行"配方"，也会让石头/金块的
        --"可制作"里多出根本做不了的东西。官方 GetValidRecipe 同样把它们排除。
        --【流浪商人的换购摊不是配方】recipes.lua:986-996 的 wanderingtradershop_* 共
        --10 条，写法是 limitedamount=true + nounlock + TECH.LOST + actionstr=
        --"WANDERINGTRADERSHOP"，实际是"拿东西跟商人换"，不是你能做的东西。
        --收进来的后果正是实测看到的：树枝/草/燧石/芦苇/齿轮这些捡来的基础材料
        --凭空多出一行"配方: 灰烬x2"，灰烬的"可制作"里也会列出一串它做不出来的东西。
        --判据用 limitedamount(recipe.lua:161)——这个字段全原版只有那 10 条商店项在用，
        --正好一一对应；nounlock 有 349 条(含香料与大量角色配方)、TECH.LOST 有 133 条
        --(含贝壳编织/暗影熔炉那些真能做的)，都不能当判据。
        --站台类(manufactured 33 条、station_tag 53 条)是真的能做，只是要在站台边上，
        --照收不误。
        if type(recipe) == "table" and type(recipe.ingredients) == "table"
            and recipe.is_deconstruction_recipe ~= true
            and recipe.limitedamount ~= true then
            local product = recipe.product
            if type(product) ~= "string" or product == "" then product = rname end
            --【v2.1.2】显示用的名字键：原版允许配方用 nameoverride 指定"按哪个
            --prefab 的名字显示"(recipe.lua:101 原话 "Override the name string in
            --the crafting menu")。温妮的便携聚光灯正是如此——配方名
            --winona_spotlight_item 在 STRINGS.NAMES 里根本没有词条，只有它
            --nameoverride 指向的 winona_spotlight 有。不读这个字段，"可制作"里
            --就会吐出原始英文 prefab 名。原版共 16 个配方这么写(温妮的聚光灯/
            --电池/弹弓的便携版、WX 无人机、嘉年华高尔夫拼块等)。
            local namekey = recipe.nameoverride
            if type(namekey) ~= "string" or namekey == "" then namekey = product end
            --同一产物的多条配方全部收下，次序必须**每局都一样**：pairs 的遍历
            --顺序在 Lua 里不确定，不排序会让同一件东西这局显示 A 配方、下局
            --显示 B 配方。次序规则：① 配方名等于产物名的排最前(官方与模组的
            --惯例主配方)；② 其余按配方名字典序。排序统一在建表末尾做。
            if byproduct[product] == nil then byproduct[product] = {} end
            table.insert(byproduct[product], { name = rname, recipe = recipe })

            for _, ing in ipairs(recipe.ingredients) do
                local t = ing.type
                --只收字符串型原料。角色代价那类(decrease_health / decrease_sanity)
                --和科技占位不是 prefab，收进来既命中不了也污染索引。
                if type(t) == "string" and t ~= "" then
                    if uses[t] == nil then uses[t] = {} end
                    --按产物去重：一个配方里同一原料写两次、或多个配方产出同
                    --一件东西时，"可制作"里都只该出现一次。
                    --【按显示名去重，不是按产物】同一件东西常有"建造版"与
                    --"便携版"两个配方(产物不同、nameoverride 相同)，萤火虫就同时
                    --是 winona_spotlight 与 winona_spotlight_item 的原料。若按
                    --产物去重，修好翻译后会并排出现两个"温妮的聚光灯"。
                    --存的是配方列表而不是 true：同一个显示名下只要有**一条**这名
                    --玩家做得了，这一项就该留着(显示层过滤见 CanCharacterBuild)。
                    if uses[t][namekey] == nil then uses[t][namekey] = {} end
                    table.insert(uses[t][namekey], recipe)
                end
            end
        end
    end

    --集合转成有序数组。排序在建表时做一次，保证同一材料在任何存档里
    --露脸的都是同一批(见下面截断的说明)。
    for ingredient, set in pairs(uses) do
        local list = {}
        for namekey, recipes in pairs(set) do
            table.insert(list, { name = namekey, recipes = recipes })
        end
        table.sort(list, function(x, y) return x.name < y.name end)
        uses[ingredient] = list
    end
    --产物侧同理定序：同名者排最前，其余字典序
    for product, list in pairs(byproduct) do
        table.sort(list, function(x, y)
            if (x.name == product) ~= (y.name == product) then return x.name == product end
            return x.name < y.name
        end)
    end
    return recipe_index
end

----------------------------------------------------------------
-- 这名玩家造不造得了这条配方——只看**角色门槛**，不看科技等级与工作台。
--
-- 判据逐条抄 builder.lua:870-880(客户端同一套在 builder_replica.lua:312-313)：
--   builder_tag / no_builder_tag  -> 实体标签
--   builder_skill / no_builder_skill -> skilltreeupdater:IsActivated
-- 原版 recipes.lua 里带这四项之一的配方有 259 条。
--
-- 【为什么不并科技等级】站到科学机器旁边就能造，那是"暂时还不能"，不是
-- "这辈子造不了"；把它也过滤掉会让绝大多数配方在野外集体消失。角色与技能
-- 门槛才是"换个人才行"。
--
-- 【为什么要过滤】石头的唯一配方是威尔逊炼金术III的 transmute_rocks
-- (recipes.lua:1466)，非威尔逊悬停石头会看到"配方: 燧石x2"和
-- (旧版还会跟一句"说明: 化燧石为石头"，那一行已整体去掉)——他这辈子都做不到。
-- 同理"可制作"反查也会列出
-- 一堆别人专属的东西。
----------------------------------------------------------------
local function CanCharacterBuild(recipe, player)
    if type(recipe) ~= "table" then return false end
    if player == nil or player.HasTag == nil then
        --取不到玩家(理论上不该发生)时不做过滤，宁可多显示也不凭空少信息
        return true
    end
    if recipe.builder_tag ~= nil and not player:HasTag(recipe.builder_tag) then
        return false
    end
    if recipe.no_builder_tag ~= nil and player:HasTag(recipe.no_builder_tag) then
        return false
    end
    if recipe.builder_skill ~= nil or recipe.no_builder_skill ~= nil then
        local stu = player.components ~= nil and player.components.skilltreeupdater or nil
        local function Activated(skill)
            if stu == nil or stu.IsActivated == nil then return false end
            local ok, v = pcall(stu.IsActivated, stu, skill)
            return ok and v == true
        end
        if recipe.builder_skill ~= nil and not Activated(recipe.builder_skill) then
            return false
        end
        if recipe.no_builder_skill ~= nil and Activated(recipe.no_builder_skill) then
            return false
        end
    end
    return true
end

----------------------------------------------------------------
-- 确定性换行：列表类信息(可制作/配方/标签)按显示宽度预算切成多行。
-- 引擎的 SetMultilineTruncatedString 对中文列表不可靠(逐字符裁剪+
-- 仅按ASCII空格回退)，生成端分行则行高/面板宽度全部确定。
-- 宽度估算：全角=1，半角≈0.55 (与 maxwchars 配置同单位)
----------------------------------------------------------------
--列表信息整条交给面板 EmitValue 统一换行：其续行与对齐列同起点，
--比这里预切行(续行只能用固定缩进、与对齐列脱节)对得更齐
local function AddWrappedList(add, prefix, parts, sep, sem, group)
    if #parts > 0 then
        add(prefix, table.concat(parts, sep), sem, group)
    end
end

----------------------------------------------------------------
-- 主入口：返回附加行列表 { {name=前缀, str=内容, color=颜色}, ... }
----------------------------------------------------------------
function SUP.Build(target)
    local items = {}
    if target == nil or not target:IsValid() then
        return items
    end
    local show = cfg().show or {}
    local rep = target.replica

    --与服务端 add() 同构：sem 决定颜色、group 决定归哪个显示开关管
    local function add(name, str, sem, group, ord)
        if str ~= nil and str ~= "" then
            table.insert(items, { name = name, str = str,
                                  color = IPDST.Soften(sem), group = group,
                                  order = type(ord) == "number" and ord or nil })
        end
    end


    ------------------------------------------------------------
    -- 装备槽（属性组）
    ------------------------------------------------------------
    if IPDST.GroupVisible("gear") and rep ~= nil and rep.equippable ~= nil then
        local slot = ReplicaEquipSlot(rep.equippable)
        if slot ~= nil then
            local n = EQUIPSLOT_NAMES[slot] or tostring(slot)
            local equipped = false
            local ok2, eq = pcall(rep.equippable.IsEquipped, rep.equippable)
            if ok2 then equipped = eq end
            add(_L"装备槽:", n .. (equipped and _L"（已装备）" or ""), C.equip, "gear")
        end
    end

    ------------------------------------------------------------
    -- 标签总览（对应 DYC 的 Show Tags，走独立开关）
    -- tail=true：这一行是概览性质的长列表，钉在补充信息的最末尾——
    -- 也就是紧挨着附魔词条之前，不要插在具体数值中间打断阅读。
    ------------------------------------------------------------
    --v1.5.5 起标签有自己的开关(详细预设默认开)，不再挂调试组
    if IPDST.GroupVisible("tags") then
        local tl = {}
        for _, v in ipairs(INFO_TAGS) do
            if target:HasTag(v.tag) then table.insert(tl, v.name) end
        end
        if #tl > 0 then
            --add 有"空串不插入"的门槛，译表里确实存在故意译成空串的词条，
            --所以不能假定这一句之后 items 一定变长——items[0].tail 是必崩。
            local before = #items
            AddWrappedList(add, _L"标签:", tl, " ", C.tags, "tags")
            if #items > before then items[#items].tail = true end
        end
    end

    ------------------------------------------------------------
    -- 配方(原料) 与 可制作
    --
    -- 【同一个开关】两者都归「配方与可制作」这一个分组开关(ipdst_g_craft)管。
    -- 早先的注释写成"两个独立开关"，是失效描述——设置里从来只有一项。
    ------------------------------------------------------------
    if type(AllRecipes) == "table" and target.prefab ~= nil then
        if IPDST.GroupVisible("craft") then
            local index = BuildRecipeIndex()

            --【按悬停这名玩家过滤】同一产物可能有多条配方，挑第一条他造得了的；
            --一条都造不了就整段不出(配方/说明/另有N种都不出)。
            local viewer = ThePlayer
            local cand = index.byproduct[target.prefab]
            local recipe, buildable = nil, 0
            if type(cand) == "table" then
                for _, e in ipairs(cand) do
                    if CanCharacterBuild(e.recipe, viewer) then
                        buildable = buildable + 1
                        if recipe == nil then recipe = e.recipe end
                    end
                end
            end
            --【守卫不能只看 ingredients】角色代价与科技材料存在另外两张表里
            --(recipe.lua:88-94 按 IsCharacterIngredient/IsTechIngredient 分流)，
            --沃姆伍德的活木 ingredients 是空表(recipes.lua:338)，只判它的话
            --下面那段角色代价永远走不到。
            if recipe ~= nil and (#(recipe.ingredients or {}) > 0
                or #(recipe.character_ingredients or {}) > 0
                or #(recipe.tech_ingredients or {}) > 0) then
                local parts = {}
                for _, ing in ipairs(recipe.ingredients or {}) do
                    table.insert(parts, string.format("%s x%s",
                        PrefabName(ing.type), tostring(ing.amount or 1)))
                end
                --角色代价与科技材料(recipe.lua:85-92 分存在另外两张表里，不在
                --ingredients 内)：麦斯威尔的影子仆从要扣最大理智、沃姆伍德的
                --活木要扣生命、雕像要雕刻材料。名字键与官方一致(STRINGS.NAMES
                --.DECREASE_HEALTH / HALF_SANITY / SCULPTING_MATERIAL)；写法沿用
                --ingredientui.lua:49-53——上限类是百分比，其余是定值。
                if type(recipe.character_ingredients) == "table" then
                    for _, ing in ipairs(recipe.character_ingredients) do
                        local t, amt = ing.type, ing.amount or 0
                        local CI = type(CHARACTER_INGREDIENT) == "table" and CHARACTER_INGREDIENT or {}
                        local isratio = t == (CI.MAX_HEALTH or "half_health")
                            or t == (CI.MAX_SANITY or "half_sanity")
                        table.insert(parts, string.format(isratio and "%s -%.0f%%" or "%s -%d",
                            PrefabName(t), isratio and amt * 100 or amt))
                    end
                end
                if type(recipe.tech_ingredients) == "table" then
                    for _, ing in ipairs(recipe.tech_ingredients) do
                        table.insert(parts, string.format("%s x%s",
                            PrefabName(ing.type), tostring(ing.amount or 1)))
                    end
                end
                --一次造出多个的(recipe.lua:133 numtogive：绳子/木板等)说清产量，
                --否则"配方: 草 x3"会被读成 1 根绳子要 3 草。
                if type(recipe.numtogive) == "number" and recipe.numtogive > 1 then
                    table.insert(parts, string.format(_L"（产出%d个）", recipe.numtogive))
                end
                --同一件东西有多种配方时把数量说出来。不说的话，玩家在别的
                --工作台看到的原料跟这里对不上，会以为面板算错了——其实是
                --我们只挑了一种。说一句"另有N种"，比沉默诚实。
                --【只数他造得了的】过滤之后 "另有N种" 也得跟着变，否则会写出
                --"另有2种配方"而那两种全是别的角色的。
                if buildable > 1 then
                    table.insert(parts, string.format(_L"（另有%d种配方）", buildable - 1))
                end
                AddWrappedList(add, _L"配方:", parts, "  ", C.recipe, "craft")

                --【v2.2.1 去掉了"说明:"行】它取的是 STRINGS.RECIPE_DESC，也就是原版
                --制作栏里每条配方底下那句一行字(craftingmenu_details.lua:362 的取法是
                --RECIPE_DESC[大写(recipe.description or recipe.product)])。当初以为那是
                --"这东西干嘛用的"最短答案，实测不是：943 条配方里 739 条有这句话，
                --而绝大多数是俹皮话而非信息——木板 BOARDS "Like logs, but flatter"、
                --石砖 CUTSTONE "Nicely squared rocks"、长矛 SPEAR "Use the pointy end"。
                --少数真有用的(书、雕像、转化配方)，它们的实际数值本面板在别的行里
                --已经给全了，而那句话游戏自带的制作栏里本来就看得到。
                --别再加回来。
            end

            local uses = index.uses[target.prefab]
            if uses ~= nil and #uses > 0 then
                --条数上限走配置(默认6)：木头/绳子/金块这类基础材料反查出来
                --动辄几十条，铺满一行后面板宽度会被顶到 maxwchars 上限。
                --截断只用省略号收尾，不报总数——"等37种"里那个数字既帮不上
                --忙(想看全的人不会满足于知道有几种)，又占掉一个词的宽度。
                --省略号与长值换行的截断符是同一个，观感一致。
                local cap = type(show.craftuse_max) == "number" and show.craftuse_max or 6
                if cap < 1 then cap = 1 end
                --去重已经在 BuildRecipeIndex 建表时按产物做过了，这里只管截断
                --同一个显示名下只要有一条这名玩家造得了，就留着
                local names, shown = {}, 0
                local more = false
                for _, e in ipairs(uses) do
                    local okone = false
                    for _, r in ipairs(e.recipes) do
                        if CanCharacterBuild(r, viewer) then okone = true break end
                    end
                    if okone then
                        if shown < cap then
                            shown = shown + 1
                            table.insert(names, PrefabName(e.name))
                        else
                            more = true
                            break
                        end
                    end
                end
                if more then
                    table.insert(names, "…")
                end
                AddWrappedList(add, _L"可制作:", names, " ", C.recipe, "craft")
            end
        end
    end

    ------------------------------------------------------------
    -- prefab代码 / GUID —— 客户端自产。
    -- 附魔服务端的 hh_99_prefab/hh_01_guid 只在其调试标记
    -- player.HHNeedShowInfo 开启时才下发(hh_rpc.lua:604 "本地测试显示代码")，
    -- 普通玩家收不到；而 target.prefab / target.GUID 客户端本来就有。
    -- late=true → 面板将其排在词条之后的底部区域。
    ------------------------------------------------------------
    --DIM 是本模组自己的定值，直接用——过 Soften 会被护眼档的明度下限
    --强行提亮，"暗灰"就名存实亡了(驯化只该用于外来 RGBA，见 ipdst_style 约定)
    --v1.5.5 起代码有自己的开关(详细预设默认开)，不再挂调试组
    if IPDST.GroupVisible("code") and target.prefab ~= nil then
        table.insert(items, { name = _L"代码:", str = tostring(target.prefab),
                              color = IPDST.Chrome("DIM"), late = true, group = "code" })
    end
    if IPDST.GroupVisible("debug") and target.GUID ~= nil then
        table.insert(items, { name = "GUID:", str = tostring(target.GUID),
                              color = IPDST.Chrome("DIM"), late = true, group = "debug" })
    end

    return items
end

----------------------------------------------------------------
-- 对外接口的客户端行单独采集。
--
-- 它们可以依赖会变化的 tag/replica/netvar，不能跟服务端应答引用绑死；面板按
-- 自己已有的 refresh 节流调用本函数，内容真变了才重建。这样动态客户端行
-- 能刷新，静态面板又不会恢复成每秒无条件重排。
----------------------------------------------------------------
function SUP.BuildClient(target)
    local items = {}
    if target == nil or not target:IsValid() then return items end
    --rawget 绕过 strict.lua 的未声明全局检查(本模组未启用时安全返回nil)
    local api = rawget(_G, "IPDST_API")
    if api == nil or type(api._client) ~= "table" then return items end

    local function ext_add(name, str, color, group, opts)
        if str == nil or str == ""
            or (type(group) == "string" and not IPDST.GroupVisible(group)) then return end
        local row = {
            name = tostring(name or ""),
            str = tostring(str),
            color = IPDST.Soften(SUP.ResolveColor(color) or C.world),
            group = type(group) == "string" and group or nil,
        }
        if type(opts) == "table" then
            row.head = opts.head == true or nil
            row.tail = opts.tail == true or nil
            row.late = opts.late == true or nil
            row.order = type(opts.order) == "number" and opts.order or nil
        end
        table.insert(items, row)
    end
    for _, provider in ipairs(api._client) do
        provider.guard(provider.fn, target, ext_add)
    end
    return items
end

----------------------------------------------------------------
-- 世界信息面板：悬停 HUD 时钟轮盘时显示。
-- 数据由服务端采集经 RPC/JSON 送达(main/ipdst_worldinfo.lua)，
-- 存于 ThePlayer.ipdst_world_rows；这里只做配色映射。
----------------------------------------------------------------
local WORLD_COLORS = { world = C.world, threat = C.threat }

--颜色解析。三种写法，按优先级：
--  1) 语义键 —— "life"/"attack"/"food"/"defense"/"resource"/"farm"/
--     "magic"/"warn"/"neutral"，随配色档整体切换，服务端采集与对外接口都用它
--  2) "#RRGGBB" 十六进制 —— 对外接口给第三方的自定义色
--  3) RGBA 表 —— 附魔那类外来原始颜色
--以及两个历史别名 world/threat（早期世界面板只有这两档）。
--
--【v1.4.1 修复】此前这里只认 world/threat 两个键，"life"/"attack" 这些
--语义名一律落到 nil → 退回 world(neutral)。也就是说服务端采集的每一行
--都是同一个中性灰，整套语义分色只在附魔行上生效。v1.4.0 把绝大多数行
--挪到服务端之后，等于整块面板都失色了——这里必须先认语义键。
local function ResolveColor(c)
    if type(c) == "table" then
        return c
    end
    if type(c) == "string" then
        --语义键原样返回：IPDST.Soften 收到字符串会走 IPDST.Sem 取当前配色档的色
        if IPDST.IsSem(c) then
            return c
        end
        local hex = string.match(c, "^#(%x%x%x%x%x%x)$")
        if hex ~= nil then
            return {
                tonumber(string.sub(hex, 1, 2), 16) / 255,
                tonumber(string.sub(hex, 3, 4), 16) / 255,
                tonumber(string.sub(hex, 5, 6), 16) / 255,
                1,
            }
        end
        return WORLD_COLORS[c]
    end
    return nil
end
SUP.ResolveColor = ResolveColor

--服务端行解码(世界面板与实体动态信息共用)：{p,s,c} → {name,str,color}
function SUP.DecodeRows(src)
    local rows = {}
    if type(src) ~= "table" then
        return rows
    end
    for _, r in ipairs(src) do
        if type(r) == "table" and type(r.s) == "string" and r.s ~= "" then
            table.insert(rows, {
                name = tostring(r.p or ""),
                str = r.s,
                color = IPDST.Soften(ResolveColor(r.c) or C.world),
                --排序标志(与客户端补充行同一套，两边行为对称)：
                --  h 置顶(描述) / t 钉底(标签总览) / l 沉到词条之后(代码/GUID)
                head = r.h == true or nil,
                tail = r.t == true or nil,
                late = r.l == true or nil,
                --g: 所属显示分组，面板据此决定这一行开不开
                group = type(r.g) == "string" and r.g or nil,
                --o: 组内次序(小在上)，缺省由面板按默认档处理
                order = type(r.o) == "number" and r.o or nil,            })
        end
    end
    return rows
end

function SUP.BuildWorld()
    return SUP.DecodeRows(ThePlayer ~= nil and ThePlayer.ipdst_world_rows or nil)
end

return SUP
