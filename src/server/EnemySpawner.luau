--!strict

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local EnemyConfig = require(ReplicatedStorage.Shared.EnemyConfig)

export type OnEnemyDiedCallback = (enemyModel: Model, enemyDef: EnemyConfig.EnemyDef, lastKillerPlayer: Player?) -> ()

type ActiveEnemyRecord = {
	model: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	enemyDef: EnemyConfig.EnemyDef,
	lastAttackTime: number,
	connections: { RBXScriptConnection },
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

local PLACEHOLDER_SIZES: { [string]: Vector3 } = {
	HollowThrall = Vector3.new(3.2, 4.6, 3.2),
	AshWraith = Vector3.new(2.2, 3.8, 2.2),
}
local DEFAULT_PLACEHOLDER_SIZE = Vector3.new(2.8, 4.0, 2.8)

local activeEnemies: { [Model]: ActiveEnemyRecord } = {}
local onEnemyDiedCallback: OnEnemyDiedCallback? = nil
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

local function attachHealthBillboard(rootPart: BasePart, humanoid: Humanoid, enemyDef: EnemyConfig.EnemyDef): RBXScriptConnection
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "EnemyStatusGui"
	billboard.Size = UDim2.fromOffset(140, 42)
	billboard.StudsOffset = Vector3.new(0, (rootPart.Size.Y * 0.5) + 1.8, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 80
	billboard.Adornee = rootPart
	billboard.Parent = rootPart

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.Size = UDim2.new(1, 0, 0.5, 0)
	nameLabel.Position = UDim2.new(0, 0, 0, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = enemyDef.name
	nameLabel.TextColor3 = Color3.fromRGB(245, 240, 235)
	nameLabel.TextStrokeTransparency = 0.2
	nameLabel.TextScaled = true
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Parent = billboard

	local hpLabel = Instance.new("TextLabel")
	hpLabel.Name = "HealthLabel"
	hpLabel.Size = UDim2.new(1, 0, 0.5, 0)
	hpLabel.Position = UDim2.new(0, 0, 0.5, 0)
	hpLabel.BackgroundTransparency = 1
	hpLabel.TextColor3 = Color3.fromRGB(255, 110, 110)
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
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
end

local function createPlaceholderEnemy(enemyDef: EnemyConfig.EnemyDef): (Model, Humanoid, BasePart)
	local model = Instance.new("Model")
	model.Name = enemyDef.id

	local size = PLACEHOLDER_SIZES[enemyDef.id] or DEFAULT_PLACEHOLDER_SIZE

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
	humanoid.AutoRotate = false
	configureHumanoid(humanoid, enemyDef)
	humanoid.Parent = model

	model.PrimaryPart = rootPart

	return model, humanoid, rootPart
end

local function createEnemyFromTemplateOrPlaceholder(enemyDef: EnemyConfig.EnemyDef): (Model, Humanoid, BasePart, boolean)
	local templatesFolder = ServerStorage:FindFirstChild("EnemyTemplates")
	if templatesFolder then
		local template = templatesFolder:FindFirstChild(enemyDef.id)
		if template and template:IsA("Model") then
			local clone = template:Clone()
			local humanoid = clone:FindFirstChildOfClass("Humanoid")
			local rootPart = clone:FindFirstChild("HumanoidRootPart")
			if rootPart and rootPart:IsA("BasePart") and humanoid then
				clone.PrimaryPart = rootPart
				configureHumanoid(humanoid, enemyDef)
				return clone, humanoid, rootPart, true
			else
				warn(`[EnemySpawner] Template "{enemyDef.id}" tidak memiliki Humanoid atau HumanoidRootPart valid; menggunakan placeholder.`)
				clone:Destroy()
			end
		end
	end

	local model, humanoid, rootPart = createPlaceholderEnemy(enemyDef)
	return model, humanoid, rootPart, false
end

local function disconnectRecord(record: ActiveEnemyRecord)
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

		if nearestTarget then
			local flatDir = (nearestTarget.rootPart.Position - enemyPos) * Vector3.new(1, 0, 1)
			if flatDir.Magnitude > 0.1 then
				record.humanoid:Move(flatDir.Unit, false)
			else
				record.humanoid:Move(Vector3.zero, false)
			end

			if nearestDistance <= CONTACT_DAMAGE_RANGE then
				if (now - record.lastAttackTime) >= record.enemyDef.attackCooldown then
					if nearestTarget.player:GetAttribute("IsInvulnerable") ~= true then
						record.lastAttackTime = now
						nearestTarget.humanoid:TakeDamage(record.enemyDef.contactDamage)
					end
				end
			end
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

	local model, humanoid, rootPart, isFromTemplate = createEnemyFromTemplateOrPlaceholder(enemyDef)

	applyEnemyCollisionGroup(model)

	model:SetAttribute("EnemyId", enemyDef.id)
	model:SetAttribute("RewardShards", enemyDef.rewardShards)

	local spawnPart = spawnPoints[math.random(1, #spawnPoints)]
	local spawnY = spawnPart.Position.Y + (spawnPart.Size.Y * 0.5) + (rootPart.Size.Y * 0.5) + 0.5
	model:PivotTo(CFrame.new(spawnPart.Position.X, spawnY, spawnPart.Position.Z))

	model.Parent = activeFolder

	-- Tetapkan network ownership ke server agar fisika musuh stabil
	local canSet, _ = rootPart:CanSetNetworkOwnership()
	if canSet then
		rootPart:SetNetworkOwner(nil)
	end

	local record: ActiveEnemyRecord = {
		model = model,
		humanoid = humanoid,
		rootPart = rootPart,
		enemyDef = enemyDef,
		lastAttackTime = 0,
		connections = {},
	}

	if not isFromTemplate or not rootPart:FindFirstChild("EnemyStatusGui") then
		local healthConn = attachHealthBillboard(rootPart, humanoid, enemyDef)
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
