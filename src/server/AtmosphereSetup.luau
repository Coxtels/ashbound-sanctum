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

local function configureDarkGothicLighting()
	Lighting.ClockTime = 0.5
	Lighting.Brightness = 1.4
	Lighting.Ambient = Color3.fromRGB(28, 24, 38)
	Lighting.OutdoorAmbient = Color3.fromRGB(36, 32, 52)
	Lighting.FogEnd = 100000

	local atmosphere = getOrCreateLightingEffect("Atmosphere", "SanctumAtmosphere") :: Atmosphere
	atmosphere.Density = 0.36
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(26, 22, 36)
	atmosphere.Decay = Color3.fromRGB(16, 12, 24)
	atmosphere.Glare = 0.1
	atmosphere.Haze = 1.8

	local bloom = getOrCreateLightingEffect("BloomEffect", "SanctumBloom") :: BloomEffect
	bloom.Enabled = true
	bloom.Intensity = 0.65
	bloom.Size = 22
	bloom.Threshold = 1.2

	local colorCorrection = getOrCreateLightingEffect("ColorCorrectionEffect", "SanctumColorCorrection") :: ColorCorrectionEffect
	colorCorrection.Enabled = true
	colorCorrection.Brightness = -0.04
	colorCorrection.Contrast = 0.14
	colorCorrection.Saturation = -0.08
	colorCorrection.TintColor = Color3.fromRGB(235, 228, 255)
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
end

local AtmosphereSetup = {}

function AtmosphereSetup.Init()
	if isInitialized then
		return
	end
	isInitialized = true

	configureDarkGothicLighting()
	polishArenaGreybox()
end

return AtmosphereSetup
