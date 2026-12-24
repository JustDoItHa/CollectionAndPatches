----
--- 《登仙》(workshop-3235319974) 适配层
---
--- 【与其它适配的不同：源码是加密的】登仙把 scripts/ 下 578 个 lua 全部加密，
--- 只有 modinfo.lua、加载器外壳和 daxsg_mod_path.txt 是明文。所以本文件的每一
--- 条依据都不是读源码得来的，而是运行时转储 + 它自己注册进 STRINGS 的文案。
--- 转储是用一次性的探针跑出来的，那份工具已在 v2.1.0 从 modmain 摘除。
--- 本模组不去破它的加密。
---
--- 【这一份不做英文，是有意的】全模组的面板文案都套了 _L"…"(见 scripts/ipdst_i18n.lua)，
--- 唯独本文件没套。规矩是：被适配的模组自己没有英文，我们就不给它的适配做英文——
--- 登仙全部文案只有简中(scripts/main/strings.lua 里 STRINGS.NAMES 全是中文，
--- 整个模组没有任何语言分支)，把行标签译成英文只会得到
--- "Cultivation: 筑基三重" 这种半中半英，比整行中文更难读。
--- 哪天登仙自己出了英文，再连同它的物品名一起补。
---
--- 【它的两条存储约定】(转储实测)
---   1. 组件的真值藏在私有表 `_` 下，每项是 { [1]=值, [2]=函数 } 的二元组。
---      所以 xd_level._.level[1] 才是等级，见下面的 Priv()。
---   2. 玩家的进度量同时做成了 netvar 挂在实体顶层(xd_level / xd_exp /
---      xd_dtlevel / xd_shamlevel ...)，两端都读得到。
---
--- 【为什么仍然只用服务端 entity 回调】netvar 客户端确实拿得到，但等级上限
--- (xd_level.max)、技能冷却表、绑定人、打磨状态这些只在组件里，而组件只有
--- 服务端有。既然大部分行无论如何都要走服务端，就不为少数几行再开一条客户端
--- 通道——两条路各写一遍是本模组吃过亏的地方(见 ipdst_panel 的 BuildRows 注释)。
--- 等级这类量也不需要逐帧精度，一个刷新周期完全够。
---
--- 【没有落实名字的字段一律进调试组】按本模组的规矩，宁可在调试组里报原始名，
--- 也不给面板编一个像模像样的假标签。目前仍在调试组里的是 shamlevel 与
--- ximo_value —— 它们在登仙自己的文案表里查不到对应词条。
--- 其余几个已经从文案里定名，见各自的正式行。
----

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime = U.FmtNumber, U.FmtTime
local API = GLOBAL.IPDST_API
if API == nil then return end

--握手位：登仙加载器在它 modmain 的明文段里执行
--  local e=_G or GLOBAL; ... e.daxsg_tn=e.tonumber; e.daxsg_nilstr=""
--这是那层加密外壳里少数几个稳定可见的标志，比按工坊目录名查 KnownModIndex 稳。
local function DengxianOn()
    return GLOBAL.rawget(GLOBAL, "daxsg_tn") ~= nil
end

--组件私有表取值。登仙把每个量存成 { [1]=值, [2]=回调 }，只有 [2] 没有 [1]
--表示当前是 nil——所以取不到时返回 nil 而不是 0，让调用方自己决定要不要显示。
local function Priv(component, key)
    if component == nil then return nil end
    local store = component._
    if type(store) ~= "table" then return nil end
    local slot = store[key]
    if type(slot) ~= "table" then return nil end
    return slot[1]
end

local function SafeNum(value, fallback)
    if type(value) == "number" then return value end
    return fallback
end

--现查 STRINGS，绝不在 modimport 阶段缓存：登仙 priority = -10，比本模组
--(-100)先加载，但汉化/文案补丁一类可能更晚，缓存下来就锁死了旧值。
local function Strings()
    local s = GLOBAL.rawget(GLOBAL, "STRINGS")
    return type(s) == "table" and s or {}
end

