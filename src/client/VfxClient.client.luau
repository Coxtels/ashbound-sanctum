--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes") :: ModuleScript)

local activeProjectileOrbs: { [number]: BasePart } = {}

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

local function createBaseVfxPart(name: string, shape: Enum.PartType, size: Vector3, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = transparency
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = getOrCreateVfxFolder()
	return part
end

local function spawnProjectileVfx(originPos: Vector3, endPos: Vector3, speed: number, projectileId: number?)
	local distance = (endPos - originPos).Magnitude
	if distance <= 0.05 then
		return
	end

	local travelTime = math.max(0.03, distance / math.max(1, speed))
	local orb = createBaseVfxPart(
		"ArcaneProjectile",
		Enum.PartType.Ball,
		Vector3.new(1.1, 1.1, 1.1),
		Color3.fromRGB(175, 85, 255),
		0.05
	)
	orb.CFrame = CFrame.new(originPos)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(185, 100, 255)
	light.Range = 9
	light.Brightness = 1.6
	light.Parent = orb

	if projectileId then
		activeProjectileOrbs[projectileId] = orb
	end

	local tween = TweenService:Create(
		orb,
		TweenInfo.new(travelTime, Enum.EasingStyle.Linear),
		{ CFrame = CFrame.new(endPos) }
	)
	tween:Play()

	Debris:AddItem(orb, travelTime + 0.15)
	task.delay(travelTime, function()
		if projectileId and activeProjectileOrbs[projectileId] == orb then
			activeProjectileOrbs[projectileId] = nil
		end
		if orb.Parent then
			orb:Destroy()
		end
	end)
end

local function spawnHitVfx(hitPos: Vector3, projectileId: number?)
	if projectileId then
		local existingOrb = activeProjectileOrbs[projectileId]
		if existingOrb then
			activeProjectileOrbs[projectileId] = nil
			if existingOrb.Parent then
				existingOrb:Destroy()
			end
		end
	end

	local spark = createBaseVfxPart(
		"ArcaneHit",
		Enum.PartType.Ball,
		Vector3.new(0.8, 0.8, 0.8),
		Color3.fromRGB(220, 150, 255),
		0.1
	)
	spark.CFrame = CFrame.new(hitPos)

	local duration = 0.18
	local tween = TweenService:Create(
		spark,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(3.2, 3.2, 3.2),
			Transparency = 1,
		}
	)
	tween:Play()
	Debris:AddItem(spark, duration + 0.05)
end

local function spawnChainSigilVfx(fromPos: Vector3, toPos: Vector3)
	local delta = toPos - fromPos
	local dist = delta.Magnitude
	if dist <= 0.05 then
		return
	end

	local beam = createBaseVfxPart(
		"ChainSigilBeam",
		Enum.PartType.Block,
		Vector3.new(0.24, 0.24, dist),
		Color3.fromRGB(130, 215, 255),
		0.05
	)
	beam.CFrame = CFrame.lookAt(fromPos + (delta * 0.5), toPos)

	local duration = 0.22
	local tween = TweenService:Create(
		beam,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.05, 0.05, dist),
			Transparency = 1,
		}
	)
	tween:Play()
	Debris:AddItem(beam, duration + 0.05)
end

local function spawnCrimsonNovaVfx(centerPos: Vector3, radius: number)
	local diameter = math.max(2, radius * 2)
	local sphere = createBaseVfxPart(
		"CrimsonNovaSphere",
		Enum.PartType.Ball,
		Vector3.new(2, 2, 2),
		Color3.fromRGB(220, 35, 50),
		0.3
	)
	sphere.CFrame = CFrame.new(centerPos)

	local duration = 0.35
	local tween = TweenService:Create(
		sphere,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(diameter, diameter, diameter),
			Transparency = 1,
		}
	)
	tween:Play()
	Debris:AddItem(sphere, duration + 0.05)
end

local function spawnDashVfx(startPos: Vector3, dir: Vector3)
	local flatDir = Vector3.new(dir.X, 0, dir.Z)
	local forward = if flatDir.Magnitude > 0.01 then flatDir.Unit else Vector3.new(0, 0, -1)

	local trail = createBaseVfxPart(
		"DashTrail",
		Enum.PartType.Block,
		Vector3.new(2.2, 3.6, 1.4),
		Color3.fromRGB(145, 110, 255),
		0.35
	)
	trail.CFrame = CFrame.lookAt(startPos, startPos + forward)

	local duration = 0.28
	local tween = TweenService:Create(
		trail,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(1.2, 2.4, 6.0),
			CFrame = CFrame.lookAt(startPos + forward * 3.0, startPos + forward * 4.0),
			Transparency = 1,
		}
	)
	tween:Play()
	Debris:AddItem(trail, duration + 0.05)
