----
--- 核心采集器与内容适配共享的无状态工具。
---
--- 只做格式化、安全读取、文本拆行和 RPC 保护注册，不保存实体状态。
----

--文案的语言层，见 scripts/ipdst_i18n.lua 的文件头
local _L = require("ipdst_i18n").T

local U = {}

-- DST uses this literal as an error sentinel when an entity has no registered
-- STRINGS.NAMES entry.  It is not a real display name and must never win over
-- our prefab/name-override fallbacks.
local NAME_FALLBACKS = {}

local function ValidDisplayName(value)
    if type(value) ~= "string" then return nil end
    local trimmed = value:match("^%s*(.-)%s*$")
    if trimmed == "" then return nil end
    local upper = string.upper(trimmed)
    if upper == "MISSING NAME" or upper == "MISSING_NAME" or upper == "MISSINGNAME"
        or upper:match("^MISSING NAME[\r\n]") ~= nil then
        return nil
    end
    return value
end

function U.IsMissingName(value)
    return ValidDisplayName(value) == nil
end

function U.RegisterNameFallback(prefab, name)
    local key = prefab ~= nil and string.upper(tostring(prefab)) or nil
    name = ValidDisplayName(name)
    if key ~= nil and key ~= "" and name ~= nil then
        NAME_FALLBACKS[key] = name
    end
end

--【原版本身就没有名字的实体】官方 STRINGS.NAMES 里没有条目，原版悬停文字
--对它们什么都不显示(hoverer.lua:67-123 只在有左键动作时才拼名字)，但本面板
--能拿到鼠标下的任何实体，不补就会把英文 prefab id 原样当标题。
--只登记"原版确实无名、但玩家看得见摸得着"的；有官方名的一律不进这里。
--  moose_nesting_ground：麋鹿鹅的筑巢地(mooseegg.lua:198-230，无 inspectable、
--  无 NAMES，只有检查台词 DESCRIBE.MOOSE_NESTING_GROUND)。"麋鹿鹅"取官方 MOOSE1/2；
--  不叫"麋鹿鹅巢"：那是官方 MOOSENEST1/2，指蛋孵化后留下的巢(SGmooseegg.lua:99)，另一个实体。
local VANILLA_UNNAMED = {
    moose_nesting_ground = "麋鹿鹅筑巢地",
}
for prefab, name in pairs(VANILLA_UNNAMED) do
    U.RegisterNameFallback(prefab, _L(name))
end

--【漏翻译报告】名字解析到最后只能吐 prefab id 时，在日志里记一行(每个 prefab
--本次运行只记一次)，玩家发日志就能直接看到是哪个实体漏了名字，不用靠截图猜。
--不受诊断开关控制：漏名本身是要修的缺陷，关着诊断的普通玩家日志里也得有。
local missing_reported = {}
local function ReportMissingName(prefab)
    local key = tostring(prefab or "?")
    if missing_reported[key] then return end
    missing_reported[key] = true
    print("[IPDST] " .. _L"缺少显示名，暂用 prefab id: " .. key)
end

--蓝图的名字不在 STRINGS.NAMES 里。blueprint.lua:240-242 是给 AllRecipes 的
--**每一条**配方批量生成一个 "<配方名>_blueprint" prefab，名字在构造时按模板拼
--(:18 与 :229 subfmt(STRINGS.NAMES.BLUEPRINT_RARE, {item = STRINGS.NAMES[大写(配方名)]}))，
--所以那张表里永远查不到 ARMORDREADSTONE_BLUEPRINT 这种键。
--我们手里只有 prefab 字符串、没有实体，调不了 GetDisplayName，只能照同一条
--规则自己拼一次：armordreadstone_blueprint → 查 ARMORDREADSTONE(绝望石盔甲)
--→ 套进 "{item}蓝图" → "绝望石盔甲蓝图"。
--【为什么值得补】不补就会在掉落/配方/可制作这些行里原样吐出英文 id，
--与本模组"不把英文标识符摆给玩家看"的一贯规矩冲突。
--【底名查不到就放弃】官方在这种情况下填 STRINGS.NAMES.UNKNOWN("未知")，
--拼出来是"未知蓝图"——那等于什么都没说，不如退回上层继续兜底。
local function BlueprintName(prefab, names)
    if type(names) ~= "table" then return nil end
    local base = string.match(tostring(prefab), "^(.+)_blueprint$")
    if base == nil then return nil end
    local item = ValidDisplayName(names[string.upper(base)])
    if item == nil then return nil end
    local fmt = ValidDisplayName(names.BLUEPRINT_RARE)
    if fmt == nil then return nil end
    --【替换用函数而不是字符串】item 里若含 % 会被 gsub 当成转义序列。
    --{ } 在 Lua 模式里不是特殊字符，"{item}" 可以直接当字面量匹配。
    local ok, out = pcall(string.gsub, fmt, "{item}", function() return item end)
    return (ok and ValidDisplayName(out)) or nil