--prefab → 显示名。登仙的产物名在 STRINGS.NAMES 下按大写键存(实测
--NAMES.XD_DANYAO_JQ = "聚气丸")。查不到就退回 prefab，不编名字。
local function NameOf(prefab)
    if type(prefab) ~= "string" or prefab == "" then return nil end
    local names = Strings().NAMES
    local n = type(names) == "table" and names[string.upper(prefab)] or nil
    if type(n) == "string" and n ~= "" then return n end
    return prefab
end

--技能显示名。登仙把它们放在 STRINGS.XD_SKILLS_TBL 下，键是大写的技能 id，
--每项有 ON/OFF/LOCK/UNLOCK 四种文案(实测：DS_QS.ON = "定身术"、
--JXSQ_LJ.ON = "聚形散气")。ON 是"已习得时的名字"，正是我们要显示的那个。
local function SkillName(id)
    if type(id) ~= "string" or id == "" then return nil end
    local tbl = Strings().XD_SKILLS_TBL
    local entry = type(tbl) == "table" and tbl[string.upper(id)] or nil
    local name = type(entry) == "table" and entry.ON or nil
    if type(name) == "string" and name ~= "" then return name end
    return id      --查不到就报 id，不编名字
end

local ORD = {
    CULTIVATE = 10,   -- 修为：人物专属组里排最前
    SKILL     = 20,
    COOLDOWN  = 30,
    PET       = 40,
    SHIELD    = 15,   -- 护盾/中毒挂在生存状态组，紧跟三围之后
    POISON    = 16,
    BIND      = 10,   -- 装备组：绑定、打磨这些排在耐久之前
    UPGRADE   = 20,
    USE       = 30,
}

----------------------------------------------------------------
-- 修为境界
--
-- xd_level 上限 15，是修仙那条主线：STRINGS.XD_SKILLS_TBL 里
-- "筑基期激活"/"结丹期激活" 说的就是它，XD_LEVEL_SKILLSTR 的键 3/6/9 也是
-- 它的里程碑("我已经可以尝试唤出身外化身了" / "正道魔道，皆在我的一念之间" /
-- "我的灵力足以掌驭玄天灵宝了")。
--
-- 【上限从组件读，不写死】max 是组件字段，跟着它的配置走；写死 15 会在作者
-- 调整或世界设置不同时变成假话。
----------------------------------------------------------------
local function EmitCultivation(c, add)
    local level = c.xd_level
    if level == nil then return end
    local now = SafeNum(Priv(level, "level"), nil)
    if now == nil then return end
    local max = SafeNum(level.max, nil)
    local text = max ~= nil and max > 0
        and string.format("%s/%s", FmtNumber(now), FmtNumber(max))
        or FmtNumber(now)

    --里程碑提示：只在正好到达那一级时附上，它是登仙自己写给玩家的一句话，
    --比我们再解释一遍准确。
    local tips = Strings().XD_LEVEL_SKILLSTR
    local tip = type(tips) == "table" and tips[now] or nil
    if type(tip) == "string" and tip ~= "" then
        text = text .. "（" .. tip .. "）"
    end
    add("修为:", text, "magic", "char", { order = ORD.CULTIVATE })
end

----------------------------------------------------------------
-- 锻体
--
-- 【名字是查出来的，不是猜的】转储的文案里有 STRINGS.NAMES.XD_DANYAO_DT =
-- "锻体丸"，登仙用 dt 指代锻体；xd_dtlevel 上限 90，与修为境界(上限15)是两条
-- 独立的进度线，正对得上"吃锻体丸练体"这套。
-- 【仍是推断】证据是"同一个 dt 缩写 + 丹药提升的东西"，不是直接的界面文案。
-- 若实际不叫锻体，改这里的标签一处就够，取值方式不受影响。
----------------------------------------------------------------
local function EmitBodyLevel(c, add)
    local dt = c.xd_dtlevel
    if dt == nil then return end
    local now = SafeNum(Priv(dt, "level"), nil)
    if now == nil then return end
    local max = SafeNum(dt.max, nil)
    local text = (max ~= nil and max > 0)
        and string.format("%s/%s", FmtNumber(now), FmtNumber(max))
        or FmtNumber(now)
    local exp = SafeNum(Priv(dt, "exp"), nil)
    if exp ~= nil and exp > 0 then
        text = text .. " 经验" .. FmtNumber(exp)
    end
    add("锻体:", text, "magic", "char", { order = ORD.CULTIVATE + 1 })
