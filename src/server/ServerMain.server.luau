--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Inisialisasi Remotes lebih awal agar folder ReplicatedStorage.Remotes dan 7 RemoteEvent langsung terbentuk
local _Remotes = require(ReplicatedStorage.Shared.Remotes)

local PlayerData = require(ServerScriptService.Server.PlayerData)
local EnemySpawner = require(ServerScriptService.Server.EnemySpawner)
local CombatServer = require(ServerScriptService.Server.CombatServer)

PlayerData.Init()
EnemySpawner.Init()
CombatServer.Init()

-- Blok uji coba sementara Fase 3 (akan dimatikan saat Fase 4 RoundManager aktif)
local DEBUG_PHASE3_TEST = true

if DEBUG_PHASE3_TEST then
	local function enableCombatForPlayer(player: Player)
		CombatServer.SetCombatEnabled(player, true)
	end

	Players.PlayerAdded:Connect(enableCombatForPlayer)
	for _, player in Players:GetPlayers() do
		enableCombatForPlayer(player)
	end

	local function spawnTestWave()
		print("[ServerMain][DEBUG_PHASE3_TEST] Spawning gelombang uji: 4 HollowThrall & 2 AshWraith...")
		for _ = 1, 4 do
			EnemySpawner.SpawnEnemy("HollowThrall")
		end
		for _ = 1, 2 do
			EnemySpawner.SpawnEnemy("AshWraith")
		end
	end

	task.spawn(function()
		local firstPlayer: Player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()

		if not firstPlayer.Character then
			firstPlayer.CharacterAdded:Wait()
		end

		task.wait(2)
		spawnTestWave()

		while DEBUG_PHASE3_TEST do
			task.wait(0.5)
			if EnemySpawner.GetActiveEnemyCount() == 0 then
				task.wait(4)
				if EnemySpawner.GetActiveEnemyCount() == 0 then
					spawnTestWave()
				end
			end
		end
	end)
end
