--- 《永不妥协》(workshop-2039181790) 适配层
---
--- 边界与能力勋章、棱镜适配一致：只读取永不妥协已经挂到实体/世界上的
--- 字段、组件和运行时文本，再经 IPDST_API 合入本面板现有 IPDST_PANEL 应答。
--- 不 require 对方私有脚本，不新增 RPC，不把通用 weapon/armor/fueled 等
--- 重复采集一遍；模组不在场时不向 IPDST_API 注册这两个回调。

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头。中文字面量一律套 _L"…"：
--简中原样返回，英文查译表，查不到也原样返回中文。
local _L = GLOBAL.require("ipdst_i18n").T

local DIAG = GLOBAL.IPDST_DIAG or GLOBAL.require("ipdst_diag")
local U = GLOBAL.require("ipdst_util")
local FmtNumber, FmtTime, PrefabName = U.FmtNumber, U.FmtTime, U.PrefabName
local TaskRemaining = U.TaskRemaining
local API = GLOBAL.IPDST_API
if API == nil then return end

--永不妥协在 init_tuning.lua 创建 TUNING.DSTU，并在 modmain.lua 明确写入
--自己的 MODROOT。这比工坊目录名稳定，也不会因本模组 priority=-100 而误判。
local function UMOn()
    local dstu = GLOBAL.TUNING ~= nil and GLOBAL.TUNING.DSTU or nil
    return type(dstu) == "table" and type(dstu.MODROOT) == "string"
        and dstu.MODROOT ~= ""
end

--直接复用永不妥协自己的提示源。汉化包 priority=-999999、晚于本模组加载，
--所以这里只在每次悬停时查 STRINGS，绝不在 modimport 阶段缓存字符串。
local function EmitRuntimeTooltips(target, player, add)
    if target.prefab == nil then return end
    local key = string.upper(tostring(target.prefab))
    local strings = GLOBAL.STRINGS or {}
    local sources = {}
    local function Push(tbl)
        local value = type(tbl) == "table" and tbl[key] or nil
        if type(value) == "string" and value ~= "" then
            table.insert(sources, value)
        end
    end

    Push(strings.UNCOMP_TOOLTIP)
    if player ~= nil and player.HasTag ~= nil then
        if player:HasTag("handyperson") then Push(strings.ENGINEERING_TOOLTIP) end
        if player:HasTag("pinetreepioneer") then Push(strings.PINETREE_TOOLTIP) end
        if player:HasTag("troublemaker") then Push(strings.WIXIE_TOOLTIP) end
    end

    local seen, first = {}, true
    for _, block in ipairs(sources) do
        for _, line in ipairs(U.TextLines(block) or {}) do
            if not seen[line] then
                seen[line] = true
                add(first and _L"永不妥协:" or "", line, "neutral", "desc", { order = 20 })
                first = false
            end
        end
    end
end

local function EmitAdrenaline(target, c, add)
    local a = c.adrenaline
    if a == nil or type(a.current) ~= "number" or type(a.max) ~= "number"
        or a.max <= 0 then return end
    local text = FmtNumber(a.current) .. "/" .. FmtNumber(a.max)
    if target:HasTag("deathamp") then
        text = text .. _L"（心脏病发作）"
    elseif target:HasTag("amped") or a.isamped == true then
        text = text .. _L"（狂暴）"
    end
    --只报组件的当前值与真实状态标签，不把各阶段的伤害倍率折算成“+-数值”。
    add(_L"肾上腺素:", text, "magic", "char", { order = 20 })
end

local function EmitHayfever(c, add)
    local h = c.hayfever
    --云霄国度也定义了同名组件；CanSneezeQueen 是永不妥协实现的稳定特征。
    if h == nil or type(h.CanSneezeQueen) ~= "function" or h.enabled ~= true then return end
    local active = true
    if type(h.CanSneeze) == "function" then
        local ok, v = GLOBAL.pcall(h.CanSneeze, h)
        if ok and v == false then active = false end
    end
    if active and type(h.CanSneezeQueen) == "function" then
        local ok, v = GLOBAL.pcall(h.CanSneezeQueen, h)
        if ok and v == false then active = false end
    end
    local text = active and _L"发作中" or _L"受抑制"
    if active and type(h.nextsneeze) == "number" then
        text = text .. _L"（下次喷嚏" .. FmtTime(h.nextsneeze) .. _L"）"
    end
    add(_L"花粉症:", text, active and "warn" or "life", "char", { order = 21 })
