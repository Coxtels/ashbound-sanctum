--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Inisialisasi Remotes lebih awal agar folder ReplicatedStorage.Remotes dan 7 RemoteEvent langsung terbentuk
local _Remotes = require(ReplicatedStorage.Shared.Remotes)

local PlayerData = require(ServerScriptService.Server.PlayerData)
local EnemySpawner = require(ServerScriptService.Server.EnemySpawner)

PlayerData.Init()
EnemySpawner.Init()

-- Blok uji coba sementara Fase 2 (akan dimatikan saat Fase 4 RoundManager aktif)
local DEBUG_PHASE2_TEST = true

if DEBUG_PHASE2_TEST then
	task.spawn(function()
		local firstPlayer: Player = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()

		if not firstPlayer.Character then
			firstPlayer.CharacterAdded:Wait()
		end

		task.wait(3)

		print("[ServerMain][DEBUG_PHASE2_TEST] Spawning 2 HollowThrall dan 1 AshWraith...")
		EnemySpawner.SpawnEnemy("HollowThrall")
		EnemySpawner.SpawnEnemy("HollowThrall")
		EnemySpawner.SpawnEnemy("AshWraith")
	end)
end