end

local function findFloorY(origin: Vector3): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude

	local excludeList: { Instance } = { getOrCreateVfxFolder() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excludeList, player.Character)
		end
	end
	local arena = Workspace:FindFirstChild("Arena")
	if arena then
		local activeEnemies = arena:FindFirstChild("ActiveEnemies")
		if activeEnemies then
			table.insert(excludeList, activeEnemies)
		end
	end
	params.FilterDescendantsInstances = excludeList

	local result = Workspace:Raycast(origin + Vector3.new(0, 1, 0), Vector3.new(0, -15, 0), params)
	if result then
		return result.Position.Y + 0.14
	end
	return origin.Y - 2.6
end

local function spawnFireZoneVfx(centerPos: Vector3, radius: number, duration: number)
	local diameter = math.max(2, radius * 2)
	local floorY = findFloorY(centerPos)
	local discPos = Vector3.new(centerPos.X, floorY, centerPos.Z)

	-- Cylinder di Roblox memiliki sumbu lingkaran pada sumbu X, sehingga diputar 90 derajat pada sumbu Z agar rebah di lantai
	local disc = createBaseVfxPart(
		"PhantomFireZone",
		Enum.PartType.Cylinder,
		Vector3.new(0.24, diameter, diameter),
		Color3.fromRGB(255, 85, 25),
		0.35
	)
	disc.CFrame = CFrame.new(discPos) * CFrame.Angles(0, 0, math.rad(90))

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 100, 30)
	light.Range = math.clamp(radius * 2, 10, 24)
	light.Brightness = 1.8
	light.Parent = disc

	local fadeDuration = 0.25
	local holdDuration = math.max(0.1, duration - fadeDuration)
	Debris:AddItem(disc, duration + 0.2)

	task.delay(holdDuration, function()
		if not disc.Parent then
			return
		end
		local fadeTween = TweenService:Create(
			disc,
			TweenInfo.new(fadeDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Transparency = 1 }
		)
		fadeTween:Play()
	end)
end

