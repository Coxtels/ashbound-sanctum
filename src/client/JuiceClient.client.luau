--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes") :: ModuleScript)
local SoundConfig = require(Shared:WaitForChild("SoundConfig") :: ModuleScript)

-- Pengaturan cepat fitur Game Feel / Juice
local SHAKE_ENABLED = true
local FLASH_ENABLED = true
local SFX_ENABLED = true

local TRAUMA_DECAY_RATE = 1.65
local MAX_SHAKE_OFFSET = 1.15
local HIT_FLASH_DURATION = 0.14
local VIGNETTE_FADE_DURATION = 0.35

local DAMAGE_TAG_COLORS: { [string]: Color3 } = {
	Projectile = Color3.fromRGB(242, 237, 228), -- #F2EDE4 Putih gading
	Melee = Color3.fromRGB(255, 77, 90), -- #FF4D5A Merah darah terang
	Chain = Color3.fromRGB(196, 124, 255), -- #C47CFF Ungu arcane
	Nova = Color3.fromRGB(255, 184, 77), -- #FFB84D Emas menyala
	Fire = Color3.fromRGB(255, 122, 41), -- #FF7A29 Oranye bara
	Heal = Color3.fromRGB(92, 230, 138), -- #5CE68A Hijau runik
}

local localPlayer = Players.LocalPlayer :: Player
local playerGui = localPlayer:WaitForChild("PlayerGui")

local function getOrCreateVfxFolder(): Folder
	local existing = Workspace:FindFirstChild("ClientVfx")
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = "ClientVfx"
	folder.Parent = Workspace
	return folder
end

-- =========================================================
-- E. Plug-and-Play SFX Helper
-- =========================================================
local function playSound(soundKey: string, worldPos: Vector3?)
	if not SFX_ENABLED then
		return
	end

	local soundDef = SoundConfig.Get(soundKey)
	if not soundDef or soundDef.id == "" then
		return
	end

	local sound = Instance.new("Sound")
	sound.Name = `SFX_{soundKey}`
	sound.SoundId = soundDef.id
	sound.Volume = soundDef.volume

	local minPitch = soundDef.pitchMin
	local maxPitch = math.max(minPitch, soundDef.pitchMax)
	sound.PlaybackSpeed = minPitch + (math.random() * (maxPitch - minPitch))

	if worldPos then
		local emitter = Instance.new("Part")
		emitter.Name = `SoundEmitter_{soundKey}`
		emitter.Size = Vector3.new(0.2, 0.2, 0.2)
		emitter.Transparency = 1
		emitter.Anchored = true
		emitter.CanCollide = false
		emitter.CanQuery = false
		emitter.CanTouch = false
		emitter.CastShadow = false
		emitter.CFrame = CFrame.new(worldPos)
		emitter.Parent = getOrCreateVfxFolder()

		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = 85
		sound.Parent = emitter
		sound:Play()

		Debris:AddItem(emitter, 5)
		sound.Ended:Once(function()
			if emitter.Parent then
				emitter:Destroy()
			end
		end)
	else
		sound.Parent = SoundService
		sound:Play()

		Debris:AddItem(sound, 5)
		sound.Ended:Once(function()
			if sound.Parent then
				sound:Destroy()
			end
		end)
	end
end

-- =========================================================
-- A. Enemy Hit Flash (Highlight reuse, no stacking)
-- =========================================================
local activeFlashTweens: { [Model]: Tween } = {}
local flashTokens: { [Model]: number } = {}

local function triggerEnemyHitFlash(enemyModel: Model)
	if not FLASH_ENABLED then
		return
	end

	if not enemyModel:IsDescendantOf(Workspace) then
		return
	end

	local existingTween = activeFlashTweens[enemyModel]
	if existingTween then
		existingTween:Cancel()
		activeFlashTweens[enemyModel] = nil
	end

	local existingHighlight = enemyModel:FindFirstChild("HitFlashHighlight")
	local highlight: Highlight
	if existingHighlight and existingHighlight:IsA("Highlight") then
		highlight = existingHighlight
	else
		highlight = Instance.new("Highlight")
		highlight.Name = "HitFlashHighlight"
		highlight.Adornee = enemyModel
		highlight.Parent = enemyModel
	end

	highlight.FillColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.15
	highlight.OutlineTransparency = 1
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded

	local token = (flashTokens[enemyModel] or 0) + 1
	flashTokens[enemyModel] = token

	local tween = TweenService:Create(
		highlight,
		TweenInfo.new(HIT_FLASH_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FillTransparency = 1 }
	)
	activeFlashTweens[enemyModel] = tween
	tween:Play()

	task.delay(HIT_FLASH_DURATION + 0.03, function()
		if flashTokens[enemyModel] ~= token then
			return
		end
		flashTokens[enemyModel] = nil
		activeFlashTweens[enemyModel] = nil
		if highlight.Parent then
			highlight:Destroy()
		end
	end)
