----
--- 信息面板DST —— 悬停面板 widget
---
--- 架构：纯显示层，三条数据来源汇到同一个 BuildRows：
---   1. 本模组服务端采集(main/ipdst_entityinfo.lua) —— 面板上绝大多数行
---   2. 本模组客户端补充(scripts/ipdst_supplement.lua) —— 装备槽/配方/标签
---   3.【附魔-强化】的 RPC 通道 —— 只剩它独有的词条/强化/等级/归属，
---      且仅在"覆盖"选项开着且它确实在场时才取(见下方 SUPERSEDED)
---
--- 排版：照搬 DYC 的固定行进模型(见 ipdst_style.lua 注释)——每行占固定高度
--- advance，而不是取文字实际高度。这是它"紧凑且整齐"的根本原因。
---
--- 坐标空间(联机版关键)：本 widget 开 SCALEMODE_PROPORTIONAL，与原版
--- hoverer(controls.lua:280) 一致。
---   · self:SetPosition / FollowMouse / TheInput:GetScreenPosition → 屏幕像素
---   · self.bg:SetPosition / content_w,h / FRAME_* → 本地单位
---   两者用 self:GetScale() 换算，写法同原版 hoverer:UpdatePosition。
----
--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头
local _L = require("ipdst_i18n").T

local Widget = require("widgets/widget")
local Text = require("widgets/text")
local Image = require("widgets/image")
local NineSlice = require("widgets/nineslice")
local IPDST = require("ipdst_style")
local HH_LABELS = require("ipdst_hh_labels")
local SUP = require("ipdst_supplement")
local DIAG = require("ipdst_diag")
local U = require("ipdst_util")

-- 九宫格边框件相对中心块的外扩(本地单位)
-- 实测自 ipdst_panel.tex：实心边框 左12 右13 上21 下12；
-- 含四角花纹也只有 左29 右30 上39 下25。原来写 40/50 过大，
-- 导致面板被推离光标太远，"紧贴/适中/宽松"三档几乎看不出差别。
local FRAME_X, FRAME_Y = 13, 16
local CURSOR_PX = 26              -- 光标图形高度(屏幕像素)
local EDGE_PX = 8                 -- 屏幕边缘保护(屏幕像素)
local CORNER_MARGIN_PX = 110      -- 固定角落模式的边距(屏幕像素)
--客户端补充行的重采间隔(秒)。与 config.refresh(向服务端请求的间隔)是两件事，
--理由见 DoUpdate 里那段注释。
local CLIENT_POLL = 0.2

--服务端请求被静默丢弃后的重试间隔与次数上限，理由见 DoUpdate 里那段注释。
--0.35 要略大于 ipdst_entityinfo 的 UPDATE_COOLDOWN(0.3)。
local REQ_RETRY = 0.35
local REQ_RETRY_MAX = 3
--接管路径下等附魔应答的上限(秒)。等不到就先上后备版本，别白板。
local ENCHANT_WAIT = 0.5
--最近看过的目标，服务端行留多久还能拿来垫(秒)。理由见 GetEntRows。
local ENT_CACHE_TTL = 8
--每目标发包节流的槽数，与 _ipdst_ent_cache 的 8 条对齐(见 DoUpdate 的说明)
local REQ_SLOTS = 8

local function cfg()
    return TUNING.IPDST or {}
end

----------------------------------------------------------------
-- 与【附魔-强化】的分工（v1.4.0 定案）
--
-- 本模组自己就能算出的每一行，一律用自己的：这些信息不需要它，
-- 而它那一侧的同名行存在可核对的缺陷——
--   · hh_01_text 描述：发送前 SubStringUTF8(desc,1,20).."..."，超20字截断
--     (hh_rpc.lua:527-531)
--   · hh_03_weapon 武器：attackrange or "1"，nil 时凭空写出"范围:1"；
--     而官方语义是"加成"(combat.lua:992-994)，nil = 不加成
--   · hh_03_combat 伤害：defaultdamage 为 0 也照发，猪王/商人这类
--     不攻击的目标会多出一行"伤害: 0 范围:0 系数:1"
--   · hh_08_fueled 燃料：一对无单位裸秒数，且把 USAGE 型(牛帽/猫帽)
--     也写成"燃料"
--   · hh_09_tool 工具：for k,v in pairs(actions)，多动作工具行内次序会跳
--   · hh_29_farmplantstress 作物：打印内部计分 stress_points，玩家看不懂；
--     本模组将累计压力换算成等级，并逐项实时检测、列出当前压力来源
--   · hh_11_naughty_value 淘气值 / hh_99_painter 画师 / hh_32_hh_equip_star
--     星级：发送代码整段被注释，是三条永不到货的死行
--
-- 所以下表列出的键在面板上整体压掉；剩下的才是它真正独有、我们无从算起的
-- 部分(词条/强化/宝石/套装/等级/归属/主仆/特殊)。装不装它、覆盖开不开，
-- 常规信息完全一致，也不存在同一信息两行。
----------------------------------------------------------------
local SUPERSEDED = {
    hh_01_text = true,          -- 描述
    hh_02_health = true, hh_02_hunger = true,
    hh_03_combat = true, hh_03_weapon = true,
    hh_04_edible = true, hh_05_food_tag = true,
    hh_06_armor = true, hh_07_finiteuses = true,
    hh_08_fueled = true, hh_09_tool = true,
    hh_10_stackable = true, hh_11_naughty_value = true,
    hh_12_container = true, hh_13_perishable = true,
    hh_14_unwrappable = true, hh_15_stewer = true,
    hh_16_growable = true, hh_17_pickable = true,
    hh_18_insulator = true, hh_20_fishable = true,
    hh_21_follower = true, hh_23_equippable = true,
    hh_24_tradable = true, hh_26_childspawner = true,
    hh_27_domesticatable = true, hh_28_dryer = true,
    hh_29_farmplantstress = true, hh_30_cookable = true,
    hh_31_locomotor = true, hh_99_painter = true,
    hh_99_prefab = true, hh_01_guid = true,
}

----------------------------------------------------------------
-- 内容分组：key → (显示分组, 语义色)。只需覆盖未被压掉的那些键。
-- 分组名与本模组自采行完全同一套，这样"关掉某组"对两边一视同仁；
-- 语义色让两边同屏时看起来是一个模组。
----------------------------------------------------------------
local KEY = {
    hh_02_boss_equip    = { "enchant",   "magic"    },
    hh_31_hh_tag        = { "debug",     "neutral"  },
    hh_32_hh_gem        = { "enchant",   "magic"    },
    hh_32_hh_gem_check  = { "enchant",   "magic"    },
    hh_32_hh_equip      = { "enchant",   "magic"    },
    hh_32_hh_equip_suit = { "enchant",   "magic"    },
    hh_32_hh_monster    = { "enchant",   "magic"    },
    hh_32_hh_save       = { "enchant",   "magic"    },
    hh_32_hh_player     = { "enchant",   "magic"    },
    hh_33_hh_follow     = { "enchant",   "magic"    },
    hh_33_hh_level      = { "enchant",   "magic"    },
    hh_34_boss_equip    = { "enchant",   "magic"    },
    hh_99_special_01    = { "enchant",   "magic"    },
    hh_99_special_02    = { "enchant",   "magic"    },
    hh_99_special_03    = { "enchant",   "magic"    },
    hh_99_special_04    = { "enchant",   "magic"    },
    hh_99_idle          = { "debug",     "neutral"  },
    hh_99_path          = { "debug",     "neutral"  },
}

--附魔的词条品级：child_ui 每条带 name，去附魔自己的配置表按
--"获取途径"标志位分级(与它的附魔石生成池同一套判定，hh_rpc.lua:946-977)。
--跨模组 require 不一定成功(没装附魔/它改了路径)，全程 pcall 并缓存，
--失败后不再重试(false 表示已试过且不可用)。
--【name 有两种形状】宝石那条 (GetGemDebugList) 写的是 name = <id字符串>；
--  词条那条 (GetBuffDebugList, hh_equip.lua:961) 写的是 name = v，而 v 是
--  equip_buff_list 里的整条 { name = <id字符串>, value = <数值> }，经 json
--  往返后到客户端仍是张表。两种都要认，只认字符串会让所有词条查不到品级。
local enchant_buffs = nil
local function BuffTier(id)
    if enchant_buffs == nil then
        local ok, cfgtbl = pcall(require, "enums/hh_enchant")
        enchant_buffs = (ok and type(cfgtbl) == "table"
            and type(cfgtbl.HH_EQUIP_BUFF_LIST) == "table")
            and cfgtbl.HH_EQUIP_BUFF_LIST or false
    end
    if type(id) == "table" then id = id.name end
    if enchant_buffs == false or type(id) ~= "string" then return nil end
    local e = enchant_buffs[id]
    if type(e) ~= "table" then return nil end
    --【v2.0.27 补 is_suit】套装词条出自 createSuitEffect(hh_enchant.lua:92-98)，
    --只写 is_suit、不写 can_add。附魔的三个生成池(hh_rpc.lua:946-977)无一例外
    --把 is_suit 排除在外，所以它不属于普通/极品/稀有中的任何一档；按原来的
    --顺序会落进"无 can_add → 极品"。现版本的词条表里还没有活的 is_suit 条目
    --(那个生成函数一次都没被调用)，这一句是为它回归时准备的，见 GRADES.suit。
    if e.is_suit == true then return "suit" end
    if e.is_special == true then return "special" end
    if e.only_compound == true then return "rare" end
    if e.can_add ~= true then return "good" end
    return "common"
end

--附魔石(hh_effect_stone)的词条 id。
--【客户端为什么读得到】附魔给这个 prefab 挂了两个 net_string，其中
--hh_client_effect 就是词条 id，服务端在 HH_Update_Server 里 set
--(hh_prefabs.lua:143-156)；net 变量在 SetPristine 之前创建，客户端同样有。
--它自己的物品栏悬停也是这么读的(hh_ui.lua:534)。
--【为什么要自己查】附魔对附魔石只发一行效果描述(hh_rpc.lua:563-582，写进
--hh_32_hh_gem)，品级一个字都没发；而"这块石头值不值得留"看的就是品级，
--所以由本模组按 id 去它的配置表补上——数据源与它自己的生成池完全同一套。
local function StoneEffectId(target)
    if target == nil or target.prefab ~= "hh_effect_stone" then return nil end
    local nv = target.hh_client_effect
    if nv == nil or nv.value == nil then return nil end
    local ok, id = pcall(nv.value, nv)
    if not ok or type(id) ~= "string" or id == "" then return nil end
    return id
end

local function IsKeyVisible(key)
    --本模组自己出的那些行：整体压掉，见上方 SUPERSEDED 的逐条理由
    if SUPERSEDED[key] then
        return false
    end
    --异常行永远显示(出问题时必须看得见)；名字行是面板的锚，不给关
    if key == "hh_99_exception" or key == "hh_01_name" then
        return true
    end
    local e = KEY[key]
    --未知键(附魔日后新增)：显示，避免静默丢信息
    return e == nil or IPDST.GroupVisible(e[1])
end

--悬停 HUD 时钟轮盘检测：沿 widget 父链上溯比对 controls.clock (UIClock)。
--DYC 同款归属：其世界信息行(moonphase/season)的标记就是 "clock"。
local function GetHoveredClock(owner, ent)
    local w = ent ~= nil and ent.widget or nil
    if w == nil then return false end
    local hud = owner ~= nil and owner.HUD or nil
    local controls = hud ~= nil and hud.controls or nil
    local clock = controls ~= nil and controls.clock or nil
    if clock == nil then return false end
    local depth = 0
    while w ~= nil and depth < 12 do
        if w == clock then return true end
        w = w.parent
        depth = depth + 1
    end
    return false
end

--【船沿要换成船本身】原版给船沿子体打的是 ignoremouseover(hull.lua:38 SetBoatLip)，
--意思就是"这东西不是拿来被悬停的"；可它带 Transform 又可见，引擎照样把它交给
--GetWorldEntityUnderMouse。于是玩家指着船边，面板拿到的是 boatlip——DECOR/NOBLOCK
--两个标签、零个组件(boatlip.lua:38-44)，整块面板空空如也。真正的船就在它脚下，
--GetCurrentPlatform()(entityscript.lua:1831-1840)客户端服务端都能取。
--判据只认 ignoremouseover + 脚下是船：跳板(walkingplank)自己有组件与检查文本，
--是正经悬停目标，不在此列；码头裂缝 dock_damage.lua:57 虽也带这个标签，
--但它脚下不是船，取不到平台，自然走不到这条。
--这一帧是不是"从船沿换过来的船"。不往实体上挂标记：挂了就摘不干净，
--指过一次船沿之后再悬停船面也会被放行。每次取目标时重写，天然自清。
local redirected_boat = nil
local function ResolveBoatPeripheral(ent)
    redirected_boat = nil
    if ent == nil or ent.HasTag == nil or not ent:HasTag("ignoremouseover") then return ent end
    if ent.GetCurrentPlatform == nil then return ent end
    local ok, platform = pcall(ent.GetCurrentPlatform, ent)
    if ok and platform ~= nil and platform.HasTag ~= nil and platform:HasTag("boat") then
        redirected_boat = platform
        return platform
    end
    return ent
end

--与附魔模组一致的目标获取：优先物品栏格子里的物品，其次世界实体
local function GetInputItem(hud_ent)
    local hud_item = hud_ent and hud_ent.widget and hud_ent.widget.parent and hud_ent.widget.parent.item
    if hud_item ~= nil then return hud_item end
    return ResolveBoatPeripheral(TheInput:GetWorldEntityUnderMouse()) or nil
end