local function spawnMeleeSlashVfx(originPos: Vector3, aimDir: Vector3, range: number, arcAngle: number, sweepDir: number)
	local flatDir = Vector3.new(aimDir.X, 0, aimDir.Z)
	local forward = if flatDir.Magnitude > 0.01 then flatDir.Unit else Vector3.new(0, 0, -1)
	local directionSign = if sweepDir < 0 then -1 else 1
	local clampedRange = math.max(4, range)
	local halfRad = math.rad(math.clamp(arcAngle, 20, 320) * 0.5)

	local sweepDuration = 0.16
	local startAngle = -directionSign * halfRad
	local endAngle = directionSign * halfRad

	local baseCF = CFrame.lookAt(originPos, originPos + forward)
	local bladeLength = clampedRange * 0.78
	local bladeRadiusCenter = clampedRange * 0.56
	local outerRadius = clampedRange * 0.92

	-- Bilah utama merah darah neon (#C81E2B)
	local coreBlade = createBaseVfxPart(
		"BloodScytheCore",
		Enum.PartType.Block,
		Vector3.new(0.45, 0.22, bladeLength),
		Color3.fromRGB(200, 30, 43),
		0.08
	)

	-- Pinggiran gelap ungu gothic (#3A102E)
	local edgeBlade = createBaseVfxPart(
		"BloodScytheEdge",
		Enum.PartType.Block,
		Vector3.new(0.95, 0.14, bladeLength * 1.06),
		Color3.fromRGB(58, 16, 46),
		0.25
	)

	local slashLight = Instance.new("PointLight")
	slashLight.Color = Color3.fromRGB(200, 30, 43)
	slashLight.Range = math.clamp(clampedRange + 4, 12, 22)
	slashLight.Brightness = 2.0
	slashLight.Parent = coreBlade

	-- Safety net pembersihan
	Debris:AddItem(coreBlade, sweepDuration + 0.25)
	Debris:AddItem(edgeBlade, sweepDuration + 0.25)

	local totalTrailSegments = 6
	local spawnedSegments = 0
	local segmentChordLength = math.max(1.2, (2 * halfRad * outerRadius) / totalTrailSegments)

	local function spawnArcRibbon(angleRad: number)
		local segCF = baseCF * CFrame.Angles(0, angleRad, 0) * CFrame.new(0, 0, -outerRadius)
		-- Putar 90 derajat agar memanjang mengikuti garis lengkung busur sabit
		local orientedCF = segCF * CFrame.Angles(0, math.rad(90), 0)

		local arcCore = createBaseVfxPart(
			"BloodScytheArc",
			Enum.PartType.Block,
			Vector3.new(1.35, 0.24, segmentChordLength * 1.15),
			Color3.fromRGB(200, 30, 43),
			0.18
		)
		arcCore.CFrame = orientedCF

		local arcShadow = createBaseVfxPart(
			"BloodScytheArcShadow",
			Enum.PartType.Block,
			Vector3.new(2.2, 0.12, segmentChordLength * 1.25),
			Color3.fromRGB(48, 12, 38),
			0.38
		)
		arcShadow.CFrame = orientedCF * CFrame.new(0, -0.04, 0)

		local fadeTime = 0.15
		TweenService:Create(
			arcCore,
			TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = Vector3.new(0.4, 0.04, segmentChordLength * 1.25),
				Transparency = 1,
			}
		):Play()

		TweenService:Create(
			arcShadow,
			TweenInfo.new(fadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = Vector3.new(0.8, 0.03, segmentChordLength * 1.3),
				Transparency = 1,
			}
		):Play()

		Debris:AddItem(arcCore, fadeTime + 0.05)
		Debris:AddItem(arcShadow, fadeTime + 0.05)
	end

	local function updateBladePose(alpha: number)
		local currentAngle = startAngle + (endAngle - startAngle) * alpha
		local tilt = CFrame.Angles(0, 0, math.rad(10 * directionSign))
		local coreCF = baseCF * CFrame.Angles(0, currentAngle, 0) * CFrame.new(0, 0, -bladeRadiusCenter) * tilt
		coreBlade.CFrame = coreCF
		edgeBlade.CFrame = baseCF
			* CFrame.Angles(0, currentAngle - (directionSign * 0.08), 0)
			* CFrame.new(0, -0.04, -(bladeRadiusCenter * 1.03))
			* tilt
	end

	updateBladePose(0)
	spawnArcRibbon(startAngle)
	spawnedSegments = 1

	local startTime = os.clock()
	local renderConn: RBXScriptConnection? = nil

	renderConn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startTime
		local alpha = math.clamp(elapsed / sweepDuration, 0, 1)
		-- Ease-out cepat agar ayunan sabit terasa tajam
		local eased = 1 - ((1 - alpha) * (1 - alpha))

		if coreBlade.Parent and edgeBlade.Parent then
			updateBladePose(eased)
		end

		local targetSegmentCount = math.min(totalTrailSegments, math.floor(eased * totalTrailSegments) + 1)
		while spawnedSegments < targetSegmentCount do
			spawnedSegments += 1
			local segAlpha = (spawnedSegments - 1) / math.max(1, totalTrailSegments - 1)
			local segAngle = startAngle + (endAngle - startAngle) * segAlpha
			spawnArcRibbon(segAngle)
		end

		if alpha >= 1 then
			if renderConn then
				renderConn:Disconnect()
				renderConn = nil
			end

			local outDuration = 0.09
			if coreBlade.Parent then
				TweenService:Create(
					coreBlade,
					TweenInfo.new(outDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Transparency = 1 }
				):Play()
			end
			if edgeBlade.Parent then
				TweenService:Create(
					edgeBlade,
					TweenInfo.new(outDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Transparency = 1 }
				):Play()
			end

			task.delay(outDuration + 0.02, function()
				if coreBlade.Parent then
					coreBlade:Destroy()
				end
				if edgeBlade.Parent then
					edgeBlade:Destroy()
				end
			end)
		end
	end)
end

local function buildObstacleRaycastParams(): RaycastParams?
	local arena = Workspace:FindFirstChild("Arena")
	if not arena then
		return nil
	end

	local includeList: { Instance } = {}
	local propsFolder = arena:FindFirstChild("Props")
	if propsFolder then
		table.insert(includeList, propsFolder)
	end
	local wallsFolder = arena:FindFirstChild("Walls")
	if wallsFolder then
		table.insert(includeList, wallsFolder)
	end

	if #includeList == 0 then
		return nil
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = includeList
	return params
end

local function closestPointOnSegment(a: Vector3, b: Vector3, p: Vector3): Vector3
	local ab = b - a
	local abLenSq = ab:Dot(ab)
	if abLenSq <= 1e-6 then
		return a
	end
	local t = math.clamp((p - a):Dot(ab) / abLenSq, 0, 1)
	return a + (ab * t)