end

local function EmitInfestation(target, c, add)
    local inf = c.infestable
    --小写 infest 是永不妥协实现；云霄国度的同名组件使用大写 Infest。
    if inf == nil or type(inf.infest) ~= "function" or not target:HasTag("infested")
        or type(inf.infesters) ~= "table" then return end
    add(_L"寄生:", U.PrefabCountText(inf.infesters) or _L"生效中",
        "warn", "life", { order = 30 })
end

local function EmitDigester(c, add)
    local d = c.um_dynamic_digester
    if d == nil or type(d.digesttime) ~= "number" or type(d.digest_per) ~= "number" then return end
    local text = string.format(_L"每%s随机消化一种物品x%s", FmtTime(d.digesttime), FmtNumber(d.digest_per))
    local left = TaskRemaining(d.task)
    if left ~= nil and left > 0 then text = text .. _L"（下次" .. FmtTime(left) .. _L"）" end
    add(_L"消化:", text, "food", "life", { order = 90 })
end

--带 antihistamine* 标签的走下面的标签分档(init_weather/init_hayfever.lua:43-46)；
--这几样是直接在自己的 oneatenfn 里调 SetNextSneezeTime 的，没有标签可认，
--只能按 prefab 列出来。数值逐个取自各自的调用点。
local PREPARED_HAYFEVER = {
    californiaking = 1920,      --um_preparedfoods.lua:166
    liceloaf       = 1440,      --um_preparedfoods.lua:249
    seafoodpaella  = 1440,      --um_preparedfoods.lua:272
    papyrus        = 30,        --papyrus.lua:7，擤鼻涕不是吃
    --蜂蜜原木按角色分叉：植物人 400、其余 300(honey_log.lua:13/25/29)。
    --按面板规矩报悬停者身上的实际值，不摆一个所有人都对不上的基础值。
    honey_log = function(player)
        return (player ~= nil and player.HasTag ~= nil and player:HasTag("plantkin"))
            and 400 or 300
    end,
}

local function EmitAntihistamine(target, player, add)
    --【只对花粉症正在生效的人说】所有调用点都先判 eater.components.hayfever.enabled
    --(init_hayfever.lua:49、um_preparedfoods.lua:165/248/271、honey_log.lua:12/24/28、
    --papyrus.lua:6)：只有春季到了发作日期后 enabled 才为真(hayfever_tracker.lua:40-45)，
    --韦斯永远没有(hayfever.lua:148)，关掉花粉症选项时组件根本不存在。不在这些条件
    --下吃，喷嚏什么都不会推迟，这一行就是空头支票。
    local h = player ~= nil and player.components ~= nil and player.components.hayfever or nil
    if h == nil or h.enabled ~= true then return end
    local seconds = PREPARED_HAYFEVER[target.prefab]
    if type(seconds) == "function" then
        local ok, v = GLOBAL.pcall(seconds, player)
        seconds = ok and v or nil
    end
    if seconds == nil and target:HasTag("antihistamine") then
        --次序照抄 init/init_weather/init_hayfever.lua:44-46 的短路顺序
        --(low → high → super)。同时带两个档位标签时，先命中哪个由这个次序决定，
        --倒过来写会报出与实际不同的秒数。
        seconds = target:HasTag("antihistamine_low") and 60
            or target:HasTag("antihistamine_high") and 300
            or target:HasTag("antihistamine_super") and 800 or 0
        if target:HasTag("antihistamine_sugar") then seconds = seconds + 60 end
    end
    if type(seconds) == "number" and seconds > 0 then
        --SetNextSneezeTime(t) 是 `if nextsneeze < t then nextsneeze = t end`——
        --把【当前这一次】的倒计时抬到不低于 t，一次性，不是一个常驻的间隔。
        --措辞必须说清是"下次喷嚏"而不是"喷嚏间隔"，否则读起来像是永久生效。
        add(_L"花粉症缓解:", _L"把下次喷嚏推迟到至少" .. FmtTime(seconds) .. _L"后",
            "food", "food", { order = 25 })
    end