----------------------------------------------------------------
--【必须是文件级 local，不能写成裸全局】本文件运行在游戏全局环境，
--strict.lua 对未声明全局的读和写都会抛错，每帧一次即形成异常风暴。
local last_noverb = nil

-- 悬停动作："采集 浆果丛"里的"采集"，以及"右键: 检查"。
--
-- 原版把动作写在 hoverer 那行悬停文字里(hoverer.lua:66-113)，而面板显示期间
-- 那行字被压成透明(modmain 的 DimVanilla)，动作就跟着一起没了——面板得自己
-- 把它接过来，否则玩家反而比不装模组时少看到一样东西。
--
-- 两种目标两种来源，都照原版的算法：
--   · 世界实体：playercontroller:GetLeftMouseAction/GetRightMouseAction，取
--     GetActionString()，只要动词，不拼名字(名字在标题里)；show_primary_input_left
--     / show_secondary_input_right / CASTAOE 三个特例与 hoverer.lua 同。
--     只认目标就是本面板目标的动作(lmb.target 或 lmb.invobject)，免得把
--     "对手上物品的动作"错贴到别的实体头上。
--   · 物品栏物品：原版是 ItemTile:GetDescriptionString() 生成"名字\n右键: 装备"
--     这样的多行提示(itemtile.lua:457-)，动作接在名字之后。直接调它、把名字
--     那一段整段切掉(名字本身可能不止一行，见下)，剩下的每行原样作为一条
--     动作行——左键/右键/按住修饰键的各种提示都是它算好的，我们不重写这套判定。
-- 返回：lmb 动词(或 nil)、rmb 行数组(可空)。
----------------------------------------------------------------
local function ActionStrings(owner, target, hud_ent)
    local tile = hud_ent ~= nil and hud_ent.widget ~= nil and hud_ent.widget.parent or nil
    if tile ~= nil and tile.item == target and tile.GetDescriptionString ~= nil then
        local ok, desc = pcall(tile.GetDescriptionString, tile)
        if not ok or type(desc) ~= "string" then return nil, nil end
        --【要丢的是"名字那一段"，不是"第一行"】原版名字只占一行，两者恰好等价，
        --所以旧写法一直没露馅。棱镜改写了 EntityScript:GetDisplayName，把自己的
        --详情用换行接在名字后面(datafix_legion.lua:3449-3482，最多四行)，
        --itemtile 又是 `adjective.." "..GetDisplayName()` 起头的
        --(itemtile.lua GetDescriptionString)——于是名字占了好几行，只丢首行就把
        --那几行详情当成了动作提示，用 ACTION 色原样顶在标题正下方。那批内容
        --适配层已经按分组排过一遍(main/ipdst_legion.lua 的 EmitStaticDetail 等)，
        --等于既重复又插队。这里按显示名在串里实际占的长度整段切掉：对原版仍是
        --丢一行，对任何借 GetDisplayName 追加行的模组都自动对齐，不写死棱镜。
        --查不到名字(同一帧内名字变了之类)就退回只丢首行，即旧行为。
        local cut = 0
        local okn, dispname = pcall(target.GetDisplayName, target)
        if okn and type(dispname) == "string" and dispname ~= "" then
            local _, last = string.find(desc, dispname, 1, true)
            if last ~= nil then cut = last end
        end
        local lines = {}
        local first = (cut == 0)
        for line in string.gmatch(string.sub(desc, cut + 1) .. "\n", "([^\r\n]*)[\r\n]+") do
            if first then
                first = false
            elseif line ~= "" then
                table.insert(lines, line)
            end
        end
        return nil, lines
    end

    if owner == nil or owner.components == nil or owner.components.playercontroller == nil
        or (owner.IsActionsVisible ~= nil and not owner:IsActionsVisible()) then
        return nil, nil
    end
    local pc = owner.components.playercontroller
    local lmb_str, rmb_lines = nil, nil
    local okl, lmb = pcall(pc.GetLeftMouseAction, pc)
    if okl and lmb ~= nil and lmb.action ~= nil and (lmb.target == target or lmb.invobject == target) then
        local oks, str = pcall(lmb.GetActionString, lmb)
        if oks and type(str) == "string" and str ~= "" then
            if lmb.action.show_primary_input_left then
                str = TheInput:GetLocalizedControl(TheInput:GetControllerID(), CONTROL_PRIMARY) .. " " .. str
            end
            lmb_str = str
        end
    end
    --【为什么这一帧没有动词】原因只记一次(变了才记)，供排查用。
    if lmb_str == nil and (TUNING.IPDST or {}).debuglog then
        local why
        if not okl then why = "GetLeftMouseAction 抛错"
        elseif lmb == nil then why = "playercontroller 当前没有左键动作"
        elseif lmb.action == nil then why = "动作对象里没有 action"
        elseif not (lmb.target == target or lmb.invobject == target) then
            why = "动作指向的是别的目标"
        else why = "动作字符串取不到或为空" end
        if last_noverb ~= why then
            last_noverb = why
            print(string.format(_L"[IPDST诊断] 无动词: %s (%s)", why, tostring(target.prefab)))
        end
    end
    local okr, rmb = pcall(pc.GetRightMouseAction, pc)
    if okr and rmb ~= nil and rmb.action ~= nil and (rmb.target == target or rmb.invobject == target) then
        local oks, str = pcall(rmb.GetActionString, rmb)
        if oks and type(str) == "string" and str ~= "" then
            local ctrl = TheInput:GetLocalizedControl(TheInput:GetControllerID(), CONTROL_SECONDARY)
            if rmb.action.show_secondary_input_right then
                rmb_lines = { str .. " " .. ctrl }
            elseif rmb.action ~= ACTIONS.CASTAOE then
                rmb_lines = { ctrl .. ": " .. str }
            end
        end
    end
    return lmb_str, rmb_lines
end

--悬停自己同样显示(查看自己的属性/等级/词条)；附魔模组原版对
--"悬停自己且无动作"做了隐藏，那是它自己widget的显示bug规避，与我们无关
--
--【v2.1.2 改判据】旧写法把带 NOBLOCK 的目标一律挡掉，再逐个开例外(阿比盖尔/
--companion/_health/_combat)。这条路本身是错的：NOBLOCK 的本义只是"不阻挡
--建造"，跟"是不是真实可交互对象"无关。后果有两层：
--  · 一致性被破坏——萤火虫(夜里发光可捕捉时会 RemoveTag("NOCLICK")，但始终
--    保留 NOBLOCK)、月光石笋、断桅、船舵、石柱这些正经可悬停目标，整块面板
--    连名字都不出现，而别的东西都有；
--  · 例外表是增长性的——每冒出一个新case就得再加一行，永远修不完。
--现在反过来判：能不能出面板 = 玩家能不能悬停它。引擎只把真正可选中的实体
--交给 GetWorldEntityUnderMouse，不该被点的本来就带 NOCLICK(萤火虫白天正是
--如此)，所以默认放行；只挡两类明确的非实体——FX(纯视觉特效)与 CLASSIFIED
--(纯网络影子，无实体无碰撞，本就选不中)，外加船体(悬停船面会持续刷屏，沿用旧策)。
--零信息行不影响出面板：BuildRows 永远先放标题行，最差也有一个名字。
--【船怎么算】直接悬停船面时引擎给的就是船，那种情况继续挡掉——走在自己船上
--鼠标随便落哪儿都会一直弹面板。但玩家特意指船沿时，上面
--ResolveBoatPeripheral 已经把目标换成了船，那是明确的"我要看这条船"，要放行。
--两者的区别就是 redirected_boat 这个本帧变量，由 ResolveBoatPeripheral 写。
local function IsValidTarget(target, owner)
    return target ~= nil
        and target.GUID ~= nil
        and target.prefab ~= nil
        and (not target:HasTag("boat") or target == redirected_boat)
        and not target:HasTag("FX")
        and not target:HasTag("CLASSIFIED")
end

--附魔模组服务端整体拒答的目标，永远等不到 hh_hoverer_list——走本模组自建的
--后备面板。判据照抄它的 CheckHovererItem(hh_utils.lua:2112-2117，v3.3)：
--NOBLOCK(阿比盖尔除外)、船、以及不可检查(没有 inspectable 标签)的东西。
--后两条是 v3.3 新加的；漏判的代价是这些目标白等 ENCHANT_WAIT 才出面板。
local function IsEnchantRejected(target)
    if target:HasTag("NOBLOCK") and target.prefab ~= "abigail" then return true end
    return target:HasTag("boat") or not target:HasTag("inspectable")
end

--分组 → 显示优先级(数字小在上)。按"悬停时最常想看什么"排：
--  生存状态(血量/饥饿) → 战斗(伤害/护甲) → 食物 → 装备与工具 →
--  生产进度 → 农业 → 容器堆叠 → 价值交易 → 世界特殊 →
--  [未分组的外部行] → 配方与可制作 → 调试。
--【v1.5.1 定案】此前实际顺序是"客户端行在前、服务端行在后"——装备槽/
--配方/可制作反而压在血量/伤害上面，纯属产出先后的偶然，不是设计。
--可制作是"查资料"性质的长列表，明确降到最后一档(调试之前)。
--描述(head)置顶、标签(tail)钉底、代码/GUID(late)沉底不在此表管辖。
local GROUP_RANK = {
    --desc 是描述行的分组。它没有对应的设置开关——和名字行一样是面板的锚，
    --不给关(GroupVisible 对未登记的分组一律放行，登记在这里是为了说明
    --"这是有意的"，而不是让人以为漏配了)。它带 h=true 会被 SortRows 顶到
    --最前，rank 只在万一没带 head 时兜底。
    desc = 0,
    --人物专属紧跟在生存状态之后：都是"这个人现在怎么样"
    life = 1, char = 1.5, combat = 2, food = 3, gear = 4, produce = 5,
    --技能冷却紧跟战斗(伤害/护甲)之后：读的人在看的是同一件事
    cooldown = 2.5,
    --【loot 与 produce 同档是有意的】「产物:」要紧跟在「作业:」下面，而那两行
    --分属 loot 与 produce 两个组。排序先比分组档位、再比组内 order，给 loot 另
    --一个档位就会把「产物:」整体拽离「作业:」。同档时两组的行照旧按 order 与
    --产出序交错，贴在一起不变；开关又各归各的。
    loot = 5,
    farm = 6, container = 7, trade = 8, world = 9,
    craft = 11, debug = 12,
}
local DEFAULT_RANK = 10   --未知分组(外部模组的行)：世界之后、可制作之前
local DEFAULT_ORDER = 50  --未声明组内次序的行(与 ipdst_entityinfo 的 ORD.NORMAL 一致)

--补充行排序：head(描述) → 普通行(按 GROUP_RANK) → tail(标签总览)。
--同分组内保持产出顺序(稳定排序)。
--同时在这里做分组过滤：所有补充行(客户端层 + 服务端下发)都必须过这一关，
--与附魔行的 IsKeyVisible 走的是同一个 IPDST.GroupVisible，不存在第二套判定。
local function SortRows(list)
    local head, mid, tail = {}, {}, {}
    for _, e in ipairs(list) do
        if IPDST.GroupVisible(e.group) then
            table.insert(e.head and head or (e.tail and tail or mid), e)
        end
    end
    --三级键：分组优先级 → 组内次序(行自带的 order) → 产出序号。
    --【为什么要组内次序】只按产出顺序排的话，同一组里的先后完全取决于
    --采集器的代码分块，而那是历史产物不是阅读优先级(淘气值就恰好排在
    --理智/体温/潮湿之前)。次序由产出点声明，见 ipdst_entityinfo 的 ORD。
    --table.sort 本身不稳定，_seq 兜底保证同分组同次序的行不会乱跳。
    for i, e in ipairs(mid) do e._seq = i end
    table.sort(mid, function(a, b)
        local ra = GROUP_RANK[a.group] or DEFAULT_RANK
        local rb = GROUP_RANK[b.group] or DEFAULT_RANK
        if ra ~= rb then return ra < rb end
        local oa = a.order or DEFAULT_ORDER
        local ob = b.order or DEFAULT_ORDER
        if oa ~= ob then return oa < ob end
        return a._seq < b._seq
    end)
    for _, e in ipairs(mid) do e._seq = nil end
    for _, e in ipairs(mid) do table.insert(head, e) end
    for _, e in ipairs(tail) do table.insert(head, e) end
    return head
end