end

local function spawnEnemyProjectileBurst(burstPos: Vector3)
	local burst = createBaseVfxPart(
		"EnemyProjectileBurst",
		Enum.PartType.Ball,
		Vector3.new(1.1, 1.1, 1.1),
		Color3.fromRGB(245, 42, 145),
		0.12
	)
	burst.CFrame = CFrame.new(burstPos)

	local duration = 0.2
	TweenService:Create(
		burst,
		TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(3.8, 3.8, 3.8),
			Transparency = 1,
		}
	):Play()
	Debris:AddItem(burst, duration + 0.06)
end

local function spawnEnemyProjectileVfx(startPos: Vector3, targetDir: Vector3, speed: number, maxRange: number)
	if targetDir.Magnitude <= 0.001 then
		return
	end

	local dir = targetDir.Unit
	local clampedSpeed = math.max(1, speed)
	local clampedRange = math.max(2, maxRange)
	local maxLifetime = clampedRange / clampedSpeed

	local orb = createBaseVfxPart(
		"EnemyProjectileOrb",
		Enum.PartType.Ball,
		Vector3.new(1.3, 1.3, 1.3),
		Color3.fromRGB(240, 34, 138),
		0.05
	)
	orb.CFrame = CFrame.new(startPos)

	local aura = createBaseVfxPart(
		"EnemyProjectileAura",
		Enum.PartType.Ball,
		Vector3.new(1.85, 1.85, 1.85),
		Color3.fromRGB(155, 20, 125),
		0.55
	)
	aura.CFrame = CFrame.new(startPos)

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(245, 48, 155)
	light.Range = 11
	light.Brightness = 2.0
	light.Parent = orb

	Debris:AddItem(orb, maxLifetime + 0.4)
	Debris:AddItem(aura, maxLifetime + 0.4)

	local currentPos = startPos
	local traveled = 0
	local renderConn: RBXScriptConnection? = nil

	local function finishProjectile(impactPos: Vector3)
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		if orb.Parent then
			orb:Destroy()
		end
		if aura.Parent then
			aura:Destroy()
		end
		spawnEnemyProjectileBurst(impactPos)
	end

	renderConn = RunService.RenderStepped:Connect(function(dt: number)
		if not orb.Parent then
			if renderConn then
				renderConn:Disconnect()
				renderConn = nil
			end
			if aura.Parent then
				aura:Destroy()
			end
			return
		end

		local stepDist = clampedSpeed * dt
		local nextPos = currentPos + (dir * stepDist)
		local segmentEnd = nextPos
		local hitObstaclePos: Vector3? = nil

		local rayParams = buildObstacleRaycastParams()
		if rayParams then
			local rayResult = Workspace:Raycast(currentPos, nextPos - currentPos, rayParams)
			if rayResult then
				segmentEnd = rayResult.Position
				hitObstaclePos = rayResult.Position
			end
		end

		for _, player in Players:GetPlayers() do
			if player:GetAttribute("IsInvulnerable") == true then
				continue
			end
			local character = player.Character
			if not character then
				continue
			end
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local rootPart = character:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and rootPart and rootPart:IsA("BasePart") then
				local closest = closestPointOnSegment(currentPos, segmentEnd, rootPart.Position)
				if (rootPart.Position - closest).Magnitude <= 3.0 then
					finishProjectile(closest)
					return
				end
			end
		end

		if hitObstaclePos then
			finishProjectile(hitObstaclePos)
			return
		end

		currentPos = nextPos
		traveled += stepDist

		local cf = CFrame.new(currentPos)
		orb.CFrame = cf
		if aura.Parent then
			aura.CFrame = cf
		end

		if traveled >= clampedRange then
			finishProjectile(currentPos)
		end
	end)
end