end

----------------------------------------------------------------
-- 本源碎片
--
-- STRINGS.NAMES.XD_BYSP = "本源碎片"；模组配置里另有一项叫"玲珑宝箱本源碎片
-- 数量"，两处印证。字段挂在 xd_level 的私有表里，与等级、斩杀数并列。
----------------------------------------------------------------
local function EmitFragment(c, add)
    local level = c.xd_level
    if level == nil then return end
    local value = SafeNum(Priv(level, "bysp"), nil)
    if value == nil or value <= 0 then return end
    add("本源碎片:", FmtNumber(value), "resource", "char",
        { order = ORD.CULTIVATE + 2 })
end

----------------------------------------------------------------
-- 当前奇术 / 灵技
--
-- currenqs 直接挂在组件上，currenlj 在私有表里(实测 "ds_qs" / "jxsq_lj")。
-- 前缀取它自己的动作名：XD_QISHUACTIONSTR = "奇术"、
-- XD_LINGJIACTION.ATTACK = "灵技"。
--
-- 【不碰 locked】那张表里当前装备着的两个技能都是 true，光看字段名判断不了
-- true 是"已锁"还是"已习得"。判断不了就不显示——面板宁可少一行，不能反着说。
----------------------------------------------------------------
local function EmitSkills(c, add)
    local skill = c.xd_wukong_skill
    if skill == nil then return end
    local strings = Strings()

    local qs = skill.currenqs
    if type(qs) == "string" and qs ~= "" then
        local label = strings.XD_QISHUACTIONSTR
        add((type(label) == "string" and label or "奇术") .. ":",
            SkillName(qs), "magic", "char", { order = ORD.SKILL })
    end

    local lj = Priv(skill, "currenlj")
    if type(lj) == "string" and lj ~= "" then
        local action = strings.XD_LINGJIACTION
        local label = type(action) == "table" and action.ATTACK or nil
        add((type(label) == "string" and label or "灵技") .. ":",
            SkillName(lj), "magic", "char", { order = ORD.SKILL + 1 })
    end
end

----------------------------------------------------------------
-- 技能冷却
--
-- 【这一条是白捡的】xd_skillcd.timers 的键本来就是中文(实测 灵技 = 19.93)，
-- 所以直接原样用它的键名——不用我翻译，它日后新增技能也自动跟得上，
-- 不会出现"模组更新了、面板还在报旧名字"这种事。
----------------------------------------------------------------
local function EmitCooldown(c, add)
    local cd = c.xd_skillcd
    local timers = cd ~= nil and cd.timers or nil
    if type(timers) ~= "table" then return end

    local parts = {}
    for name, left in pairs(timers) do
        if type(left) == "number" and left > 0 then
            table.insert(parts, tostring(name) .. " " .. FmtTime(left))
        end
    end
    if #parts == 0 then return end
    table.sort(parts)
    add("冷却:", table.concat(parts, " "), "warn", "char", { order = ORD.COOLDOWN })
end

----------------------------------------------------------------
-- 召唤物 / 护盾 / 中毒 / 神识防御
----------------------------------------------------------------
--登仙有四套召唤物挂载点(转储实测：xd_petleash / _bjms / _qy / _xinmo)。
--xd_petleash 与 _qy 把宠物实体存在私有表的 pet 里；_xinmo 是计数式，存
--numpets/maxpets 和一张 pets 表；_bjms 连私有表都没有，只挂了个回调。
--四套合并成一行，否则面板上会排出四行几乎一样的东西。
local PET_LEASHES = { "xd_petleash", "xd_petleash_bjms", "xd_petleash_qy",
                      "xd_petleash_xinmo" }

--pets 表在原版 petleash 里是以实体为**键**的集合，模组也可能写成数组。
--两种都收，且按实体去重——同一只被两种写法各记一次不该显示两遍。
local function CollectPets(container, out, seen)
    if type(container) ~= "table" then return end
    for key, value in pairs(container) do
        for _, candidate in ipairs({ key, value }) do
            if type(candidate) == "table" and candidate.prefab ~= nil
                and candidate.GUID ~= nil and not seen[candidate] then
                seen[candidate] = true
                table.insert(out, U.EntityName(candidate))
            end
        end
    end
