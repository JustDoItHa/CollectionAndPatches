----
--- 【附魔-强化】客户端标签/配色表（从其 scripts/enums/hh_hoverer.lua 提取）
---
--- 为什么需要这张表：其服务端 handleFormatStr 只写 bool 和 str 两个字段，
--- 标签文字(name)与配色(str_color)不过网络，由客户端本地枚举表补齐。
--- 只有 hh_99_special_01..04 这4项服务端会覆盖发送。
---
--- 【只留仍归它管的键】v1.4.0 起常规信息(血量/伤害/护甲/食用/工具…)全部由
--- 本模组自采，那些键在面板上已整体压掉(ipdst_panel 的 SUPERSEDED)，标签自然
--- 也没人查了；连同它三条发送代码被注释掉的死行(hh_11_naughty_value 淘气值、
--- hh_99_painter 画师、hh_32_hh_equip_star 星级)一并删除。
--- 运行时仍优先 require 其原表（自动跟随该模组更新），失败才用这份内嵌副本。
----
--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头
local _L = require("ipdst_i18n").T

local FALLBACK = {
    ["hh_01_name"]        = { name = "    ",     str_color = { 1.0, 0.949, 0.0, 1.0 } },
    ["hh_02_boss_equip"]  = { name = _L"星级:",     str_color = { 1.0, 0.0, 0.0, 1.0 } },
    ["hh_31_hh_tag"]      = { name = _L"特殊标签:", str_color = { 0.8235, 0.549, 0.8235, 1.0 } },
    ["hh_32_hh_gem"]      = { name = _L"宝石:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_32_hh_gem_check"] = { name = _L"前置条件:", str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_32_hh_equip"]    = { name = _L"附魔:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_32_hh_equip_suit"] = { name = _L"套装:",   str_color = { 0.3961, 1.0, 0.0, 1.0 } },
    ["hh_32_hh_monster"]  = { name = _L"强化:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_32_hh_save"]     = { name = _L"归属:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_32_hh_player"]   = { name = _L"属性:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_33_hh_follow"]   = { name = _L"主仆强化:", str_color = { 1.0, 0.0431, 0.0, 1.0 } },
    ["hh_33_hh_level"]    = { name = _L"等级:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_34_boss_equip"]  = { name = _L"绑定:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_99_special_01"]  = { name = _L"特殊:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_99_special_02"]  = { name = _L"特殊:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_99_special_03"]  = { name = _L"特殊:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_99_special_04"]  = { name = _L"特殊:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_99_idle"]        = { name = _L"动画:",     str_color = { 1.0, 0.4, 0.0, 1.0 } },
    ["hh_99_path"]        = { name = _L"路径:",     str_color = { 1.0, 0.0431, 0.0, 1.0 } },
    ["hh_99_exception"]   = { name = _L"异常:",     str_color = { 1.0, 0.0431, 0.0, 1.0 } },
}

local ENUM = FALLBACK
--优先取【附魔-强化】的实时表：模组脚本目录是共用搜索路径，
--其自身 widget 也是这样 require 的。校验表内容确认拿对了模组。
local ok, live = pcall(require, "enums/hh_hoverer")
if ok and type(live) == "table" and type(live["hh_32_hh_equip"]) == "table" then
    ENUM = setmetatable({}, { __index = function(_, k)
        return live[k] or FALLBACK[k]
    end })
end

return ENUM