local function spawnBossSlamTelegraphVfx(bossPos: Vector3, slamRadius: number, duration: number)
	local clampedRadius = math.max(2, slamRadius)
	local diameter = clampedRadius * 2
	local clampedDuration = math.max(0.1, duration)
	local floorY = findFloorY(bossPos)
	local baseRot = CFrame.Angles(0, 0, math.rad(90))

	-- Cincin batas luar peringatan merah menyala
	local outerBorder = createBaseVfxPart(
		"BossSlamTelegraphBorder",
		Enum.PartType.Cylinder,
		Vector3.new(0.12, diameter + 0.65, diameter + 0.65),
		Color3.fromRGB(255, 42, 42),
		0.22
	)
	outerBorder.CFrame = CFrame.new(bossPos.X, floorY, bossPos.Z) * baseRot

	-- Lapisan dalam merah gelap transparan
	local innerBase = createBaseVfxPart(
		"BossSlamTelegraphBase",
		Enum.PartType.Cylinder,
		Vector3.new(0.14, math.max(1, diameter - 0.7), math.max(1, diameter - 0.7)),
		Color3.fromRGB(145, 16, 24),
		0.62
	)
	innerBase.CFrame = CFrame.new(bossPos.X, floorY + 0.02, bossPos.Z) * baseRot

	-- Cakram pengisi yang membesar menuju tepi selama durasi telegraph
	local fillDisc = createBaseVfxPart(
		"BossSlamTelegraphFill",
		Enum.PartType.Cylinder,
		Vector3.new(0.18, 1.4, 1.4),
		Color3.fromRGB(255, 64, 46),
		0.36
	)
	fillDisc.CFrame = CFrame.new(bossPos.X, floorY + 0.05, bossPos.Z) * baseRot

	local warnLight = Instance.new("PointLight")
	warnLight.Color = Color3.fromRGB(255, 48, 38)
	warnLight.Range = math.clamp(clampedRadius * 1.6, 16, 36)
	warnLight.Brightness = 2.4
	warnLight.Parent = outerBorder

	-- Denyutan batas luar agar sangat mencolok
	local pulseTween = TweenService:Create(
		outerBorder,
		TweenInfo.new(0.16, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Transparency = 0.55 }
	)
	pulseTween:Play()

	-- Pengisian linear menuju radius penuh tepat saat impact
	TweenService:Create(
		fillDisc,
		TweenInfo.new(clampedDuration, Enum.EasingStyle.Linear),
		{
			Size = Vector3.new(0.18, diameter, diameter),
			Transparency = 0.16,
		}
	):Play()

	Debris:AddItem(outerBorder, clampedDuration + 0.15)
	Debris:AddItem(innerBase, clampedDuration + 0.15)
	Debris:AddItem(fillDisc, clampedDuration + 0.15)

	task.delay(clampedDuration, function()
		pulseTween:Cancel()
		if outerBorder.Parent then
			outerBorder:Destroy()
		end
		if innerBase.Parent then
			innerBase:Destroy()
		end
		if fillDisc.Parent then
			fillDisc:Destroy()
		end
	end)
end

local function spawnBossSlamImpactVfx(bossPos: Vector3, slamRadius: number)
	local clampedRadius = math.max(2, slamRadius)
	local diameter = clampedRadius * 2
	local floorY = findFloorY(bossPos)
	local baseRot = CFrame.Angles(0, 0, math.rad(90))

	-- Gelombang kejut luar emas-merah yang mengembang cepat di lantai
	local outerWave = createBaseVfxPart(
		"BossSlamWaveGold",
		Enum.PartType.Cylinder,
		Vector3.new(0.52, 3.0, 3.0),
		Color3.fromRGB(255, 172, 54),
		0.1
	)
	outerWave.CFrame = CFrame.new(bossPos.X, floorY + 0.18, bossPos.Z) * baseRot

	-- Gelombang dalam merah menyala
	local innerWave = createBaseVfxPart(
		"BossSlamWaveCrimson",
		Enum.PartType.Cylinder,
		Vector3.new(0.42, 2.4, 2.4),
		Color3.fromRGB(225, 38, 42),
		0.18
	)
	innerWave.CFrame = CFrame.new(bossPos.X, floorY + 0.28, bossPos.Z) * baseRot

	-- Kubah hentakan awal di titik pusat
	local blastDome = createBaseVfxPart(
		"BossSlamBlastDome",
		Enum.PartType.Ball,
		Vector3.new(3.2, 2.4, 3.2),
		Color3.fromRGB(245, 92, 36),
		0.24
	)
	blastDome.CFrame = CFrame.new(bossPos.X, floorY + 0.45, bossPos.Z)

	local impactLight = Instance.new("PointLight")
	impactLight.Color = Color3.fromRGB(255, 155, 52)
	impactLight.Range = math.clamp(clampedRadius * 2.2, 22, 44)
	impactLight.Brightness = 3.6
	impactLight.Parent = outerWave

	local outerDuration = 0.38
	TweenService:Create(
		outerWave,
		TweenInfo.new(outerDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.1, diameter * 1.12, diameter * 1.12),
			Transparency = 1,
		}
	):Play()

	TweenService:Create(
		impactLight,
		TweenInfo.new(outerDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0 }
	):Play()

	local innerDuration = 0.32
	TweenService:Create(
		innerWave,
		TweenInfo.new(innerDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.08, diameter * 0.96, diameter * 0.96),
			Transparency = 1,
		}
	):Play()

	local domeDuration = 0.28
	TweenService:Create(
		blastDome,
		TweenInfo.new(domeDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(diameter * 0.65, diameter * 0.4, diameter * 0.65),
			Transparency = 1,
		}
	):Play()

	Debris:AddItem(outerWave, outerDuration + 0.08)
	Debris:AddItem(innerWave, innerDuration + 0.08)
	Debris:AddItem(blastDome, domeDuration + 0.08)
