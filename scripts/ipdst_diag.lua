----
--- 统一错误上报（错误诊断 / 崩溃恢复类模组的对接基础）
---
--- 目标有两条：
---   1. 本模组的任何异常都不该把游戏带崩。每一处"每帧执行"与"事件回调"
---      的入口都套上 Guard —— 出错就退化成"这一帧不画"，而不是抛到引擎。
---   2. 一旦出错，日志里那一行必须能被人和工具直接归因到本模组：
---      模组名、版本、运行端、出错的子系统、原始错误、完整调用栈，
---      一条不少。CNM 这类"深度解析错误报告并定位异常模组"的工具，
---      吃的就是这种信息；写得含糊的错误行它也认不出是谁的。
---
--- 【为什么要限流】崩溃恢复类模组会拦下错误让游戏继续跑，于是同一个
--- 每帧异常会被反复触发。不限流的话几分钟就能写出上百兆日志，反而把
--- 真正有用的上下文冲掉。这里同一个错误只详细打印一次，之后只累计计数。
---
--- 本文件在游戏环境(game env)加载：
---   · scripts/ 下的文件   require("ipdst_diag")
---   · mod 环境的 main/*   GLOBAL.require("ipdst_diag")
----

local DIAG = {}

DIAG.MOD = "信息面板DST"

--最近若干条错误摘要，供外部工具/排障时读取(GLOBAL.IPDST_DIAG.recent)
DIAG.recent = {}
local RECENT_MAX = 8

--同一错误详细打印一次，之后每累计到这个次数补一行汇总
local SUMMARY_EVERY = 200
local seen = {}

local function cfg()
    return (rawget(_G, "TUNING") or {}).IPDST or {}
end

function DIAG.Version()
    return tostring(cfg().version or "?")
end

--运行端。取不到就写"?"，绝不因为诊断代码本身再抛一次
function DIAG.Side()
    local net = rawget(_G, "TheNet")
    if net == nil then return "?" end
    local ok, dedicated = pcall(net.IsDedicated, net)
    if ok and dedicated then return "专用服务器" end
    local ok2, isserver = pcall(net.GetIsServer, net)
    if ok2 and isserver then return "主机" end
    return "客户端"
end

--统一前缀：[信息面板DST v1.4.2|客户端|面板刷新]
--固定字段、固定顺序、方括号包裹——人扫一眼就知道是谁，
--工具按 "[信息面板DST " 前缀也能直接抓出本模组的全部行
function DIAG.Tag(sub)
    return string.format("[%s v%s|%s|%s]", DIAG.MOD, DIAG.Version(),
        DIAG.Side(), tostring(sub or "未分类"))
end

--普通通知(非异常)：同样带前缀，方便一起抓
function DIAG.Notice(sub, msg)
    print(DIAG.Tag(sub) .. " " .. tostring(msg))
end

--错误上报。err 为原始错误，tb 为调用栈(可空)
function DIAG.Report(sub, err, tb)
    local emsg = tostring(err)
    --去重键取"子系统 + 错误首行"：同一个 bug 每帧触发只算一条
    local first = string.match(emsg, "^[^\n]*") or emsg
    local key = tostring(sub) .. "|" .. first
    local rec = seen[key]

    if rec == nil then
        seen[key] = { count = 1 }
        print(DIAG.Tag(sub) .. " 异常: " .. emsg)
        if tb ~= nil and tb ~= "" then
            print(tostring(tb))
        end
        print(DIAG.Tag(sub) .. " ↑ 以上异常同类只详报一次，后续仅计数")
        table.insert(DIAG.recent, {
            sub = tostring(sub), err = first, tag = DIAG.Tag(sub),
        })
        while #DIAG.recent > RECENT_MAX do table.remove(DIAG.recent, 1) end
        return
    end

    rec.count = rec.count + 1
    if rec.count % SUMMARY_EVERY == 0 then
        print(string.format("%s 同一异常已累计 %d 次: %s",
            DIAG.Tag(sub), rec.count, first))
    end
end

----------------------------------------------------------------
-- 带调用栈的保护调用。返回 ok, 第一个返回值
-- (本模组的边界函数要么无返回值，要么只返回一个表，够用)
--
-- 【为什么要为它专门写成零分配】Guard 在两条最热的路径上：客户端每帧两次
-- (面板 breaker + 原版悬停文字压制)，服务端每次采集十几次(分节 + 各适配)。
-- 原来的写法每次调用分配三样东西：{...} 参数表、调用主体闭包、错误处理器闭包。
-- 实测 lua5.1：0.65 微秒 / 432 字节一次。客户端 120 次/秒就是约 44 KB/秒纯垃圾，
-- 服务端 10 人服约 69 KB/秒——CPU 可以忽略，但这是本模组喂给 GC 的绝对主力。
--
-- 现在：错误处理器提到模块级建一次；参数走固定槽位 + 常驻蹦床，
-- 六个参数以内零分配(本模组所有调用点都在六个以内)，更多参数退回原来的变参路径。
-- 实测降到 0.20 微秒 / 0 字节，traceback 一字不少。
--
-- 【嵌套是安全的】Sec_External 的 provider guard 就嵌在 Collect 的 Guard 里。
-- 蹦床被调用的第一件事就是把槽位读进求值栈，之后不再读，所以内层把槽位覆盖掉
-- 也影响不到已经在跑的外层。
-- 【槽位用完必须清掉】否则模块级变量会长期持有 target/player 的引用，
-- 挡住已经被移除的实体被回收。
-- 【唯一的使用约束】被保护的函数不能靠 select("#", ...) 判断"收到几个参数"——
-- 快路一律按六个形参调用，尾部补 nil。本模组所有调用点传的都是定参函数，
-- 新增调用点若是变参函数，要么改成定参，要么传第七个参数走变参路径。
----------------------------------------------------------------
local TB = nil
local function HANDLER(e)
    --【必须在这里取栈】xpcall 返回之后栈已经展开，
    --那时候再 traceback 只能看到调用点，看不到真正出错的行
    TB = debug.traceback(tostring(e), 2)
    return e
end

local S_fn, S_a, S_b, S_c, S_d, S_e, S_f
local function TRAMPOLINE()
    local fn, a, b, c, d, e, f = S_fn, S_a, S_b, S_c, S_d, S_e, S_f
    return fn(a, b, c, d, e, f)
end

function DIAG.Guard(sub, fn, ...)
    if type(fn) ~= "function" then
        DIAG.Report(sub, "Guard 收到的不是函数: " .. type(fn))
        return false, nil
    end
    local n = select("#", ...)
    TB = nil
    local ok, res
    if n <= 6 then
        --固定槽位快路：不建表、不建闭包
        local pa, pb, pc, pd, pe, pf = S_fn, S_a, S_b, S_c, S_d, S_e
        local pg = S_f
        S_fn, S_a, S_b, S_c, S_d, S_e, S_f = fn, ...
        ok, res = xpcall(TRAMPOLINE, HANDLER)
        --还原外层的槽位(嵌套调用时外层还要继续用)，同时不留引用
        S_fn, S_a, S_b, S_c, S_d, S_e, S_f = pa, pb, pc, pd, pe, pf, pg
    else
        local args = { ... }
        ok, res = xpcall(function() return fn(unpack(args, 1, n)) end, HANDLER)
    end
    if not ok then
        DIAG.Report(sub, res, TB)
    end
    TB = nil
    return ok, res
end

--连续失败熔断器：给每帧执行的入口用。
--连续失败到上限就停掉这个子系统，打印一条明确的停用行——
--既不刷屏，也不会让玩家对着一块坏掉的界面莫名其妙。
function DIAG.MakeBreaker(sub, limit, on_trip)
    local fails, tripped = 0, false
    return function(fn, ...)
        if tripped then return false end
        local ok = DIAG.Guard(sub, fn, ...)
        if ok then
            fails = 0
            return true
        end
        fails = fails + 1
        if fails >= (limit or 30) then
            tripped = true
            DIAG.Notice(sub, string.format(
                "连续 %d 次异常，本次游戏内已停用该功能以免继续刷日志；"
                .. "模组其余部分不受影响，重进游戏即可恢复", fails))
            if on_trip ~= nil then pcall(on_trip) end
        end
        return false
    end
end

--排障摘要：一行给出版本/端/最近错误，贴日志时先看这一行
function DIAG.Summary()
    local parts = { string.format("%s v%s 运行于%s",
        DIAG.MOD, DIAG.Version(), DIAG.Side()) }
    if #DIAG.recent == 0 then
        table.insert(parts, "无异常记录")
    else
        for _, r in ipairs(DIAG.recent) do
            table.insert(parts, r.sub .. ": " .. r.err)
        end
    end
    return table.concat(parts, " / ")
end

--对外可读(排障时在控制台敲 IPDST_DIAG.Summary() 即可)
rawset(_G, "IPDST_DIAG", DIAG)

return DIAG