end

local function EmitPets(c, add)
    --先确认这个实体真有挂载点再分配表。entity 回调对**任意实体**都会调用，
    --悬停一朵花不该付表分配的钱。
    local any = false
    for _, key in ipairs(PET_LEASHES) do
        if c[key] ~= nil then
            any = true
            break
        end
    end
    if not any then return end

    local names, seen = {}, {}
    local now, max = nil, nil
    for _, key in ipairs(PET_LEASHES) do
        local leash = c[key]
        if leash ~= nil then
            --xd_petleash_bjms 的 Class 没有第三参数(props 表)，pet 是普通字段，
            --Priv 对它永远返回 nil；两种写法都试。
            local pet = Priv(leash, "pet") or leash.pet
            if type(pet) == "table" and pet.prefab ~= nil and not seen[pet] then
                seen[pet] = true
                table.insert(names, U.EntityName(pet))
            end
            CollectPets(leash.pets, names, seen)

            local n = SafeNum(Priv(leash, "numpets"), nil)
            if n ~= nil then now = (now or 0) + n end
            local m = SafeNum(leash.maxpets, nil)
            if m ~= nil then max = (max or 0) + m end
        end
    end

    --名字优先：知道召出来的是什么，比只知道数量有用。
    --一只都没有时才退回计数，而且计数上限取不到就干脆不显示——
    --"0/?" 这种半吊子写法只会让人以为面板坏了。
    local text
    if #names > 0 then
        table.sort(names)
        --【不拼分数】四套挂载点里只有 xinmo 一套有 maxpets，分子却是四套加起来
        --的实际召唤物数量，凑成"2/1"这种分数就是编数据。名字本身已经把"有几只、
        --是哪几只"说清楚了，上限那半截宁可不要。
        text = table.concat(names, " ")
    elseif now ~= nil and now > 0 and max ~= nil and max > 0 then
        text = string.format("%s/%s", FmtNumber(now), FmtNumber(max))
    else
        --【必须判 now > 0，不能只判 max > 0】xd_petleash_xinmo 是每个登仙玩家
        --无条件带的组件，恒为 maxpets=1 / numpets=0。只看 max 会让**所有人**
        --常驻一条"召唤物: 0/1"。核心采集器对原版 petleash 踩过一模一样的坑，
        --那里的结论就是"有宠物才报"，这里照办。
        return
    end
    add("召唤物:", text, "life", "char", { order = ORD.PET })
end

--护盾值挂在实体顶层，除 _xd_hudun 外还有 _xd_hudun_ltz_one / _ltz_three。
--
--【为什么不把三个加起来】转储里三个恒为 0，无从判断 _xd_hudun 到底是"总值"
--还是"与另外两项并列的一项"。若它是总值，相加就是把护盾报大——面板宁可少说，
--不能报一个偏大的假数。所以正式行只用名字最直白的 _xd_hudun，另外两项进调试
--组保留原始值；等哪天实际吃到护盾、看清三者关系，再决定要不要合并。
local function EmitShield(target, add)
    --_xd_hudun 是剩余格挡次数(prefabpostInit.lua:193 置 3、:147 每次受击 -1、
    --:208 十五秒到期清零)，不是护盾点数。
    local value = SafeNum(target._xd_hudun, 0)
    if value <= 0 then return end
    add("护盾:", "可挡" .. FmtNumber(value) .. "次", "defense", "life", { order = ORD.SHIELD })
end

local function EmitPoison(c, add)
    local poison = c.xd_poisonable
    if poison == nil or poison.poisoned ~= true then return end
    local text = "中毒中"
    local duration = SafeNum(poison.duration, nil)
    if duration ~= nil and duration > 0 then
        text = text .. " 持续" .. FmtTime(duration)
    end
    local interval = SafeNum(poison.damageinterval, nil)
    if interval ~= nil and interval > 0 then
        text = text .. " 每" .. FmtNumber(interval) .. "秒结算"
    end
    add("中毒:", text, "warn", "life", { order = ORD.POISON })
