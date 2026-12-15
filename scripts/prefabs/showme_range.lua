local assets=
{
    Asset("ANIM", "anim/winona_spotlight_placement.zip"),
    Asset("ANIM", "anim/firefighter_placement.zip"),
}
PLACER_SCALE = 1.5

local function MakeEnableHelper(config)
    return function(inst, enabled)
        if enabled then
            if inst.helper == nil then
                inst.helper = CreateEntity()
                --[[Non-networked entity]]
                inst.helper.entity:SetCanSleep(false)
                inst.helper.persists = false
                inst.helper.entity:AddTransform()
                inst.helper.entity:AddAnimState()
                inst.helper:AddTag("CLASSIFIED")
                inst.helper:AddTag("NOCLICK")
                inst.helper:AddTag("placer")

                local p_s_r = string.format(config.scale_format, PLACER_SCALE * config.rval)

                inst.helper.Transform:SetScale(p_s_r, p_s_r, p_s_r)
                inst.helper.AnimState:SetBank(config.bank)
                inst.helper.AnimState:SetBuild(config.build)
                inst.helper.AnimState:SetAddColour(config.r, config.g, config.b, 0) --光叠加，RGBA
                inst.helper.AnimState:PlayAnimation("idle")
                inst.helper.AnimState:SetLightOverride(1)
                inst.helper.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
                inst.helper.AnimState:SetLayer(LAYER_BACKGROUND)
                inst.helper.AnimState:SetSortOrder(1)
                inst.helper.entity:SetParent(inst.entity)
            end
        elseif inst.helper ~= nil then
            inst.helper:Remove()
            inst.helper = nil
        end
    end
end

OnEnableHelper_lhr = MakeEnableHelper({
    bank = "winona_spotlight_placement",
    build = "winona_spotlight_placement",
    r = .3, g = .3, b = .1,       --光叠加，RGBA橙黄
    rval = 1.063,      --40范围，圈似乎有点不圆...
    scale_format = "%0.3f",
})

OnEnableHelper_ocep = MakeEnableHelper({
    bank = "firefighter_placement",
    build = "firefighter_placement",
    r = 0, g = .2, b = .8,     --蓝紫
    rval = 1.25,
    scale_format = "%0.2f",
})

local function lhr_fn()     --避雷针
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.persists = false

    if not TheNet:IsDedicated() then
        inst:AddComponent("deployhelper")
        inst.components.deployhelper.onenablehelper = OnEnableHelper_lhr
    end
    --inst:ListenForEvent("onremove", function () inst:Remove() end)
    return inst
end

local function ocep_fn()        --大树干
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.persists = false

    if not TheNet:IsDedicated() then
        inst:AddComponent("deployhelper")
        inst.components.deployhelper.onenablehelper = OnEnableHelper_ocep
    end
	-- if RANGE_CHECK_TIME > 1 then
	-- 	inst:DoTaskInTime(RANGE_CHECK_TIME, function() inst:Remove() end)
	-- end

    return inst
end

return
		Prefab( "common/lhr_range_indicator", lhr_fn, assets),
		Prefab( "common/ocep_range_indicator", ocep_fn, assets)
