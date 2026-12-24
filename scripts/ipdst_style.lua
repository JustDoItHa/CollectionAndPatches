----
--- 信息面板DST —— 样式与度量系统
---
--- 度量全部照搬 DYC 全能信息面板 dycguis.lua : _XKoP:RefreshPage 的实测值：
---   lineHeight   = fontSize            (行高等于字号，不是1.3倍)
---   lineSpacingY = -fontSize/3.3       (联机分支；单机分支是 -fontSize/5)
---   行进 NewLine(n) = n*lineHeight + lineSpacingY
---     → 正文行 = 1.0*fs - 0.303*fs = 0.697*fs
---     → 标题后 NewLine(0.7) 额外 0.397*fs
---   paddingX/Y   = 35   (相对其默认字号25 ≈ 1.4*fs)
---   标题字号     = fontSize * 1.3
---   词条图标     = lineHeight - fontSize/3.33 = 0.7*fs
---   图标后间距   = fontSize/10
---   最大宽度     = min(fontSize/25*750, 1200) = fontSize*30 封顶1200
---
--- 字体结论(联机版实测于 fonts.lua)：
---   DST 主字体不含中文，中文一律走 fallback 字体渲染；
---   NUMBERFONT/DEFAULTFONT/UIFONT → fallback_outline (黑边中文)
---   CHATFONT/HEADERFONT/BUTTONFONT/NEWFONT → fallback (无描边中文)
--- 因此本面板只使用无描边组：正文 NEWFONT、标题 HEADERFONT(见下方定义)。
----

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头
local I18N = require("ipdst_i18n")
local _L = I18N.T

----------------------------------------------------------------
-- 拉丁文界面的版式补偿（字号缩放 + 行距）
--
-- 【为什么需要】见上面那段字体说明：DST 的主字体不含中文，一行里的拉丁来自
-- 主字体、中文来自 fallback，**拉丁比中文大一号**，而 Text 只有一个 size，
-- 调不动其中一边。中文界面下一行里绝大多数是方块字，0.74 的行进看着正好；
-- 英文界面下整行都是那个"大一号"的拉丁，字母还带上下伸出的笔画(pjqy 的下伸、
-- bdfhkl 的上伸)，同样的行进就挤到一块儿去了。
--
-- 【为什么不改字号】字号是玩家自己选的，替他改等于把设置架空；这里只动行距。
-- 玩家的行距档位照旧生效——整条梯子在拉丁界面下按同一个系数放宽而已。
--
-- 【判据是客户端自己的语言】排版发生在客户端，用本机语言判断最直接。
-- 混合语言的服务器上，正文由服务端语言决定(见 ipdst_i18n.lua 的文件头)，
-- 这时可能出现"中文正文按拉丁行距排"，只是略松一点，不会错乱。

local IPDST = {}

--设置读取的唯一入口(字体/字号/配色档等都从这里取，随时反映当前设置)
local function cfg()
    return TUNING.IPDST or {}
end

-- 【全自动，没有开关】语言由 I18N.IsTranslating() 判定(它读的就是本机的
-- LOC.GetLocaleCode())，中文界面一切照旧，非中文界面自动套用下面两个系数。
-- 不做成设置项的理由：这不是审美取舍，是同一套字号在两种字形下的客观差异，
-- 该由模组自己补平；玩家要的是"换了语言版式还是舒服的"，不是再多一个旋钮。
-- 真嫌大/嫌小，现成的「字号」六档照样管用，不必为此单开一项。
--
-- 【两个系数分别管什么】
--   · 字号缩放管"拉丁字形整体偏大"。缩的是 fs，而行距/图标/内边距/标题
--     全都按 fs 推导，所以是整块面板一起缩，各部分比例关系不变。
--     0.9 大致等于在六档字号梯子上降一档(18→16、21→19)。
--   · 行距系数管"缩完之后仍然偏挤"那一点残差——拉丁有 pjqy 的下伸与 bdfhkl
--     的上伸，方块字没有，同样的行进拉丁天生更容易碰头。所以即便字号已经
--     对齐，行距还要再松一点点。
--   两件事治的是同一个病，叠在一起容易过头：字号既然已经缩了 10%，
--   行距这一层就只留一点余量(1.06，不是最初试的 1.12)。
local LATIN_FONT_SCALE = 0.9
local LATIN_LINE_MULT = 1.06

local function latin()
    return I18N.IsTranslating()
end

local function line_mult()
    return latin() and LATIN_LINE_MULT or 1
end

--拉丁界面的字号缩放。中文界面原样返回，一个数都不动。
--【为什么要取整】字体是位图图集，非整数字号采样时更糊。
--【为什么还要夹 >=1】字号本身来自配置，专服的 modoverrides.lua 是手写的，
--管理员能把它设成任意数；乘完取整得到 0 的话，Text:SetSize(0) 整块面板就没了。
local function scaled_fontsize(fs)
    if not latin() then return fs end
    local v = math.floor(fs * LATIN_FONT_SCALE + 0.5)
    return v >= 1 and v or 1