end

--【原版无名的附属实体：借主体的官方名】它们是某个主体生成的视觉附件，原版
--没有 NAMES 条目，但看上去就是主体的一部分，所以直接显示主体的名字。
--查表时现取 STRINGS.NAMES，不在加载时抄下来——语言包晚加载也能跟着变，
--中英文都不用另配译文。
--  archive_switch_pad：华丽基座脚下的地面底座(archive_props.lua switchfn 里
--    SpawnPrefab("archive_switch_pad")，无 inspectable)→ 官方 ARCHIVE_SWITCH 华丽基座
--  bullkelp_plant_leaves：公牛海带的水下叶子(bullkelp_plant.lua fn 里作为
--    inst.underwater 挂在植株下，带 DECOR)→ 官方 BULLKELP_PLANT 公牛海带
local VANILLA_ALIAS = {
    ARCHIVE_SWITCH_PAD = "ARCHIVE_SWITCH",
    BULLKELP_PLANT_LEAVES = "BULLKELP_PLANT",
}

local function RegisteredName(prefab)
    if prefab == nil then return nil end
    local key = string.upper(tostring(prefab))
    local strings = rawget(_G, "STRINGS")
    local names = type(strings) == "table" and strings.NAMES or nil
    local name = type(names) == "table" and ValidDisplayName(names[key]) or nil
    if name == nil and VANILLA_ALIAS[key] ~= nil and type(names) == "table" then
        name = ValidDisplayName(names[VANILLA_ALIAS[key]])
    end
    return name or NAME_FALLBACKS[key] or BlueprintName(prefab, names)
end

function U.FmtNumber(value)
    if type(value) ~= "number" then return "?" end
    return (string.format("%.2f", value):gsub("%.?0+$", ""))
end

function U.FmtTime(seconds)
    if type(seconds) ~= "number" then return "?" end
    seconds = math.max(0, math.floor(seconds + 0.5))
    local tuning = rawget(_G, "TUNING") or {}
    local daytime = tuning.TOTAL_DAY_TIME or 480
    local days = math.floor(seconds / daytime)
    local minutes = math.floor(seconds % daytime / 60)
    local secs = seconds % 60
    if days > 0 then return string.format(_L"%d天%d分", days, minutes) end
    if minutes > 0 then return string.format(_L"%d分%d秒", minutes, secs) end
    return string.format(_L"%d秒", secs)
end

--只查不报：用来试探"有没有名字"的地方用它，免得试探本身被记成漏翻译
function U.LookupName(prefab)
    return RegisteredName(prefab)
end

function U.PrefabName(prefab)
    local name = RegisteredName(prefab)
    if name ~= nil then return name end
    if prefab ~= nil then ReportMissingName(prefab) end
    return tostring(prefab or "?")
end

--【false 要原样返回】以前写成 `ok and value or nil`，方法正常返回 false 会被
--吞成 nil，于是所有 `SafeCall(x, "IsXxx") == false` 的分支永远走不到：云霄国度的
--花粉症"受抑制"、樱花林铋附魔的"已耗尽"、捕虫瓶草的"空"都因此成了死分支。
--只有"方法不存在"或"调用抛错"才返回 nil。
function U.SafeCall(object, method, ...)
    --【取字段这一步也得进 pcall】与下面 U.NetValue 同一个坑：Lua 里对数字取字段
    --直接抛错，没有元表的 userdata 取字段同样抛。object 来自第三方(比如
    --U.EntityName 传进来的 inst._name，约定是 netvar，但模组把它写成数字也拦不住)，
    --只判 ~= nil 挡不住这两种。
    local okf, fn = pcall(function() return object ~= nil and object[method] or nil end)
    if not okf or type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, object, ...)
    if ok then return value end
    return nil
end