end

local function EmitCurseItem(target, c, add)
    if c.equippable ~= nil
        and (target:HasTag("vetcurse_item") or target:HasTag("vetsitem")) then
        add(_L"使用条件:", _L"老兵的诅咒", "magic", "gear", { order = 25 })
    end
    local drop = c.vetcurselootdropper
    if drop ~= nil and drop.loot ~= nil then
        --该组件当前 OnDeath 直接 AddChanceLoot(..., 1)；vetrate 的门槛代码已注释，
        --所以不能把累计伤害占比伪装成“掉率进度”。
        add(_L"诅咒掉落:", PrefabName(drop.loot) .. _L"（100%）",
            "magic", "combat", { order = 90 })
    end
end

local function EmitJessie(target, add)
    if target.prefab ~= "slingshot_jessie" or type(target.firing_mode) ~= "number" then return end
    local mode = math.max(1, math.min(3, math.floor(target.firing_mode)))
    add(_L"射击模式:", string.format(_L"%d/3（每次%d发）", mode, mode),
        "attack", "gear", { order = 20 })
    if type(target.shot_count) == "number" and target.gun_is_full == true then
        add(_L"下一发:", string.format(_L"弹仓第%d格", target.shot_count),
            "resource", "gear", { order = 21 })
    end
end

--让永不妥协的私有 debuff 继续走核心采集器已有的单一“加成”汇总行。
--这些键只描述名字；剩余时间仍由核心从 timer/task 读取。
local buffnames = {}
    buffnames.buff_vetcurse = function()
        return GLOBAL.STRINGS.VETS_TITLE or _L"老兵的诅咒"
    end
    buffnames.healthregenbuff_vetcurse = _L"生命缓慢恢复"
    buffnames.healthregenbuff_vetcurse_walter_curse = _L"伤口流血"
    buffnames.sanityregenbuff_vetcurse = _L"理智缓慢恢复"
    buffnames.hungerregenbuff_vetcurse = _L"饥饿缓慢恢复"
    buffnames.hayfeverbuff = _L"花粉症变化"
    buffnames.buff_electricretaliation = _L"受击电火花"
    buffnames.buff_frozenfury = _L"攻击附加冰冻"
    buffnames.buff_lesserelectricattack = _L"电击攻击"
    buffnames.buff_knockbackimmune = _L"击退免疫"
    --这个 debuff 只加 californiaking 标签、驱动一张全屏迷幻遮罩
    --(uncompromising_foodbuffs.lua:95-111 + widgets/californiakingoverlay.lua:46)；
    --花粉症延迟是吃下时 oneatenfn 单独调的 SetNextSneezeTime(um_preparedfoods.lua:165-167)，
    --时长也不同。叫"花粉症免疫"的话，核心接在名字后面的剩余时间说的是另一件事。
    buffnames.buff_californiaking = _L"迷幻视野"
    buffnames.buff_largehungerslow = _L"饥饿消耗减半"
    buffnames.buff_stantonslumber = _L"沉睡累积"
    buffnames.buff_hypercourage = _L"疯狂光环免疫"
    buffnames.buff_amusementcorn = function(inst)
        local tier = inst ~= nil and inst.tier or nil
        return type(tier) == "number" and (_L"理智恢复+" .. FmtNumber(tier) .. _L"/秒")
            or _L"理智持续恢复"
    end
    --其余私有 debuff：核心采集器会自行补上当前剩余时间；这里消除 prefab id，
    --并在对方确实保存了当前层数时把它折进同一个名称，仍不另开信息行。
    buffnames.buff_ancient_amulet_red = _L"远古护符复苏"
    buffnames.confighealbuff = _L"生命恢复+1/秒"
    buffnames.lifeinjector_redcap_buff = _L"生命上限恢复+1%/秒"
    buffnames.shockstundebuff = _L"电击眩晕"
    buffnames.shockstundebuffimmunity = _L"电击眩晕免疫"
    buffnames.sporebomb = _L"孢子炸弹"
    buffnames.ratpoison_debuff = _L"鼠药中毒"
    buffnames.wixiecurse_debuff = _L"弹弓诅咒标记"
    buffnames.slingshotammo_purebrilliance_debuff = _L"纯粹辉煌标记"
    buffnames.wixie_shockscrap_debuff = _L"延迟电击"
    buffnames.wixie_stinger_debuff = function(inst)
        local stacks = inst ~= nil and type(inst.stingercounter) == "table"
            and #inst.stingercounter or 0
        return stacks > 0 and (_L"蜂刺x" .. stacks) or _L"蜂刺"
    end
    buffnames.wixie_stinkdebuff = _L"恶臭干扰"
    buffnames.umdebuff_moonburn = _L"月灼"
    buffnames.umdebuff_pyre_toxin = _L"火荨麻毒素"
    buffnames.bigwoby_debuff = _L"沃比惊吓（移速-25%）"
    buffnames.walterbonus_buff = function(_, target)
        return target ~= nil and target:HasTag("player") and _L"生命恢复+1/秒"
            or _L"生命恢复+2/秒"
    end
    buffnames.wixietaunt_debuff = _L"薇希嘲讽"

