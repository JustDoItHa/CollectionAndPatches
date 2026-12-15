--PrefabFiles = { "showme_range" }	--加载prefab文件
table.insert(PrefabFiles, "showme_range")

local showmePRL = {		--显示范围的物品列表
	{ prefab = "oceantree_pillar", indicator = "ocep_range_indicator", always = true },
	{ prefab = "lightning_rod", indicator = "lhr_range_indicator" },
	{ prefab = "nightstick", indicator = "lhr_range_indicator" },		--星辰锤，不妥协添加了避雷针标签，当然，没不妥协是不显示范围的
	{ prefab = "fimbul_axe", indicator = "lhr_range_indicator" },		--棱镜电气斧
	{ prefab = "tourmalinecore", indicator = "lhr_range_indicator" },	--棱镜电气石
}

local function RemoveIndicator(inst)
	local showme_range = inst._showme_range
	if showme_range then
		if showme_range.Remove then
			showme_range:Remove()
		end
		inst._showme_range = nil
	end
end

local function ShouldShowIndicator(inst, always)
	return always or inst:HasTag("lightningrod")
end

local function CanShowInWorld(inst)
	if inst.components.inventory ~= nil then
		return false
	end
	local invitem = inst.components.inventoryitem
	return invitem == nil or invitem.owner == nil
end

local function SpawnIndicator(inst, indicator, always)
	if (inst.IsValid and not inst:IsValid()) or not inst.Transform
			or not ShouldShowIndicator(inst, always) or not CanShowInWorld(inst) then
		RemoveIndicator(inst)
		return
	end
	RemoveIndicator(inst)
	local showme_range = _G.SpawnPrefab(indicator)
	if showme_range == nil then
		return
	end
	local x, _, z = inst.Transform:GetWorldPosition()
	showme_range.Transform:SetPosition(x, 0, z)
	inst._showme_range = showme_range
end

for k, v in pairs(showmePRL) do
	local prefab = type(v) == "table" and v.prefab or v
	local indicator = type(v) == "table" and v.indicator or (k == 1 and "ocep_range_indicator" or "lhr_range_indicator")
	local always = type(v) == "table" and v.always or k == 1
	AddPrefabPostInit(prefab, function(inst)
		inst:DoTaskInTime(.5, function()
			if inst.IsValid and not inst:IsValid() then
				return
			end
			SpawnIndicator(inst, indicator, always)

			inst:ListenForEvent("onpickup", function()	--监听拾取
				RemoveIndicator(inst)
			end)
			inst:ListenForEvent("equipped", function()	--监听装备
				RemoveIndicator(inst)
			end)
			inst:ListenForEvent("ondropped", function()	--监听丢弃
				SpawnIndicator(inst, indicator, always)
			end)
			inst:ListenForEvent("onremove", function()		--监听建筑物品是否被移除，若移除了范围圈圈也跟着移除
				RemoveIndicator(inst)
			end)
		end)
	end)
end