-- Prefer the entity's dynamic display name (player names, upgraded medals,
-- adjectived items), but recover from the engine's MISSING NAME sentinel.
-- nameoverride covers normal DST aliases; _name covers Above the Clouds'
-- reconstruction_project, which networks the original building prefab key.
function U.EntityName(inst)
    if inst == nil then return "?" end

    local inspectable = inst.components ~= nil and inst.components.inspectable or nil
    local nameoverride = inst.nameoverride
        or (inspectable ~= nil and inspectable.nameoverride or nil)
    local networkname = U.SafeCall(inst._name, "value")
    local registered = RegisteredName(nameoverride)
        or RegisteredName(networkname)
        or RegisteredName(inst.prefab)

    local displayed = U.SafeCall(inst, "GetDisplayName")
    displayed = ValidDisplayName(displayed)
    if displayed ~= nil then
        -- EntityScript:SetPrefabName caches self.name when the entity spawns.
        -- A late-loaded Chinese language pack can therefore update STRINGS.NAMES
        -- while GetDisplayName still returns the old English base name.  Replace
        -- only that exact cached base inside the dynamic result, preserving
        -- adjectives, custom medal levels and player-assigned names.
        local assigned = ValidDisplayName(inst.name)
        local registered_is_localized = registered ~= nil and registered:find("[\128-\255]") ~= nil
        local assigned_is_ascii = assigned ~= nil and assigned:find("[\128-\255]") == nil
        if registered_is_localized and assigned_is_ascii
            and not (inst.HasTag ~= nil and inst:HasTag("player")) then
            local first, last = string.find(displayed, assigned, 1, true)
            if first ~= nil then
                return string.sub(displayed, 1, first - 1) .. registered
                    .. string.sub(displayed, last + 1)
            end
        end
        if registered ~= nil and (displayed == tostring(inst.prefab)
            or displayed == tostring(nameoverride)
            or displayed == tostring(networkname)) then
            return registered
        end
        return displayed
    end

    if registered ~= nil then return registered end

    local assigned = ValidDisplayName(inst.name)
    if assigned ~= nil then return assigned end
    networkname = ValidDisplayName(networkname)
    if networkname ~= nil then return networkname end
    nameoverride = ValidDisplayName(nameoverride)
    if nameoverride ~= nil then return nameoverride end
    if inst.prefab ~= nil then ReportMissingName(inst.prefab) end
    return tostring(inst.prefab or "?")
end

function U.SafeSave(object)
    local data = U.SafeCall(object, "OnSave")
    return type(data) == "table" and data or nil
end

--岛屿冒险与云霄国度的天气组件沿用同一套动态含水量模型。集中计算，避免
--两个按需适配器复制公式；只读 OnSave 的小型标量快照，不访问天气闭包。
--返回 "until"/"remaining"/"idle"，以及可用时的秒数。
function U.PrecipitationTime(data)
    if type(data) ~= "table" or data.precipmode ~= "dynamic" then return nil end
    if data.preciptype == "none" then
        if type(data.moisture) ~= "number" or type(data.moistureceil) ~= "number" then
            return nil
        end
        if type(data.moisturerate) ~= "number" or data.moisturerate <= 0 then
            return "idle"
        end
        return "until", math.max(0, (data.moistureceil - data.moisture) / data.moisturerate)
    elseif data.preciptype == "rain" then
        if type(data.moisture) ~= "number" or type(data.moisturefloor) ~= "number"
            or type(data.moistureceil) ~= "number"
            or data.moistureceil <= data.moisturefloor then return nil end
        --【速率不是常数，要沿含水量积分】官方每帧按当前含水量重算降水速率
        --(weather.lua:400-406 rate = 0.1 + 0.9*sin(p*PI)，p 随含水量走)，再以
        --moisture -= rate * dt * 10 扣水(:897)。拿当前这一刻的瞬时速率去除整段
        --水量，等于把一条正弦曲线当成水平线：雨刚落下时 p≈1、sin(PI)≈0、速率正好
        --压在下限 0.1 上，这么算会把剩余时间报大约五倍；p≈0.5 时又反过来报小。
        --改成沿含水量做数值积分：dt = dM / (rate(M) * 10)，取中点法 64 段。
        local span = data.moistureceil - data.moisturefloor
        local progress = math.max(0, math.min(1,
            (data.moisture - data.moisturefloor) / span))
        local peak = type(data.peakprecipitationrate) == "number"
            and data.peakprecipitationrate or nil
        local STEPS = 64
        local step, total = span * progress / STEPS, 0
        for i = 1, STEPS do
            local u = progress * (i - 0.5) / STEPS
            local rate = 0.1 + 0.9 * math.sin(u * math.pi)
            if peak ~= nil then rate = math.min(rate, peak) end
            if rate <= 0 then return nil end
            total = total + step / (rate * 10)
        end
        return "remaining", math.max(0, total)
    end
    return nil