local function EntityInfo(target, player, add)
    if target == nil or target.HasTag == nil then return end
    local c = target.components or {}
    EmitRuntimeTooltips(target, player, add)
    EmitAdrenaline(target, c, add)
    EmitHayfever(c, add)
    EmitInfestation(target, c, add)
    EmitDigester(c, add)
    EmitAntihistamine(target, player, add)
    EmitCurseItem(target, c, add)
    EmitJessie(target, add)
end

local function WorldInfo(world, add)
    if world == nil or world.HasTag == nil then return end
    local active = {}
    if world:HasTag("snowstormstart")
        or (world.net ~= nil and world.net:HasTag("snowstormstartnet")) then
        table.insert(active, _L"暴风雪")
    end
    if world:HasTag("heatwavestart")
        or (world.net ~= nil and world.net:HasTag("heatwavestartnet")) then
        table.insert(active, _L"热浪")
    end
    --只检查当前已经存在的天气实体，不读取 um_storm_timer（未来事件倒计时）。
    if GLOBAL.TheSim ~= nil and type(GLOBAL.TheSim.FindFirstEntityWithTag) == "function" then
        local ok, tornado = GLOBAL.pcall(GLOBAL.TheSim.FindFirstEntityWithTag,
            GLOBAL.TheSim, "um_tornado")
        if ok and tornado == nil then
            --洞穴版龙卷风实体本身没有 um_tornado 标签，但活动期间一定保留
            --带该标签的目的地实体；仍然只是在检查“现在有没有”，不是计时器。
            ok, tornado = GLOBAL.pcall(GLOBAL.TheSim.FindFirstEntityWithTag,
                GLOBAL.TheSim, "um_tornado_destination")
        end
        if ok and tornado ~= nil then table.insert(active, _L"龙卷风") end
    end
    if #active > 0 then add(_L"永不妥协天气:", table.concat(active, " / "), "warn") end
end

--注册失败(尤其 buff_names 与别的适配撞键)时必须让日志说实话，见 ipdst_medal.lua
local function RegisterAdapter()
    if not UMOn() then return end

    local ok, err = API.Register({
        id = "ipdst:uncompromising",
        entity = EntityInfo,
        world = WorldInfo,
        buff_names = buffnames,
    })

    if ok then
        DIAG.Notice(_L"永不妥协适配", _L"检测到永不妥协，已按需注册")
    else
        DIAG.Report(_L"永不妥协适配", _L"注册失败，本适配未生效: " .. tostring(err))
    end
end

RegisterAdapter()