end

local function EmitConsciousness(c, add)
    local defense = c.xd_consciousnessdefense
    local absorb = defense ~= nil and SafeNum(defense.defenseabsorb, 0) or 0
    if absorb <= 0 then return end
    --defenseabsorb 是 0~1 的减伤比例(xd_consciousnessdefense.lua:8-11
    --damage = damage * (1 - defenseabsorb))，不是吸收点数；直接报数会显示成 0.5。
    add("神识防御:", string.format("减伤%.0f%%", absorb * 100), "defense", "combat")
end

----------------------------------------------------------------
-- 妖物（「万物境界」开启后，生物身上会挂 xd_guaiwu_skills）
--
-- qxname 是现成的中文属性名(实测蜘蛛战士 = "火")，skills 下正好是
-- 金木水火土 + 无极 + 混元 七套，所以这就是它的五行/属性体系。
--
-- 【cds 是绝对时刻，不是剩余秒数】同一只蜘蛛战士在三次相隔 5 秒以上的转储里
-- 依次是 98.33 / 103.83 / 109.93 —— 剩余时间只会变小，它却随游戏时间一起涨，
-- 说明存的是 GetTime()+冷却 的到期时刻。所以要减掉当前时间。
-- 万一这个判断错了(它其实是相对秒数)，减出来是负数，这一行就不显示——
-- 失败方向是"少一行"，不会变成"报一个假的倒计时"。
----------------------------------------------------------------
local function EmitMonster(c, add)
    local skills = c.xd_guaiwu_skills
    if skills == nil then return end

    local qx = skills.qxname
    if type(qx) == "string" and qx ~= "" then
        add("妖物属性:", qx, "magic", "combat", { order = 15 })
    end

    local cds = skills.cds
    if type(cds) ~= "table" then return end
    local now = U.GetTime()
    local parts = {}
    for name, deadline in pairs(cds) do
        if type(deadline) == "number" then
            local left = deadline - now
            if left > 0 then
                table.insert(parts, tostring(name) .. " " .. FmtTime(left))
            end
        end
    end
    if #parts == 0 then return end
    table.sort(parts)
    add("妖物冷却:", table.concat(parts, " "), "warn", "combat", { order = 16 })
end

----------------------------------------------------------------
-- 道具：绑定 / 打磨 / 灵技可用 / 用途 / 装备升级 / 皮肤 / 升级材料
----------------------------------------------------------------
--xd_bd 存的是绑定人：name 是玩家显示名，私有表里的 owner 是 userid。
--显示名就够了，userid 属于账号标识，不往面板上写。
local function EmitBind(c, add)
    local bind = c.xd_bd
    if bind == nil then return end
    local name = bind.name
    if type(name) ~= "string" or name == "" then return end
    add("绑定:", name, "neutral", "gear", { order = ORD.BIND })
end

local function EmitPolish(c, add)
    local polish = c.xd_zlt_polishable
    if polish == nil then return end
    add("", polish.polished == true and "已打磨" or "未打磨",
        polish.polished == true and "resource" or "neutral",
        "gear", { order = ORD.BIND + 1 })
end

--灵技可用性分两个：canuse(本身能不能用)、canusescene(当前场合能不能用)。
--两个都为假时只说"不可用"，不去猜是哪一个卡住了。
local function EmitLingji(c, add)
    local lingji = c.xd_lingji
    if lingji == nil then return end
    local canuse = Priv(lingji, "canuse")
    local canscene = Priv(lingji, "canusescene")
    if canuse == nil and canscene == nil then return end
    local ok = (canuse == true) and (canscene ~= false)
    local action = Strings().XD_LINGJIACTION
    local label = type(action) == "table" and action.ATTACK or nil
    add((type(label) == "string" and label or "灵技") .. ":",
        ok and "可用" or "当前不可用", ok and "magic" or "neutral",
        "gear", { order = ORD.USE })
end