end

function U.TaskRemaining(task)
    local getremaining = rawget(_G, "GetTaskRemaining")
    if task == nil then return nil end
    if type(getremaining) == "function" then
        local ok, remaining = pcall(getremaining, task)
        --官方 GetTaskRemaining 用 -1 当"没有任务/已过期"的哨兵(util.lua:851-856)，
        --用 math.max 压成 0 的话调用方拿到的是"还剩0秒"，而不是"没有这回事"。
        --拿到 -1 时也不再去走下面的 NextTime 兜底：官方那三个 -1 分支
        --(task 为 nil / NextTime 为 nil / 已过期)全都意味着没有有效倒计时。
        if ok and type(remaining) == "number" then
            return remaining >= 0 and remaining or nil
        end
    end
    local nexttime = type(task.NextTime) == "function" and U.SafeCall(task, "NextTime") or nil
    if type(nexttime) == "number" then
        local left = nexttime - U.GetTime()
        return left > 0 and left or nil
    end
    return nil
end

function U.IsValid(entity)
    if entity == nil then return false end
    if type(entity.IsValid) ~= "function" then return true end
    local ok, valid = pcall(entity.IsValid, entity)
    return ok and valid == true
end

function U.GetTime()
    local gettime = rawget(_G, "GetTime")
    return type(gettime) == "function" and gettime() or 0
end

--net 变量取值。【必须先判类型再取字段】Lua 里对数字取字段是直接抛错，不是
--返回 nil；原来只判 netvar ~= nil 就去读 .value，一旦某个字段实际是数字
--(模组换了实现、或字段同名不同义)，这个共用工具就会把调用它的那份适配带崩。
--userdata 没有元表时取字段同样会抛，所以连取字段这一步也包进 pcall。
function U.NetValue(netvar)
    local kind = type(netvar)
    if kind ~= "table" and kind ~= "userdata" then return nil end
    local ok, fn = pcall(function() return netvar.value end)
    if not ok or type(fn) ~= "function" then return nil end
    local ok2, value = pcall(fn, netvar)
    --【不能写成 ok2 and value or nil】net_bool 合法返回 false 时那个写法会退化成
    --nil，调用方就分不清"值为假"和"不是 netvar"。
    if not ok2 then return nil end
    return value
end

function U.Trim(text)
    return string.match(text or "", "^%s*(.-)%s*$") or ""
end

--把本地化文本的第一个完整冒号拆成“前缀/正文”。Lua pattern 的字符类按字节
--工作，不能写成 [:：]：全角冒号的三个 UTF-8 字节会各自成为匹配项，可能在
--普通汉字中间误命中并截断文本。能力勋章与棱镜的自由文本入口共用这一实现。
function U.SplitInfoPrefix(text)
    if type(text) ~= "string" then return nil, nil end
    local ascii = string.find(text, ":", 1, true)
    local full = string.find(text, "：", 1, true)
    local pos, width
    if ascii ~= nil and (full == nil or ascii < full) then
        pos, width = ascii, 1
    elseif full ~= nil then
        pos, width = full, #"："
    end
    if pos == nil then return nil, nil end
    local prefix = string.sub(text, 1, pos + width - 1)
    local value = U.Trim(string.sub(text, pos + width))
    if value == "" then return nil, nil end
    return prefix, value
end

