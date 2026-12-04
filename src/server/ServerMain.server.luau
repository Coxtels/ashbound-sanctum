--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

-- Inisialisasi Remotes lebih awal agar folder ReplicatedStorage.Remotes dan 7 RemoteEvent langsung terbentuk
local _Remotes = require(ReplicatedStorage.Shared.Remotes)

local AtmosphereSetup = require(ServerScriptService.Server.AtmosphereSetup)
local PlayerData = require(ServerScriptService.Server.PlayerData)
local EnemySpawner = require(ServerScriptService.Server.EnemySpawner)
local CombatServer = require(ServerScriptService.Server.CombatServer)
local RoundManager = require(ServerScriptService.Server.RoundManager)

AtmosphereSetup.Init()
PlayerData.Init()
EnemySpawner.Init()
CombatServer.Init()
RoundManager.Init()