end


----------------------------------------------------------------
-- 字体
--
-- 【为什么小字号会糊】DST 的字体是位图图集，fonts.lua 的文件名就写着原生
-- 尺寸(hammerhead50 / bellefair50 / stint-ucr50 / stint-ucr20 / ptmono32 …)。
-- 面板开着 SCALEMODE_PROPORTIONAL，UI 以 1280x720 为基准缩放
-- (constants.lua:21-22)，1080p 下系数 1.5。于是字号 20 实际以 30 物理像素
-- 从图集里采样，图集原生尺寸离 30 越远损失越大：
--   stint-ucr20 30/20 = 1.5   放大(发软但不掉笔画)
--   *50 那一批  30/50 = 0.6   缩小(细横画会掉，"5"的上横最先没)
--
-- 【中西混排的两处差异都改不了】一行里拉丁来自主字体、中文来自 fallback
-- (fonts.lua 的 fallback 表)，基线与字形大小都由各自 .fnt 定死：
--   基线不同 → 数字浮在中文之上；Text 没有基线接口
--   大小不同 → 拉丁比中文大一号；Text 只有一个 size，调它两边同时缩放
-- 两者在 Lua 侧都无解，只能靠选字体规避。hammerhead 与 spirequal 就是
-- 因为数字上浮被拿掉的；标题也不再单独用 hammerhead，否则"第375天"照样浮。
--
-- 【四档】
--   stint-ucr50 数字体    有描边  血量数字/DYC/附魔同款
--   stint-ucr20 小号数字体 有描边  同一字族，小字号档用
--   opensans50  通用      有描边  Open Sans
--   bellefair50 衬线      无描边  原版聊天体
-- 深色面板上黑边其实白给(黑对黑看不见)，只稍微吃掉一点笔画，不构成排除理由。
-- 想试别的：跟包附带的《字体对照_控制台脚本.lua》会把游戏里所有能用的
-- 字体一次画出来。
----------------------------------------------------------------
--正文字体档位 → 引擎字体名，以及它在原版里对应的那个字体全局(fonts.lua)。
--【跟随字体模组】字体模组(如「补丁像素」3213835671)的做法是加载自己的字体，
--再在 Start/RegisterPrefabs 之后把 NUMBERFONT、CHATFONT 这些全局整体改写
--成自己的字体名。以前这里只写死引擎名，于是装了字体模组整个游戏都换了，
--唯独本面板不变(玩家反馈)。现在每次取字体时看一眼对应全局：
--  · 还是原版的值 → 用本档的引擎名(与以前逐字相同)
--  · 被改成了别的 → 有字体模组接管，跟着它走
--【必须每次现取】字体模组是在游戏 Start 之后才改写全局的，比本文件加载晚，
--在文件加载时取一次只会拿到原版值。
local FONT_CHOICE = {
    number = { name = "stint-ucr",   global = "NUMBERFONT" },      -- 50px；血量数字/DYC/附魔同款
    small  = { name = "stint-small", global = "SMALLNUMBERFONT" }, -- 20px 图集(stint-ucr20)，小字号档用
    sans   = { name = "opensans",    global = "DEFAULTFONT" },     -- 50px；Open Sans
    serif  = { name = "bellefair",   global = "CHATFONT" },        -- 50px；原版聊天体
}
local FONT_DEFAULT = "number"

local function ResolveFont(c)
    local g = rawget(_G, c.global)
    if type(g) == "string" and g ~= "" and g ~= c.name then
        return g
    end
    return c.name
end

function IPDST.BodyFont()
    return ResolveFont(FONT_CHOICE[cfg().font or FONT_DEFAULT] or FONT_CHOICE[FONT_DEFAULT])
end

--标题跟正文同一款，只是放大 1.3 倍。以前标题固定 hammerhead，结果
--"第375天"里的数字照样浮——层次靠字号与颜色区分就够了，不必换字体。
function IPDST.TitleFont()
    return IPDST.BodyFont()
end

--兼容旧写法(以前是常量)；新代码一律调 IPDST.BodyFont() / IPDST.TitleFont()
IPDST.FONT_BODY = FONT_CHOICE[FONT_DEFAULT].name
IPDST.FONT_TITLE = FONT_CHOICE[FONT_DEFAULT].name