--【唯一的取数判定】只有"替代选项开着 且 附魔确实在场"才吃它的数据，
--其余一切情况(选项关掉、根本没装附魔)一律走自己的采集，不对它有任何依赖。
--GetModRPC 内部是 MOD_RPC[ns][name]，命名空间不存在时索引 nil 会报错
--(networkclientrpc.lua:1968)，所以逐层查表判空。
local IPDSTPanel = Class(Widget, function(self, owner)
    Widget._ctor(self, "IPDSTPanel")
    self.owner = owner
    self.config = cfg()
    local panel_rpc = MOD_RPC ~= nil and MOD_RPC["IPDST_PANEL"] or nil
    self.ent_rpc = panel_rpc ~= nil and panel_rpc["ent_req"] or nil
    self.world_rpc = panel_rpc ~= nil and panel_rpc["world_req"] or nil
    local enchant = MOD_RPC ~= nil and MOD_RPC["hh_rpc"] or nil
    self.enchant_rpc = self.config.takeover == true and enchant ~= nil
        and enchant["hh_hoverer_server"] or nil
    self:SetClickable(false)
    --与原版悬停文字(controls.lua:280)一致
    self:SetScaleMode(SCALEMODE_PROPORTIONAL)

    --边框样式(见 ipdst_style 的 BORDERS)：图集、边块缩放、外扩比例都从那张表取
    self.border = IPDST.Border()
    self.bg = self:AddChild(NineSlice(self.border.atlas))
    self.bg:SetClickable(false)
    self.bg:SetTint(1, 1, 1, self.config.opacity or 0.8)
    self:ScaleBorderEdges(self.border.edge)
    --无边框模式：只留中心块，隐藏八个边框件
    self.plain = self.border.plain == true
    if self.plain and self.bg.elements ~= nil then
        for _, e in ipairs(self.bg.elements) do
            if e ~= nil then e:Hide() end
        end
    end

    self.content = self.bg:AddChild(Widget("ipdst_content"))
    --内容相对中心块的偏移在 CommitRows 里按四边内边距算(见 ipdst_style Metrics
    --的 pad_l/r/t/b)，这里先归零。
    self.content:SetPosition(0, 0)
    self.built_ref = nil     -- 上次构建所用数据表的引用(引用未变=数据未变)
    self.built_clientref = nil
    self.client_rows = nil
    self.last_target = nil
    self.req_at = nil
    self.req_tries = nil
    self.tile_poll = nil
    self.logged_first, self.logged_ent = nil, nil
    self.last_poll = nil
    self.hover_since = nil
    self.content_w, self.content_h = 0, 0
    self.action_key = nil       -- 当前动作(lmb .. rmb 拼接)，变了才重建
    self.action_lmb = nil
    self.action_rmb = nil
    self.built_actkey = nil

    if (self.config.mode or "follow") == "follow" then
        self:FollowMouse()
    end

    --【边界】事件回调直接跑在引擎的派发里，抛出去就是一次崩溃。
    --这里退化成"这次不重建"，错误进日志。
    self.inst:ListenForEvent("hh_update_hoverer", function()
        --应答计数：新协议不回传名字，换目标后靠它判断手里的数据是不是新的(见 Rebuild)
        self.hh_arrivals = (self.hh_arrivals or 0) + 1
        DIAG.Guard(_L"附魔事件重建", self.Rebuild, self)
    end, owner)

    --每帧入口的熔断器：连续出错到上限就停掉面板，不再刷日志
    self.breaker = DIAG.MakeBreaker(_L"面板刷新", 30, function()
        if self.shown then self:Hide() end
    end)

    self:Hide()
    self:StartUpdating()
end)

function IPDSTPanel:GetTargetName(target)
    local name = U.EntityName(target)
    --棱镜会把自己的详情附在显示名换行之后；这些详情已经由适配层
    --单独排版。只对带棱镜详情标记的实体截首行，不能误删其他模组
    --借 GetDisplayName 附加的内容。
    local c = target.components
    -- widget 脚本运行在游戏全局环境，不存在 modmain 才有的 GLOBAL 别名。
    -- 这里误用 GLOBAL 会被 strict.lua 每帧抛错，最终形成异常风暴并卡死。
    local legiondetail = TUNING.mod_legion_enabled == true and (
        target.mouseinfo_l ~= nil or target.legion_namedetail ~= nil
        or target:HasTag("fireproof_legion")
        or (c ~= nil and c.skinedlegion ~= nil
            and c.skinedlegion.problemskin ~= nil)
    )
    if legiondetail then
        name = string.match(name, "^[^\r\n]+") or name
    end
    --【名字变了就把它的全部来源打出来】玩家实测："常青树"这类世界实体，
    --面板一开始显示的名字是错的(短一截)，过一会儿才换成对的；背包里的物品
    --没有这个问题。名字完全是客户端算的(U.EntityName)，所以一定是它这一帧
    --与下一帧拿到的输入不同。光看结果猜不出是哪一路，直接把五个输入一起记下来。
    --只在开了诊断日志、且**同一个目标的名字真的变了**时打一行，不会刷屏。
    if self.config.debuglog and target.GUID ~= nil then
        if self.dbg_name_guid ~= target.GUID then
            self.dbg_name_guid, self.dbg_name = target.GUID, name
        elseif self.dbg_name ~= name then
            local function q(v) return v == nil and "nil" or ("[" .. tostring(v) .. "]") end
            local okd, disp = pcall(target.GetDisplayName, target)
            local nv = nil
            if target._name ~= nil and target._name.value ~= nil then
                local okn, v = pcall(function() return target._name:value() end)
                nv = okn and v or nil
            end
            print(string.format(
                _L"[IPDST诊断] 名字变了: %s %s→%s | GetDisplayName=%s name=%s nameoverride=%s _name=%s NAMES=%s",
                tostring(target.prefab), q(self.dbg_name), q(name),
                q(okd and disp or nil), q(target.name), q(target.nameoverride), q(nv),
                q(STRINGS ~= nil and STRINGS.NAMES ~= nil
                    and STRINGS.NAMES[string.upper(tostring(target.prefab))] or nil)))
            self.dbg_name = name
        end
    end
    return name
end

----------------------------------------------------------------
-- 每帧入口。
-- 【为什么必须包一层】OnUpdate 由引擎逐帧直接调用，这里抛任何错都会
-- 直接把游戏带崩——而面板只是个显示层，坏掉最多不该显示，不该致命。
-- 出错时这一帧什么都不画，错误带调用栈进日志；连续 30 帧都错就停用，
-- 免得崩溃恢复类模组把游戏救活之后，日志被同一条异常刷爆。
----------------------------------------------------------------
----------------------------------------------------------------
-- 【每帧开销自测】
--
-- 此前所有的计时都是"面板判定目标变了"之后才起算的(hover_since)，所以
-- 无论帧掉得多厉害，首帧永远是 0 毫秒——那把最该量的一段整个漏掉了：
-- 鼠标压上去之后，这一帧本身什么时候才轮到。
--
-- 这里直接量两个数：本面板每帧真实占用多少 CPU，以及**这 5 秒里实际跑了
-- 多少帧**。后者才是判官：如果只有 20 帧/秒，那"名字出得慢"跟本面板无关，
-- 是整机掉帧；如果有 60 帧/秒而本面板每帧要几毫秒，那就是本面板的锅。
--
-- 【为什么用 os.clock 而不是 GetTime】GetTime 是游戏时间，一帧之内不推进，
-- 拿它测帧内耗时恒等于 0。os.clock 至少会走。
-- 【它在 Windows 上只有毫秒精度】底下是 CRT 的 clock()，CLOCKS_PER_SEC = 1000
-- (崩溃现场 t0 = 5506.649，只有三位小数)。面板每帧开销远小于 1 毫秒时，单帧
-- 量出来多半是 0，偶尔是 1——但一帧跨过刻度边界的概率正比于它的真实耗时，所以
-- 几百帧的平均值仍然近似真实开销；单帧的"最大"只能当粗略参考。
-- 【为什么 5 秒才打一行】诊断本身不能变成新的开销来源：逐帧 print 是同步
-- 文件写，正是这类"测量把被测对象压垮"的经典坑。5 秒一行可以忽略不计。
----------------------------------------------------------------
local PROF_PERIOD = 5
--逐帧回调里绝不能因为一个诊断而抛错。os.clock 在客户端脚本环境里应当存在，
--万一哪天被裁掉，这里退化成"不计时"，面板照常跑。
local CLOCK = (type(os) == "table" and type(os.clock) == "function") and os.clock or nil

function IPDSTPanel:OnUpdate(dt)
    if CLOCK == nil or not (TUNING.IPDST or {}).debuglog then
        self.breaker(self.DoUpdate, self, dt)
        return
    end
    local t0 = CLOCK()
    self.breaker(self.DoUpdate, self, dt)
    --【统计必须进守卫】上面的 breaker 只包住 DoUpdate，这里在它外面。这一步抛错
    --就是逐帧回调里没人接的异常，游戏当场弹崩溃——v2.7.0 实机撞上过一次，
    --经过见 ProfileTick 的注释。诊断代码坏了，最多是这一帧少记一笔。
    DIAG.Guard(_L"面板自测计时", self.ProfileTick, self, (CLOCK() - t0) * 1000)
end

--诊断计时的累计与每 5 秒一行的汇总。
--【prof_max 必须在第一帧就落值】原来写的是 `if ms > (prof_max or 0) then prof_max = ms`：
--os.clock 只有毫秒精度，面板不显示时每帧量出来恒为 0，于是 0 > 0 永远不成立，
--prof_max 一直是 nil；5 秒后 string.format 的 %.2f 收到 nil，抛
--"bad argument #6 to 'format' (number expected, got nil)"。又因为这段原来在
--breaker 外面，直接把游戏带崩。只在开着诊断日志、且开局头 5 秒一次都没悬停
--东西时才会撞上——悬停会触发重建，那一帧超过 1 毫秒，prof_max 就有了值，
--所以之前一直没暴露。
function IPDSTPanel:ProfileTick(ms)
    self.prof_n = (self.prof_n or 0) + 1
    self.prof_sum = (self.prof_sum or 0) + ms
    if self.prof_max == nil or ms > self.prof_max then self.prof_max = ms end
    local now = GetTime()
    if self.prof_t == nil then self.prof_t = now end
    local span = now - self.prof_t
    if span >= PROF_PERIOD then
        print(string.format(
            _L"[IPDST诊断] 面板: %.1f秒内%d帧(%.0f帧/秒) 每帧平均%.3f毫秒 最大%.2f毫秒 新建文字控件%d个",
            span, self.prof_n, self.prof_n / span, self.prof_sum / self.prof_n,
            self.prof_max or 0, self.created or 0))
        --prof_max 清回 nil 而不是 0：下一个周期照样由第一帧落值，与上面同一条规矩
        self.prof_n, self.prof_sum, self.prof_max, self.prof_t = 0, 0, nil, now
        self.created = 0
    end
end