--用途：实体顶层的 XD_USE_TYPE 是个键，登仙自己的动作名表
--STRINGS.XD_USE_INVENTORY 有 35 项(USE=使用、JIQU=汲取灵力、LIANHUA=炼化、
--XTLB_OPEN=神识探查 ...)。查得到就用它的说法，查不到不显示——报一个
--"XTLB_OPEN" 这样的内部键给玩家看没有意义。
local function EmitUse(target, c, add)
    local use = c.xd_use_inventory
    if use == nil then return end
    local key = target.XD_USE_TYPE
    if type(key) ~= "string" or key == "" then return end
    local tbl = Strings().XD_USE_INVENTORY
    local name = type(tbl) == "table" and tbl[key] or nil
    if type(name) ~= "string" or name == "" then return end

    --与 EmitLingji 用同一套判据：canuse 是"本身能不能用"，canusescene 是
    --"当前场合能不能用"，两者都要看。转储里唯一那个实例正好是
    --canuse=true / canusescene=false —— 只看 canuse 会把一件当下用不了的东西
    --说成可用。
    local canuse = Priv(use, "canuse")
    local canscene = Priv(use, "canusescene")
    local text = name
    if canuse == false or canscene == false then
        text = text .. "（当前不可用）"
    end
    add("用途:", text, "resource", "gear", { order = ORD.USE + 1 })
end

--装备升级。【current 不是进度】它只在 OnLoad 里从存档写入一次
--(xd_armor_levelup.lua:34 OnSave current = armor.condition、:40 OnLoad)，运行中
--从不更新——那是读档瞬间的护甲耐久快照，实测的 840 正是耐久值。报它等于报了个
--陈旧的耐久数。只报能不能升级，以及升级后的耐久上限。
local function EmitArmorUpgrade(c, add)
    local up = c.xd_armor_levelup
    if up == nil then return end
    local can = Priv(up, "canuse")
    local max = SafeNum(up.max, nil)
    --两个字段都读不到时仍出行：挂着这个组件本身就说明这件装备能被升级。
    local text = (can == false)
        and ("已升级" .. (max ~= nil and ("，耐久上限" .. FmtNumber(max)) or ""))
        or "可升级"
    add("装备升级:", text, can == false and "neutral" or "resource", "gear", { order = ORD.UPGRADE })
end

--交易。【键在 ACTIONS.GIVE 下，不在 NAMES 下】XD_TRADER_STR 是给予动作的
--文案键(strings.lua:200-206 ACTIONS.GIVE.XD_LINGLI="补充灵力"、XD_REPAIR="修复"、
--XD_TIANCHONG="填充"、XD_JITAN="激活祭坛")，说的是"能对它做什么"。
--往 NAMES 里查基本查不到，唯一查得到的 XD_JITAN 还会把"激活祭坛"错读成物品名"祭坛"。
local function EmitTrader(target, c, add)
    if c.trader == nil then return end
    local key = target.XD_TRADER_STR
    if type(key) ~= "string" or key == "" then return end
    local strings = Strings()
    local acts = strings.ACTIONS
    local give = type(acts) == "table" and acts.GIVE or nil
    local name = type(give) == "table" and give[string.upper(key)] or nil
    if type(name) ~= "string" or name == "" then return end
    add("可交付:", name, "resource", "trade")
end

--道具效果 / 可用于
--
--【为什么改用检视文案】升级材料组件(xd_levelupitem / xd_armor_levelupitem /
--xd_jllingshi)在转储里全是空表，没有实例状态，只报"可用于:升级"等于没说清各种
--丹药到底不同在哪。而登仙给每件道具都写了检视文案，且是明文躺在
--STRINGS.CHARACTERS.GENERIC.DESCRIBE 下——那才是它自己对这件东西作用的权威说明
--(实测：御风神行丹"大幅提升移动速度"、磐石护身丹"大幅提升防御力"、洗髓丸
--"能彻底洗涤我的凡髓"、上品灵石"祭炼法宝时可以增加一定的成功率")。所以优先
--显示检视文案；查不到时才退回按组件类别报"可用于:升级/装备升级/祭炼"。
--
--【标签来路(退回用)】
--  · xd_levelupitem / xd_armor_levelupitem：按组件名直译；护甲上确有对应的
--    xd_armor_levelup 组件在累计 current，两边对得上。
--  · xd_jllingshi："jl" 在登仙命名里一贯指**祭炼**(同清单有 xd_jilianmanager /
--    xd_lingbaojilian / prefabs/xd_lbjlt 灵宝祭炼台)，灵石检视也写明祭炼成功率。
--  · xd_reskin 不在这里：它是右键动作(切换皮肤)，玩家右键菜单本就看得到。
local UPGRADE_MARKERS = {
    { key = "xd_levelupitem",       label = "升级" },
    { key = "xd_armor_levelupitem", label = "装备升级" },
    { key = "xd_jllingshi",         label = "祭炼" },
}