end

-- =========================================================
-- B. Floating Damage & Heal Numbers
-- =========================================================
local function spawnFloatingNumber(worldPos: Vector3, text: string, color: Color3, isEmphasized: boolean)
	local offsetX = (math.random() * 2.4) - 1.2
	local offsetZ = (math.random() * 2.4) - 1.2
	local startPos = worldPos + Vector3.new(offsetX, 1.4, offsetZ)
	local endPos = startPos + Vector3.new(0, 2.5, 0)

	local anchor = Instance.new("Part")
	anchor.Name = "FloatingDamageAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.CFrame = CFrame.new(startPos)
	anchor.Parent = getOrCreateVfxFolder()

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DamageNumberGui"
	billboard.Size = UDim2.fromOffset(96, 40)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 95
	billboard.LightInfluence = 0
	billboard.Adornee = anchor
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Name = "ValueLabel"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = text
	label.TextColor3 = color
	label.TextSize = if isEmphasized then 23 else 19
	label.TextTransparency = 0
	label.Parent = billboard

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 0, 0)
	stroke.Thickness = 2.2
	stroke.Transparency = 0
	stroke.Parent = label

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0.55
	uiScale.Parent = label

	-- Pop-in scale
	local popInTween = TweenService:Create(
		uiScale,
		TweenInfo.new(0.1, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = if isEmphasized then 1.18 else 1.08 }
	)
	popInTween:Play()

	task.delay(0.1, function()
		if uiScale.Parent then
			TweenService:Create(
				uiScale,
				TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Scale = 1.0 }
			):Play()
		end
	end)

	-- Melayang naik 2.5 studs selama 0.65 detik
	local floatDuration = 0.65
	TweenService:Create(
		anchor,
		TweenInfo.new(floatDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.new(endPos) }
	):Play()

	-- Memudar halus di paruh akhir
	task.delay(0.28, function()
		if label.Parent then
			TweenService:Create(
				label,
				TweenInfo.new(0.37, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ TextTransparency = 1 }
			):Play()
		end
		if stroke.Parent then
			TweenService:Create(
				stroke,
				TweenInfo.new(0.37, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Transparency = 1 }
			):Play()
		end
	end)

	Debris:AddItem(anchor, floatDuration + 0.08)
end

-- =========================================================
-- C. Trauma Camera Shake
-- =========================================================
local trauma = 0
local wasShaking = false

local function addTrauma(amount: number)
	if not SHAKE_ENABLED then
		return
	end
	trauma = math.clamp(trauma + amount, 0, 1)
end

RunService.RenderStepped:Connect(function(dt: number)
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil

	if not SHAKE_ENABLED or trauma <= 0 then
		trauma = 0
		if wasShaking and humanoid then
			humanoid.CameraOffset = Vector3.zero
			wasShaking = false
		end
		return
	end

	if humanoid then
		local shake = trauma * trauma
		local t = os.clock() * 28
		local offsetX = math.noise(t, 1.37) * 2 * MAX_SHAKE_OFFSET * shake
		local offsetY = math.noise(t, 7.91) * 2 * MAX_SHAKE_OFFSET * shake
		local offsetZ = math.noise(t, 13.43) * 2 * (MAX_SHAKE_OFFSET * 0.4) * shake
		humanoid.CameraOffset = Vector3.new(offsetX, offsetY, offsetZ)
		wasShaking = true
	end

	trauma = math.max(0, trauma - (TRAUMA_DECAY_RATE * dt))
	if trauma == 0 and wasShaking and humanoid then
		humanoid.CameraOffset = Vector3.zero
		wasShaking = false
	end
end)