end

Remotes.VfxEvent.OnClientEvent:Connect(function(vfxType: unknown, ...: any)
	if type(vfxType) ~= "string" then
		return
	end

	local args = { ... }

	if vfxType == "Projectile" then
		local originPos = args[1]
		local endPos = args[2]
		local speed = args[3]
		local projectileId = args[4]
		if typeof(originPos) == "Vector3" and typeof(endPos) == "Vector3" and type(speed) == "number" then
			local validId: number? = if type(projectileId) == "number" then projectileId else nil
			spawnProjectileVfx(originPos, endPos, speed, validId)
		end
	elseif vfxType == "Hit" then
		local hitPos = args[1]
		-- Mendukung format v0.3 (hitPos, damage, enemyModel, damageTag, projectileId?) sekaligus format lama (hitPos, projectileId?)
		local rawProjectileId = if args[5] ~= nil then args[5] elseif args[3] == nil then args[2] else nil
		if typeof(hitPos) == "Vector3" then
			local validId: number? = if type(rawProjectileId) == "number" then rawProjectileId else nil
			spawnHitVfx(hitPos, validId)
		end
	elseif vfxType == "ChainSigil" then
		local fromPos = args[1]
		local toPos = args[2]
		if typeof(fromPos) == "Vector3" and typeof(toPos) == "Vector3" then
			spawnChainSigilVfx(fromPos, toPos)
		end
	elseif vfxType == "CrimsonNova" then
		local centerPos = args[1]
		local radius = args[2]
		if typeof(centerPos) == "Vector3" and type(radius) == "number" then
			spawnCrimsonNovaVfx(centerPos, radius)
		end
	elseif vfxType == "Dash" then
		local startPos = args[2]
		local dir = args[3]
		if typeof(startPos) == "Vector3" and typeof(dir) == "Vector3" then
			spawnDashVfx(startPos, dir)
		end
	elseif vfxType == "FireZone" then
		local centerPos = args[1]
		local radius = args[2]
		local duration = args[3]
		if typeof(centerPos) == "Vector3" and type(radius) == "number" and type(duration) == "number" then
			spawnFireZoneVfx(centerPos, radius, duration)
		end
	elseif vfxType == "MeleeSlash" then
		local originPos = args[1]
		local aimDir = args[2]
		local range = args[3]
		local arcAngle = args[4]
		local sweepDir = args[5]
		if
			typeof(originPos) == "Vector3"
			and typeof(aimDir) == "Vector3"
			and type(range) == "number"
			and type(arcAngle) == "number"
			and type(sweepDir) == "number"
		then
			spawnMeleeSlashVfx(originPos, aimDir, range, arcAngle, sweepDir)
		end
	elseif vfxType == "EnemyProjectile" then
		local startPos = args[1]
		local targetDir = args[2]
		local speed = args[3]
		local maxRange = args[4]
		if
			typeof(startPos) == "Vector3"
			and typeof(targetDir) == "Vector3"
			and type(speed) == "number"
			and type(maxRange) == "number"
		then
			spawnEnemyProjectileVfx(startPos, targetDir, speed, maxRange)
		end
	elseif vfxType == "BossSlamTelegraph" then
		local bossPos = args[1]
		local slamRadius = args[2]
		local duration = args[3]
		if typeof(bossPos) == "Vector3" and type(slamRadius) == "number" and type(duration) == "number" then
			spawnBossSlamTelegraphVfx(bossPos, slamRadius, duration)
		end
	elseif vfxType == "BossSlamImpact" then
		local bossPos = args[1]
		local slamRadius = args[2]
		if typeof(bossPos) == "Vector3" and type(slamRadius) == "number" then
			spawnBossSlamImpactVfx(bossPos, slamRadius)
		end
	end
end)
