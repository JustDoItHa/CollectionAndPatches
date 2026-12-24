local upvaluehelper = require "utils/upvaluehelp_cap"
local moonbeastspawner = require "components/moonbeastspawner"

-- 兼容说明（对照 build 768999 验证）：
-- DoSpawn 的离屏(IsAsleep)分支对 FindWalkableOffset 的返回值不做 nil 检查直接取 offset.x；
-- 最新签名中第6个参数是 ignore_walls 而非 allow_water（allow_water 缺省为 false，水域被拒绝），
-- 当月台位于非陆地地块（海洋等，如填海/开渠模组改变地形后）时所有寻点落水返回 nil，
-- 导致每3秒报 "attempt to index local 'offset' (a nil value)"。
-- 修复：离屏且非陆地的月台在刷怪前用 workable:Destroy 击碎——
-- 原版 ToggleMoonCharge 的 workleft<=0 分支会掉落月岩、弹出法杖并 Stop 刷怪任务，干净结束满月事件；
-- 码头(MONKEY_DOCK)属于陆地地块，不受影响。
local DoSpawn = upvaluehelper.Get(moonbeastspawner.Start, "DoSpawn")
if type(DoSpawn) == "function" then
    local function new_DoSpawn(inst, self, ...)
        if inst:IsAsleep() then
            if not IsLandTile(TheWorld.Map:GetTileAtPoint(inst:GetPosition():Get())) then
                -- workable 缺失时也直接跳过刷怪，避免落入原版崩溃分支
                if inst.components.workable ~= nil then
                    inst.components.workable:Destroy(inst)
                end
                return
            end
            -- 兜底：陆地月台若被水域完全包围（孤岛）离屏分支仍可能取到 nil offset，
            -- 捕获错误防止服务器崩溃；仅记录一次日志，不击碎月台（保护玩家财产），
            -- 离屏期间暂停刷怪，玩家靠近(唤醒)后走原版安全分支恢复正常
            local ok, err = pcall(DoSpawn, inst, self, ...)
            if not ok and not inst._cap_do_spawn_err then
                inst._cap_do_spawn_err = true
                print("[fix_moon_beast_error] 月台离屏DoSpawn错误: " .. tostring(err))
            end
            return
        end
        return DoSpawn(inst, self, ...)
    end
    upvaluehelper.Set(moonbeastspawner.Start, "DoSpawn", new_DoSpawn)
end