function IPDSTPanel:DoUpdate(dt)
    if self.owner == nil then
        return
    end
    --快捷键收起时整条链路停在这儿：不取目标、不发 RPC、不画。
    --放在最前面而不是只 Hide()，是为了连"向服务端要数据"也一起省掉——
    --这正是这个开关比去配置里关更值钱的地方。
    if (TUNING.IPDST or {}).off == true then
        self:Clear()
        return
    end
    local hud_ent = TheInput:GetHUDEntityUnderMouse()
    local target = GetInputItem(hud_ent)
    if not IsValidTarget(target, self.owner) then
        --非实体目标：检查是否悬停时钟轮盘 → 世界信息面板
        if GetHoveredClock(self.owner, hud_ent) then
            self:UpdateWorldPanel()
            return
        end
        self:Clear()
        return
    end
    self.world_last_request = nil
    self.built_worldref = nil
    --这一帧要不要向附魔要词条。数据主体一律自采，这里只决定"要不要加词条"：
    --  · 覆盖选项关掉 / 没装附魔 → 不要
    --  · 就算在接管，NOBLOCK 生物它也整体拒答(hh_rpc.lua:716) → 这些目标不要
    local config = self.config
    local rpc = self.enchant_rpc
    local takeover = rpc ~= nil
    self.fallback_active = (not takeover) or IsEnchantRejected(target)

    local now = GetTime()
    if target ~= self.last_target then
        self.last_target = target
        self.hover_since = now
        self.hh_gate = self.hh_arrivals or 0
        self.built_ref = nil
        self.built_entref = nil
        self.built_clientref = nil
        self.client_rows = nil
        --【为什么不再清 last_req】它以前是挂在面板上的一个标量，换目标就清零,
        --于是"回到一秒前刚看过的那棵树"被当成全新目标、立刻重发。而 DST 自己的
        --悬停判定会在重叠实体间逐帧跳(实测密林里一秒跳 5 棵树)，等于每跳一次
        --就是一次 RPC。改成按 GUID 记(req_at)，回到看过的目标时照常走刷新间隔。
        --req_tries 仍然清：它是"这个新目标连续重试了几次"的计数，本来就该归零。
        self.req_tries = nil
        self.tile_poll = nil
        self.logged_first, self.logged_ent = nil, nil
        self.last_poll = nil
        self.action_key, self.action_lmb, self.action_rmb, self.built_actkey = nil, nil, nil, nil
        if self.shown then
            self:Hide()
        end
    end

    --显示延迟：悬停不足配置时长不发请求
    if now - (self.hover_since or 0) < (config.delay or 0) then
        return
    end

    ----------------------------------------------------------------
    -- 客户端补充行的重采，与网络请求解耦
    --
    -- 【v2.0.30 修正】以前这一句挤在下面那个 refresh 判断里，等于把"重采"
    -- 绑在了"发包"的节拍上。可这两件事的性质完全不同：发包是网络行为，
    -- 该按用户设的 refresh 节流；重采只是在本端把 provider 再跑一遍、
    -- 拿新表跟旧表比一比，一个字节都不过网。
    --
    -- 绑在一起的代价是一整个周期的空窗。客户端 provider 的内容多数不是本
    -- 模组产出的：棱镜的 mouseinfo 由它自己的钩子(itemtile.GetDescriptionString
    -- 与 playercontroller.GetLeftMouseAction)去取，取回来异步写进 mouseinfo_l.str。
    -- 它写得再快，我们也要等下一个 refresh 才看得见——默认 1 秒，用户调到
    -- 2 秒就是 2 秒。表现出来就是子圭那批专属信息总要慢一拍才冒出来，
    -- 而且鼠标一划走就白等了。
    --
    -- 【为什么是 0.2 而不是逐帧】provider 是第三方按 API 注册进来的，逐帧
    -- 调用等于把别人的开销放大到帧率。0.2 秒低于人对"悬停后出字"的容忍
    -- 阈值，又只有帧率的十几分之一；SameClientRows 仍然按内容去重，没变就
    -- 保留旧表引用，Rebuild/RebuildFallback 两条路继续 O(1) 短路。
    --
    -- 【网络由 provider 自己把关，不是"绝不发包"】本模组在这条路上一个包都不发，
    -- 但第三方 provider 的取数动作就挂在读取路径里(ipdst_legion 的 ClientInfo →
    -- NudgeMouseInfo 会在棱镜原生取数关闭时补发一次 RPC)。它自己有三重节流：
    -- 棱镜的 period、每实体 limitedtime、每目标 21 次预算，所以发包间隔仍不会
    -- 小于 period ——【但节拍确实变快了】：以前受 max(period, refresh) 约束，
    -- 现在只受 period 约束，也就是回到了棱镜自己的节奏。这是我们想要的，
    -- 代价是那 21 次预算在墙钟上会更早用完(换目标即归零，可接受)。
    -- 结论：别在这条路上放更重的东西，也别把它当成"纯读取"。
    ----------------------------------------------------------------
    if self.last_poll == nil or now - self.last_poll >= CLIENT_POLL then
        self.last_poll = now
        self:PollClientRows(target)
    end
    --动作逐帧取(理由见 PollActions 的注释)：它是每帧都在变的量，
    --跟着 0.2 秒的节拍采会让动词晚到 0.2 秒、之后还来回跳。
    self:PollActions(target, hud_ent, now)

    ----------------------------------------------------------------
    -- 【未应答时要快重试，不能按 refresh 等】
    --
    -- refresh 回答的是"内容多久刷新一次"，不是"丢包多久重试一次"。这里在
    -- **发出的瞬间**就推进 req_at[目标]，等于把"发出去了"当成"已送达"——可服务端
    -- 有两处会静默丢弃请求(ipdst_entityinfo 的按目标 UPDATE_COOLDOWN=0.3 秒，
    -- 以及每 0.3 秒窗口最多应答 4 次的预算)，两处都是不打日志的 return。
    -- 鼠标在密集区扫过一串目标时，第 5 个起就会被预算窗口丢掉，于是面板上
    -- 整整 refresh 秒(默认 1 秒 = 60 帧)只有名字，描述/生命/护甲一行都没有。
    -- 实测日志里 957 次请求有 38 次(4.0%)被丢，其中 9 次表现为约 1 秒的空窗——
    -- 与玩家说的"有时候能看到明显延迟"完全对得上。
    --
    -- 【为什么 0.35】要略大于服务端的 UPDATE_COOLDOWN，否则重试本身又会被
    -- "同目标节流"那一条挡掉，变成空转。
    -- 【为什么要限次】服务端对"没有补充行"的实体是不发包的(#rows == 0 直接
    -- return)，那类目标永远等不到应答。不限次就会对着它们每 0.35 秒发一次，
    -- 白白把网络开销抬到三倍。三次之后回到 refresh 节拍，该等就等。
    -- 【为什么不改成更快】首次请求本来就是悬停当帧发出的，这里修的只是
    -- "被丢掉之后多久补一次"，不是首次出现的速度。
    ----------------------------------------------------------------
    local refresh = config.refresh or 1
    local interval = refresh
    if self.ent_rpc ~= nil and REQ_RETRY < refresh
        and self:GetEntRows() == nil and (self.req_tries or 0) < REQ_RETRY_MAX then
        interval = REQ_RETRY
    end
    --【按目标记节流，不是按面板记】没有数据时(GetEntRows()==nil)照旧当帧发——
    --首帧 0 毫秒和 v0.22 修过的"换目标等一个刷新间隔"都靠这一条，别动它。
    local gkey = tostring(target.GUID)
    local req_at = self.req_at
    if req_at == nil then req_at = {}; self.req_at = req_at end
    local last = req_at[gkey]
    if self:GetEntRows() == nil or last == nil or now - last > interval then
        --与 _ipdst_ent_cache 同为 8 条：超了先淘汰最旧的，表长恒 <= REQ_SLOTS
        local cnt, oldk, oldt = 0, nil, nil
        for k, v in pairs(req_at) do
            cnt = cnt + 1
            if oldt == nil or v < oldt then oldk, oldt = k, v end
        end
        if last == nil and cnt >= REQ_SLOTS and oldk ~= nil then req_at[oldk] = nil end
        req_at[gkey] = now
        self.req_tries = (self.req_tries or 0) + 1
        --后备目标不发附魔请求(其服务端必拒答，见 IsEnchantRejected)
        if rpc ~= nil and not self.fallback_active then
            SendModRPCToServer(rpc, target, self:GetTargetName(target))
        end
        --实体信息请求(面板上绝大多数行都由它的应答提供)。
        --【关键】第二个参数把"客户端自己的GUID"作为回显令牌带给服务端：
        --GUID是每个Lua进程本地分配的，带洞穴时服务器独立进程，同一实体
        --两端GUID不同——服务端必须原样回显客户端令牌，客户端才能归属应答
        --(v0.22.1 修复：此前误把GUID当跨端身份，所有补充行到货即被丢弃)
        local ent_rpc = self.ent_rpc
        if ent_rpc ~= nil then
            --第三个参数：本端此刻还一行服务端数据都没有 → 要整份。
            --服务端在内容没变时会跳过应答(省掉绝大多数重复包)，这个标志是
            --那条优化的安全阀，保证"我这儿是空的"永远能拿到数据。
            SendModRPCToServer(ent_rpc, target, target.GUID, self:GetEntRows() == nil)
            --往返计时的起点(只在开了诊断日志时记)。应答那头
            --(ipdst_entityinfo 的 ent_resp)按这个算出毫秒差并打进日志——
            --日志时间戳只有秒精度，不自己算就量不出真实延迟。
            if config.debuglog and self.owner ~= nil then
                self.owner._ipdst_req_at =
                    { g = target.GUID, t = now, n = self.req_tries }
            end
            if config.debuglog then
                print(string.format(_L"[IPDST诊断] 面板: 发出ent_req %s GUID=%d",
                    tostring(target.prefab), target.GUID or -1))
            end
        elseif config.debuglog then
            print(_L"[IPDST诊断] 面板: ent_req RPC不存在(ipdst_entityinfo未加载?)")
        end
    end

    --后备面板：不等附魔事件，直接由本帧驱动(内部按数据引用去重)
    if self.fallback_active then
        self:RebuildFallback()
    else
        --接管路径同样由本帧驱动，不把首次构建押在 hh_update_hoverer 事件上：
        --附魔对"数据未变"的目标不触发事件(它按内容比对)，换目标后 built_ref
        --已清空，若只等事件，短时间内二次悬停同一静态目标会永远不显示。
        --【v1.5.0 修正】此前这里有 built_ref ~= nil 的门槛，恰好把"首建"
        --挡在外面。多调无害：Rebuild 开头有引用去重与归属校验，未变即空转。
        local ent = self:GetEntRows()
        if self.built_ref == nil or (ent or false) ~= self.built_entref
            or (self.client_rows or false) ~= self.built_clientref
            or self.action_key ~= self.built_actkey then
            self:Rebuild()
            --【超时兜底 v1.5.2】附魔服务端对个别目标可能静默不答(拒答/限流/
            --丢包，NOBLOCK 特判之外的路径)。等满两个刷新周期还没建成，
            --就先按无词条版本上屏——自己的数据早就到了，没理由陪它白板。
            --RebuildFallback 内部有引用去重，之后每帧空转；附魔数据一旦
            --到货，上面的 built_ref == nil 条件仍在，立即换全量版本。
            --【v2.4.2 收紧】原来是 refresh x 2：用户把 refresh 设成 1 秒(默认)
            --就得白板 2 秒，设成 2 秒就是 4 秒——而这段时间里面板上连名字都没有
            --(Rebuild 在拿不到 hh_hoverer_list 时早退)。自己的数据早就到了，
            --没道理陪它等这么久。改成固定上限：最多等 ENCHANT_WAIT，
            --附魔数据到货后上面的 built_ref == nil 条件仍在，立刻换全量版本。
            if self.built_ref == nil
                and now - (self.hover_since or now)
                    > math.min((config.refresh or 1) * 2, ENCHANT_WAIT) then
                self:RebuildFallback()
            end
        end
    end

    if self.shown then
        self:Reposition()
    end
end

----------------------------------------------------------------
-- 取属于当前目标的服务端补充行。
-- 严格归属校验：令牌 g 是客户端 GUID，由服务端原样回显。
-- 不能再拿 prefab 当兜底：快速从一株草移到另一株草、从一件同名装备移到
-- 另一件时，旧应答的 prefab 完全相同，但血量/耐久/阶段/模组私有进度可能不同。
-- 宁可等当前目标的新包，也不能短暂展示上一个实体的数据。
----------------------------------------------------------------
function IPDSTPanel:GetEntRows()
    local target = self.last_target
    if target == nil or self.owner == nil then return nil end
    local ent = self.owner.ipdst_ent_rows
    if ent ~= nil and ent.g == target.GUID then return ent end
    --【垫一份最近看过的】服务端应答比鼠标慢一拍(实测中位 33 毫秒)，只有一个
    --槽位时，A 的数据在鼠标移到 B 的那一刻就被顶掉，回头看 A 又要重等一轮。
    --缓存由 ipdst_entityinfo 的 ent_resp 按 GUID 写入(那边有完整说明)。
    --只是垫着不让面板空白：刷新请求照发，新数据一到就换成新的。
    local c = self.owner._ipdst_ent_cache
    local e = c ~= nil and c[tostring(target.GUID)] or nil
    if e ~= nil and type(e.t) == "number" and GetTime() - e.t <= ENT_CACHE_TTL then
        return e.v
    end
    return nil
end