--取登仙写的检视文案。DESCRIBE 按 prefab 大写名索引，值可能是字符串，也可能是
--随机变体数组(取第一条)或 GENERIC/... 分角色的表(那种无[1]，跳过不猜)。
local function ExamineDesc(target)
    local prefab = target.prefab
    if type(prefab) ~= "string" or prefab == "" then return nil end
    local ch = Strings().CHARACTERS
    local generic = type(ch) == "table" and ch.GENERIC or nil
    local desc = type(generic) == "table" and generic.DESCRIBE or nil
    if type(desc) ~= "table" then return nil end
    local v = desc[string.upper(prefab)]
    if type(v) == "table" then v = v[1] end
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

--丹药类(修为丹 xd_danyao_*、属性丹 xd_dy_*)与升级材料的效果行。
local function EmitItemEffect(target, c, add)
    local hasMarker = false
    for _, m in ipairs(UPGRADE_MARKERS) do
        if c[m.key] ~= nil then hasMarker = true break end
    end
    --只对升级材料，以及登仙自己的可食用道具(丹药)出这行；别的可用道具走
    --EmitUse 的"用途"就够，不在这里凑效果行。
    local eatable = target.XD_USE_TYPE == "EAT"
    if not hasMarker and not eatable then return end

    local desc = ExamineDesc(target)
    if type(desc) == "string" then
        add("效果:", desc, "farm", "craft")
        return
    end

    --查不到检视文案：退回按组件类别标注(仅升级材料有类别可报)。
    if hasMarker then
        local parts = {}
        for _, m in ipairs(UPGRADE_MARKERS) do
            if c[m.key] ~= nil then table.insert(parts, m.label) end
        end
        add("可用于:", table.concat(parts, " / "), "farm", "craft")
    end
end

----------------------------------------------------------------
-- 未定名字段的原始值（调试组，默认不显示）
--
-- 留在这里的是从字段名和它自己的文案里都推不出游戏内叫法的量：
--   shamlevel / ximo_value / killplayers / 妖物的 by、qx / 护盾的两个分项 /
--   护心玉佩的冷却时长配置
-- (xd_dtlevel 与 bysp 已按文案定名为锻体、本源碎片，见上面的正式行。)
-- shamlevel 有个诱人的线索——境界 6 那句"正道魔道，皆在我的一念之间"，
-- 加上拼音 sham≈善魔——但那是推测。按本模组的规矩，推测不上正式面板：
-- 宁可在调试组里报原始名，也不给玩家一个像模像样的假标签。
-- 名字确认后，把对应项挪成上面那样的正式行即可。
----------------------------------------------------------------
local function EmitRaw(target, c, add)
    local level = c.xd_level
    local guaiwu = c.xd_guaiwu_skills
    --没有任何可报的来源就直接走，别为无关实体分配表与闭包
    --守卫列表必须与下面的 Push 列表一一对应，少一项就会在只带那一项的实体上漏报
    if level == nil and guaiwu == nil and c.xd_hxyp == nil
        and target._xd_hudun_ltz_one == nil and target._xd_hudun_ltz_three == nil
        and target.ximo_value == nil then
        return
    end

    local parts = {}
    local function Push(label, value)
        if type(value) == "number" then
            table.insert(parts, label .. "=" .. FmtNumber(value))
        end
    end

    if level ~= nil then
        Push("shamlevel", Priv(level, "shamlevel"))
        Push("killplayers", Priv(level, "killplayers"))
    end
    if guaiwu ~= nil then
        Push("guaiwu_by", Priv(guaiwu, "by"))
        Push("guaiwu_qx", Priv(guaiwu, "qx"))
    end

    --护盾的另外两档，见 EmitShield 里不求和的理由
    Push("hudun_ltz_one", target._xd_hudun_ltz_one)
    Push("hudun_ltz_three", target._xd_hudun_ltz_three)

    --ximo_value 是 netvar(userdata)，不是普通字段。直接 type() 判数字永远不成立，
    --上一版这一行是死代码；netvar 要走 U.NetValue(内部 pcall 调 :value())。
    Push("ximo", U.NetValue(target.ximo_value))

    --护心玉佩(STRINGS.NAMES.XD_HXYP)的冷却**时长配置**，不是剩余时间：
    --转储里两次采样恒为 1440，标签写 cd 会被读成倒计时。
    if c.xd_hxyp ~= nil then Push("hxyp_cd时长", c.xd_hxyp.cdtime) end

    --守卫只判"挂载点在不在"，Push 只在值是数字时才入表(Priv 的契约见文件头)，
    --所以带 xd_level 但两个槽都还没值的玩家会走到这里且 parts 为空——
    --与 EmitCooldown/EmitMonster 一致，空表就别出行。
    if #parts == 0 then return end
    add("登仙原始:", table.concat(parts, " "), "neutral", "debug", { tail = true })
