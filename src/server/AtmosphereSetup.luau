--!strict

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local isInitialized = false

local function getOrCreateLightingEffect(className: string, defaultName: string): Instance
	local existing = Lighting:FindFirstChildOfClass(className)
	if existing then
		return existing
	end

	local created = Instance.new(className)
	created.Name = defaultName
	created.Parent = Lighting
	return created
end

local AUTO_PROP_LIGHT_NAME = "AutoPropLight"
local AUTO_PROP_ANCHOR_NAME = "AutoPropLightAnchor"

local function configureMoonlitGothicLighting()
	Lighting.ClockTime = 0.8
	Lighting.Brightness = 2.1
	Lighting.Ambient = Color3.fromRGB(58, 56, 78)
	Lighting.OutdoorAmbient = Color3.fromRGB(76, 78, 108)
	Lighting.FogEnd = 100000

	local atmosphere = getOrCreateLightingEffect("Atmosphere", "SanctumAtmosphere") :: Atmosphere
	atmosphere.Density = 0.24
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(52, 54, 76)
	atmosphere.Decay = Color3.fromRGB(28, 28, 44)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 1.2

	local bloom = getOrCreateLightingEffect("BloomEffect", "SanctumBloom") :: BloomEffect
	bloom.Enabled = true
	bloom.Intensity = 0.55
	bloom.Size = 20
	bloom.Threshold = 1.25

	local colorCorrection = getOrCreateLightingEffect("ColorCorrectionEffect", "SanctumColorCorrection") :: ColorCorrectionEffect
	colorCorrection.Enabled = true
	colorCorrection.Brightness = 0.03
	colorCorrection.Contrast = 0.1
	colorCorrection.Saturation = -0.04
	colorCorrection.TintColor = Color3.fromRGB(228, 232, 255)
end

local function resolvePropLightTarget(prop: Instance): (BasePart?, Vector3?)
	if prop:IsA("BasePart") then
		local upperPos = prop.Position + Vector3.new(0, prop.Size.Y * 0.25, 0)
		return prop, upperPos
	end

	if prop:IsA("Model") then
		local hostPart: BasePart? = prop.PrimaryPart
		if not hostPart then
			local largestVolume = -1
			for _, descendant in prop:GetDescendants() do
				if descendant:IsA("BasePart") then
					local size = descendant.Size
					local volume = size.X * size.Y * size.Z
					if volume > largestVolume then
						largestVolume = volume
						hostPart = descendant
					end
				end
			end
		end

		if not hostPart then
			return nil, nil
		end

		local bboxCF, bboxSize = prop:GetBoundingBox()
		local upperPos = bboxCF.Position + Vector3.new(0, bboxSize.Y * 0.25, 0)
		return hostPart, upperPos
	end

	return nil, nil
end

local function attachPropPointLight(prop: Instance, color: Color3, range: number, brightness: number)
	-- Idempoten: jangan pasang dobel jika AutoPropLight sudah ada
	if prop:FindFirstChild(AUTO_PROP_LIGHT_NAME, true) then
		return
	end

	local hostPart, worldLightPos = resolvePropLightTarget(prop)
	if not hostPart or not worldLightPos then
		return
	end

	local anchor = hostPart:FindFirstChild(AUTO_PROP_ANCHOR_NAME)
	local attachment: Attachment
	if anchor and anchor:IsA("Attachment") then
		attachment = anchor
	else
		attachment = Instance.new("Attachment")
		attachment.Name = AUTO_PROP_ANCHOR_NAME
		attachment.Parent = hostPart
	end
	attachment.WorldPosition = worldLightPos

	local light = Instance.new("PointLight")
	light.Name = AUTO_PROP_LIGHT_NAME
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Parent = attachment
end

local function setupArenaPropLights(arena: Instance)
	local propsFolder = arena:FindFirstChild("Props")
	if not propsFolder then
		return
	end

	for _, child in propsFolder:GetChildren() do
		if string.find(child.Name, "GothicPillar", 1, true) then
			attachPropPointLight(child, Color3.fromRGB(165, 130, 255), 34, 1.8)
		elseif string.find(child.Name, "ArcaneAltar", 1, true) then
			attachPropPointLight(child, Color3.fromRGB(210, 165, 255), 46, 2.6)
		end
	end
end

local function polishArenaGreybox()
	local arena = Workspace:FindFirstChild("Arena")
	if not arena then
		warn("[AtmosphereSetup] Workspace.Arena tidak ditemukan; melewati polesan greybox arena.")
		return
	end

	-- Lantai utama arena -> Cobblestone gelap
	local floor = arena:FindFirstChild("lantai-kotak")
	if floor and floor:IsA("BasePart") then
		floor.Material = Enum.Material.Cobblestone
		floor.Color = Color3.fromRGB(48, 46, 56)
	end

	-- Dinding arena -> Slate gelap
	local walls = arena:FindFirstChild("Walls")
	if walls then
		for _, descendant in walls:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Material = Enum.Material.Slate
				descendant.Color = Color3.fromRGB(34, 32, 42)
			end
		end
	end

	-- Sembunyikan kotak debug SpawnPoints saat game berjalan
	local spawnPoints = arena:FindFirstChild("SpawnPoints")
	if spawnPoints then
		for _, child in spawnPoints:GetChildren() do
			if child:IsA("BasePart") then
				child.Transparency = 1
				child.CanCollide = false
				child.Anchored = true
			end
		end
	end

	-- Fokus cahaya redup ungu-emas di tengah arena (PlayerSpawn)
	local playerSpawn = arena:FindFirstChild("PlayerSpawn")
	if playerSpawn and playerSpawn:IsA("BasePart") then
		local existingLight = playerSpawn:FindFirstChildOfClass("PointLight")
		if not existingLight then
			local centerLight = Instance.new("PointLight")
			centerLight.Name = "SanctumCenterLight"
			centerLight.Color = Color3.fromRGB(168, 125, 255)
			centerLight.Range = 36
			centerLight.Brightness = 1.6
			centerLight.Parent = playerSpawn
		end
	end
	-- Auto-lighting untuk prop arena (GothicPillar & ArcaneAltar)
	setupArenaPropLights(arena)
end

local AtmosphereSetup = {}

function AtmosphereSetup.Init()
	if isInitialized then
		return
	end
	isInitialized = true

	configureMoonlitGothicLighting()
	polishArenaGreybox()
end

return AtmosphereSetup
