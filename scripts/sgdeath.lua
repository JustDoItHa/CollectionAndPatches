--抄自夜雨空心 noe开服脚本 无敌sg进入死亡崩溃 (多出现于通过代码强制杀死玩家，例如 影天体 在夜雨r的过程中 击杀夜雨)
--完整复刻官方 death.onexit 的清理逻辑，仅将致命的 assert(false, "Left death state.") 改为广播提示并重新进入死亡
AddStategraphPostInit("wilson", function(self)
    self.states.death.onexit = function(inst)
        if inst.sg.mem.wx_chassis_build then
            inst.sg.mem.wx_chassis_build = nil
            inst.AnimState:ClearOverrideBuild("wx_chassis")
            if inst.components.rider ~= nil and inst.components.rider:IsRiding() then
                --should not happen
                inst.Transform:SetSixFaced()
            else
                inst.Transform:SetFourFaced()
            end
        end
        if inst.sg.statemem.vinesaving then
            return
        elseif inst.components.revivablecorpse == nil then
            --You should never leave this state once you enter it!
            -- assert(false, "Left death state.") -- 官方报错直接崩溃
            if inst.components.playercontroller ~= nil then
                inst.components.playercontroller:Enable(true)
            end
            if inst.components.health ~= nil and not inst.components.health:IsDead() then -- 再次进入死亡
                if TheWorld ~= nil and TheWorld.ismastersim then
                    local name = inst.name or (inst.GetDisplayName ~= nil and inst:GetDisplayName()) or tostring(inst)
                    TheNet:Announce(name .. "触发了(Left death state)，尝试再次进入死亡，如果出现奇怪问题，建议重进游戏")
                end
                inst:PushEvent("death")
                print("再次进入死亡")
            end
        end
        inst.charlie_vinesave = nil
        if inst.sg.statemem.dovinesave then
            inst.AnimState:ClearOverrideBuild("winona_death")
        end
        inst:SetCameraDistance()
    end
end)
