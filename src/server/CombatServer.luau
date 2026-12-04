--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)
local BuffConfig = require(ReplicatedStorage.Shared.BuffConfig)
local EnemyConfig = require(ReplicatedStorage.Shared.EnemyConfig)
local UpgradeConfig = require(ReplicatedStorage.Shared.UpgradeConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local EnemySpawner = require(ServerScriptService.Server.EnemySpawner)
local PlayerData = require(ServerScriptService.Server.PlayerData)

export type PlayerCombatState = {
	combatEnabled: boolean,
	weaponId: string,
	activeBuffs: { [string]: number },
	killCount: number,
	lastDashTime: number,
	lastFireTime: number,
	invulnToken: number,
	nextSweepDir: number,
	resetToken: number,
}

export type OnEnemyDiedHook = (enemyModel: Model, enemyDef: EnemyConfig.EnemyDef, killerPlayer: Player?) -> ()

type ActiveProjectile = {
	id: number,
	owner: Player,
	position: Vector3,
	direction: Vector3,
	speed: number,
	damage: number,
	maxRange: number,
	distanceTraveled: number,
}

type ActiveFireZone = {
	owner: Player,
	position: Vector3,
	radius: number,
	damagePerTick: number,
	tickInterval: number,
	nextTickTime: number,
	expireTime: number,
}

local MIN_FIRE_RATE = 0.2
local DASH_COOLDOWN = 2.5
local DASH_INVULNERABILITY_DURATION = 0.25
local FIRE_ZONE_TICK_INTERVAL = 0.5
local PROJECTILE_HIT_PADDING = 1.2
local DEFAULT_MELEE_ARC_ANGLE = 110
local MELEE_POINT_BLANK_RANGE = 3.5
local MELEE_FOLLOWUP_DELAY = 0.14
local MELEE_FOLLOWUP_DAMAGE_MULTIPLIER = 0.7

local playerStates: { [Player]: PlayerCombatState } = {}
local activeProjectiles: { ActiveProjectile } = {}
local activeFireZones: { ActiveFireZone } = {}
local connections: { RBXScriptConnection } = {}
local onEnemyDiedHook: OnEnemyDiedHook? = nil

local nextProjectileId = 0
local isInitialized = false

local function getOrCreateState(player: Player): PlayerCombatState
	local existing = playerStates[player]
	if existing then
		return existing
	end

	local state: PlayerCombatState = {
		combatEnabled = false,
		weaponId = PlayerData.GetEquippedWeaponId(player),
		activeBuffs = {},
		killCount = 0,
		lastDashTime = 0,
		lastFireTime = 0,
		invulnToken = 0,
		nextSweepDir = 1,
		resetToken = 0,
	}
	playerStates[player] = state
	return state
end

local function getBuffStacks(state: PlayerCombatState, buffId: string): number
	return state.activeBuffs[buffId] or 0
end

local function getLivingCharacterParts(player: Player): (Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and rootPart and rootPart:IsA("BasePart") then
		return humanoid, rootPart
	end

	return nil, nil
end

local function getLivingEnemyParts(enemyModel: Model): (Humanoid?, BasePart?)
	if not enemyModel.Parent then
		return nil, nil
	end

	local humanoid = enemyModel:FindFirstChildOfClass("Humanoid")
	local rootPart = enemyModel.PrimaryPart or enemyModel:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and rootPart and rootPart:IsA("BasePart") then
		return humanoid, rootPart
	end

	return nil, nil
end

local function damageEnemy(enemyModel: Model, amount: number, attacker: Player?)
	local humanoid = enemyModel:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	if attacker and attacker.Parent then
		enemyModel:SetAttribute("LastDamagerUserId", attacker.UserId)
	end

	humanoid:TakeDamage(amount)
end

local function findNearestEnemy(origin: Vector3, maxRange: number, excludeSet: { [Model]: boolean }?): (Model?, BasePart?, number)
	local nearestModel: Model? = nil
	local nearestRoot: BasePart? = nil
	local nearestDist = maxRange

	for _, enemyModel in EnemySpawner.GetActiveEnemies() do
		if excludeSet and excludeSet[enemyModel] then
			continue
		end

		local _, rootPart = getLivingEnemyParts(enemyModel)
		if not rootPart then
			continue
		end

		local dist = (rootPart.Position - origin).Magnitude
		if dist <= nearestDist then
			nearestDist = dist
			nearestModel = enemyModel
			nearestRoot = rootPart
		end
	end

	return nearestModel, nearestRoot, nearestDist
end

local function closestPointOnSegmentT(a: Vector3, b: Vector3, p: Vector3): (number, Vector3)
	local ab = b - a
	local abLenSq = ab:Dot(ab)
	if abLenSq <= 1e-6 then
		return 0, a
	end

	local t = math.clamp((p - a):Dot(ab) / abLenSq, 0, 1)
	return t, a + ab * t
end

local function rotateDirectionAroundY(dir: Vector3, angleRadians: number): Vector3
	local cosA = math.cos(angleRadians)
	local sinA = math.sin(angleRadians)
	local x = dir.X * cosA - dir.Z * sinA
	local z = dir.X * sinA + dir.Z * cosA
	local rotated = Vector3.new(x, dir.Y, z)
	if rotated.Magnitude > 1e-4 then
		return rotated.Unit
	end
	return dir
end

local function triggerChainSigil(
	owner: Player,
	state: PlayerCombatState,
	firstEnemy: Model,
	firstPos: Vector3,
	baseDamage: number,
	maxBouncesOverride: number?
)
	local chainStacks = getBuffStacks(state, "ChainSigil")
	if chainStacks <= 0 then
		return
	end

	local buffDef = BuffConfig.Get("ChainSigil")
	if not buffDef then
		return
	end

	local bounceCount = (buffDef.params.bounceCount or 1) * chainStacks
	if maxBouncesOverride then
		bounceCount = math.min(bounceCount, maxBouncesOverride)
	end
	local bounceRadius = buffDef.params.bounceRadius or 14
	local damageMultiplier = buffDef.params.damageMultiplier or 0.7
	local bounceDamage = baseDamage * damageMultiplier

	local hitSet: { [Model]: boolean } = {
		[firstEnemy] = true,
	}
	local currentPos = firstPos

	for _ = 1, bounceCount do
		local nextEnemy, nextRoot = findNearestEnemy(currentPos, bounceRadius, hitSet)
		if not nextEnemy or not nextRoot then
			break
		end

		hitSet[nextEnemy] = true
		local nextPos = nextRoot.Position
		damageEnemy(nextEnemy, bounceDamage, owner)
		Remotes.VfxEvent:FireAllClients("Hit", nextPos, math.max(1, math.round(bounceDamage)), nextEnemy, "Chain")
		Remotes.VfxEvent:FireAllClients("ChainSigil", currentPos, nextPos)
		currentPos = nextPos
	end
end

local function computeHorizontalAimDir(originPos: Vector3, targetPos: Vector3, fallbackRoot: BasePart): Vector3
	local flatDelta = (targetPos - originPos) * Vector3.new(1, 0, 1)
	if flatDelta.Magnitude > 1e-4 then
		return flatDelta.Unit
	end

	local flatLook = fallbackRoot.CFrame.LookVector * Vector3.new(1, 0, 1)
	if flatLook.Magnitude > 1e-4 then
		return flatLook.Unit
	end

	return Vector3.new(0, 0, -1)
end

local function executeMeleeSlash(
	player: Player,
	state: PlayerCombatState,
	weaponDef: WeaponConfig.WeaponDef,
	slashDamage: number,
	originPos: Vector3,
	aimDir: Vector3,
	sweepDir: number
)
	local arcAngle = weaponDef.arcAngle or DEFAULT_MELEE_ARC_ANGLE
	local halfAngleCos = math.cos(math.rad(arcAngle * 0.5))

	local hitEnemies: { [Model]: boolean } = {}
	local primaryHitEnemy: Model? = nil
	local primaryHitPos: Vector3? = nil
	local primaryHitDist = math.huge

	for _, enemyModel in EnemySpawner.GetActiveEnemies() do
		if hitEnemies[enemyModel] then
			continue
		end

		local _, enemyRoot = getLivingEnemyParts(enemyModel)
		if not enemyRoot then
			continue
		end

		local enemyPos = enemyRoot.Position
		local flatToEnemy = (enemyPos - originPos) * Vector3.new(1, 0, 1)
		local flatDist = flatToEnemy.Magnitude

		if flatDist > weaponDef.range then
			continue
		end

		local inArc = false
		if flatDist <= MELEE_POINT_BLANK_RANGE then
			inArc = true
		else
			local dirToEnemy = flatToEnemy / flatDist
			if dirToEnemy:Dot(aimDir) >= halfAngleCos then
				inArc = true
			end
		end

		if inArc then
			hitEnemies[enemyModel] = true
			damageEnemy(enemyModel, slashDamage, player)
			Remotes.VfxEvent:FireAllClients("Hit", enemyPos, math.max(1, math.round(slashDamage)), enemyModel, "Melee")

			if flatDist < primaryHitDist then
				primaryHitDist = flatDist
				primaryHitEnemy = enemyModel
				primaryHitPos = enemyPos
			end
		end
	end

	Remotes.VfxEvent:FireAllClients("MeleeSlash", originPos, aimDir, weaponDef.range, arcAngle, sweepDir)

	-- Sinergi ChainSigil pada MeleeArc: maksimal 1 pantulan petir per ayunan dari musuh utama yang terkena
	if primaryHitEnemy and primaryHitPos then
		triggerChainSigil(player, state, primaryHitEnemy, primaryHitPos, slashDamage, 1)
	end
end

local function fireMeleeArcAttack(
	player: Player,
	state: PlayerCombatState,
	weaponDef: WeaponConfig.WeaponDef,
	effectiveDamage: number,
	rootPart: BasePart,
	targetPos: Vector3
)
	local originPos = rootPart.Position
	local aimDir = computeHorizontalAimDir(originPos, targetPos, rootPart)

	local mainSweepDir = state.nextSweepDir
	state.nextSweepDir = -mainSweepDir

	executeMeleeSlash(player, state, weaponDef, effectiveDamage, originPos, aimDir, mainSweepDir)

	-- Sinergi TwinCast: ayunan lanjutan setiap 0.14s per stack dengan arah balik dan 70% damage
	local twinStacks = getBuffStacks(state, "TwinCast")
	if twinStacks > 0 then
		local capturedResetToken = state.resetToken
		local followupDamage = effectiveDamage * MELEE_FOLLOWUP_DAMAGE_MULTIPLIER

		for stackIndex = 1, twinStacks do
			local delaySeconds = stackIndex * MELEE_FOLLOWUP_DELAY
			local followupSweepDir = if (stackIndex % 2) == 1 then -mainSweepDir else mainSweepDir

			task.delay(delaySeconds, function()
				if not player.Parent or playerStates[player] ~= state then
					return
				end
				if not state.combatEnabled or state.resetToken ~= capturedResetToken then
					return
				end

				local _, liveRoot = getLivingCharacterParts(player)
				if not liveRoot then
					return
				end

				local liveOrigin = liveRoot.Position
				local _, liveTargetRoot = findNearestEnemy(liveOrigin, weaponDef.range, nil)
				local followAimDir = if liveTargetRoot
					then computeHorizontalAimDir(liveOrigin, liveTargetRoot.Position, liveRoot)
					else aimDir

				executeMeleeSlash(player, state, weaponDef, followupDamage, liveOrigin, followAimDir, followupSweepDir)
			end)
		end
	end
end

local function fireProjectileAttack(
	player: Player,
	state: PlayerCombatState,
	weaponDef: WeaponConfig.WeaponDef,
	effectiveDamage: number,
	originPos: Vector3,
	targetPos: Vector3
)
	local delta = targetPos - originPos
	if delta.Magnitude <= 1e-4 then
		return
	end

	local baseDirection = delta.Unit
	local twinStacks = getBuffStacks(state, "TwinCast")
	local extraPerStack = 1
	local spreadDegrees = 15

	if twinStacks > 0 then
		local twinDef = BuffConfig.Get("TwinCast")
		if twinDef then
			extraPerStack = twinDef.params.extraProjectiles or 1
			spreadDegrees = twinDef.params.spreadAngleDegrees or 15
		end
	end

	local projectileCount = 1 + (twinStacks * extraPerStack)

	for i = 1, projectileCount do
		local dir = baseDirection
		if projectileCount > 1 then
			local offsetIndex = i - ((projectileCount + 1) * 0.5)
			local angleRad = math.rad(offsetIndex * spreadDegrees)
			dir = rotateDirectionAroundY(baseDirection, angleRad)
		end

		nextProjectileId += 1
		local projId = nextProjectileId

		local projectile: ActiveProjectile = {
			id = projId,
			owner = player,
			position = originPos,
			direction = dir,
			speed = weaponDef.projectileSpeed,
			damage = effectiveDamage,
			maxRange = weaponDef.range,
			distanceTraveled = 0,
		}
		table.insert(activeProjectiles, projectile)

		local endPos = originPos + dir * weaponDef.range
		Remotes.VfxEvent:FireAllClients("Projectile", originPos, endPos, weaponDef.projectileSpeed, projId)
	end
end

local function stepProjectiles(dt: number)
	local enemies = EnemySpawner.GetActiveEnemies()

	for i = #activeProjectiles, 1, -1 do
		local proj = activeProjectiles[i]
		local stepDist = proj.speed * dt
		local prevPos = proj.position
		local nextPos = prevPos + proj.direction * stepDist

		local hitEnemy: Model? = nil
		local hitPos: Vector3 = nextPos
		local bestT = math.huge

		for _, enemyModel in enemies do
			local _, rootPart = getLivingEnemyParts(enemyModel)
			if not rootPart then
				continue
			end

			local hitRadius = (math.max(rootPart.Size.X, rootPart.Size.Z) * 0.5) + PROJECTILE_HIT_PADDING
			local t, closestPoint = closestPointOnSegmentT(prevPos, nextPos, rootPart.Position)
			local distToEnemy = (rootPart.Position - closestPoint).Magnitude

			if distToEnemy <= hitRadius and t < bestT then
				bestT = t
				hitEnemy = enemyModel
				hitPos = closestPoint
			end
		end

		if hitEnemy then
			table.remove(activeProjectiles, i)

			local enemyRoot = hitEnemy.PrimaryPart or hitEnemy:FindFirstChild("HumanoidRootPart")
			local effectPos = if enemyRoot and enemyRoot:IsA("BasePart") then enemyRoot.Position else hitPos

			damageEnemy(hitEnemy, proj.damage, proj.owner)
			Remotes.VfxEvent:FireAllClients(
				"Hit",
				effectPos,
				math.max(1, math.round(proj.damage)),
				hitEnemy,
				"Projectile",
				proj.id
			)

			local ownerState = playerStates[proj.owner]
			if ownerState and proj.owner.Parent then
				triggerChainSigil(proj.owner, ownerState, hitEnemy, effectPos, proj.damage)
			end
		else
			proj.position = nextPos
			proj.distanceTraveled += stepDist

			if proj.distanceTraveled >= proj.maxRange then
				table.remove(activeProjectiles, i)
			end
		end
	end
end

local function stepFireZones(now: number)
	if #activeFireZones == 0 then
		return
	end

	local enemies = EnemySpawner.GetActiveEnemies()

	for i = #activeFireZones, 1, -1 do
		local zone = activeFireZones[i]
		if now >= zone.expireTime then
			table.remove(activeFireZones, i)
			continue
		end

		if now >= zone.nextTickTime then
			zone.nextTickTime = now + zone.tickInterval

			for _, enemyModel in enemies do
				local _, rootPart = getLivingEnemyParts(enemyModel)
				if not rootPart then
					continue
				end

				-- Cek jarak horizontal agar musuh yang menginjak zona api terkena damage
				local flatDelta = Vector3.new(
					rootPart.Position.X - zone.position.X,
					0,
					rootPart.Position.Z - zone.position.Z
				)
				if flatDelta.Magnitude <= zone.radius then
					damageEnemy(enemyModel, zone.damagePerTick, zone.owner)
					Remotes.VfxEvent:FireAllClients(
						"Hit",
						rootPart.Position,
						math.max(1, math.round(zone.damagePerTick)),
						enemyModel,
						"Fire"
					)
				end
			end
		end
	end
end

local function stepAutoCast(now: number)
	for player, state in playerStates do
		if not state.combatEnabled or not player.Parent then
			continue
		end

		local _, rootPart = getLivingCharacterParts(player)
		if not rootPart then
			continue
		end

		local equippedWeaponId = PlayerData.GetEquippedWeaponId(player)
		state.weaponId = equippedWeaponId
		local weaponDef = WeaponConfig.Get(equippedWeaponId)
		if not weaponDef then
			continue
		end

		local effectiveFireRate = weaponDef.fireRate
		local frenzyStacks = getBuffStacks(state, "FrenzyChant")
		if frenzyStacks > 0 then
			local frenzyDef = BuffConfig.Get("FrenzyChant")
			local reductionPerStack = if frenzyDef then (frenzyDef.params.fireRateReduction or 0.25) else 0.25
			effectiveFireRate = math.max(MIN_FIRE_RATE, weaponDef.fireRate * (1 - (frenzyStacks * reductionPerStack)))
		end

		if (now - state.lastFireTime) < effectiveFireRate then
			continue
		end

		local originPos = rootPart.Position
		local nearestEnemy, nearestRoot = findNearestEnemy(originPos, weaponDef.range, nil)
		if not nearestEnemy or not nearestRoot then
			continue
		end

		state.lastFireTime = now

		local arcaneMightLevel = PlayerData.GetUpgradeLevel(player, "ArcaneMight")
		local damageMultiplier = 1 + UpgradeConfig.GetBonus("ArcaneMight", arcaneMightLevel)
		local effectiveDamage = weaponDef.damage * damageMultiplier

		if weaponDef.attackType == "Projectile" then
			fireProjectileAttack(player, state, weaponDef, effectiveDamage, originPos, nearestRoot.Position)
		elseif weaponDef.attackType == "MeleeArc" then
			fireMeleeArcAttack(player, state, weaponDef, effectiveDamage, rootPart, nearestRoot.Position)
		end
	end
end

local function handleEnemyDied(enemyModel: Model, enemyDef: EnemyConfig.EnemyDef, killerPlayer: Player?)
	local primaryPart = enemyModel.PrimaryPart
	local deathPos = if primaryPart then primaryPart.Position else enemyModel:GetPivot().Position

	Remotes.VfxEvent:FireAllClients("EnemyDeath", deathPos, enemyDef.placeholderColor)

	if killerPlayer and killerPlayer.Parent then
		PlayerData.AddShards(killerPlayer, enemyDef.rewardShards)

		local state = playerStates[killerPlayer]
		if state then
			state.killCount += 1

			-- Efek SoulSiphon: setiap 5 kill memulihkan 15 HP (skala stack)
			local siphonStacks = getBuffStacks(state, "SoulSiphon")
			if siphonStacks > 0 then
				local siphonDef = BuffConfig.Get("SoulSiphon")
				local killsRequired = if siphonDef then (siphonDef.params.killsRequired or 5) else 5
				local healAmount = if siphonDef then (siphonDef.params.healAmount or 15) else 15

				if killsRequired > 0 and (state.killCount % killsRequired) == 0 then
					local humanoid, killerRoot = getLivingCharacterParts(killerPlayer)
					if humanoid then
						local totalHeal = healAmount * siphonStacks
						local beforeHp = humanoid.Health
						humanoid.Health = math.min(humanoid.MaxHealth, beforeHp + totalHeal)
						local actualHeal = math.round(humanoid.Health - beforeHp)
						if actualHeal > 0 and killerRoot then
							Remotes.VfxEvent:FireClient(killerPlayer, "Heal", killerRoot.Position, actualHeal)
						end
					end
				end
			end

			-- Efek CrimsonNova: ledakan area di posisi musuh yang mati
			local novaStacks = getBuffStacks(state, "CrimsonNova")
			if novaStacks > 0 then
				local novaDef = BuffConfig.Get("CrimsonNova")
				local novaDamage = (if novaDef then (novaDef.params.damage or 18) else 18) * novaStacks
				local novaRadius = if novaDef then (novaDef.params.radius or 10) else 10

				for _, otherEnemy in EnemySpawner.GetActiveEnemies() do
					if otherEnemy == enemyModel then
						continue
					end

					local _, otherRoot = getLivingEnemyParts(otherEnemy)
					if not otherRoot then
						continue
					end

					if (otherRoot.Position - deathPos).Magnitude <= novaRadius then
						damageEnemy(otherEnemy, novaDamage, killerPlayer)
						Remotes.VfxEvent:FireAllClients(
							"Hit",
							otherRoot.Position,
							math.max(1, math.round(novaDamage)),
							otherEnemy,
							"Nova"
						)
					end
				end

				Remotes.VfxEvent:FireAllClients("CrimsonNova", deathPos, novaRadius)
			end
		end
	end

	local hook = onEnemyDiedHook
	if hook then
		task.spawn(hook, enemyModel, enemyDef, killerPlayer)
	end
end

local function validateDashDirection(rawDirection: unknown, rootPart: BasePart): Vector3
	if typeof(rawDirection) == "Vector3" then
		local vec = rawDirection :: Vector3
		if vec.X == vec.X and vec.Z == vec.Z then
			local flat = Vector3.new(vec.X, 0, vec.Z)
			if flat.Magnitude > 0.01 then
				return flat.Unit
			end
		end
	end

	local look = rootPart.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 0.01 then
		return flatLook.Unit
	end

	return Vector3.new(0, 0, -1)
end

local function handleRequestDash(player: Player, rawDirection: unknown)
	local _, rootPart = getLivingCharacterParts(player)
	if not rootPart then
		return
	end

	local state = getOrCreateState(player)
	local now = os.clock()
	if (now - state.lastDashTime) < DASH_COOLDOWN then
		return
	end

	state.lastDashTime = now
	local validatedDir = validateDashDirection(rawDirection, rootPart)
	local startPos = rootPart.Position

	-- Aktifkan kebal damage selama 0.25 detik
	state.invulnToken += 1
	local currentToken = state.invulnToken
	player:SetAttribute("IsInvulnerable", true)

	task.delay(DASH_INVULNERABILITY_DURATION, function()
		if player.Parent and playerStates[player] == state and state.invulnToken == currentToken then
			player:SetAttribute("IsInvulnerable", false)
		end
	end)

	-- Efek PhantomStep: tinggalkan zona api di posisi awal dash
	local phantomStacks = getBuffStacks(state, "PhantomStep")
	if phantomStacks > 0 then
		local phantomDef = BuffConfig.Get("PhantomStep")
		local duration = if phantomDef then (phantomDef.params.duration or 3) else 3
		local dps = if phantomDef then (phantomDef.params.damagePerSecond or 10) else 10
		local zoneRadius = if phantomDef then (phantomDef.params.zoneRadius or 6) else 6
		local damagePerTick = (dps * FIRE_ZONE_TICK_INTERVAL) * phantomStacks

		local fireZone: ActiveFireZone = {
			owner = player,
			position = startPos,
			radius = zoneRadius,
			damagePerTick = damagePerTick,
			tickInterval = FIRE_ZONE_TICK_INTERVAL,
			nextTickTime = now,
			expireTime = now + duration,
		}
		table.insert(activeFireZones, fireZone)

		Remotes.VfxEvent:FireAllClients("FireZone", startPos, zoneRadius, duration)
	end

	Remotes.RequestDash:FireClient(player, validatedDir)
	Remotes.VfxEvent:FireAllClients("Dash", player, startPos, validatedDir)
end

local CombatServer = {}

function CombatServer.Init()
	if isInitialized then
		return
	end
	isInitialized = true

	EnemySpawner.SetOnEnemyDied(handleEnemyDied)

	local dashConn = Remotes.RequestDash.OnServerEvent:Connect(handleRequestDash)
	table.insert(connections, dashConn)

	local heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		stepProjectiles(dt)
		stepFireZones(now)
		stepAutoCast(now)
	end)
	table.insert(connections, heartbeatConn)

	local addedConn = Players.PlayerAdded:Connect(function(player: Player)
		getOrCreateState(player)
	end)
	table.insert(connections, addedConn)

	local removingConn = Players.PlayerRemoving:Connect(function(player: Player)
		playerStates[player] = nil
	end)
	table.insert(connections, removingConn)

	for _, player in Players:GetPlayers() do
		getOrCreateState(player)
	end
end

function CombatServer.SetCombatEnabled(player: Player, enabled: boolean)
	local state = getOrCreateState(player)
	state.combatEnabled = enabled
end

function CombatServer.AddBuff(player: Player, buffId: string): boolean
	local buffDef = BuffConfig.Get(buffId)
	if not buffDef then
		warn(`[CombatServer] BuffId "{buffId}" tidak ditemukan di BuffConfig.`)
		return false
	end

	local state = getOrCreateState(player)
	local currentStacks = state.activeBuffs[buffId] or 0
	if currentStacks >= buffDef.maxStacks then
		return false
	end

	state.activeBuffs[buffId] = currentStacks + 1
	return true
end

function CombatServer.ResetPlayerCombatState(player: Player)
	local state = getOrCreateState(player)
	state.combatEnabled = false
	state.weaponId = PlayerData.GetEquippedWeaponId(player)
	table.clear(state.activeBuffs)
	state.killCount = 0
	state.lastDashTime = 0
	state.lastFireTime = 0
	state.invulnToken += 1
	state.nextSweepDir = 1
	state.resetToken += 1
	player:SetAttribute("IsInvulnerable", false)
end

function CombatServer.GetPlayerBuffs(player: Player): { [string]: number }
	local state = playerStates[player]
	local copy: { [string]: number } = {}
	if not state then
		return copy
	end

	for buffId, stacks in state.activeBuffs do
		copy[buffId] = stacks
	end
	return copy
end

function CombatServer.SetOnEnemyDiedHook(callback: OnEnemyDiedHook?)
	onEnemyDiedHook = callback
end

return CombatServer
