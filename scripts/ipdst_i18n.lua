----------------------------------------------------------------
--- 面板文案的语言层
---
--- 【为什么用"中文原文当键"而不是 STR.HEALTH 这种 id】
--- 本模组是先有中文、后补英文的。全模组一千多条文案全部内联在采集逻辑里，
--- 改成 id 意味着逐条改调用点——那是把一个五千行的文件整体重写，风险远大
--- 于收益。用中文原文做键(gettext 的 msgid 做法)则只需在字面量外面套一层
--- T"…"，改动是机械的、可脚本化、可逐条比对的，而且：
---   * 表里查不到 → 原样返回中文，永远不会变成空白或 nil；
---   * 中文那一路完全不查表(cur == nil 直接返回)，对现有玩家零开销、零风险；
---   * 翻译可以一批一批补，补到哪算哪，没补的照旧显示中文。
---
--- 【为什么按"服务端的语言"而不是每个客户端各自的语言】
--- 面板正文是服务端采集、经 RPC 下发的成品字符串，里面的物品名走
--- STRINGS.NAMES——那本来就是**服务端**那份语言包。也就是说"面板跟随服务端
--- 语言"是本模组从第一版起就有的既成事实，不是这里新引入的。若只把标签
--- 改成按客户端语言、物品名却仍是服务端语言，反而会出现"Health: 燧石"这种
--- 半中半英。所以整块统一按服务端语言走，语义自洽。
--- 客户端自己生成的那几行(悬停动作、诊断)用的是本机语言，单语服务器上两者
--- 一致；混合语言的服务器上以服务端为准。
---
--- 【语言判定】LOC 是原版的全局(main.lua:194 LOC = require("languages/loc"))，
--- 专用服务器上同样存在；LOC.GetLocaleCode() 取不到语言时返回 "en"
--- (languages/loc.lua:82-89)。繁中(zht)归中文一路——繁简差异远小于中英差异，
--- 给繁中玩家看英文是倒退。
----------------------------------------------------------------
local I18N = {}

--当前译表。nil 表示"直接输出原文"，也就是简中/繁中那一路。
local cur = nil

--已有的译表。键是 loc.lua:5-17 里的 code。
local TABLES = {}

local function LoadTable(name)
    local ok, tbl = pcall(require, name)
    return (ok and type(tbl) == "table") and tbl or nil
end

--【中文一路不加载英文表】简中玩家占绝大多数，没必要为他们多读一个文件、
--多占一份内存。
local CHINESE = { zh = true, zhr = true, zht = true }

function I18N.SetLang(code)
    if code == nil or CHINESE[code] then
        cur = nil
        return
    end
    if TABLES.en == nil then
        TABLES.en = LoadTable("ipdst_lang_en") or false
    end
    --其它语言(俄语/韩语/葡语…)也退到英文：英文至少读得懂，中文读不懂。
    cur = TABLES.en or nil
end

--【谁来调】modmain 在加载时调一次。之所以不在本文件里直接读 LOC，是为了
--让这个模块能被测试单独载入(测试环境里没有 LOC)。
function I18N.Init(loc)
    local code = nil
    if loc ~= nil and loc.GetLocaleCode ~= nil then
        local ok, c = pcall(loc.GetLocaleCode)
        if ok then code = c end
    end
    I18N.SetLang(code)
    return code
end

--译。查不到就原样返回——绝不返回 nil，绝不返回空串。
--【为什么不判 type】调用点全部是源码里的字面量，传进来的一定是字符串；
--多一次 type() 是每行文案都要付的钱。
function I18N.T(s)
    if cur == nil then
        return s
    end
    return cur[s] or s
end

--给测试和诊断用：现在走的是哪一路
function I18N.IsTranslating()
    return cur ~= nil
end

return I18N