end

----------------------------------------------------------------

--丹炉：登仙的炼丹容器组件 xd_stewer_fur，是原版 stewer 的克隆，公开方法一致
--(运行时实测 IsCooking/IsDone/GetTimeToCook 均可用，targettime-GetTime 即剩余)。
--故与原版锅同样三态处理；动词用它自己的 STRINGS.XD_FUR_COOK("炼制")。
--核心的通用锅识别会跳过 xd_ 前缀组件，专门留给这里，避免同一口炉出两行。
--product 字段只在炼制中/已出炉时有值，空炉不出行。
local function EmitStewer(c, add)
    local sw = c.xd_stewer_fur
    if sw == nil or type(sw.product) ~= "string" then return end
    local function SW(fn)
        if type(sw[fn]) ~= "function" then return nil end
        local ok, v = GLOBAL.pcall(sw[fn], sw)
        return ok and v or nil
    end
    local verb = Strings().XD_FUR_COOK
    if type(verb) ~= "string" or verb == "" then verb = "炼制" end
    local pname = NameOf(sw.product)
    if SW("IsCooking") then
        local t = SW("GetTimeToCook")
        add("作业:", verb .. " " .. pname .. (type(t) == "number" and t > 0
            and (" " .. FmtTime(t) .. "后完成") or " 即将完成"), "farm", "produce")
    elseif SW("IsDone") then
        add("作业:", verb .. " 已完成 " .. pname, "farm", "produce")
    else
        add("作业:", verb .. " " .. pname, "farm", "produce")
    end
end

local function EntityInfo(target, player, add)
    --任意实体都会进来。登仙不在场时本文件根本不加载，这里只付出一次表取值。
    if target == nil or target.HasTag == nil then return end
    local c = target.components
    if c == nil then return end

    --人物侧
    EmitCultivation(c, add)
    EmitBodyLevel(c, add)
    EmitFragment(c, add)
    EmitSkills(c, add)
    EmitCooldown(c, add)
    EmitPets(c, add)
    EmitShield(target, add)
    EmitPoison(c, add)
    EmitConsciousness(c, add)
    EmitMonster(c, add)

    --道具侧
    EmitBind(c, add)
    EmitPolish(c, add)
    EmitLingji(c, add)
    EmitUse(target, c, add)
    EmitArmorUpgrade(c, add)
    EmitTrader(target, c, add)
    EmitStewer(c, add)
    EmitItemEffect(target, c, add)

    EmitRaw(target, c, add)
end

--注册失败(id 重复、字段类型不对)时必须让日志说实话，见 ipdst_medal.lua 的说明
local function RegisterAdapter()
    if not DengxianOn() then return end

    local ok, err = API.Register({
        id = "ipdst:dengxian",
        entity = EntityInfo,
    })

    if ok then
        DIAG.Notice("登仙适配", "检测到登仙，已按需注册")
    else
        DIAG.Report("登仙适配", "注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