local CLIENT_ROW_FIELDS = { "name", "str", "group", "head", "tail", "late", "order" }
local function SameClientRows(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i, row in ipairs(a) do
        local old = b[i]
        if type(old) ~= "table" then return false end
        for _, key in ipairs(CLIENT_ROW_FIELDS) do
            if row[key] ~= old[key] then return false end
        end
        local ca, cb = row.color, old.color
        if type(ca) ~= "table" or type(cb) ~= "table" then
            if ca ~= cb then return false end
        else
            for n = 1, 4 do
                if ca[n] ~= cb[n] then return false end
            end
        end
    end
    return true
end

--按 CLIENT_POLL 的固定节拍重采客户端 provider；相同内容保留旧表引用，供两条
--面板路径继续用 O(1) 的引用比较短路。动态 tag/netvar 与异步 RPC 到货后的文本
--最迟 CLIENT_POLL 之后上屏，既不逐帧调用 provider，也不产生任何网络请求。
function IPDSTPanel:PollClientRows(target)
    local rows = SUP.BuildClient(target)
    if not SameClientRows(rows, self.client_rows) then
        self.client_rows = rows
    end
end

--悬停动作与客户端行同节拍重采(见 ActionStrings)。换了工具、按住修饰键、拿起
--物品，动作都会变而实体数据不变，所以它单独参与重建判定(action_key)。
----------------------------------------------------------------
-- 【动作必须逐帧取，不能跟着 0.2 秒的轮询走】
--
-- 日志实测(v2.5.3)：世界实体每一次首帧都是「动词=nil」，动词要等下一个
-- 0.2 秒轮询才出现；之后还会在 nil / 检查 / 走向 之间来回跳。而标题串本身
-- 一个字都没变过——玩家看到的"名字先一个样再变一个样"，其实是**动词晚到，
-- 把名字整体往右推了一截**，面板也跟着变宽、重新定位。
-- 背包里的物品没有这个问题，日志里也对得上：物品栏那一支的左键动词恒为 nil
-- (动作全在右键提示行里)，名字自然不会挪。
--
-- 根因是采样频率：原版 hoverer 每帧重算悬停文字，而 playercontroller 的
-- LMBaction 本来就是逐帧变的(距离一变就在「走向」和「检查」之间切)。我们拿
-- 0.2 秒去采一个每帧都在变的量，既晚到又必然跳变——典型的采样别名。
-- GetLeftMouseAction 只是读一个已经算好的字段，逐帧取几乎不花钱。
--
-- 【物品栏那一支仍然按 0.2 秒】它走的是原版 ItemTile:GetDescriptionString，
-- 里面有输入状态查询与容器遍历，不便宜；而且它的内容本来就是稳的，
-- 不存在别名问题。
----------------------------------------------------------------
function IPDSTPanel:PollActions(target, hud_ent, now)
    if self.config.actions == false then
        if self.action_key ~= nil then
            self.action_key, self.action_lmb, self.action_rmb = nil, nil, nil
        end
        return
    end
    --物品栏格子：贵且稳，按 CLIENT_POLL 节流
    local tile = hud_ent ~= nil and hud_ent.widget ~= nil and hud_ent.widget.parent or nil
    if tile ~= nil and tile.item == target and tile.GetDescriptionString ~= nil then
        if self.tile_poll ~= nil and now ~= nil
            and now - self.tile_poll < CLIENT_POLL then
            return
        end
        self.tile_poll = now
    else
        self.tile_poll = nil
    end
    local lmb, rmb = ActionStrings(self.owner, target, hud_ent)
    ----------------------------------------------------------------
    -- 【动词只补不撤】
    --
    -- 日志实测(v2.5.3/2.5.4)：同一棵树悬停不动，playercontroller 给出的左键
    -- 动作在「检查」与 nil 之间来回跳，逐帧取也照跳——也就是说 DST 自己会
    -- 反复进入"这个目标当前没有动作"的瞬时状态。动词画在名字左边，它一闪
    -- 一灭就把名字整体左右推，面板跟着变宽变窄、重新定位。玩家看到的
    -- "名字先一个样再变一个样"就是这个。
    --
    -- "这一瞬间没有动作"对玩家不是信息，是噪声：真正有意义的变化是动词
    -- **换成了另一个动词**(走近了从「走向」变「砍」)，那种变化照常跟随。
    -- 所以只在「本来有、这一帧变成 nil」时保留上一次的动词；换目标时
    -- action_lmb 本来就被清空，不会把上一个目标的动词带过来。
    ----------------------------------------------------------------
    if lmb == nil and self.action_lmb ~= nil then
        lmb = self.action_lmb
    end
    local key = (lmb or "") .. "\n" .. (rmb ~= nil and table.concat(rmb, "\n") or "")
    if key ~= self.action_key then
        self.action_key, self.action_lmb, self.action_rmb = key, lmb, rmb
    end
end

function IPDSTPanel:Clear()
    --鼠标不在任何可悬停目标上时这里每帧都会被调一次，而那正是游戏里占比很大的
    --一种状态。已经是干净的就直接返回，别每帧往 self 上写十几个 nil。
    if self.last_target == nil and not self.shown and self.client_rows == nil
        and self.action_key == nil and self.built_ref == nil then
        return
    end
    self.action_key, self.action_lmb, self.action_rmb, self.built_actkey = nil, nil, nil, nil
    self.world_last_request = nil
    self.built_worldref = nil
    self.built_worldtitle = nil
    self.mismatch_list = nil
    self.mismatch_tgt = nil
    self.last_target = nil
    self.built_ref = nil
    self.built_entref = nil
    self.built_clientref = nil
    self.client_rows = nil
    self.fallback_active = false
    self.req_at = nil
    self.req_tries = nil
    self.tile_poll = nil
    self.logged_first, self.logged_ent = nil, nil
    self.last_poll = nil
    self.hover_since = nil
    if self.shown then
        self:Hide()
    end
end

----------------------------------------------------------------
-- 唯一的内容构建器（物品面板 / 后备面板 / 世界面板共用）
--
-- 【为什么必须只有一个】此前是两套：Rebuild(接管附魔时)自己排版，
-- RebuildFallback/世界面板走另一个 BuildSimpleRows。同一个功能加在一边
-- 忘了另一边，前后出过三次回归(位面合并、标签置底、物品图标)，而且
-- BuildSimpleRows 压根没实现"长词条换行行数"的截断——那个配置项在
-- 没装附魔的用户那里(也就是绝大多数人)一直是不起作用的。
-- 现在三条路径共用这一个函数，不存在"只改了一边"的可能。
--
--   title      标题
--   list       附魔数据表(没有则 nil)
--   keys       已过滤排序的附魔行键(没有则空表)
--   sup_early  补充行：排在附魔词条之前
--   sup_late   补充行：排在最末(代码/GUID)
-- 返回 rows, M
----------------------------------------------------------------
----------------------------------------------------------------
-- 【文字控件池】
--
-- 此前每次重建都 self.content:KillAllChildren() 再逐行新建 Text。Lua 侧看起来
-- 很便宜——实测整个 DoUpdate 平均 0.1 毫秒、稳定 60 帧——但那把真正的代价整个
-- 漏掉了：新建一个 Text 的开销在**引擎侧**(分配渲染节点、按字体取字形，中文
-- 还要走回退字体的字形图集)，os.clock 量的是本线程 CPU 时间，这些一概看不见。
-- 表现出来就是"每次名字出现都慢半拍"：Lua 这一帧确实画完了，屏幕上要晚一点
-- 才有字。而且重建很频繁——换目标一次、数据每秒刷新一次、动作文字变一次。
--
-- 池化之后：控件建一次就一直留着，重建时只 SetString / SetColour / SetPosition，
-- 用不到的 Hide 起来。行数不变时**新建数量为 0**。
-- 【按字体+有无阴影分池】同一个槽位上字体来回变会退化成"照样重建"。字体只有
-- 正文/标题/数字几种，各自一条队列，取用时次序稳定。字号变了只 SetSize，便宜。
-- 【图片仍然重建】图集与贴图每次都不同，池化收益小；数量也少(物品图标 + 少量
-- 词条图标)，单独记账、下次重建前统一销毁。
----------------------------------------------------------------
local POOL_CAP = 200   --单条队列的上限，防止异常数据把池撑爆

function IPDSTPanel:ResetContent()
    self.pools = self.pools or {}
    for _, q in pairs(self.pools) do
        --【上界要夹住】超过 POOL_CAP 的槽位不入队(见 TakeLine)，而 q.n 照样递增。
        --直接按 q.n 循环会索引到 nil 并抛错——那是逐帧回调里的必崩，连续 30 帧
        --之后整块面板会被熔断器停用。
        local n = q.n < POOL_CAP and q.n or POOL_CAP
        for i = 1, n do q[i].root:Hide() end
        q.n = 0
    end
    if self.imgs ~= nil then
        for _, im in ipairs(self.imgs) do
            if im ~= nil and im.Kill ~= nil then im:Kill() end
        end
    end
    self.imgs = {}
end

--记下这一轮建的图片，下次重建前销毁(替代原来的 KillAllChildren)
function IPDSTPanel:TrackImg(img)
    if img ~= nil then
        self.imgs = self.imgs or {}
        table.insert(self.imgs, img)
    end
    return img
end

function IPDSTPanel:TakeLine(font, size, shadow_on)
    self.pools = self.pools or {}
    local key = tostring(font) .. (shadow_on and "|s" or "|p")
    local q = self.pools[key]
    if q == nil then q = { n = 0 }; self.pools[key] = q end
    q.n = q.n + 1
    local e = q[q.n]
    if e == nil then
        e = {}
        if shadow_on then
            e.root = self.content:AddChild(Widget("ipdst_shadowed_text"))
            e.shadow = e.root:AddChild(Text(font, size))
            e.shadow:SetColour(0, 0, 0, 0.8)
            e.shadow:SetHAlign(ANCHOR_LEFT)
            e.shadow:SetVAlign(ANCHOR_MIDDLE)
            e.body = e.root:AddChild(Text(font, size))
        else
            e.root = self.content:AddChild(Text(font, size))
            e.body = e.root
        end
        e.body:SetHAlign(ANCHOR_LEFT)
        e.body:SetVAlign(ANCHOR_MIDDLE)
        e.size = size
        if q.n <= POOL_CAP then
            q[q.n] = e
        else
            --【超出上限的不留】不入队就没人再 Hide 它，会变成留在屏幕上的孤儿。
            --当场标记，用完这一轮由 CommitRows 之后的持有者销毁——这里直接
            --记进 imgs 那条"用完就销毁"的队列最省事(它只判 Kill 方法)。
            self:TrackImg(e.root)
        end
        self.created = (self.created or 0) + 1
    end
    if e.size ~= size then
        e.body:SetSize(size)
        if e.shadow ~= nil then e.shadow:SetSize(size) end
        e.size = size
        --区域宽度随字号变，缓存的串与宽度一并作废
        e.str, e.w = nil, nil
    end
    e.root:Show()
    return e
end

function IPDSTPanel:BuildRows(title, list, keys, sup_early, sup_late)
    local M = IPDST.Metrics()
    local soften = IPDST.Soften
    local textshadow = self.config.textshadow ~= false
    self:ResetContent()

    local rows = {}
    local function AddRow(widgets, w, h)
        table.insert(rows, { widgets = widgets, w = w, h = h })
    end

    --单行文本工厂：每段正文使用一份本体和一份同字体的右下阴影。本体仍是
    --唯一参与测宽的对象，因此阴影不会改变换行、对齐或面板尺寸。黑色阴影在
    --沙滩等浅色背景上形成清楚的边缘，在深色底板上则自然融入；无需检测地皮、
    --环境光或屏幕像素，也比四/八份文字组成的描边轻得多。配置关闭时直接
    --把本体挂到 content，不创建 holder 和阴影 Text，绘制开销也随之消失。
    --【文字没变就一个引擎调用都不做】重建很频繁(换目标、每秒刷新、动作文字变化)，
    --但两次重建之间通常只有一两行真的变了——倒计时动一个数字，其余逐字节相同。
    --SetString 会让引擎重排整段文字、重建顶点，中文还要走回退字体的字形图集，
    --这些都不在 os.clock 能量到的范围里。缓存住上次的串与算出来的宽度，
    --没变就直接返回，把一次重建的几十次跨引擎调用压到只剩真正变了的那几次。
    --【字号变了要作废】区域宽度随字号变，TakeLine 改 SetSize 时会清掉缓存。
    local function MakeLine(size, str, colour, font)
        local e = self:TakeLine(font or IPDST.BodyFont(), size, textshadow)
        if e.str ~= str then
            e.str = str
            if e.shadow ~= nil then e.shadow:SetString(str) end
            e.body:SetString(str)
            e.w = e.body:GetRegionSize()
        end
        if e.shadow ~= nil and e.offset ~= size then
            e.offset = size
            e.shadow:SetPosition(math.max(1, size * 0.06), -math.max(1, size * 0.06))
        end
        --颜色是 {r,g,b,a} 表或四个分量，逐分量比对比一次 SetColour 便宜
        local c1, c2, c3, c4 = colour, nil, nil, nil
        if type(colour) == "table" then c1, c2, c3, c4 = colour[1], colour[2], colour[3], colour[4] end
        if e.c1 ~= c1 or e.c2 ~= c2 or e.c3 ~= c3 or e.c4 ~= c4 then
            e.c1, e.c2, e.c3, e.c4 = c1, c2, c3, c4
            e.body:SetColour(colour)
        end
        return e.root, e.w
    end

    --发射一条"前缀+值"，值切行后逐行成row；lead_img 为词条首行图标
    local function EmitValue(prefix_str, prefix_col, value_str, value_col, indent, lead_img)
        local dx0 = indent or 0
        local widgets = {}
        local row_w = dx0
        if lead_img ~= nil then
            lead_img.dx = dx0
            table.insert(widgets, lead_img)
            row_w = dx0 + lead_img.size + M.icongap
        end
        if prefix_str ~= nil and prefix_str ~= "" then
            local base = row_w
            local p, pw = MakeLine(M.fontsize, prefix_str, prefix_col)
            table.insert(widgets, { ui = p, dx = base, w = pw })
            --值紧随标签；换行续行与首行值同起点(row_w 贯穿本条全部行)
            row_w = base + pw + M.fontsize * 0.15
        end
        local lines = IPDST.WrapText(value_str, (self.config.maxwchars or 26) - row_w / M.fontsize)
        local maxl = M.maxlines
        if #lines > maxl then
            for i = #lines, maxl + 1, -1 do table.remove(lines, i) end
            lines[maxl] = lines[maxl] .. "…"
        end
        if #lines == 0 then
            if #widgets > 0 then AddRow(widgets, row_w, M.advance) end
            return
        end
        for i, line in ipairs(lines) do
            local v, vw = MakeLine(M.fontsize, line, value_col)
            if i == 1 then
                table.insert(widgets, { ui = v, dx = row_w, w = vw })
                AddRow(widgets, row_w + vw, M.advance)
            else
                AddRow({ { ui = v, dx = row_w, w = vw } }, row_w + vw, M.advance)
            end
        end
    end

    ----------------------------------------------------------------
    -- 附魔行（只剩它独有的那些：词条/强化/宝石/套装/等级/归属/特殊）
    ----------------------------------------------------------------
    --附魔石的品级：本帧目标是石头才查(一次)，随后钉在效果那一行前面。
    --查不到(没装附魔/它改了配置路径/词条 id 不在表里)就什么都不加，不猜。
    local stone_tier = nil
    do
        local sid = StoneEffectId(self.last_target)
        if sid ~= nil then stone_tier = BuffTier(sid) end
    end

    local function EmitKey(key)
        local entry = list ~= nil and list[key] or nil
        if type(entry) ~= "table" then return end
        --【关键】附魔服务端只发 bool+str；标签与配色从其客户端枚举表补齐
        local label = HH_LABELS[key]
        local prefix_str = tostring(entry.name or (label and label.name) or "")
        local value_str = tostring(entry.str or "")
        --【v1.8.0 改】认得出的键一律用本模组的语义色，两档都用。
        --以前只有护眼档改判，默认档"沿用附魔自己的配色方向"——查过它的
        --枚举表(hh_hoverer.lua)才发现所谓方向就是：我们保留的那十几个键里
        --十五个是同一个橙 {255,102,0}，其余是黄/红/白/绿各一两个。
        --照着它走的结果是默认档下整个附魔区一片橙，既跟本模组的分组语义
        --对不上，也让"换配色档"在这半张面板上完全没反应。
        --未知键(它日后新增的行)仍退回它自己的 str_color 驯化，不猜语义。
        local ke = KEY[key]
        if ke == nil and entry.ipdst_group ~= nil then
            ke = { entry.ipdst_group, entry.ipdst_sem or "magic" }
        end
        local value_col
        if ke ~= nil then
            value_col = IPDST.Sem(ke[2])
        else
            value_col = soften(entry.str_color or (label and label.str_color) or nil)
        end

        --附魔石：效果那一行(附魔写进 hh_32_hh_gem，标签"宝石:")之上补一行品级。
        --【为什么钉在它前面而不是单独一处】品级是这块石头的定语，与效果分开
        --摆读的人要自己配对；紧贴着放，"什么品级的什么效果"一眼读完。
        --【颜色】与装备上的词条子行同一套品级色(IPDST.GRADES)，同屏时
        --"石头的极品"与"装备上的极品"是同一个颜色，不用重新学一遍。
        if stone_tier ~= nil and (key == "hh_32_hh_gem" or entry.ipdst_stone) then
            local gcol, gname = IPDST.GradeColor(stone_tier)
            EmitValue(_L"品质:", IPDST.Chrome("PREFIX"), gname, gcol, 0)
        end

        local has_prefix = prefix_str ~= "" and prefix_str:gsub("%s", "") ~= ""
        if value_str ~= "" or has_prefix then
            EmitValue(has_prefix and prefix_str or nil, IPDST.Chrome("PREFIX"),
                value_str, value_col, 0)
        end
        --词条子行(child_ui)：图标 + 描述
        if type(entry.child_ui) == "table" then
            for _, cv in ipairs(entry.child_ui) do
                if type(cv) == "table" then
                    local lead = nil
                    if cv.xml and cv.tex then
                        local ok, img = pcall(function()
                            return self:TrackImg(self.content:AddChild(Image(cv.xml, cv.tex)))
                        end)
                        if ok and img then
                            img:SetSize(M.iconsize, M.iconsize)
                            img:SetClickable(false)
                            lead = { ui = img, is_image = true, size = M.iconsize }
                        end
                    end
                    --词条子行按品级取色，两档都取——只是各用各的那一列。
                    --【v1.8.0 改】以前只有护眼档查品级，默认档走 soften(desc_color)，
                    --理由是"沿用附魔自己的配色方向"。这个前提是错的：附魔的 89 条
                    --词条、28 颗宝石没有一条定义 desc_color，全吃 hh_equip.lua:911
                    --的缺省红，"它自己的方向"其实是一片同色，零信息量。
                    --现在两档都按品级上色，desc_color 只在查不到品级时兜底
                    --(宝石不在词条表里，走的就是这条路，仍是它自己的品红)。
                    local tier = cv.ipdst_tier or BuffTier(cv.name)
                    local cvcol = tier ~= nil and IPDST.GradeColor(tier)
                        or soften(cv.desc_color)
                    local desc = cv.desc ~= nil and tostring(cv.desc) or ""
                    if desc ~= "" or lead ~= nil then
                        --词条统一文字列：无图标时也预留图标位，
                        --有无图标的词条行及其换行续行全部同列
                        local indent = lead ~= nil and M.childindent
                            or (M.childindent + M.iconsize + M.icongap)
                        EmitValue(nil, nil, desc, cvcol, indent, lead)
                    end
                end
            end
        end
    end

    --补充信息行。name=="" 的行是"值本身已是完整一句"的无前缀行(可扩容、睡眠中、
    --可种植海芽……见 ipdst_entityinfo.lua add 前的【行的两种形式】)，它们与带前缀的
    --行是同一级的条目，必须同一列起笔——早先这里给空名行缩了半个字，那是把它当
    --"续行"的遗留；现在没有任何产出点用空名表示续行，缩进只会让整栏参差不齐。
    local function EmitExtra(extra)
        if extra.name ~= "" then
            EmitValue(extra.name, IPDST.Chrome("PREFIX"), extra.str, extra.color, 0)
        else
            EmitValue(nil, nil, extra.str, extra.color, 0)
        end
    end

    ----------------------------------------------------------------
    -- 组装：标题 → 补充行 → 附魔词条 → 末尾补充行(代码/GUID)
    -- 认知顺序：先"这是什么/什么数值"，再"被强化成什么样"。
    ----------------------------------------------------------------
    --标题行 = [左键动词 ]名字。动词与名字同字号、不同颜色，中间留 0.3 字号——
    --原版悬停文字"采集 浆果丛"的两段在这里各归各位，名字仍是金色主角。
    --【多行名字】有些模组把状态拼进显示名里，用换行隔开(雪见茶屋
    --"雪见茶屋\n状态：…\n食材储备：…"、雪见的剑"「渊」\n- 攻击伤害 +10% -")。
    --整串塞进一个 Text 会画成多行，可这一行只占 title_adv 一行的高度，多出来的
    --几行就压在下面的动作行和正文上。所以标题只取第一行；其余各行照原样、
    --按原顺序紧接着各占一行(正文字号、标题色，表明它们是名字的一部分)，
    --一个字都不丢。title 本身不改——迟到应答校验拿它比对 hh_01_name。
    local title_extra = nil
    do
        local s = tostring(title)
        if string.find(s, "[\r\n]") ~= nil then
            local first = true
            for line in string.gmatch(s .. "\n", "([^\r\n]*)[\r\n]+") do
                if first then
                    first = false
                    title = line
                elseif line ~= "" then
                    title_extra = title_extra or {}
                    table.insert(title_extra, line)
                end
            end
            --名字以换行开头时首行是空的，拿下一行当标题
            if title == "" and title_extra ~= nil then
                title = table.remove(title_extra, 1)
                if #title_extra == 0 then title_extra = nil end
            end
        end
    end
    do
        local widgets, x = {}, 0
        if self.action_lmb ~= nil and self.last_target ~= nil then
            local at, aw = MakeLine(M.title_fs, self.action_lmb, IPDST.Chrome("ACTION"), IPDST.TitleFont())
            table.insert(widgets, { ui = at, dx = 0, w = aw })
            x = aw + M.fontsize * 0.3
        end
        local tt, tw = MakeLine(M.title_fs, title, IPDST.Chrome("TITLE"), IPDST.TitleFont())
        table.insert(widgets, { ui = tt, dx = x, w = tw })
        AddRow(widgets, x + tw, M.title_adv)
        if title_extra ~= nil then
            for _, line in ipairs(title_extra) do
                EmitValue(nil, nil, line, IPDST.Chrome("TITLE"), 0)
            end
        end
        --【名字字符串没变、看着却变了 → 怀疑是量不到宽度】日志已经证实
        --同一个目标的标题串从头到尾一个字都没改，那玩家看到的"先显示一半、
        --再显示全"就只能出在排版上。Text:GetRegionSize 对**刚建出来或刚
        --SetString 过**的控件有可能这一帧还量不出来(引擎的文字排版晚一拍)，
        --量成 0 的话整块面板会按 0 宽度算，下一帧量准了再撑开。
        --这里把每次重建的标题串、量到的宽度、动词一起记下来，对照就知道了。
        if self.config.debuglog then
            local key = tostring(title) .. "|" .. tostring(self.action_lmb)
            if self.dbg_title ~= key or self.dbg_tw ~= tw then
                self.dbg_title, self.dbg_tw = key, tw
                print(string.format(_L"[IPDST诊断] 标题: [%s] 动词=[%s] 量得宽度=%s 字号=%s",
                    tostring(title), tostring(self.action_lmb),
                    tostring(tw), tostring(M.title_fs)))
            end
        end
    end
    --右键动作(或物品栏提示的各行)：紧贴标题，正文字号，与动词同色。
    if self.action_rmb ~= nil and self.last_target ~= nil then
        for _, line in ipairs(self.action_rmb) do
            EmitValue(nil, nil, line, IPDST.Chrome("ACTION"), 0)
        end
    end

    local SECTION_GAP = M.advance * 0.45
    for _, e in ipairs(sup_early) do EmitExtra(e) end
    if #keys > 0 then
        if #rows > 0 then AddRow({}, 0, SECTION_GAP) end
        for _, key in ipairs(keys) do EmitKey(key) end
    elseif stone_tier ~= nil and IPDST.GroupVisible("enchant") then
        --后备路径(覆盖关掉，或附魔这一帧没有应答)：效果那一行不会出现，
        --但品级是本模组自己从 net 变量查来的，与附魔答不答话无关——单独成行。
        --这样"关掉覆盖"的用户看自己的面板，同样知道手里这块石头是什么货色。
        if #rows > 0 then AddRow({}, 0, SECTION_GAP) end
        local gcol, gname = IPDST.GradeColor(stone_tier)
        EmitValue(_L"品质:", IPDST.Chrome("PREFIX"), gname, gcol, 0)
    end
    if #sup_late > 0 then
        if #rows > 0 then AddRow({}, 0, SECTION_GAP) end
        for _, e in ipairs(sup_late) do EmitExtra(e) end
    end

    return rows, M
end

----------------------------------------------------------------
-- 收集本目标的全部行：客户端补充层 + 服务端实体行，分成 early/late 两段
----------------------------------------------------------------
function IPDSTPanel:CollectSupRows(target, ent)
    local early, late = {}, {}
    for _, e in ipairs(SUP.Build(target)) do
        table.insert(e.late and late or early, e)
    end
    for _, e in ipairs(self.client_rows or {}) do
        table.insert(e.late and late or early, e)
    end
    if ent ~= nil then
        for _, e in ipairs(SUP.DecodeRows(ent.r)) do
            table.insert(e.late and late or early, e)
        end
    end
    --描述提到最前，"标签:"总览钉到最末尾(紧挨附魔词条之前)，其余保持原序
    return SortRows(early), SortRows(late)
end

----------------------------------------------------------------
-- 附魔词条行：从 hh_hoverer_list 里挑出仍归它管的键并排序
----------------------------------------------------------------
local function EnchantKeys(list)
    local keys = {}
    if type(list) ~= "table" then return keys end
    for k, v in pairs(list) do
        --新协议转出来的行自带分组(ipdst_group)，按分组开关判；旧协议照旧按键名判
        local visible
        if type(v) == "table" and v.ipdst_group ~= nil then
            visible = IPDST.GroupVisible(v.ipdst_group)
        else
            visible = IsKeyVisible(k)
        end
        if type(v) == "table" and v.bool == true and visible
            and k ~= "hh_01_name" then
            table.insert(keys, k)
        end
    end
    --异常行垫底(出问题时它在最后一行最好找)，其余按键名定序
    table.sort(keys, function(a, b)
        local ra = a == "hh_99_exception" and 1 or 0
        local rb = b == "hh_99_exception" and 1 or 0
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    return keys
end

----------------------------------------------------------------
-- 【附魔 v3.3 起的新协议】hh_hoverer_list 不再是 { hh_32_hh_equip = {bool,str,...} }
-- 这种按键名的表，而是按显示顺序排的数组 { {str = "富文本"}, ... }，名字也不再
-- 回传(hh_rpc.lua:1576-1614 → getAllItemInfoV2；客户端 hh_hoverer.lua:281-300)。
-- 每行的富文本由它的语言表 HH_LANGUAGE.hoverer 套模板生成(hh_language.lua:195)：
--   #文字:颜色:字号    @图片键:颜色:宽:高    <%>当前:最大:前景:背景:宽:高
-- 一行的第一段文字就是标签("附魔 "、"血量 "…)；颜色写 hide 表示"续行，不重复
-- 标签"(handleSpecialStr，hh_rpc.lua:780-797)。
--
-- 这里把它翻回旧的键名结构，后面的 BuildRows/EmitKey 不用跟着改：
--   · 按标签认模板。标签直接从它的语言表现取(换语言/改文案自动跟上)，
--     取不到才用内嵌的中文副本。
--   · 常规信息(血量/伤害/食用/护甲…)仍由本模组自采，这些模板的行整行丢掉，
--     理由同 SUPERSEDED；认不出的标签一律保留，宁可多一行也不静默丢信息。
--   · 续行(标签 hide)与宝石行(以 @ 开头)挂到上一条下面，当词条子行显示。
--   · 词条的品级藏在续行的颜色里：GetBuffDebugListV2(hh_equip.lua:944-976)
--     按 can_add→""、only_compound→red、非 is_special→orange、其余→yellow 上色。
----------------------------------------------------------------
--这些模板对应的信息本模组自己算(与 SUPERSEDED 同理)，整行不要
local V2_OWN = {
    name = true, desc = true, health = true, hunger = true, combat = true, weapon = true,
    planardamage = true, edible = true, edible_temperature = true, edible_spice = true,
    food_tag = true, armor = true, finiteuses = true, fueled = true, tool = true,
    stackable = true, container = true, container_items = true, perishable = true,
    unwrappable = true, stewer = true, growable = true, pickable = true, pickable_count = true,
    insulator_warm = true, insulator_cool = true, fishable = true, follower = true,
    equippable_speed = true, tradable = true, childspawner = true, domesticatable = true,
    dryer = true, farmplantstress = true, cookable = true, locomotor = true,
    planarentity = true, sanityaura = true, cooldown = true, planardefense = true,
    waterproofer = true, oar = true, fertilizer = true, healer = true, temperature = true,
    hunger_slow = true, saddler_speed = true, saddler_damage = true, repairer = true,
    friendlevels = true, debug_prefab = true,
}
local V2_DEBUG = { hh_tag = true, debug_path = true, debug_idle = true }
--语言表取不到时的内嵌副本(hh_language.lua:195-271 的中文标签)
local V2_FALLBACK = {
    ["描述"] = "own", ["血量"] = "own", ["饥饿"] = "own", ["伤害"] = "own", ["武器"] = "own",
    ["食用"] = "own", ["温度"] = "own", ["增益"] = "own", ["标签"] = "own", ["护甲"] = "own",
    ["耐久"] = "own", ["燃料"] = "own", ["工具"] = "own", ["堆叠"] = "own", ["容器"] = "own",
    ["物品"] = "own", ["距离腐烂"] = "own", ["包裹"] = "own", ["烹饪"] = "own", ["阶段"] = "own",
    ["成熟"] = "own", ["采摘次数"] = "own", ["保暖"] = "own", ["隔热"] = "own", ["可钓"] = "own",
    ["主人"] = "own", ["移速"] = "own", ["价值"] = "own", ["生物"] = "own", ["驯服"] = "own",
    ["晾干"] = "own", ["作物"] = "own", ["火烤"] = "own", ["位面伤害"] = "own",
    ["位面防御"] = "own", ["理智光环"] = "own", ["冷却"] = "own", ["防水"] = "own",
    ["动力"] = "own", ["治疗"] = "own", ["饥饿减缓"] = "own", ["修理"] = "own",
    ["好感度"] = "own", ["代码"] = "own",
    ["附魔标签"] = "debug", ["路径"] = "debug", ["动画"] = "debug",
    ["异常"] = "exception",
}
local V2_TIER = { [""] = "common", red = "rare", orange = "good", yellow = "special" }

local function Trim(s)
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    return s
end

--标签 → 类别(own/debug/exception/enchant)；另返回"装备词条"那一行的标签，
--只有它的续行颜色代表品级。结果缓存，失败也只试一次。
--【第一段里就有占位符的模板】例如施肥"#催长剂 {{data_one}}/堆肥…"，整段文字
--每次都不一样，只能按占位符之前的字面前缀认(v2_prefixes)。前缀太短(如
--"#{{data_str}}" 的空前缀)认不出东西，不收。
local v2_labels, v2_effect_label, v2_prefixes = nil, nil, nil
local function V2Labels()
    if v2_labels ~= nil then return v2_labels, v2_effect_label, v2_prefixes end
    local labels, prefixes = {}, {}
    local ok, lang = pcall(require, "enums/hh_language")
    local tpl = ok and type(lang) == "table" and type(lang.hoverer) == "table" and lang.hoverer or nil
    if tpl ~= nil then
        for id, s in pairs(tpl) do
            local lb = type(s) == "string" and string.match(s, "^#([^:#@<]*)") or nil
            if lb ~= nil then
                local cls = id == "exception" and "exception"
                    or V2_DEBUG[id] and "debug"
                    or V2_OWN[id] and "own" or "enchant"
                local brace = string.find(lb, "{{", 1, true)
                if brace == nil then
                    lb = Trim(lb)
                    if lb ~= "" then
                        --同一标签对应多个模板时，只要有一个不归本模组管就保留
                        if labels[lb] == nil or labels[lb] == "own" then labels[lb] = cls end
                        if id == "equip_effect" then v2_effect_label = lb end
                    end
                else
                    local pre = Trim(string.sub(lb, 1, brace - 1))
                    if #pre >= 3 then table.insert(prefixes, { pre = pre, cls = cls }) end
                end
            end
        end
    end
    if next(labels) == nil then
        labels = V2_FALLBACK
        prefixes = { { pre = "催长剂", cls = "own" } }
    end
    v2_labels, v2_prefixes = labels, prefixes
    v2_effect_label = v2_effect_label or "附魔"
    return v2_labels, v2_effect_label, v2_prefixes
end

--按它的富文本语法切段(hh_utils.lua:1816-1906 的 FindNextMark/RICH_PARSERS)。
--正文里的 : # @ 已被它的 cleanRichText 换成全角，按半角切不会切坏。
local V2_MARKS = { "<%>", "#", "@" }
local function V2Segments(s)
    local segs, pos, len = {}, 1, #s
    local function NextMark(p)
        local bm, bp = nil, nil
        for _, m in ipairs(V2_MARKS) do
            local q = string.find(s, m, p, true)
            if q ~= nil and (bp == nil or q < bp or (q == bp and #m > #bm)) then bm, bp = m, q end
        end
        return bm, bp
    end
    while pos <= len do
        local m, mp = NextMark(pos)
        local te = mp ~= nil and mp - 1 or len
        if te >= pos then table.insert(segs, { t = "text", s = string.sub(s, pos, te), col = "" }) end
        if m == nil then break end
        local _, np = NextMark(mp + #m)
        local de = np ~= nil and np - 1 or len
        local parts = {}
        for piece in string.gmatch(string.sub(s, mp + #m, de) .. ":", "(.-):") do
            table.insert(parts, piece)
        end
        if m == "#" then
            table.insert(segs, { t = "text", s = parts[1] or "", col = parts[2] or "" })
        elseif m == "@" then
            table.insert(segs, { t = "img", key = parts[1] or "" })
        else
            table.insert(segs, { t = "bar", v = parts[1] or "", m = parts[2] or "" })
        end
        pos = de + 1
    end
    return segs
end

local function V2Image(key)
    local c = TUNING.HH_OVO_CONFIG
    local t = type(c) == "table" and c.UI_IMAGE or nil
    local r = type(t) == "table" and t[key] or nil
    if type(r) == "table" and type(r[1]) == "string" and type(r[2]) == "string" then
        return r[1], r[2]
    end
    return nil, nil
end

--新协议数组 → 旧的键名结构。is_stone：目标是附魔石(它的"附魔"续行是效果描述，
--颜色是固定的橙，不代表品级)。
local function ConvertV2(raw, is_stone)
    local labels, effect_label, prefixes = V2Labels()
    local out, last, n = {}, nil, 0
    local stone_marked = false
    for _, item in ipairs(raw) do
        local s = type(item) == "table" and item.str ~= nil and tostring(item.str) or ""
        local segs = s ~= "" and V2Segments(s) or {}
        local first = segs[1]
        local label, hidden, cls, vstart = nil, false, "enchant", 1
        if first ~= nil and first.t == "text" then
            local lb = Trim(first.s)
            if labels[lb] ~= nil then
                label, cls, vstart = lb, labels[lb], 2
                hidden = first.col == "hide"
            else
                for _, p in ipairs(prefixes) do
                    if string.sub(lb, 1, #p.pre) == p.pre then cls = p.cls break end
                end
            end
        end
        if #segs == 0 then
            --空行：什么都不做
        elseif cls == "own" then
            last = nil      --被压掉那条的续行也一并不要
        else
            local parts, img, vcol = {}, nil, nil
            for i = vstart, #segs do
                local g = segs[i]
                if g.t == "text" then
                    if g.col ~= "hide" then
                        table.insert(parts, g.s)
                        if vcol == nil then vcol = g.col end
                    end
                elseif g.t == "bar" then
                    table.insert(parts, g.v .. "/" .. g.m)
                elseif img == nil then
                    img = g.key
                end
            end
            local value = Trim(table.concat(parts))
            if last ~= nil and (hidden or (img ~= nil and label == nil)) then
                local cv = { desc = value, desc_color = "magic" }
                if img ~= nil then cv.xml, cv.tex = V2Image(img) end
                if not is_stone and hidden and label == effect_label and vcol ~= nil then
                    cv.ipdst_tier = V2_TIER[vcol]
                end
                last.child_ui = last.child_ui or {}
                table.insert(last.child_ui, cv)
            else
                n = n + 1
                local key = cls == "exception" and "hh_99_exception" or string.format("hh_v2_%03d", n)
                local e = { bool = true, name = label ~= nil and (label .. ":") or "", str = value }
                if cls ~= "exception" then
                    e.ipdst_group = cls == "debug" and "debug" or "enchant"
                    e.ipdst_sem = cls == "debug" and "neutral" or "magic"
                end
                --附魔石的品级钉在它的效果行(第一条"附魔"行)之前，见 EmitKey
                if is_stone and not stone_marked and label == effect_label then
                    e.ipdst_stone = true
                    stone_marked = true
                end
                out[key] = e
                last = e
            end
        end
    end
    return out
end

----------------------------------------------------------------
-- 由 ThePlayer.hh_hoverer_list 重建面板内容（接管【附魔-强化】时）
----------------------------------------------------------------
function IPDSTPanel:Rebuild()
    --后备目标(切斯特等)：附魔数据要么不存在要么是上个目标的残留，一律忽略
    if self.fallback_active then
        return
    end
    local list = self.owner and self.owner.hh_hoverer_list
    if type(list) ~= "table" then
        return
    end
    --新协议(数组、不回传名字)：先翻回键名结构，同一份原始数据只翻一次，
    --保证 list 引用不变时下面的去重照常短路。
    --【迟到应答】新协议没有 hh_01_name 可以对名字，只能看"换目标之后有没有
    --新应答到过"：没到过的话手里这份必然是上一个目标的，先不用(超时会走后备)。
    if list.hh_01_name == nil then
        if (self.hh_arrivals or 0) <= (self.hh_gate or 0) then
            return
        end
        local tgt = self.last_target
        local is_stone = tgt ~= nil and tgt.prefab == "hh_effect_stone"
        if self.v2_src ~= list or self.v2_stone ~= is_stone then
            self.v2_src, self.v2_stone = list, is_stone
            self.v2_out = ConvertV2(list, is_stone)
        end
        list = self.v2_out
    end
    --本模组实体补充行(GUID校验归属)。必须与附魔数据一同参与
    --"是否需要重建"的判定：附魔对静态目标(草/冰箱/池塘)永远应答
    --"未变化"，若只按附魔引用短路，迟到的补充行将永无上屏机会
    --(v0.20.2 修复——燃料值/保鲜/鱼群在游戏里不显示的根因)
    local ent = self:GetEntRows()
    local entref = ent or false
    --附魔数据与补充行引用都未变 → 跳过重建
    local clientref = self.client_rows or false
    if list == self.built_ref and entref == self.built_entref
        and clientref == self.built_clientref
        and self.action_key == self.built_actkey then
        if self.last_target ~= nil and not self.shown then
            self:ShowOnTop()
        end
        return
    end
    if self.last_target == nil then
        return  --鼠标已离开目标：忽略迟到的数据
    end
    --同一份失配数据对同一目标只判一次(GetTargetName 内含 pcall 与字符串
    --拼接，失配窗口内每帧重算是纯浪费)
    if list == self.mismatch_list and self.last_target == self.mismatch_tgt then
        return
    end
    --迟到应答归属校验：附魔协议不带GUID回显，但 hh_01_name 是我们发起
    --请求时传入、被服务端原样回发的(hh_rpc.lua:722)。与当前目标名不符
    --即上一个目标的迟到数据——丢弃，等待本目标的应答(下个刷新周期必到)。
    --同名实体(两丛浆果)误放行无害：数据本就几乎相同。
    local title = self:GetTargetName(self.last_target)
    local nm = list.hh_01_name
    if nm ~= nil and nm.str ~= nil and tostring(nm.str) ~= title then
        self.mismatch_list = list
        self.mismatch_tgt = self.last_target
        return
    end
    self.built_ref = list
    self.built_entref = entref
    self.built_clientref = clientref
    self.built_actkey = self.action_key
    if self.config.debuglog then
        print(string.format(_L"[IPDST诊断] 面板: 重建 目标=%s 补充行=%s",
            tostring(self.last_target and self.last_target.prefab),
            ent ~= nil and tostring(#(ent.r or {})) .. _L"条" or _L"无"))
    end

    local early, late = self:CollectSupRows(self.last_target, ent)
    local rows, M = self:BuildRows(title, list, EnchantKeys(list), early, late)
    --BuildRows 内部会清空内容(ResetContent)，图标必须在它之后建
    local item_icon, icon_w = self:BuildItemIcon(M)
    self:CommitRows(rows, M, item_icon, icon_w)
end


----------------------------------------------------------------
-- 布局提交：第二遍排版 + 底板尺寸 + 定位显示（物品/世界面板共用）
----------------------------------------------------------------
--物品图标(右上角)。数据来自 inventoryitem 的 replica，客户端本来就读得到，
--与走不走【附魔-强化】无关，所以两条渲染路径都要建。
--【曾经的 bug】这段原先内联在 Rebuild 里，而 RebuildFallback 一直传的是
--(nil, 0)。v1.0.3 之后"没装附魔/关掉替代"的目标全部改走后备路径，
--于是图标开关明明开着却永远不出图——必须抽成共用函数，不能只挂一条路径上。
function IPDSTPanel:BuildItemIcon(M)
    local target = self.last_target
    if self.config.itemicon == false
        or target == nil or target.IsValid == nil or not target:IsValid()
        or target.replica == nil or target.replica.inventoryitem == nil then
        return nil, 0
    end
    local inv = target.replica.inventoryitem
    local oka, atlas = pcall(inv.GetAtlas, inv)
    local okt, tex = pcall(inv.GetImage, inv)
    if not (oka and okt) or atlas == nil or tex == nil then
        return nil, 0
    end
    --贴图缺失时 Image 构造会抛错，别让整块面板跟着挂掉
    local function MakeImage(a, t)
        local okimg, img = pcall(function()
            return self:TrackImg(self.content:AddChild(Image(a, t)))
        end)
        if not okimg or img == nil then return nil end
        img:SetSize(M.itemicon, M.itemicon)
        img:SetClickable(false)
        return img
    end
    --【调味料理是两层图】沃利调味后的料理，GetImage 拿到的只是那一撇
    --调料装饰(spice_xxx_over.tex)，真正的食物底图挂在 inst.inv_image_bg
    --(preparedfoods.lua:56，客户端同样有)。游戏自己的物品栏格子就是
    --底图+装饰两层叠的(itemtile.lua:152-159)，这里照做：先画底图，
    --再把装饰叠上去；没有 inv_image_bg 的普通物品仍是一层。
    local img = nil
    local bg = target.inv_image_bg
    if type(bg) == "table" and bg.image ~= nil then
        --atlas 回退与官方一致(itemtile.lua:153)：优先 bg 自带，否则按图名
        --反查图集。回退到"调料装饰层的 atlas"是错的——模组料理的底图与
        --装饰常分属不同图集，传错图集不抛错、底图直接空白。
        local bg_atlas = bg.atlas
        if bg_atlas == nil and GetInventoryItemAtlas ~= nil then
            local okga, ga = pcall(GetInventoryItemAtlas, bg.image)
            if okga then bg_atlas = ga end
        end
        img = MakeImage(bg_atlas or atlas, bg.image)
    end
    local over = MakeImage(atlas, tex)
    if img == nil then
        img = over          --底图建失败(或无底图)：退回单层
    elseif over ~= nil then
        img.ipdst_overlay = over  --随主图一起定位(见 CommitRows)
    end
    if img == nil then
        return nil, 0
    end
    return img, M.itemicon + M.iconpad
end

function IPDSTPanel:CommitRows(rows, M, item_icon, icon_w)
    ----------------------------------------------------------------
    -- 第二遍：布局。内容区左上角为 (-W/2, H/2)，行自上而下
    -- 每个元素在自己的行槽内垂直居中(DYC 的 -lineHeight*0.5 同理)
    ----------------------------------------------------------------
    local W, H = 0, 0
    for _, row in ipairs(rows) do
        W = math.max(W, row.w)
        H = H + row.h
    end
    W = math.max(W + icon_w, M.fontsize * 4)
    H = math.max(H, M.advance)

    --像素对齐用的缩放系数(见 ipdst_style 的 IPDST.SnapTo)。取不到就按 1 处理，
    --退化成整数本地单位吸附，不会更糟。
    local sc = self.GetScale ~= nil and self:GetScale() or nil
    local snapx = (sc ~= nil and type(sc.x) == "number" and sc.x > 0) and sc.x or 1
    local snapy = (sc ~= nil and type(sc.y) == "number" and sc.y > 0) and sc.y or 1
    local snap = IPDST.SnapTo
    --四边内边距不对称(边块自带的内部色上 10 下 0、左 2 右 3 已从对应边扣掉)，
    --内容要从中心块的几何中心挪到视觉中心；偏移同样落在像素栅格上，
    --否则前面逐行吸附出来的整数位置会被它整体推回半个像素。
    if self.content ~= nil then
        self.content:SetPosition(snap((M.pad_l - M.pad_r) / 2, snapx),
                                 snap((M.pad_b - M.pad_t) / 2, snapy))
    end

    local y = H / 2
    for _, row in ipairs(rows) do
        local cy = snap(y - row.h / 2, snapy)
        for _, item in ipairs(row.widgets) do
            local dx = item.dx or 0
            if item.is_image then
                item.ui:SetPosition(snap(-W / 2 + dx + item.size / 2, snapx), cy)
            else
                --宽度在 MakeLine 时已量过随行携带；标题行等未带宽度的才现量
                local w = item.w or item.ui:GetRegionSize()
                item.ui:SetPosition(snap(-W / 2 + dx + w / 2, snapx), cy)
            end
        end
        y = y - row.h
    end

    if item_icon ~= nil then
        item_icon:SetPosition(W / 2 - M.itemicon / 2, H / 2 - M.itemicon / 2)
        --调味装饰层与底图同位置同大小(两层叠出完整图标)
        if item_icon.ipdst_overlay ~= nil then
            item_icon.ipdst_overlay:SetPosition(W / 2 - M.itemicon / 2, H / 2 - M.itemicon / 2)
        end
    end

    self.content_w = W + M.pad_l + M.pad_r
    self.content_h = H + M.pad_t + M.pad_b
    self.bg:SetSize(self.content_w, self.content_h)
    self.bg:SetTint(1, 1, 1, self.config.opacity or 0.8)
    if self.plain and self.bg.elements ~= nil then
        for _, e in ipairs(self.bg.elements) do
            if e ~= nil then e:Hide() end
        end
    end

    self:Reposition()
    self:ShowOnTop()
end

----------------------------------------------------------------
-- 后备面板：没装【附魔-强化】、关掉覆盖、或它拒答的目标
-- (新版切斯特/哈奇/宠物等 NOBLOCK 生物，hh_rpc.lua:716)。
-- 与主面板走同一个 BuildRows，区别只是没有附魔词条那一段。
----------------------------------------------------------------
function IPDSTPanel:RebuildFallback()
    local target = self.last_target
    if target == nil then
        return
    end
    --服务端实体行(归属校验；未到货或错目标视为无)
    local ent = self:GetEntRows()
    --数据引用未变且已显示 → 跳过重建(与 Rebuild 的 built_ref 同思路)
    local clientref = self.client_rows or false
    if self.shown and self.built_entref == (ent or false)
        and self.built_clientref == clientref
        and self.built_actkey == self.action_key then
        return
    end
    self.built_entref = ent or false
    self.built_clientref = clientref
    self.built_actkey = self.action_key

    --【首帧与补帧的耗时】这条路(没装附魔的玩家走的就是它)此前一行诊断都没有，
    --于是"面板多久才出现"、"服务端行多久才补上"在日志里完全是个盲区——只能看到
    --网络往返，看不到玩家眼睛里的那段。这里按目标各打两行：
    --  首帧 = 从悬停到面板第一次上屏(纯客户端，不等网络)
    --  补帧 = 从悬停到服务端行并进来(之后才是完整内容)
    --只在开了诊断日志时打，且每个目标各一次，不会刷屏。
    if self.config.debuglog then
        local dt = (GetTime() - (self.hover_since or GetTime())) * 1000
        if not self.logged_first then
            self.logged_first = true
            print(string.format(_L"[IPDST诊断] 面板: %s 首帧 %.0f毫秒(客户端行%d)",
                tostring(target.prefab), dt, #(self.client_rows or {})))
        elseif ent ~= nil and not self.logged_ent then
            self.logged_ent = true
            print(string.format(_L"[IPDST诊断] 面板: %s 服务端行补上 %.0f毫秒(共%d行)",
                tostring(target.prefab), dt, #(ent.r or {})))
        end
    end

    local early, late = self:CollectSupRows(target, ent)
    local rows, M = self:BuildRows(self:GetTargetName(target), nil, {}, early, late)
    --BuildRows 内部会清空内容(ResetContent)，图标必须在它之后建
    local item_icon, icon_w = self:BuildItemIcon(M)
    self:CommitRows(rows, M, item_icon, icon_w)
end

----------------------------------------------------------------
-- 世界信息面板：悬停 HUD 时钟轮盘时显示(DYC 的 "clock" 归属同款)
-- 标题为当前天数，内容来自 SUP.BuildWorld
----------------------------------------------------------------
function IPDSTPanel:UpdateWorldPanel()
    local now = GetTime()
    self.last_target = nil
    self.built_ref = nil
    self.fallback_active = false

    --只节流网络请求，不节流数据上屏。旧实现把整个函数每0.5秒才放行一次，
    --服务端即使已经回包，也要等下一窗口才能重建，造成肉眼可见的悬停延迟。
    --现在回包改变表引用后下一帧立即重建；采集/RPC频率仍不超过每0.5秒一次。
    if self.world_last_request == nil or now - self.world_last_request >= 0.5 then
        self.world_last_request = now
        local rpc = self.world_rpc
        if rpc ~= nil then SendModRPCToServer(rpc) end
    end

    --标题：第X天
    local day = TheWorld ~= nil and TheWorld.state ~= nil and TheWorld.state.cycles or nil
    local title = day ~= nil and string.format(_L"第%d天", math.floor(day) + 1) or _L"世界"

    --世界数据引用+标题未变 → 不重建(应答端同 payload 保持旧表引用)
    local wref = self.owner ~= nil and self.owner.ipdst_world_rows or false
    if self.shown and wref == self.built_worldref and title == self.built_worldtitle then
        self:Reposition()
        return
    end
    self.built_worldref = wref
    self.built_worldtitle = title

    local rows, M = self:BuildRows(title, nil, {}, SortRows(SUP.BuildWorld()), {})
    self:CommitRows(rows, M, nil, 0)
end

----------------------------------------------------------------
-- 边块缩放(精致花纹)
--
-- 原版 NineSlice 的八个边块按 elements 顺序是：
--   左上 上 右上 / 左 右 / 左下 下 右下
-- 每个边块的注册点都在"贴着中心块的那条边/那个角"上(nineslice.lua 的
-- OPPOSITEALIGN)，而 Widget 的缩放以位置点为中心——所以直接缩放边块，
-- 它们会朝中心块收拢、始终贴合，不用另算位置。
-- 只缩"厚度"方向：上下两条的宽度、左右两条的高度由 NineSlice:SetSize 随
-- 内容拉伸，那个方向必须保持 1，否则整条边会跟着变短。
-- 不能调 self.bg:SetScale —— NineSlice 把 SetScale 改成了另一套语义
-- (nineslice.lua 的 RescaleSubElement)，这里直接缩放各个子元素。
----------------------------------------------------------------
local EDGE_AXES = {
    { true, true }, { false, true }, { true, true },    -- 左上 上 右上
    { true, false }, { true, false },                   -- 左 右
    { true, true }, { false, true }, { true, true },    -- 左下 下 右下
}

function IPDSTPanel:ScaleBorderEdges(s)
    if s == nil or s == 1 or self.bg == nil or self.bg.elements == nil then return end
    for i, e in ipairs(self.bg.elements) do
        local ax = EDGE_AXES[i]
        if e ~= nil and ax ~= nil then
            e:SetScale(ax[1] and s or 1, ax[2] and s or 1)
        end
    end
end

----------------------------------------------------------------
-- 显示（带一次置顶）
--
-- 面板挂在 HUD 的 controls 下(modmain 的 controls postconstruct)。比本模组更晚
-- 往 controls 上挂控件的模组，其控件会排在我们后面、盖在面板上。在"隐藏→显示"
-- 翻转的那一帧调一次 MoveToFront 就能让面板回到最前；只在翻转时调，不每帧调——
-- 每帧重排子控件既没必要，也会跟同样想置顶的模组互相抢个没完。
----------------------------------------------------------------
function IPDSTPanel:ShowOnTop()
    local was_shown = self.shown
    self:Show()
    if not was_shown and self.MoveToFront ~= nil then
        --第三方可能把 MoveToFront 换掉，出错不该拖垮显示
        pcall(self.MoveToFront, self)
    end
end

----------------------------------------------------------------
-- 定位
--   跟随模式：水平(偏左/居中/偏右/自动) × 垂直(上方/下方/自动) 两个独立轴
--   固定模式：屏幕四角
----------------------------------------------------------------
function IPDSTPanel:Reposition()
    local config = self.config
    --边框外扩随边框尺寸同比缩放(精致花纹 2/3、简洁边框 1/2)
    local fx = self.plain and 4 or FRAME_X * self.border.k
    local fy = self.plain and 4 or FRAME_Y * self.border.k
    local half_w = self.content_w / 2 + fx  -- 本地单位
    local half_h = self.content_h / 2 + fy
    local scale = self:GetScale()
    local sx = (scale.x ~= 0) and scale.x or 1
    local sy = (scale.y ~= 0) and scale.y or 1
    local scr_w, scr_h = TheSim:GetScreenSize()

    if (config.mode or "follow") ~= "follow" then
        --固定角落：self 用屏幕像素定位
        local corner = config.corner or "tl"
        local px_hw, px_hh = half_w * sx, half_h * sy
        local x = (corner == "tl" or corner == "bl")
            and (CORNER_MARGIN_PX + px_hw)
            or (scr_w - CORNER_MARGIN_PX - px_hw)
        local y = (corner == "tl" or corner == "tr")
            and (scr_h - CORNER_MARGIN_PX - px_hh)
            or (CORNER_MARGIN_PX + px_hh)
        --屏幕像素直接取整：这里的单位就是物理像素，不用除 scale
        self:SetPosition(math.floor(x + 0.5), math.floor(y + 0.5))
        self.bg:SetPosition(0, 0)
        return
    end

    local gap = IPDST.GAPS[config.gap or "mid"] or IPDST.GAPS.mid
    local pos = TheInput:GetScreenPosition()
    --把光标周围的剩余空间换算成本地单位，才能和 half_w/half_h 直接比
    local room_right = (scr_w - EDGE_PX - pos.x) / sx
    local room_left  = (pos.x - EDGE_PX) / sx
    local room_up    = (scr_h - EDGE_PX - pos.y) / sy
    local room_down  = (pos.y - EDGE_PX) / sy
    local cursor_h   = CURSOR_PX / sy

    ---------------- 水平轴 ----------------
    local hpos = config.hpos or "auto"
    local off_x
    if hpos == "center" then
        off_x = 0
    else
        local want_right = (hpos ~= "left")
        if hpos == "auto" then
            --优先右侧；右边放不下且左边放得下才翻
            local need = gap.x + half_w * 2
            if need > room_right and need <= room_left then
                want_right = false
            end
        end
        off_x = want_right and (gap.x + half_w) or -(gap.x + half_w)
    end

    ---------------- 垂直轴 ----------------
    local vpos = config.vpos or "auto"
    local off_y
    local up_off = gap.y + half_h
    local down_off = -(cursor_h + gap.y + half_h)
    if vpos == "down" then
        off_y = down_off
    elseif vpos == "up" then
        off_y = up_off
    else
        --自动：优先上方；上方放不下且下方放得下才翻
        off_y = up_off
        local need_up = gap.y + half_h * 2
        local need_down = cursor_h + gap.y + half_h * 2
        if need_up > room_up and need_down <= room_down then
            off_y = down_off
        end
    end

    ---------------- 最终夹取：保证不出屏 ----------------
    local cx = pos.x + off_x * sx
    local cy = pos.y + off_y * sy
    local px_hw, px_hh = half_w * sx, half_h * sy
    local minx, maxx = EDGE_PX + px_hw, scr_w - EDGE_PX - px_hw
    local miny, maxy = EDGE_PX + px_hh, scr_h - EDGE_PX - px_hh
    if minx <= maxx then
        if cx < minx then off_x = (minx - pos.x) / sx
        elseif cx > maxx then off_x = (maxx - pos.x) / sx end
    end
    if miny <= maxy then
        if cy < miny then off_y = (miny - pos.y) / sy
        elseif cy > maxy then off_y = (maxy - pos.y) / sy end
    end

    --【必须吸附】off_x/off_y 是本地单位的小数(half_w 由量出来的内容宽推得)，
    --它会把整个内容层推离像素栅格，抵消掉逐行的对齐。跟随模式下根节点位置
    --由 FollowMouse 给的鼠标屏幕像素决定，本身就是整数，所以只需管这一层。
    self.bg:SetPosition(IPDST.SnapTo(off_x, sx), IPDST.SnapTo(off_y, sy))
end

return IPDSTPanel