-- =========================================================
-- D. Player Damage Vignette
-- =========================================================
local juiceGui = Instance.new("ScreenGui")
juiceGui.Name = "AshboundJuiceUI"
juiceGui.ResetOnSpawn = false
juiceGui.IgnoreGuiInset = true
juiceGui.DisplayOrder = 5
juiceGui.Parent = playerGui

local damageVignette = Instance.new("Frame")
damageVignette.Name = "DamageVignette"
damageVignette.Size = UDim2.fromScale(1, 1)
damageVignette.BackgroundColor3 = Color3.fromRGB(150, 18, 26)
damageVignette.BackgroundTransparency = 1
damageVignette.BorderSizePixel = 0
damageVignette.Active = false
damageVignette.Parent = juiceGui

local vignetteStroke = Instance.new("UIStroke")
vignetteStroke.Color = Color3.fromRGB(95, 8, 14)
vignetteStroke.Thickness = 26
vignetteStroke.Transparency = 1
vignetteStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
vignetteStroke.Parent = damageVignette

local activeVignetteTween: Tween? = nil
local activeVignetteStrokeTween: Tween? = nil

local function flashDamageVignette()
	if activeVignetteTween then
		activeVignetteTween:Cancel()
	end
	if activeVignetteStrokeTween then
		activeVignetteStrokeTween:Cancel()
	end

	damageVignette.BackgroundTransparency = 0.72
	vignetteStroke.Transparency = 0.35

	local tweenInfo = TweenInfo.new(VIGNETTE_FADE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	activeVignetteTween = TweenService:Create(damageVignette, tweenInfo, { BackgroundTransparency = 1 })
	activeVignetteStrokeTween = TweenService:Create(vignetteStroke, tweenInfo, { Transparency = 1 })

	if activeVignetteTween then
		activeVignetteTween:Play()
	end
	if activeVignetteStrokeTween then
		activeVignetteStrokeTween:Play()
	end
end

local characterConnections: { RBXScriptConnection } = {}

local function disconnectCharacterConnections()
	for _, conn in characterConnections do
		conn:Disconnect()
	end
	table.clear(characterConnections)
end

local function bindLocalCharacter(character: Model)
	disconnectCharacterConnections()

	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end

	local lastHealth = humanoid.Health
	local lastMaxHealth = humanoid.MaxHealth

	table.insert(
		characterConnections,
		humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
			lastMaxHealth = humanoid.MaxHealth
			lastHealth = humanoid.Health
		end)
	)

	table.insert(
		characterConnections,
		humanoid.HealthChanged:Connect(function(newHealth: number)
			if humanoid.MaxHealth ~= lastMaxHealth then
				lastMaxHealth = humanoid.MaxHealth
				lastHealth = newHealth
				return
			end

			if newHealth < (lastHealth - 0.5) then
				flashDamageVignette()
				addTrauma(0.35)
				playSound("PlayerHit", nil)
			end

			lastHealth = newHealth
		end)
	)
end

if localPlayer.Character then
	task.spawn(bindLocalCharacter, localPlayer.Character)
end
localPlayer.CharacterAdded:Connect(function(character: Model)
	trauma = 0
	wasShaking = false
	bindLocalCharacter(character)
end)

-- =========================================================
-- E. EnemyDeath Burst Effect
-- =========================================================
local function spawnEnemyDeathBurst(deathPos: Vector3, baseColor: Color3?)
	local vfxFolder = getOrCreateVfxFolder()
	local shardCount = 9
	local primaryColor = baseColor or Color3.fromRGB(95, 90, 96)
	local accentColor = Color3.fromRGB(185, 32, 42)

	for i = 1, shardCount do
		local shardSize = 0.38 + (math.random() * 0.38)
		local shard = Instance.new("Part")
		shard.Name = "EnemyDeathShard"
		shard.Shape = Enum.PartType.Block
		shard.Size = Vector3.new(shardSize, shardSize, shardSize)
		shard.Color = if (i % 3) == 0 then accentColor else primaryColor
		shard.Material = if (i % 3) == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
		shard.Transparency = 0.05
		shard.Anchored = true
		shard.CanCollide = false
		shard.CanQuery = false
		shard.CanTouch = false
		shard.CastShadow = false
		shard.CFrame = CFrame.new(deathPos)
			* CFrame.Angles(math.random() * math.pi, math.random() * math.pi, math.random() * math.pi)
		shard.Parent = vfxFolder

		local angle = ((i / shardCount) * math.pi * 2) + ((math.random() - 0.5) * 0.6)
		local spreadDist = 2.6 + (math.random() * 3.0)
		local peakHeight = 0.8 + (math.random() * 2.2)
		local endPos = deathPos + Vector3.new(math.cos(angle) * spreadDist, peakHeight, math.sin(angle) * spreadDist)
		local endCF = CFrame.new(endPos)
			* CFrame.Angles(math.random() * math.pi * 2, math.random() * math.pi * 2, math.random() * math.pi * 2)

		local duration = 0.38 + (math.random() * 0.14)
		TweenService:Create(
			shard,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				CFrame = endCF,
				Size = Vector3.new(0.12, 0.12, 0.12),
				Transparency = 1,
			}
		):Play()

		Debris:AddItem(shard, duration + 0.06)
	end
