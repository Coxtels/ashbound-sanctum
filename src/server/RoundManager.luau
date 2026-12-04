--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local BuffConfig = require(ReplicatedStorage.Shared.BuffConfig)
local EnemyConfig = require(ReplicatedStorage.Shared.EnemyConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local UpgradeConfig = require(ReplicatedStorage.Shared.UpgradeConfig)
local WaveConfig = require(ReplicatedStorage.Shared.WaveConfig)

local CombatServer = require(ServerScriptService.Server.CombatServer)
local EnemySpawner = require(ServerScriptService.Server.EnemySpawner)
local PlayerData = require(ServerScriptService.Server.PlayerData)

export type RoundState = "LOBBY_WAIT" | "WAVE_ACTIVE" | "BUFF_SELECT" | "ROUND_END"
export type RunResult = "VICTORY" | "GAME_OVER"

type OfferedCardPayload = {
	id: string,
	name: string,
	description: string,
	currentStacks: number,
	maxStacks: number,
}

local BUFF_SELECT_TIMEOUT = 15
local ROUND_END_DELAY = 4
local MAX_BUFF_CHOICES = 3
local BASE_MAX_HEALTH = 100
local BASE_WALK_SPEED = 16

local currentState: RoundState = "LOBBY_WAIT"
local currentWave = 0
local enemiesRemaining = 0
local runId = 0

local activePlayers: { [Player]: boolean } = {}
local alivePlayers: { [Player]: boolean } = {}
local runShardsEarned: { [Player]: number } = {}
local offeredBuffs: { [Player]: { string } } = {}
local selectedBuffPlayers: { [Player]: boolean } = {}

local runConnections: { RBXScriptConnection } = {}
local globalConnections: { RBXScriptConnection } = {}
local isInitialized = false

local function disconnectRunConnections()
	for _, conn in runConnections do
		conn:Disconnect()
	end
	table.clear(runConnections)
end

local function buildWaveStatePayload()
	return {
		state = currentState,
		wave = currentWave,
		totalWaves = WaveConfig.TotalWaves,
		enemiesRemaining = enemiesRemaining,
	}
end

local function broadcastWaveState()
	Remotes.WaveStateChanged:FireAllClients(buildWaveStatePayload())
end

local function sendWaveStateToPlayer(player: Player)
	if not player.Parent then
		return
	end
	Remotes.WaveStateChanged:FireClient(player, buildWaveStatePayload())
end

local function countAlivePlayers(): number
	local count = 0
	for player in alivePlayers do
		if player.Parent then
			count += 1
		end
	end
	return count
end

local function haveAllAlivePlayersSelected(): boolean
	for player in alivePlayers do
		if player.Parent and not selectedBuffPlayers[player] then
			return false
		end
	end
	return true
end

local function getPlayerSpawnCFrame(index: number, totalCount: number): CFrame?
	local arena = Workspace:FindFirstChild("Arena")
	if not arena then
		return nil
	end

	local playerSpawn = arena:FindFirstChild("PlayerSpawn")
	if not playerSpawn or not playerSpawn:IsA("BasePart") then
		return nil
	end

	local offsetX = 0
	local offsetZ = 0
	if totalCount > 1 then
		local angle = ((index - 1) / totalCount) * (math.pi * 2)
		offsetX = math.cos(angle) * 4
		offsetZ = math.sin(angle) * 4
	end

	local spawnY = playerSpawn.Position.Y + (playerSpawn.Size.Y * 0.5) + 3.5
	return CFrame.new(playerSpawn.Position.X + offsetX, spawnY, playerSpawn.Position.Z + offsetZ)
end

local function applyPermanentStats(player: Player, humanoid: Humanoid, healToFull: boolean)
	local vitalityBonus = UpgradeConfig.GetBonus("Vitality", PlayerData.GetUpgradeLevel(player, "Vitality"))
	local swiftnessBonus = UpgradeConfig.GetBonus("Swiftness", PlayerData.GetUpgradeLevel(player, "Swiftness"))

	humanoid.MaxHealth = BASE_MAX_HEALTH + vitalityBonus
	humanoid.WalkSpeed = BASE_WALK_SPEED + swiftnessBonus

	if healToFull then
		humanoid.Health = humanoid.MaxHealth
	else
		humanoid.Health = math.min(humanoid.Health, humanoid.MaxHealth)
	end
end

local function preparePlayerCharacter(player: Player, targetCFrame: CFrame?): Humanoid?
	if not player.Parent then
		return nil
	end

	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil

	if not character or not humanoid or humanoid.Health <= 0 then
		player:LoadCharacter()
		character = player.Character
		humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	end

	if not character or not humanoid then
		return nil
	end

	applyPermanentStats(player, humanoid, true)

	if targetCFrame then
		character:PivotTo(targetCFrame)
	end

	return humanoid
end

local function shuffleArray<T>(list: { T })
	for i = #list, 2, -1 do
		local j = math.random(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function buildShuffledSpawnQueue(waveDef: WaveConfig.WaveDef): { string }
	local queue: { string } = {}
	for _, entry in waveDef.enemies do
		for _ = 1, entry.count do
			table.insert(queue, entry.enemyId)
		end
	end
	shuffleArray(queue)
	return queue
end

local function buildBuffChoicesForPlayer(player: Player): ({ string }, { OfferedCardPayload })
	local currentStacks = CombatServer.GetPlayerBuffs(player)
	local eligible: { BuffConfig.BuffDef } = {}

	for _, buffDef in BuffConfig.BuffList do
		local stacks = currentStacks[buffDef.id] or 0
		if stacks < buffDef.maxStacks then
			table.insert(eligible, buffDef)
		end
	end

	shuffleArray(eligible)

	local offerIds: { string } = {}
	local clientCards: { OfferedCardPayload } = {}
	local limit = math.min(MAX_BUFF_CHOICES, #eligible)

	for i = 1, limit do
		local buffDef = eligible[i]
		table.insert(offerIds, buffDef.id)
		table.insert(clientCards, {
			id = buffDef.id,
			name = buffDef.name,
			description = buffDef.description,
			currentStacks = currentStacks[buffDef.id] or 0,
			maxStacks = buffDef.maxStacks,
		})
	end

	return offerIds, clientCards
end

local function endRun(result: RunResult, expectedRunId: number)
	if expectedRunId ~= runId then
		return
	end

	if currentState == "ROUND_END" or currentState == "LOBBY_WAIT" then
		return
	end

	currentState = "ROUND_END"
	runId += 1
	local endToken = runId

	disconnectRunConnections()
	table.clear(offeredBuffs)
	table.clear(selectedBuffPlayers)

	EnemySpawner.ClearAllEnemies()
	enemiesRemaining = 0

	local waveReached = currentWave
	local shardsSnapshot: { [Player]: number } = {}
	for player, earned in runShardsEarned do
		shardsSnapshot[player] = earned
	end

	for _, player in Players:GetPlayers() do
		CombatServer.ResetPlayerCombatState(player)
		PlayerData.SavePlayer(player)
	end

	broadcastWaveState()

	for _, player in Players:GetPlayers() do
		Remotes.RunEnded:FireClient(player, {
			result = result,
			waveReached = waveReached,
			shardsEarned = shardsSnapshot[player] or 0,
		})
	end

	table.clear(activePlayers)
	table.clear(alivePlayers)
	table.clear(runShardsEarned)

	task.delay(ROUND_END_DELAY, function()
		if endToken ~= runId then
			return
		end

		local allPlayers = Players:GetPlayers()
		for index, player in allPlayers do
			local spawnCF = getPlayerSpawnCFrame(index, #allPlayers)
			task.spawn(preparePlayerCharacter, player, spawnCF)
		end

		currentState = "LOBBY_WAIT"
		currentWave = 0
		enemiesRemaining = 0
		broadcastWaveState()
	end)
end

local function handlePlayerDiedInRun(player: Player, expectedRunId: number)
	if expectedRunId ~= runId then
		return
	end

	if not activePlayers[player] then
		return
	end

	alivePlayers[player] = nil
	CombatServer.SetCombatEnabled(player, false)

	if countAlivePlayers() == 0 then
		endRun("GAME_OVER", expectedRunId)
	end
end

local function runBuffSelectionPhase(myRunId: number): boolean
	if myRunId ~= runId then
		return false
	end

	currentState = "BUFF_SELECT"
	enemiesRemaining = 0
	table.clear(offeredBuffs)
	table.clear(selectedBuffPlayers)

	for player in activePlayers do
		if player.Parent then
			CombatServer.SetCombatEnabled(player, false)
		end
	end

	broadcastWaveState()

	for player in alivePlayers do
		if not player.Parent then
			continue
		end

		local offerIds, clientCards = buildBuffChoicesForPlayer(player)
		offeredBuffs[player] = offerIds

		if #offerIds == 0 then
			selectedBuffPlayers[player] = true
		else
			Remotes.OfferBuffs:FireClient(player, {
				cards = clientCards,
				timeout = BUFF_SELECT_TIMEOUT,
				waveCleared = currentWave,
			})
		end
	end

	local deadline = os.clock() + BUFF_SELECT_TIMEOUT
	while os.clock() < deadline do
		if myRunId ~= runId or currentState ~= "BUFF_SELECT" then
			return false
		end
		if haveAllAlivePlayersSelected() then
			break
		end
		task.wait(0.1)
	end

	if myRunId ~= runId or currentState ~= "BUFF_SELECT" then
		return false
	end

	-- Pilih acak otomatis untuk pemain yang belum memilih saat timeout habis
	for player in alivePlayers do
		if player.Parent and not selectedBuffPlayers[player] then
			local choices = offeredBuffs[player]
			if choices and #choices > 0 then
				local autoBuffId = choices[math.random(1, #choices)]
				CombatServer.AddBuff(player, autoBuffId)
			end
			selectedBuffPlayers[player] = true
		end
	end

	table.clear(offeredBuffs)
	table.clear(selectedBuffPlayers)

	return true
end

local function runWaveSession(myRunId: number)
	for waveNumber = 1, WaveConfig.TotalWaves do
		if myRunId ~= runId then
			return
		end

		local waveDef = WaveConfig.GetWave(waveNumber)
		if not waveDef then
			break
		end

		currentState = "WAVE_ACTIVE"
		currentWave = waveNumber

		local spawnQueue = buildShuffledSpawnQueue(waveDef)
		enemiesRemaining = #spawnQueue

		for player in alivePlayers do
			if player.Parent then
				CombatServer.SetCombatEnabled(player, true)
			end
		end

		broadcastWaveState()

		-- Spawn musuh bertahap sesuai spawnInterval
		for idx, enemyId in spawnQueue do
			if myRunId ~= runId or currentState ~= "WAVE_ACTIVE" then
				return
			end

			local spawned = EnemySpawner.SpawnEnemy(enemyId)
			if not spawned then
				enemiesRemaining = math.max(0, enemiesRemaining - 1)
				broadcastWaveState()
			end

			if idx < #spawnQueue then
				local waitUntil = os.clock() + waveDef.spawnInterval
				while os.clock() < waitUntil do
					if myRunId ~= runId or currentState ~= "WAVE_ACTIVE" then
						return
					end
					task.wait(0.1)
				end
			end
		end

		-- Tunggu sampai seluruh musuh di wave gugur
		while enemiesRemaining > 0 do
			if myRunId ~= runId or currentState ~= "WAVE_ACTIVE" then
				return
			end
			task.wait(0.15)
		end

		if myRunId ~= runId or currentState ~= "WAVE_ACTIVE" then
			return
		end

		-- Cek apakah Wave terakhir telah diselesaikan
		if waveNumber >= WaveConfig.TotalWaves then
			if waveDef.clearBonusShards > 0 then
				for player in alivePlayers do
					if player.Parent then
						PlayerData.AddShards(player, waveDef.clearBonusShards)
						runShardsEarned[player] = (runShardsEarned[player] or 0) + waveDef.clearBonusShards
					end
				end
			end

			endRun("VICTORY", myRunId)
			return
		end

		-- Masuk fase pemilihan kartu buff sebelum wave berikutnya
		local completedBuffSelect = runBuffSelectionPhase(myRunId)
		if not completedBuffSelect then
			return
		end
	end
end

local function handleStartRun(requestingPlayer: Player)
	if currentState ~= "LOBBY_WAIT" then
		return
	end

	local participants = Players:GetPlayers()
	if #participants == 0 then
		participants = { requestingPlayer }
	end

	runId += 1
	local myRunId = runId

	currentState = "WAVE_ACTIVE"
	currentWave = 1
	enemiesRemaining = 0

	disconnectRunConnections()
	table.clear(activePlayers)
	table.clear(alivePlayers)
	table.clear(runShardsEarned)
	table.clear(offeredBuffs)
	table.clear(selectedBuffPlayers)
	EnemySpawner.ClearAllEnemies()

	for index, player in participants do
		if not player.Parent then
			continue
		end

		activePlayers[player] = true
		runShardsEarned[player] = 0
		CombatServer.ResetPlayerCombatState(player)

		local spawnCF = getPlayerSpawnCFrame(index, #participants)
		local humanoid = preparePlayerCharacter(player, spawnCF)
		if humanoid and humanoid.Health > 0 then
			alivePlayers[player] = true
			CombatServer.SetCombatEnabled(player, true)

			local diedConn = humanoid.Died:Connect(function()
				handlePlayerDiedInRun(player, myRunId)
			end)
			table.insert(runConnections, diedConn)
		end
	end

	if countAlivePlayers() == 0 then
		currentState = "LOBBY_WAIT"
		currentWave = 0
		broadcastWaveState()
		return
	end

	task.spawn(runWaveSession, myRunId)
end

local function handleSelectBuff(player: Player, rawBuffId: unknown)
	if currentState ~= "BUFF_SELECT" then
		return
	end

	if type(rawBuffId) ~= "string" then
		return
	end

	if not alivePlayers[player] or selectedBuffPlayers[player] then
		return
	end

	local allowedChoices = offeredBuffs[player]
	if not allowedChoices then
		return
	end

	local isAllowed = false
	for _, offeredId in allowedChoices do
		if offeredId == rawBuffId then
			isAllowed = true
			break
		end
	end

	if not isAllowed then
		return
	end

	selectedBuffPlayers[player] = true
	CombatServer.AddBuff(player, rawBuffId)
end

local function handleRequestBuyUpgrade(player: Player, rawUpgradeId: unknown)
	if currentState ~= "LOBBY_WAIT" then
		return
	end
	if type(rawUpgradeId) ~= "string" then
		return
	end

	local success, _reason = PlayerData.BuyUpgrade(player, rawUpgradeId)
	if success then
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid and humanoid.Health > 0 then
			applyPermanentStats(player, humanoid, true)
		end
	end
end

local function handleRequestUnlockWeapon(player: Player, rawWeaponId: unknown)
	if currentState ~= "LOBBY_WAIT" then
		return
	end
	if type(rawWeaponId) ~= "string" then
		return
	end

	PlayerData.UnlockWeapon(player, rawWeaponId)
end

local function handleRequestEquipWeapon(player: Player, rawWeaponId: unknown)
	if currentState ~= "LOBBY_WAIT" then
		return
	end
	if type(rawWeaponId) ~= "string" then
		return
	end

	PlayerData.EquipWeapon(player, rawWeaponId)
end

local function handleEnemyDiedHook(_enemyModel: Model, enemyDef: EnemyConfig.EnemyDef, killerPlayer: Player?)
	if currentState ~= "WAVE_ACTIVE" then
		return
	end

	enemiesRemaining = math.max(0, enemiesRemaining - 1)

	if killerPlayer and activePlayers[killerPlayer] then
		runShardsEarned[killerPlayer] = (runShardsEarned[killerPlayer] or 0) + enemyDef.rewardShards
	end

	broadcastWaveState()
end

local RoundManager = {}

function RoundManager.Init()
	if isInitialized then
		return
	end
	isInitialized = true

	CombatServer.SetOnEnemyDiedHook(handleEnemyDiedHook)

	local startConn = Remotes.StartRun.OnServerEvent:Connect(handleStartRun)
	table.insert(globalConnections, startConn)

	local selectConn = Remotes.SelectBuff.OnServerEvent:Connect(handleSelectBuff)
	table.insert(globalConnections, selectConn)

	local buyUpgradeConn = Remotes.RequestBuyUpgrade.OnServerEvent:Connect(handleRequestBuyUpgrade)
	table.insert(globalConnections, buyUpgradeConn)

	local unlockWeaponConn = Remotes.RequestUnlockWeapon.OnServerEvent:Connect(handleRequestUnlockWeapon)
	table.insert(globalConnections, unlockWeaponConn)

	local equipWeaponConn = Remotes.RequestEquipWeapon.OnServerEvent:Connect(handleRequestEquipWeapon)
	table.insert(globalConnections, equipWeaponConn)

	local addedConn = Players.PlayerAdded:Connect(function(player: Player)
		sendWaveStateToPlayer(player)
		task.delay(1, function()
			sendWaveStateToPlayer(player)
		end)
	end)
	table.insert(globalConnections, addedConn)

	local removingConn = Players.PlayerRemoving:Connect(function(player: Player)
		local wasInRun = activePlayers[player] == true
		activePlayers[player] = nil
		alivePlayers[player] = nil
		runShardsEarned[player] = nil
		offeredBuffs[player] = nil
		selectedBuffPlayers[player] = nil

		if wasInRun and (currentState == "WAVE_ACTIVE" or currentState == "BUFF_SELECT") then
			if countAlivePlayers() == 0 then
				endRun("GAME_OVER", runId)
			end
		end
	end)
	table.insert(globalConnections, removingConn)

	-- Sinkronkan pemain yang mungkin sudah join sebelum Init()
	for _, player in Players:GetPlayers() do
		sendWaveStateToPlayer(player)
	end
end

function RoundManager.GetState(): RoundState
	return currentState
end

return RoundManager
