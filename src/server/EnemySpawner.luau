--!strict

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local EnemyConfig = require(ReplicatedStorage.Shared.EnemyConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

export type OnEnemyDiedCallback = (enemyModel: Model, enemyDef: EnemyConfig.EnemyDef, lastKillerPlayer: Player?) -> ()

type ActiveEnemyRecord = {
	model: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	alignOrientation: AlignOrientation,
	enemyDef: EnemyConfig.EnemyDef,
	lastAttackTime: number,
	lastFireTime: number,
	lastSlamTime: number,
	isSlamming: boolean,
	activeSlamThread: thread?,
	connections: { RBXScriptConnection },
}

type ActiveEnemyProjectile = {
	position: Vector3,
	direction: Vector3,
	speed: number,
	damage: number,
	maxRange: number,
	distanceTraveled: number,
}

type LivingTarget = {
	player: Player,
	humanoid: Humanoid,
	rootPart: BasePart,
}

local AI_TICK_INTERVAL = 0.05
local CONTACT_DAMAGE_RANGE = 4.5
local DEATH_CLEANUP_DELAY = 0.4
local ENEMY_COLLISION_GROUP = "Enemies"
local RANGED_RETREAT_RANGE = 14
local RANGED_RETREAT_SPEED_FACTOR = 0.55
local ENEMY_PROJECTILE_MAX_RANGE = 65
local ENEMY_PROJECTILE_HIT_RADIUS = 3
local BOSS_SLAM_TRIGGER_RANGE = 22
local BOSS_SLAM_TELEGRAPH_DURATION = 0.9

local PLACEHOLDER_SIZES: { [string]: Vector3 } = {
	HollowThrall = Vector3.new(3.2, 4.6, 3.2),
	AshWraith = Vector3.new(2.2, 3.8, 2.2),
	RuneCultist = Vector3.new(2.6, 4.2, 2.6),
	SanctumWarden = Vector3.new(3.2, 4.6, 3.2),
}
local DEFAULT_PLACEHOLDER_SIZE = Vector3.new(2.8, 4.0, 2.8)

local activeEnemies: { [Model]: ActiveEnemyRecord } = {}
local activeEnemyProjectiles: { ActiveEnemyProjectile } = {}
local onEnemyDiedCallback: OnEnemyDiedCallback? = nil
local roundSessionToken = 0
local isInitialized = false
local hasWarnedMissingArena = false
local hasWarnedMissingSpawns = false

local function getArenaFolder(): Instance?
	local arena = Workspace:FindFirstChild("Arena")
	if not arena then
		if not hasWarnedMissingArena then
			hasWarnedMissingArena = true
			warn("[EnemySpawner] Workspace.Arena tidak ditemukan. Pastikan kontrak hierarki Arena sudah dibuat di Studio.")
		end
		return nil
	end
	hasWarnedMissingArena = false
	return arena
end

local function getOrCreateActiveEnemiesFolder(): Folder?
	local arena = getArenaFolder()
	if not arena then
		return nil
	end

	local existing = arena:FindFirstChild("ActiveEnemies")
	if existing and existing:IsA("Folder") then
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = "ActiveEnemies"
	folder.Parent = arena
	return folder
end

local function getSpawnPoints(): { BasePart }
	local arena = getArenaFolder()
	if not arena then
		return {}
	end

	local spawnFolder = arena:FindFirstChild("SpawnPoints")
	if not spawnFolder then
		if not hasWarnedMissingSpawns then
			hasWarnedMissingSpawns = true
			warn("[EnemySpawner] Workspace.Arena.SpawnPoints tidak ditemukan. Tambahkan folder SpawnPoints berisi BasePart di Studio.")
		end
		return {}
	end

	local parts: { BasePart } = {}
	for _, child in spawnFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(parts, child)
		end
	end

	if #parts == 0 then
		if not hasWarnedMissingSpawns then
			hasWarnedMissingSpawns = true
			warn("[EnemySpawner] Workspace.Arena.SpawnPoints tidak memiliki BasePart. Tambahkan minimal 4 BasePart titik spawn.")
		end
	else
		hasWarnedMissingSpawns = false
	end

	return parts
end

local function attachHealthBillboard(
	rootPart: BasePart,
	humanoid: Humanoid,
	enemyDef: EnemyConfig.EnemyDef,
	heightOffset: number
): RBXScriptConnection
	local isBoss = enemyDef.behaviorType == "Boss"

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "EnemyStatusGui"
	billboard.Size = if isBoss then UDim2.fromOffset(210, 52) else UDim2.fromOffset(140, 42)
	billboard.StudsOffset = Vector3.new(0, heightOffset, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = if isBoss then 120 else 80
	billboard.Adornee = rootPart
	billboard.Parent = rootPart

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Size = UDim2.new(1, 0, 0.5, 0)
	nameLabel.Position = UDim2.new(0, 0, 0, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = if isBoss then `[BOSS] {enemyDef.name}` else enemyDef.name
	nameLabel.TextColor3 = if isBoss then Color3.fromRGB(235, 182, 58) else Color3.fromRGB(245, 240, 235)
	nameLabel.TextStrokeColor3 = if isBoss then Color3.fromRGB(52, 32, 6) else Color3.fromRGB(0, 0, 0)
	nameLabel.TextStrokeTransparency = if isBoss then 0.05 else 0.2
	nameLabel.TextScaled = true
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Parent = billboard

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HealthLabel"
	hpLabel.Size = UDim2.new(1, 0, 0.5, 0)
	hpLabel.Position = UDim2.new(0, 0, 0.5, 0)
	hpLabel.BackgroundTransparency = 1
	hpLabel.TextColor3 = if isBoss then Color3.fromRGB(255, 204, 102) else Color3.fromRGB(255, 110, 110)
	hpLabel.TextStrokeTransparency = 0.2
	hpLabel.TextScaled = true
	hpLabel.Font = Enum.Font.GothamSemibold
	hpLabel.Parent = billboard

	local function updateHpText(currentHealth: number)
		local displayHp = math.max(0, math.ceil(currentHealth))
		local displayMax = math.ceil(humanoid.MaxHealth)
		hpLabel.Text = `{displayHp} / {displayMax}`
	end

	updateHpText(humanoid.Health)

	return humanoid.HealthChanged:Connect(function(newHealth: number)
		updateHpText(newHealth)
	end)
end

local function attachFacingController(rootPart: BasePart, facingOffsetDeg: number): AlignOrientation
	local existingAlign = rootPart:FindFirstChild("FacingAlignOrientation")
	if existingAlign then
		existingAlign:Destroy()
	end
	local existingAttachment = rootPart:FindFirstChild("FacingAttachment")
	if existingAttachment then
		existingAttachment:Destroy()
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "FacingAttachment"
	attachment.Parent = rootPart

	local alignOrientation = Instance.new("AlignOrientation")
	alignOrientation.Name = "FacingAlignOrientation"
	alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOrientation.Attachment0 = attachment
	alignOrientation.MaxTorque = 100000
	alignOrientation.Responsiveness = 18
	alignOrientation.CFrame = CFrame.Angles(0, math.rad(facingOffsetDeg), 0)
	alignOrientation.Parent = rootPart

	return alignOrientation
end

local function setupEnemyCollisionGroup()
	local isRegistered = false
	for _, group in PhysicsService:GetRegisteredCollisionGroups() do
		if group.name == ENEMY_COLLISION_GROUP then
			isRegistered = true
			break
		end
	end

	if not isRegistered then
		PhysicsService:RegisterCollisionGroup(ENEMY_COLLISION_GROUP)
	end

	PhysicsService:CollisionGroupSetCollidable(ENEMY_COLLISION_GROUP, ENEMY_COLLISION_GROUP, false)
end

local function applyEnemyCollisionGroup(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = ENEMY_COLLISION_GROUP
		end
	end
end

local function configureHumanoid(humanoid: Humanoid, enemyDef: EnemyConfig.EnemyDef)
	humanoid.MaxHealth = enemyDef.maxHealth
	humanoid.Health = enemyDef.maxHealth
	humanoid.WalkSpeed = enemyDef.walkSpeed
	humanoid.AutoRotate = false
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
end

local function computeWorldBounds(model: Model): (Vector3, number, number, number, number, number)
	local bboxCF, bboxSize = model:GetBoundingBox()
	local half = bboxSize * 0.5

	local minX, maxX = math.huge, -math.huge
	local minY, maxY = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge

	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local corner = bboxCF:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
				if corner.X < minX then minX = corner.X end
				if corner.X > maxX then maxX = corner.X end
				if corner.Y < minY then minY = corner.Y end
				if corner.Y > maxY then maxY = corner.Y end
				if corner.Z < minZ then minZ = corner.Z end
				if corner.Z > maxZ then maxZ = corner.Z end
			end
		end
	end

	local center = Vector3.new((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)
	local widthX = math.max(1.5, maxX - minX)
	local heightY = math.max(2.0, maxY - minY)
	local depthZ = math.max(1.5, maxZ - minZ)
	return center, widthX, heightY, depthZ, minY, maxY
end

local function prepareTemplateModel(template: Instance, enemyDef: EnemyConfig.EnemyDef): (Model?, Humanoid?, BasePart?, number, number)
	local clone: Model
	if template:IsA("Model") then
		clone = template:Clone()
	elseif template:IsA("BasePart") then
		clone = Instance.new("Model")
		clone.Name = enemyDef.id
		local partClone = template:Clone()
		partClone.Parent = clone
	else
		return nil, nil, nil, 0, 0
	end

	clone.Name = enemyDef.id

	local visualParts: { BasePart } = {}
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(visualParts, descendant)
		end
	end

	if #visualParts == 0 then
		warn(`[EnemySpawner] Template "{enemyDef.id}" tidak memiliki BasePart/MeshPart; menggunakan placeholder.`)
		clone:Destroy()
		return nil, nil, nil, 0, 0
	end

	local center, widthX, heightY, depthZ, minY, maxY = computeWorldBounds(clone)

	local existingRoot = clone:FindFirstChild("HumanoidRootPart")
	local rootPart: BasePart

	if existingRoot and existingRoot:IsA("BasePart") then
		rootPart = existingRoot
		rootPart.Anchored = false
		rootPart.CanCollide = true
		rootPart.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.05, 0, 1, 1)
	else
		-- Auto-rig untuk model .glb multi-mesh tanpa HumanoidRootPart
		local generatedRoot = Instance.new("Part")
		generatedRoot.Name = "HumanoidRootPart"
		generatedRoot.Size = Vector3.new(
			math.clamp(widthX * 0.75, 1.8, 5.0),
			heightY,
			math.clamp(depthZ * 0.75, 1.8, 5.0)
		)
		generatedRoot.CFrame = CFrame.new(center)
		generatedRoot.Transparency = 1
		generatedRoot.Anchored = false
		generatedRoot.CanCollide = true
		generatedRoot.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.05, 0, 1, 1)
		generatedRoot.Parent = clone
		rootPart = generatedRoot

		for _, part in visualParts do
			part.Anchored = false
			part.CanCollide = false
			part.Massless = true

			local weld = Instance.new("WeldConstraint")
			weld.Name = "AutoRootWeld"
			weld.Part0 = rootPart
			weld.Part1 = part
			weld.Parent = part
		end
	end

	clone.PrimaryPart = rootPart

	local existingHumanoid = clone:FindFirstChildOfClass("Humanoid")
	local humanoid: Humanoid
	if existingHumanoid then
		humanoid = existingHumanoid
	else
		humanoid = Instance.new("Humanoid")
		humanoid.RigType = Enum.HumanoidRigType.R15
		humanoid.HipHeight = 0.25
		humanoid.Parent = clone
	end

	configureHumanoid(humanoid, enemyDef)

	local bottomOffset = math.max(rootPart.Size.Y * 0.5, rootPart.Position.Y - minY)
	local topOffset = math.max(rootPart.Size.Y * 0.5, maxY - rootPart.Position.Y)

	return clone, humanoid, rootPart, bottomOffset, topOffset
end

local function createPlaceholderEnemy(enemyDef: EnemyConfig.EnemyDef): (Model, Humanoid, BasePart, number, number)
	local model = Instance.new("Model")
	model.Name = enemyDef.id

	local baseSize = PLACEHOLDER_SIZES[enemyDef.id] or DEFAULT_PLACEHOLDER_SIZE
	local scaleMultiplier = enemyDef.scaleMultiplier or 1
	local size = baseSize * scaleMultiplier

	local rootPart = Instance.new("Part")
	rootPart.Name = "HumanoidRootPart"
	rootPart.Size = size
	rootPart.Color = enemyDef.placeholderColor
	rootPart.Material = Enum.Material.SmoothPlastic
	rootPart.TopSurface = Enum.SurfaceType.Smooth
	rootPart.BottomSurface = Enum.SurfaceType.Smooth
	rootPart.Anchored = false
	rootPart.CanCollide = true
	rootPart.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.05, 0, 1, 1)
	rootPart.Parent = model

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 0.25
	configureHumanoid(humanoid, enemyDef)
	humanoid.Parent = model

	model.PrimaryPart = rootPart

	local halfHeight = size.Y * 0.5
	return model, humanoid, rootPart, halfHeight, halfHeight
end

local function createEnemyFromTemplateOrPlaceholder(enemyDef: EnemyConfig.EnemyDef): (Model, Humanoid, BasePart, boolean, number, number)
	local templatesFolder = ServerStorage:FindFirstChild("EnemyTemplates")
	if templatesFolder then
		local template = templatesFolder:FindFirstChild(enemyDef.id)
		if template then
			local model, humanoid, rootPart, bottomOffset, topOffset = prepareTemplateModel(template, enemyDef)
			if model and humanoid and rootPart then
				return model, humanoid, rootPart, true, bottomOffset, topOffset
			end
		end
	end

	local model, humanoid, rootPart, bottomOffset, topOffset = createPlaceholderEnemy(enemyDef)
	return model, humanoid, rootPart, false, bottomOffset, topOffset
end

local function disconnectRecord(record: ActiveEnemyRecord)
	if record.activeSlamThread then
		local threadToCancel = record.activeSlamThread
		record.activeSlamThread = nil
		if coroutine.running() ~= threadToCancel then
			task.cancel(threadToCancel)
		end
	end
	record.isSlamming = false

	for _, conn in record.connections do
		conn:Disconnect()
	end
	table.clear(record.connections)
end

local function resolveLastKiller(enemyModel: Model): Player?
	local userIdAttr = enemyModel:GetAttribute("LastDamagerUserId")
	if type(userIdAttr) == "number" then
		return Players:GetPlayerByUserId(userIdAttr)
	end
	return nil
end

local function collectLivingTargets(): { LivingTarget }
	local targets: { LivingTarget } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if not character then
			continue
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and rootPart and rootPart:IsA("BasePart") then
			table.insert(targets, {
				player = player,
				humanoid = humanoid,
				rootPart = rootPart,
			})
		end
	end
	return targets
end

local function closestPointOnSegmentT(a: Vector3, b: Vector3, p: Vector3): (number, Vector3)
	local ab = b - a
	local abLenSq = ab:Dot(ab)
	if abLenSq <= 1e-6 then
		return 0, a
	end

	local t = math.clamp((p - a):Dot(ab) / abLenSq, 0, 1)
	return t, a + (ab * t)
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

local function spawnEnemyProjectile(startPos: Vector3, targetDir: Vector3, speed: number, damage: number)
	local projectile: ActiveEnemyProjectile = {
		position = startPos,
		direction = targetDir,
		speed = speed,
		damage = damage,
		maxRange = ENEMY_PROJECTILE_MAX_RANGE,
		distanceTraveled = 0,
	}
	table.insert(activeEnemyProjectiles, projectile)

	Remotes.VfxEvent:FireAllClients("EnemyProjectile", startPos, targetDir, speed, ENEMY_PROJECTILE_MAX_RANGE)
end

local function stepEnemyProjectiles(dt: number)
	if #activeEnemyProjectiles == 0 then
		return
	end

	local targets = collectLivingTargets()
	local rayParams = buildObstacleRaycastParams()

	for i = #activeEnemyProjectiles, 1, -1 do
		local proj = activeEnemyProjectiles[i]
		local stepDist = proj.speed * dt
		local prevPos = proj.position
		local nextPos = prevPos + (proj.direction * stepDist)
		local segmentEnd = nextPos
		local hitObstacle = false

		if rayParams then
			local rayResult = Workspace:Raycast(prevPos, nextPos - prevPos, rayParams)
			if rayResult then
				segmentEnd = rayResult.Position
				hitObstacle = true
			end
		end

		local hitTarget: LivingTarget? = nil
		local bestT = math.huge

		for _, target in targets do
			if target.player:GetAttribute("IsInvulnerable") == true then
				continue
			end

			local t, closestPoint = closestPointOnSegmentT(prevPos, segmentEnd, target.rootPart.Position)
			local distToPlayer = (target.rootPart.Position - closestPoint).Magnitude
			if distToPlayer <= ENEMY_PROJECTILE_HIT_RADIUS and t < bestT then
				bestT = t
				hitTarget = target
			end
		end

		if hitTarget then
			hitTarget.humanoid:TakeDamage(proj.damage)
			table.remove(activeEnemyProjectiles, i)
			continue
		end

		if hitObstacle then
			table.remove(activeEnemyProjectiles, i)
			continue
		end

		proj.position = nextPos
		proj.distanceTraveled += stepDist

		if proj.distanceTraveled >= proj.maxRange then
			table.remove(activeEnemyProjectiles, i)
		end
	end
end

local function triggerBossSlam(model: Model, record: ActiveEnemyRecord, now: number)
	local slamRadius = record.enemyDef.slamRadius or 15
	local slamDamage = record.enemyDef.slamDamage or 28
	local bossPos = record.rootPart.Position
	local capturedSession = roundSessionToken

	record.isSlamming = true
	record.lastSlamTime = now
	record.humanoid:Move(Vector3.zero, false)

	Remotes.VfxEvent:FireAllClients("BossSlamTelegraph", bossPos, slamRadius, BOSS_SLAM_TELEGRAPH_DURATION)

	record.activeSlamThread = task.delay(BOSS_SLAM_TELEGRAPH_DURATION, function()
		record.activeSlamThread = nil

		if capturedSession ~= roundSessionToken then
			return
		end
		if activeEnemies[model] ~= record or not model.Parent or not record.humanoid.Parent then
			return
		end
		if record.humanoid.Health <= 0 then
			return
		end

		record.isSlamming = false

		for _, target in collectLivingTargets() do
			if target.player:GetAttribute("IsInvulnerable") == true then
				continue
			end

			local flatDelta = (target.rootPart.Position - bossPos) * Vector3.new(1, 0, 1)
			if flatDelta.Magnitude <= slamRadius then
				target.humanoid:TakeDamage(slamDamage)
			end
		end

		Remotes.VfxEvent:FireAllClients("BossSlamImpact", bossPos, slamRadius)
	end)
end

local function tryDealContactDamage(record: ActiveEnemyRecord, target: LivingTarget, distance: number, now: number)
	local contactRange = math.max(
		CONTACT_DAMAGE_RANGE,
		(math.max(record.rootPart.Size.X, record.rootPart.Size.Z) * 0.5) + 2.2
	)
	if distance <= contactRange then
		if (now - record.lastAttackTime) >= record.enemyDef.attackCooldown then
			if target.player:GetAttribute("IsInvulnerable") ~= true then
				record.lastAttackTime = now
				target.humanoid:TakeDamage(record.enemyDef.contactDamage)
			end
		end
	end
end

local function stepAI()
	local targets = collectLivingTargets()
	local now = os.clock()

	for model, record in activeEnemies do
		if not model.Parent or not record.rootPart.Parent or not record.humanoid.Parent then
			disconnectRecord(record)
			activeEnemies[model] = nil
			continue
		end

		if record.humanoid.Health <= 0 then
			continue
		end

		if #targets == 0 then
			record.humanoid:Move(Vector3.zero, false)
			continue
		end

		local enemyPos = record.rootPart.Position
		local nearestTarget: LivingTarget? = nil
		local nearestDistance = math.huge

		for _, target in targets do
			local dist = (target.rootPart.Position - enemyPos).Magnitude
			if dist < nearestDistance then
				nearestDistance = dist
				nearestTarget = target
			end
		end

		if not nearestTarget then
			continue
		end

		local flatDir = (nearestTarget.rootPart.Position - enemyPos) * Vector3.new(1, 0, 1)
		local flatDist = flatDir.Magnitude

		if flatDist > 0.1 then
			record.alignOrientation.CFrame = CFrame.lookAt(Vector3.zero, flatDir)
				* CFrame.Angles(0, math.rad(record.enemyDef.facingOffsetDeg), 0)
		end

		local behaviorType = record.enemyDef.behaviorType

		if behaviorType == "RangedKite" then
			local preferredRange = record.enemyDef.preferredRange or 34
			if flatDist > preferredRange then
				if flatDist > 0.1 then
					record.humanoid:Move(flatDir.Unit, false)
				else
					record.humanoid:Move(Vector3.zero, false)
				end
			else
				if flatDist < RANGED_RETREAT_RANGE and flatDist > 0.1 then
					record.humanoid:Move(-flatDir.Unit * RANGED_RETREAT_SPEED_FACTOR, false)
				else
					record.humanoid:Move(Vector3.zero, false)
				end

				local fireCooldown = record.enemyDef.fireCooldown or 2.4
				if (now - record.lastFireTime) >= fireCooldown and flatDist > 0.1 then
					record.lastFireTime = now
					local projSpeed = record.enemyDef.projectileSpeed or 32
					local projDamage = record.enemyDef.projectileDamage or 16
					spawnEnemyProjectile(enemyPos, flatDir.Unit, projSpeed, projDamage)
				end
			end

			tryDealContactDamage(record, nearestTarget, nearestDistance, now)
		elseif behaviorType == "Boss" then
			if record.isSlamming then
				record.humanoid:Move(Vector3.zero, false)
				continue
			end

			local slamCooldown = record.enemyDef.slamCooldown or 5.5
			if nearestDistance <= BOSS_SLAM_TRIGGER_RANGE and (now - record.lastSlamTime) >= slamCooldown then
				triggerBossSlam(model, record, now)
				continue
			end

			if flatDist > 0.1 then
				record.humanoid:Move(flatDir.Unit, false)
			else
				record.humanoid:Move(Vector3.zero, false)
			end

			tryDealContactDamage(record, nearestTarget, nearestDistance, now)
		else
			-- MeleeChase
			if flatDist > 0.1 then
				record.humanoid:Move(flatDir.Unit, false)
			else
				record.humanoid:Move(Vector3.zero, false)
			end

			tryDealContactDamage(record, nearestTarget, nearestDistance, now)
		end
	end
end

local EnemySpawner = {}

function EnemySpawner.Init()
	if isInitialized then
		return
	end
	isInitialized = true

	-- Daftarkan CollisionGroup "Enemies" agar musuh tidak saling bertabrakan saat berkerumun
	local ok, err = pcall(setupEnemyCollisionGroup)
	if not ok then
		warn(`[EnemySpawner] Gagal menyiapkan CollisionGroup "{ENEMY_COLLISION_GROUP}": {tostring(err)}`)
	end

	-- Siapkan folder ActiveEnemies dan validasi SpawnPoints lebih awal
	getOrCreateActiveEnemiesFolder()
	getSpawnPoints()

	RunService.Heartbeat:Connect(stepEnemyProjectiles)

	task.spawn(function()
		while true do
			stepAI()
			task.wait(AI_TICK_INTERVAL)
		end
	end)
end

function EnemySpawner.SpawnEnemy(enemyId: string): Model?
	local enemyDef = EnemyConfig.Get(enemyId)
	if not enemyDef then
		warn(`[EnemySpawner] EnemyId "{enemyId}" tidak ditemukan di EnemyConfig.`)
		return nil
	end

	local spawnPoints = getSpawnPoints()
	if #spawnPoints == 0 then
		return nil
	end

	local activeFolder = getOrCreateActiveEnemiesFolder()
	if not activeFolder then
		return nil
	end

	local model, humanoid, rootPart, isFromTemplate, bottomOffset, topOffset = createEnemyFromTemplateOrPlaceholder(enemyDef)

	applyEnemyCollisionGroup(model)

	model:SetAttribute("EnemyId", enemyDef.id)
	model:SetAttribute("RewardShards", enemyDef.rewardShards)

	local spawnPart = spawnPoints[math.random(1, #spawnPoints)]
	local spawnY = spawnPart.Position.Y + (spawnPart.Size.Y * 0.5) + bottomOffset + 0.25
	model:PivotTo(CFrame.new(spawnPart.Position.X, spawnY, spawnPart.Position.Z))

	model.Parent = activeFolder

	-- Tetapkan network ownership ke server agar fisika musuh stabil
	local canSet, _ = rootPart:CanSetNetworkOwnership()
	if canSet then
		rootPart:SetNetworkOwner(nil)
	end

	local alignOrientation = attachFacingController(rootPart, enemyDef.facingOffsetDeg)

	local now = os.clock()
	local initialFireCooldown = enemyDef.fireCooldown or 2.4
	local initialSlamCooldown = enemyDef.slamCooldown or 5.5

	local record: ActiveEnemyRecord = {
		model = model,
		humanoid = humanoid,
		rootPart = rootPart,
		alignOrientation = alignOrientation,
		enemyDef = enemyDef,
		lastAttackTime = 0,
		lastFireTime = now - (initialFireCooldown * 0.5),
		lastSlamTime = now - (initialSlamCooldown * 0.4),
		isSlamming = false,
		activeSlamThread = nil,
		connections = {},
	}

	if not isFromTemplate or not rootPart:FindFirstChild("EnemyStatusGui") then
		local billboardOffset = topOffset + 1.5
		local healthConn = attachHealthBillboard(rootPart, humanoid, enemyDef, billboardOffset)
		table.insert(record.connections, healthConn)
	end

	local diedConn = humanoid.Died:Connect(function()
		if activeEnemies[model] ~= record then
			return
		end

		activeEnemies[model] = nil
		disconnectRecord(record)

		local callback = onEnemyDiedCallback
		if callback then
			local lastKiller = resolveLastKiller(model)
			task.spawn(callback, model, enemyDef, lastKiller)
		end

		task.delay(DEATH_CLEANUP_DELAY, function()
			if model.Parent then
				model:Destroy()
			end
		end)
	end)
	table.insert(record.connections, diedConn)

	local ancestryConn = model.AncestryChanged:Connect(function(_, newParent: Instance?)
		if newParent == nil and activeEnemies[model] == record then
			activeEnemies[model] = nil
			disconnectRecord(record)
		end
	end)
	table.insert(record.connections, ancestryConn)

	activeEnemies[model] = record
	return model
end

function EnemySpawner.GetActiveEnemies(): { Model }
	local list: { Model } = {}
	for model in activeEnemies do
		table.insert(list, model)
	end
	return list
end

function EnemySpawner.GetActiveEnemyCount(): number
	local count = 0
	for _ in activeEnemies do
		count += 1
	end
	return count
end

function EnemySpawner.ClearAllEnemies()
	roundSessionToken += 1
	table.clear(activeEnemyProjectiles)

	for model, record in activeEnemies do
		disconnectRecord(record)
		activeEnemies[model] = nil
		if model.Parent then
			model:Destroy()
		end
	end

	local arena = Workspace:FindFirstChild("Arena")
	if arena then
		local activeFolder = arena:FindFirstChild("ActiveEnemies")
		if activeFolder then
			for _, child in activeFolder:GetChildren() do
				child:Destroy()
			end
		end
	end
end

function EnemySpawner.SetOnEnemyDied(callback: OnEnemyDiedCallback?)
	onEnemyDiedCallback = callback
end

return EnemySpawner