end

-- =========================================================
-- Event Listener Terpusat (Remotes.VfxEvent)
-- =========================================================
local function isNearLocalPlayer(worldPos: Vector3, maxDistance: number): boolean
	local character = localPlayer.Character
	local rootPart = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if rootPart and rootPart:IsA("BasePart") then
		return (rootPart.Position - worldPos).Magnitude <= maxDistance
	end
	return false
end

Remotes.VfxEvent.OnClientEvent:Connect(function(vfxType: unknown, ...: any)
	if type(vfxType) ~= "string" then
		return
	end

	local args = { ... }

	if vfxType == "Projectile" then
		local originPos = args[1]
		if typeof(originPos) == "Vector3" then
			playSound("ProjectileCast", originPos)
		end
	elseif vfxType == "MeleeSlash" then
		local originPos = args[1]
		if typeof(originPos) == "Vector3" then
			playSound("MeleeSlash", originPos)
			if isNearLocalPlayer(originPos, 8) then
				addTrauma(0.18)
			end
		end
	elseif vfxType == "Hit" then
		local hitPos = args[1]
		local damage = args[2]
		local enemyModel = args[3]
		local damageTag = args[4]

		if typeof(hitPos) == "Vector3" then
			playSound("Hit", hitPos)

			if typeof(enemyModel) == "Instance" and enemyModel:IsA("Model") then
				triggerEnemyHitFlash(enemyModel)
			end

			if type(damage) == "number" and damage > 0 then
				local tagStr = if type(damageTag) == "string" then damageTag else "Projectile"
				local color = DAMAGE_TAG_COLORS[tagStr] or DAMAGE_TAG_COLORS.Projectile
				local isEmphasized = (tagStr == "Melee" or tagStr == "Nova")
				spawnFloatingNumber(hitPos, tostring(math.round(damage)), color, isEmphasized)
			end
		end
	elseif vfxType == "Heal" then
		local healPos = args[1]
		local healAmount = args[2]
		if typeof(healPos) == "Vector3" and type(healAmount) == "number" and healAmount > 0 then
			spawnFloatingNumber(healPos, `+{math.round(healAmount)}`, DAMAGE_TAG_COLORS.Heal, true)
			playSound("Heal", nil)
		end
	elseif vfxType == "EnemyDeath" then
		local deathPos = args[1]
		local colorHint = args[2]
		if typeof(deathPos) == "Vector3" then
			local validColor: Color3? = if typeof(colorHint) == "Color3" then colorHint else nil
			spawnEnemyDeathBurst(deathPos, validColor)
			playSound("EnemyDeath", deathPos)
		end
	elseif vfxType == "CrimsonNova" then
		local centerPos = args[1]
		if typeof(centerPos) == "Vector3" then
			addTrauma(0.45)
			playSound("CrimsonNova", centerPos)
		end
	elseif vfxType == "BossSlamImpact" then
		local centerPos = args[1]
		if typeof(centerPos) == "Vector3" then
			addTrauma(0.5)
		end
	elseif vfxType == "ChainSigil" then
		local fromPos = args[1]
		if typeof(fromPos) == "Vector3" then
			playSound("ChainSigil", fromPos)
		end
	elseif vfxType == "Dash" then
		local dashPlayer = args[1]
		local startPos = args[2]
		if dashPlayer == localPlayer then
			addTrauma(0.12)
		end
		if typeof(startPos) == "Vector3" then
			playSound("Dash", startPos)
		end
	end
end)