function U.DisplayWidth(text)
    local width = 0
    for char in string.gmatch(text or "", "[%z\1-\127\194-\244][\128-\191]*") do
        width = width + (#char > 1 and 1 or 0.55)
    end
    return width
end

--注册函数由 mod 环境传入，使三个网络子系统复用同一层错误隔离。
function U.RegisterRPC(register, diag, namespace, name, fn)
    register(namespace, name, function(...)
        diag.Guard("RPC:" .. name, fn, ...)
    end)
end

--按完整 JSON 行切分 RPC 负载。实体信息与世界信息共用这一算法：既不劈开
--UTF-8 字符，也把数组逗号和协议外壳的空间算进保守预算。单行超限时让它
--独占一批，交由调用方照常编码并报告真正的失败。
function U.BatchRows(rows, budget, reserve)
    local room = math.max(120, (budget or 700) - (reserve or 56))
    local batches, current, size = {}, {}, 0
    local codec = rawget(_G, "json")
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        local ok, encoded = false, nil
        if type(codec) == "table" and type(codec.encode) == "function" then
            ok, encoded = pcall(codec.encode, row)
        end
        local bytes = ok and encoded ~= nil and #encoded or 0
        if size > 0 and size + bytes > room then
            table.insert(batches, current)
            current, size = {}, 0
        end
        table.insert(current, row)
        size = size + bytes + 1
    end
    if #current > 0 or #batches == 0 then table.insert(batches, current) end
    return batches
end

--与 BatchRows 同一套切分算法，但返回**已编码的行字符串**而不是行表。
--【为什么要有它】原来的流程把同一份数据编码了两遍：BatchRows 为了量尺寸
--把每一行 json.encode 一次(结果只取 #encoded 然后丢掉)，调用方再把整批
--encode 一次。实测 20 行的应答共 400 微秒，其中 188 微秒花在这第二遍上。
--切分边界与 BatchRows 逐字一致(量尺算法一个字没动)，调用方用
--  '{"g":'..echo..',"i":'..i..',"n":'..n..',"r":['..table.concat(batch, ",")..']}'
--拼出来的 r 数组与 json.encode(整批) 逐字节相同；外壳只有四个键的顺序可能
--与 pairs() 不同，客户端走 json.decode 不关心键序。
--编不出来的行放一个 false 占位：调用方发现就整批放弃并上报，与原来
--"整批 encode 失败"的行为一致。
function U.BatchEncodedRows(rows, budget, reserve)
    local room = math.max(120, (budget or 700) - (reserve or 56))
    local batches, current, size = {}, {}, 0
    local codec = rawget(_G, "json")
    for _, row in ipairs(type(rows) == "table" and rows or {}) do
        local ok, encoded = false, nil
        if type(codec) == "table" and type(codec.encode) == "function" then
            ok, encoded = pcall(codec.encode, row)
        end
        if not (ok and type(encoded) == "string") then encoded = nil end
        local bytes = encoded ~= nil and #encoded or 0
        if size > 0 and size + bytes > room then
            table.insert(batches, current)
            current, size = {}, 0
        end
        table.insert(current, encoded or false)
        size = size + bytes + 1
    end
    if #current > 0 or #batches == 0 then table.insert(batches, current) end
    return batches
end

--一批已编码的行 → 完整 payload；有编不出来的行就返回 nil(调用方上报失败)
function U.JoinBatch(prefix, batch)
    for k = 1, #batch do
        if batch[k] == false then return nil end
    end
    return prefix .. table.concat(batch, ",") .. "]}"
end

--这一批里第一个编不出来的行的序号，只给失败上报用
function U.BadRow(batch)
    for k = 1, #batch do
        if batch[k] == false then return k end
    end
    return nil
end

function U.PrefabCountText(entities)
    if type(entities) ~= "table" then return nil end
    local counts = {}
    for _, entity in ipairs(entities) do
        if U.IsValid(entity) and entity.prefab ~= nil then
            counts[entity.prefab] = (counts[entity.prefab] or 0) + 1
        end
    end
    local parts = {}
    for prefab, count in pairs(counts) do
        table.insert(parts, U.PrefabName(prefab) .. (count > 1 and ("x" .. count) or ""))
    end
    table.sort(parts)
    return #parts > 0 and table.concat(parts, " ") or nil
end

--运行时说明通常是静态本地化字符串。按字符串本身缓存拆行结果：语言包晚加载或
--切换语言后字符串值会变化，自然得到另一份缓存，不会把旧语言锁死。
local line_cache = {}
function U.TextLines(block)
    if type(block) ~= "string" or block == "" then return nil end
    local cached = line_cache[block]
    if cached ~= nil then return cached end

    local lines, seen = {}, {}
    for line in string.gmatch(block .. "\n", "([^\r\n]*)[\r\n]+") do
        line = U.Trim(line):gsub("^%-%s*", ""):gsub("^•%s*", "")
        if line ~= "" and not seen[line] then
            seen[line] = true
            table.insert(lines, line)
        end
    end
    line_cache[block] = lines
    return lines
end

return U