----------------------------------------------------------------
-- 显示宽度估算与确定性切行（全角=1 半角≈0.55，与 maxwchars 同单位）
-- 所有多行文本都经此切行为多个单行Text——行距由行进模型唯一控制，
-- 避免引擎多行文本块内部行高(≥1x字号)与压缩行进(0.88x)冲突导致的重叠
----------------------------------------------------------------
function IPDST.DisplayWidth(s)
    local w = 0
    for ch in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
        w = w + (#ch > 1 and 1 or 0.55)
    end
    return w
end

--行首禁排标点。中文排版不应让句号、省略号、右引号等单独落到下一行；
--宁可让上一行超出不到几个半角字符，也不要产生截图里只有“...”的一行。
--用 plain find 而不是 Lua 字符类：字符类按 UTF-8 字节工作，会误命中汉字。
local NO_LINE_START_PUNCT = ".,!?;:%)]}，。！？；：、）】》〉」』”’…"
local function IsNoLineStartPunct(ch)
    return string.find(NO_LINE_START_PUNCT, ch, 1, true) ~= nil
end

--str 先按\n分段，再按宽度预算(全角字符数)贪心切行；返回行数组
function IPDST.WrapText(str, budget)
    if budget == nil or budget < 4 then budget = 4 end
    local out = {}
    for seg in string.gmatch(tostring(str) .. "\n", "(.-)\n") do
        if seg == "" then
            --空段落跳过(连续\n不产生空行)
        elseif IPDST.DisplayWidth(seg) <= budget then
            table.insert(out, seg)
        else
            local line, w = "", 0
            for ch in string.gmatch(seg, "[%z\1-\127\194-\244][\128-\191]*") do
                local cw = (#ch > 1 and 1 or 0.55)
                if w + cw > budget and line ~= "" and not IsNoLineStartPunct(ch) then
                    table.insert(out, line)
                    line, w = "", 0
                end
                if not (line == "" and ch == " ") then --行首空格剥除
                    line = line .. ch
                    w = w + cw
                end
            end
            if line ~= "" then table.insert(out, line) end
        end
    end
    return out
end

--DYC 的负行距系数(联机分支)
local DYC_SPACING = 1 / 3.3        -- 0.30303
local DYC_TITLE_MULT = 1.3         -- 标题字号倍率
local DYC_TITLE_EXTRA = 0.7        -- 标题后 NewLine(0.7)

--【边距】"字离边框有多近"是 DYC 面板紧凑感的来源之一，而它的边框贴图与我们的
--ipdst_panel.tex 逐字节相同(对比过 alpha)，所以差的只是数字。从贴图量出来的
--几何：128x128 里内部色块从左 36 / 右 90 / 上 46 / 下 83 像素开始，原版 NineSlice
--把八个边块按原尺寸贴在中心块外面，于是边块自带一段"内部色"——左 2、右 3、
--上 10、下 0 像素——这段是白送的可见边距，算边距时要扣掉，否则上边总比下边宽
--(以前那个固定 +5 的"内衬补偿"就是在手工抵这 10 像素)。扣完可以是负数：内容
--探进边块那段内部色里，画出来仍是同一块底色，看不出中心块的边界在哪。
--DYC 自己(paddingX/Y=35、角块 31x28/31x40 原尺寸贴在面板外缘)算下来文字到框
--内沿是横 6、顶 5、底 7 像素，按它默认 25 号字即 0.24 / 0.20 / 0.28 倍字号——
--"适中"档照此，其余档只缩放系数 m，三边比例(1 : 0.83 : 1.17)不变。无边框模式
--没有边块也没有内部色，上下取同一个 1.0m。
--其余边框档(精致花纹/简洁边框)的内部色按边框尺寸 k 同比缩放，见下方 BORDERS。
--因为扣掉的正是各自边块实际带的那段内部色，所以同一字号、同一边距档下，
--文字到墨线内沿的可见距离在所有边框档完全一致。
local INSET_FANCY = { l = 2, r = 3, t = 10, b = 0 }

----------------------------------------------------------------
-- 边框样式表：全模组唯一的判定点(面板构建、定位、内边距都从这里取)
--   atlas  九宫格图集
--   edge   边块在游戏里的缩放(1 = 贴图原尺寸)。精致花纹直接缩原贴图，
--          原贴图带完整 mipmap，由引擎缩小比离线烘焙更干净
--   k      边框整体相对花纹边框的尺寸：边块自带的内部色(INSET_FANCY)与
--          定位用的外扩(面板的 FRAME_X/Y)都按它同比缩放
--          —— 简洁边框的贴图本身就是按 1/2 烘焙的，实测内部色恰为花纹边框的一半
--   plain  无边框：隐藏八个边块，上下边距改用对称的 1.0 倍
----------------------------------------------------------------
IPDST.BORDERS = {
    fancy  = { atlas = "images/ipdst_panel.xml",        edge = 1,     k = 1 },
    fine   = { atlas = "images/ipdst_panel.xml",        edge = 2 / 3, k = 2 / 3 },
    simple = { atlas = "images/ipdst_panel_simple.xml", edge = 1,     k = 0.5 },
    plain  = { atlas = "images/ipdst_panel.xml",        edge = 1,     k = 0, plain = true },
}
IPDST.BORDER_DEFAULT = "fine"

--当前边框样式。认不出的值(手写 modoverrides、旧版本存档)退回默认档
function IPDST.Border()
    return IPDST.BORDERS[cfg().border] or IPDST.BORDERS[IPDST.BORDER_DEFAULT]
end

----------------------------------------------------------------
-- 度量：一切从字号推导
----------------------------------------------------------------
--行数上限的取值夹取：既要是数字，又要是 >=1 的整数(见下面 maxlines 的注释)
local function ClampLines(v)
    if type(v) ~= "number" or v ~= v then return 8 end
    v = math.floor(v)
    if v < 1 then return 1 end
    return v
end

function IPDST.Metrics()
    --字号先过一遍拉丁缩放：下面所有尺寸(行进/图标/内边距/标题)都由 fs 推导，
    --在这里缩一次就等于整块面板按比例缩，不必逐项去乘。
    local fs = scaled_fontsize(cfg().fontsize or 18)
    --行距档位直接就是"行进 / 字号"。"适中"档 0.74：DYC 是 0.70(1.0*fs - fs/3.3)，
    --实测略挤，放宽一点点；五档 0.64 / 0.69 / 0.74 / 0.82 / 0.92，往紧步子小
    --(再紧汉字要叠)，往松步子大。
    --【兼容旧存档】2.1.3 及之前存的是 NewLine 的 n 值(0.95~1.50)，行进 = n - 0.303；
    --新档位全在 0.95 以下，按阈值区分，老用户的设置不会突然变松。
    local ls = cfg().linespacing or 0.74
    local ratio = (ls >= 0.95) and (ls - DYC_SPACING) or ls
    --拉丁界面下整条行距梯子放宽，理由见文件上方 LATIN_LINE_MULT
    local lm = line_mult()
    local advance = fs * ratio * lm

    local m = cfg().margin or 0.24
    --边块自带的内部色随边框尺寸同比缩放(无边框 k=0 即不扣)
    local bd = IPDST.Border()
    local plain = bd.plain == true
    local k = bd.k
    local gap_x = m * fs
    local gap_t = plain and (1.0 * m * fs) or (0.83 * m * fs)
    local gap_b = plain and (1.0 * m * fs) or (1.17 * m * fs)
    return {
        fontsize    = fs,
        title_fs    = fs * DYC_TITLE_MULT,
        advance     = advance,                                  -- 正文每行行进
        title_adv   = fs * (1.0 + DYC_TITLE_EXTRA - DYC_SPACING * 2) * lm, -- 标题行行进
        childindent = fs * 0.5,                                 -- 词条子行缩进
        iconsize    = fs * 0.7,                                 -- 词条内小图标(DYC同款)
        icongap     = fs * 0.1,                                 -- 图标后间距(DYC同款)
        itemicon    = fs * 2,                                   -- 右上物品大图标(DYC同款)
        iconpad     = fs * 0.3,                                 -- 大图标与正文之间的横向留白
        --中心块四边各自的内边距：目标可见距离减去边块自带的内部色，允许为负
        --(最多负到该边的内部色宽度，内容不会碰到黑框)。以前上下共用一个 pad_y
        --再用固定 +5 硬抵上边的 10 像素，现在四边各算各的，面板层按
        --(pad_b - pad_t)/2、(pad_l - pad_r)/2 把内容挪回视觉中心。
        pad_l       = gap_x - INSET_FANCY.l * k,
        pad_r       = gap_x - INSET_FANCY.r * k,
        pad_t       = gap_t - INSET_FANCY.t * k,
        pad_b       = gap_b - INSET_FANCY.b * k,
        --【必须夹到 >=1 的整数】面板层的截断写的是
        --`lines[maxl] = lines[maxl] .. "…"`：maxl 为 0/负数/小数时 lines[maxl]
        --是 nil，拼接直接抛错。modmain 的 N() 只夹类型不夹范围，而专服的
        --modoverrides.lua 可以把 ipdst_maxlines 设成任何值并同步给每个客户端。
        --与 ipdst_supplement.lua:375-376 对 craftuse_max 的处理对齐。
        maxlines    = ClampLines(cfg().maxlines),
    }
end

----------------------------------------------------------------
-- 像素对齐
--
-- 文字是贴图四边形。四边形落在非整数物理像素上时，采样点偏离纹素中心，
-- 双线性过滤把每个像素混成相邻两个的加权平均——整行字就"发虚"。
-- 本面板的行进是 字号 x (行距档 - 0.303)，字号 20 / 适中档算出来是 17.5758，
-- 逐行累加下去每一行的 y 都是小数；水平方向的 -W/2 + dx + w/2 也是小数
-- (W 与 w 都是量出来的浮点宽度)。也就是说以前**每一个字**都踩在半个像素上。
--
-- 这里把坐标吸附到整数物理像素。本地单位到物理像素的系数就是 widget 的
-- scale(SCALEMODE_PROPORTIONAL 下 = 屏幕高 / 720，1080p 是 1.5)，所以
-- 吸附栅格是 1/scale 本地单位，而不是 1 本地单位——按 1 本地单位吸附在
-- 1080p 下反而会错过 1.5px 栅格上的那些合法位置。
----------------------------------------------------------------
function IPDST.SnapTo(v, scale)
    if type(v) ~= "number" then return v end
    local s = (type(scale) == "number" and scale > 0) and scale or 1
    return math.floor(v * s + 0.5) / s
end

--面板与光标的间距档位(本地单位)
IPDST.GAPS = {
    near = { x = 0,  y = 0 },
    mid  = { x = 9,  y = 7 },
    far  = { x = 22, y = 18 },
}

----------------------------------------------------------------
-- 调色板 —— 两档是两套不同的设计，不是同一套的深浅
--
-- 【v1.8.0 重做】旧版两档只差明度与饱和度(同名色 ΔE00 只有 6~7)，
-- 号称"护眼"的那一档在色觉障碍下反而比默认档更糟：实测绿色盲下
-- attack↔resource 的 ΔE00 = 0.7、defense↔magic = 1.8——等于同色。
-- 根子在"全部锁同一感知明度"这条规矩上：明度锁死之后，全部信息都压在
-- 色相上，而色相恰恰是二色觉里会坍缩的那一维。所以本版把两档的目标
-- 彻底分开：
--
--   default 鲜明档 —— 面向绝大多数人。色相是主载体，彩度放开到 C*≤52，
--     明度也拉开(L* 64~90)，正常色觉下两两至少 ΔE00=19.3。
--     同时给红/绿色盲留了底线(≥8.4)，不至于对约 8% 的男性完全失效。
--
--   care 无障碍档 —— 真的按色觉障碍来设计，不是"调淡一点"。
--     核心思路：色相在二色觉下会坍缩，明度不会。于是把九个语义排成一条
--     明度阶梯(L* 66→88)，色相只做锦上添花；彩度封顶 C*≤32、蓝紫段再降到
--     ≤22(深色底上蓝紫的色差最大、边缘最颤)。代价是没有默认档鲜艳，
--     换来的是四种视觉下的最差值从 0.7 提到 5.3。
--
-- 【为什么中性色带一点冷调】两档的 neutral 都不是纯灰(default h≈162、
-- care h≈286，C* 只有 3~4)。这不是装饰：neutral 是用得最多的颜色，
-- 在二色觉下它要跟一整排暖色(life/attack/resource/warn)分开，纯灰做不到。
-- 实测把它掰成暖灰(h=80)后，care 档红色盲的最差值从 7.1 掉到 2.0，
-- default 档正常色觉从 21.2 掉到 15.1。别动它。
--
-- 色相语义仍沿用 Insight 的意图(modmain.lua:86-150 的 COLORS 表)：
--   life 取 HEALTH 红系、attack 取 LIGHT 金系、resource 取 SWEETENER 黄、
--   farm 取 NATURE 绿、defense 取 WET 蓝、magic 取 PLANAR 紫、food 取 MEAT 粉。
-- 两处改动：Insight 的 SHADOW_ALIGNED 是红色(作者自己注释里就写了"和
-- HEALTH 太像")，本表把阵营并入 magic 紫；farm 从纯绿挪到青绿(h≈160/175)，
-- 因为纯绿在绿色盲下会落到黄那一侧，跟 resource 撞车。
-- 一贯规避纯红(h<15)——深色底上明度最低、边缘颤动最强、最费眼。
--
-- 数值是解出来的不是调出来的：在 CIELAB LCh 里给每个语义划一个
-- "明度×色相×彩度"的盒子(盒子表达设计意图)，再用模拟退火在盒子里最大化
-- "四种视觉下所有两两 ΔE00 的最小值"。四种视觉 = 正常/红色盲(protan)/
-- 绿色盲(deutan)/蓝色盲(tritan)。红绿两种用 Viénot-Brettel-Mollon 1999
-- 的 LMS 投影矩阵；蓝色盲用 Machado 2009 的严重度 1.0 矩阵——Viénot 那套
-- 单平面近似对 tritan 不准(会把红算成黄绿)。验证脚本 test_cvd.lua 在 Lua 里
-- 重算同一套数，每次跑测试都会重验。
--
-- 实测(对面板底 #1A1C21)：
--            正常   红色盲  绿色盲  蓝色盲   对比度范围
--   旧 default  13.3   2.8    1.3    4.9     7.42~10.62:1
--   旧 care     13.1   2.2    0.7    3.5     9.41~13.22:1
--   新 default  19.3   8.4    8.8    7.5     6.06~13.71:1
--   新 care     12.2   7.1    6.8    5.3     6.53~14.71:1
-- (WCAG AA 正文门槛 4.5:1；ΔE00>5 可分、>10 明显可分。)
----------------------------------------------------------------
local function H(hex)
    local r = tonumber(string.sub(hex, 2, 3), 16) / 255
    local g = tonumber(string.sub(hex, 4, 5), 16) / 255
    local b = tonumber(string.sub(hex, 6, 7), 16) / 255
    return { r, g, b, 1 }
end

IPDST.PALETTE = {
    --鲜明档：色相为主，彩度放开(C* 3~52)，明度 L* 64~88
    default = {
        neutral  = H("#B9C1BD"),  -- 描述/标签/名称/装备槽/堆叠/容器/代码
        life     = H("#F57C79"),  -- 血量/饥饿/理智/体温/潮湿/移速/主人/友善度
        attack   = H("#CC8F41"),  -- 伤害/武器/位面伤害/对XX加成/格挡
        resource = H("#E1E17F"),  -- 耐久/燃料/照明/充能/冷却/价值/防水/绝缘
        farm     = H("#5CC494"),  -- 烹饪/鱼群/收获/土壤/堆肥/晾晒/孵化/研制
        defense  = H("#4EB2FF"),  -- 护甲/位面防御/受XX抗性
        magic    = H("#9A97CA"),  -- 词条/套装/阵营/裂隙
        food     = H("#FFA9DB"),  -- 食用/保鲜/腐烂/食物类型
        warn     = H("#FFD9B7"),  -- 倒计时/加速腐烂/陷阱已触发(全表最亮)
    },
    --无障碍档：明度阶梯为主(按 L* 从低到高排 —— 这个顺序就是设计本身)，
    --彩度封顶 C*≤32、蓝紫≤22
    care = {
        magic    = H("#B09CBA"),  -- L*67.0  C*18.0
        attack   = H("#C69879"),  -- L*66.4  C*26.6
        neutral  = H("#ADADB3"),  -- L*71.0  C* 3.1
        defense  = H("#8BBAD9"),  -- L*73.4  C*21.9
        life     = H("#DFACAA"),  -- L*75.0  C*20.0
        farm     = H("#A4D3C6"),  -- L*81.0  C*18.0
        resource = H("#D8D497"),  -- L*84.0  C*32.0
        food     = H("#EACCE2"),  -- L*85.0  C*16.0
        warn     = H("#FFD3BE"),  -- L*87.7  C*20.5
    },
}

-- 附魔词条品级。
-- 【v1.2.3 改正】品级不在 star_rating 上(那是喂给整件装备 1..5 星评级
-- GetEquipStars 的权重)，而在"附魔石的获取途径"标志位上。附魔自己的
-- 生成函数就是按这三个标志分池的(hh_rpc.lua:946-977)：
--     can_add=true                     → 普通石，可直接附魔      66 条
--     无 can_add 且无 only_compound    → 极品石，怪物掉落/低概率  13 条
--        (附魔自己的播报与设置项都叫"极品附魔石"，本模组沿用这个词)
--     only_compound=true               → 稀有石，仅合成，概率 1%   6 条
--        (播报"超超超稀有"，石头底色纯红，不可再转换)
--     is_special=true                  → 特殊/活动来源             4 条
--        (生命上限系列，石头底色棕；数量以运行时表为准——作者注释掉了
--         一批词条的 is_special，静态数文本会数错)
-- 【为什么不照抄它的配色】附魔的悬停面板里词条全是同一个默认红
-- (hh_equip.lua:911 缺省 {1,0,0,1}，92 条词条无一定义 desc_color)，
-- 分不出高下；它的 F1 帮助界面(hh_help_ui.lua:119-124)只判了 can_add，
-- 极品和稀有共用同一个橙，也分不出来。所以品级配色是本模组自己出的。
--
-- 【设计】品级是有序量(普通<极品<稀有)，所以阶梯三级用"明度与彩度同向
-- 递增"编码：灰(L*64/C*6) → 琥珀(L*73/C*43) → 金(L*89/C*58)。这样即使
-- 完全看不见颜色，谁高谁低也一眼可读——这是唯一对全色盲也成立的编码。
-- "特殊"不在阶梯上(它是来源特殊，不是更强)，所以给一个离阶梯最远的色相：
-- 默认档青(h≈225)、护眼档淡紫(h≈292)。
-- 求解时额外惩罚了"与本档语义色撞车"，因为品级色和语义色会出现在同一张
-- 面板上——实测最近的一对是 default good↔attack ΔE00=7.4、
-- care rare↔resource ΔE00=8.2，都在可分辨线以上。
--
-- 四种视觉下的最小两两距离(旧值→新值)：
--   default  正常 9.6→16.7  红色盲 4.4→14.0  绿色盲 7.0→12.0  蓝色盲 7.9→10.1
--   care     正常 9.2→12.8  红色盲 4.1→11.9  绿色盲 6.3→11.2  蓝色盲 6.9→ 9.6
--
-- 【v2.0.27 补】第五档"套装"。附魔的套装词条由 createSuitEffect 统一生成
-- (hh_enchant.lua:92-98，一律 is_suit=true 且不写 can_add)，它的三个生成池
-- 全都把 is_suit 排除在外(hh_rpc.lua:946-977 三个函数无一例外)——套装石既
-- 不是普通也不是极品，是"另一类石头"；按"无 can_add"去判会算成极品，是错的。
-- 【当前版本查证】附魔现版本(3096210166)里 createSuitEffect 一次都没被调用，
-- 词条表里没有活的 is_suit 条目，所以这一档现在不会上屏。留着是因为它的
-- 判定分支、镶嵌逻辑、炫彩石头标签都还在(hh_equip.lua:403/914、
-- hh_prefabs.lua:138)——套装词条一旦回归，不至于被报成"极品"。
-- 配色沿用"特殊"那一档：两者同为不在阶梯上的类别(不是更强的一档)，而且
-- 一次只看一块石头，不存在要一眼分辨这两类的场合；靠"套装"二字区分即可。
IPDST.GRADES = {
    common  = { key = _L"普通", default = H("#9E99A3"), care = H("#AC9D9A") },
    good    = { key = _L"极品", default = H("#DEA866"), care = H("#D3B494") },
    rare    = { key = _L"稀有", default = H("#FFDF6F"), care = H("#FADEA0") },
    special = { key = _L"特殊", default = H("#45CDED"), care = H("#C9C9EB") },
    suit    = { key = _L"套装", default = H("#45CDED"), care = H("#C9C9EB") },
}

-- 面板骨架色。也分两档：护眼档把正文与前缀都往上提一档——
-- "护眼=降对比"是个流行的误解，真正费眼的是大面积高彩度与眩光，
-- 悬停面板是小块文字，对比度不足反而更累。
IPDST.CHROME = {
    default = {
        TITLE  = H("#FFC873"),  -- 首行金 (DYC titleColor 同源)
        ACTION = H("#FFF5BB"),  -- 标题里的动作动词/右键提示: 淡黄，让名字的金色仍是主角
        PREFIX = H("#949EAD"),  -- 前缀标签: 压一档, 让位给值  对比 6.29:1
        TEXT   = H("#EBE6DD"),  -- 正文: 暖白                 对比 13.71:1
        DIM    = H("#9A9A9A"),  -- 对比 6.06:1
    },
    care = {
        TITLE  = H("#FFD79A"),
        ACTION = H("#FFF8D0"),
        PREFIX = H("#A9AFB8"),  -- 对比 7.72:1
        TEXT   = H("#F0EEEA"),  -- 对比 14.71:1
        DIM    = H("#AEAEAE"),  -- 对比 7.79:1
    },
}

--骨架色的唯一取用点。写成函数而不是 IPDST.COLORS.XXX 那样的表，是因为
--本文件也会在模组沙盒环境里被载入，那里连 setmetatable 都没有(test_v020
--就是照那个环境跑的)，做不了"按档位取值"的代理表。函数最省事也最直白：
--每次现取，设置里换了配色档下一帧就生效。
function IPDST.Chrome(key)
    local t = IPDST.CHROME[IPDST.PaletteMode()]
    return t[key] or t.TEXT
end

----------------------------------------------------------------
-- 分组可见性：全模组唯一的判定点。
-- 服务端行、客户端补充行、附魔行三条来源都走这里，保证"设置里关掉某组，
-- 该组所有行一定消失"——以前每条来源各判各的，才会出现改了选项没作用。
-- 未知分组按可见处理：宁可多显示，也不要让新增的行被静默吞掉。
----------------------------------------------------------------
function IPDST.GroupVisible(group)
    if group == nil then return true end
    local show = cfg().show
    if type(show) ~= "table" then return true end
    local v = show[group]
    if v == nil then return true end
    return v ~= false
end

--当前配色档。care=护眼(等明度)，default=鲜明
local function mode()
    return cfg().palette == "care" and "care" or "default"
end
IPDST.PaletteMode = mode

--某个字符串是不是合法的语义键(两档配色的键集完全相同，查默认档即可)。
--服务端行与对外接口传过来的是"语义名"而不是 RGBA，得先认出来才不会
--被当成未知值退回中性灰——v1.4.1 修的正是这个。
function IPDST.IsSem(key)
    return type(key) == "string" and IPDST.PALETTE.default[key] ~= nil
end

--全部语义键名(对外接口文档与测试用，顺序固定)
IPDST.SEM_KEYS = { "neutral", "life", "attack", "resource",
                 "farm", "defense", "magic", "food", "warn" }

--语义键 → 颜色。未知键退回 neutral，绝不返回 nil。
function IPDST.Sem(key)
    local p = IPDST.PALETTE[mode()]
    local c = p[key] or p.neutral
    return { c[1], c[2], c[3], 1 }
end

--品级键(common/good/rare/special/suit) → 品级色 + 品级中文名。
--未知键按"普通"处理。
function IPDST.GradeColor(tier)
    local g = IPDST.GRADES[tier] or IPDST.GRADES.common
    local c = g[mode()]
    return { c[1], c[2], c[3], 1 }, g.key
end

----------------------------------------------------------------
-- 外来颜色的驯化(仅用于附魔/外部模组给的原始 RGBA，语义色不走这里)
-- RGB→HSV 压饱和提明度保色相，再用 BT.709 相对亮度兜底。
-- HSV 的 v 只代表"最亮的那个通道"：橙(0.84,0.51,0.40)与紫(0.50,0.46,1.00)
-- 都满足 v>=0.80，可人眼实际亮度只有 0.57/0.53，在深底上发闷——必须按
-- 相对亮度再兜一次，不够亮就整体朝白插值(色相不变，只掉一点饱和度)。
----------------------------------------------------------------
local function rgb2hsv(r, g, b)
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    local d = mx - mn
    local h = 0
    if d > 0 then
        if mx == r then h = ((g - b) / d) % 6
        elseif mx == g then h = (b - r) / d + 2
        else h = (r - g) / d + 4 end
        h = h / 6
    end
    return h, (mx > 0 and d / mx or 0), mx
end

local function hsv2rgb(h, s, v)
    if s <= 0 then return v, v, v end
    local i = math.floor(h * 6) % 6
    local f = h * 6 - math.floor(h * 6)
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    if i == 0 then return v, t, p
    elseif i == 1 then return q, v, p
    elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v
    elseif i == 4 then return t, p, v
    else return v, p, q end
end

local function lum(r, g, b)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
end

--两档的驯化力度：护眼档压得更狠、亮度门槛更高，并且只有护眼档做红色改判
local TAME = {
    default = { sat = 0.62, val = 0.72, lum = 0.55, redmap = false },
    care    = { sat = 0.52, val = 0.80, lum = 0.66, redmap = true  },
}
--红色系规避(纯红/深红在深色底上最费眼)：改映射到琥珀。
--【只在护眼档生效】默认档的承诺是"原色降饱和"——改色相就不是降饱和了，
--纯红在默认档驯化后是柔红(如 {1,0,0}→#FF6D6D)，色相保持不变。
local RED_LO, RED_HI, AMBER_HUE = 0.028, 0.945, 0.10

function IPDST.Soften(c)
    if type(c) == "string" then          --语义键
        return IPDST.Sem(c)
    end
    if type(c) ~= "table" then return IPDST.Chrome("TEXT") end
    --【分量必须确认是数字】下面 rgb2hsv 直接把它们送进 math.max/math.min，
    --不是数字就抛 "bad argument #1 to 'max' (number expected, got table)"。
    --这张表可能来自第三方：对外接口允许传 {r,g,b,a}，但传错形状(例如把
    --"#33CCFF" 包成 {"#33CCFF"}、或误传一层嵌套表)我们收得到、拦不住——
    --服务端提供者的颜色是原样过 JSON 下来的。《API说明.md》答应过"认不出的值
    --不报错，按 neutral 显示"，这条承诺此前只对字符串成立、对表不成立。
    local function comp(v1, v2)
        if type(v1) == "number" then return v1 end
        if type(v2) == "number" then return v2 end
        return 1
    end
    local r = comp(c[1], c.r)
    local g = comp(c[2], c.g)
    local b = comp(c[3], c.b)
    local a = comp(c[4], c.a)
    local T = TAME[mode()]
    local h, s, v = rgb2hsv(r, g, b)
    if T.redmap and s > 0.35 and (h < RED_LO or h > RED_HI) then
        h = AMBER_HUE
        s = math.min(s, T.sat + 0.03)
        v = math.max(v, T.val + 0.02)
    end
    if s > T.sat then s = T.sat end
    if v < T.val then v = T.val end
    r, g, b = hsv2rgb(h, s, v)
    local L = lum(r, g, b)
    if L < T.lum and L < 1 then
        local t = (T.lum - L) / (1 - L)
        r = r + (1 - r) * t
        g = g + (1 - g) * t
        b = b + (1 - b) * t
    end
    return { r, g, b, a }
end

return IPDST
