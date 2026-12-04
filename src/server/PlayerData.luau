--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

export type PlayerProfile = {
	SoulShards: number,
}

type PlayerRecord = {
	data: PlayerProfile,
	isLoaded: boolean,
	shardsValue: IntValue,
}

local DATASTORE_NAME = "AshboundSanctum_v1"
local KEY_PREFIX = "User_"

local dataStore: DataStore? = nil
local records: { [Player]: PlayerRecord } = {}
local connections: { RBXScriptConnection } = {}
local isInitialized = false

local function getPlayerKey(player: Player): string
	return KEY_PREFIX .. tostring(player.UserId)
end

local function createLeaderstats(player: Player): IntValue
	local existingFolder = player:FindFirstChild("leaderstats")
	local leaderstats: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		leaderstats = existingFolder
	else
		leaderstats = Instance.new("Folder")
		leaderstats.Name = "leaderstats"
		leaderstats.Parent = player
	end

	local existingShards = leaderstats:FindFirstChild("SoulShards")
	if existingShards and existingShards:IsA("IntValue") then
		return existingShards
	end

	local shardsValue = Instance.new("IntValue")
	shardsValue.Name = "SoulShards"
	shardsValue.Value = 0
	shardsValue.Parent = leaderstats
	return shardsValue
end

local function loadPlayer(player: Player)
	if records[player] then
		return
	end

	local shardsValue = createLeaderstats(player)
	local record: PlayerRecord = {
		data = {
			SoulShards = 0,
		},
		isLoaded = false,
		shardsValue = shardsValue,
	}
	records[player] = record

	local store = dataStore
	if not store then
		warn(`[PlayerData] DataStore tidak tersedia; menggunakan fallback SoulShards = 0 untuk {player.Name} (tidak akan menimpa data saat keluar).`)
		return
	end

	local key = getPlayerKey(player)
	local success, result = pcall(function()
		return store:GetAsync(key)
	end)

	-- Pemain mungkin sudah keluar saat GetAsync berlangsung
	if not player.Parent or records[player] ~= record then
		return
	end

	if not success then
		warn(`[PlayerData] Gagal memuat data {player.Name} ({key}): {tostring(result)}. Menggunakan fallback SoulShards = 0 tanpa menimpa data asli.`)
		return
	end

	local loadedShards = 0
	if type(result) == "table" then
		local rawShards = (result :: { [string]: unknown }).SoulShards
		if type(rawShards) == "number" then
			loadedShards = math.max(0, math.floor(rawShards))
		end
	elseif result ~= nil then
		warn(`[PlayerData] Format data tidak dikenali untuk {player.Name}; mereset ke 0.`)
	end

	-- Gabungkan dengan SoulShards yang mungkin sempat ditambahkan saat proses load
	local pendingEarned = record.data.SoulShards
	record.data.SoulShards = loadedShards + pendingEarned
	record.shardsValue.Value = record.data.SoulShards
	record.isLoaded = true
end

local PlayerData = {}

function PlayerData.GetShards(player: Player): number
	local record = records[player]
	if not record then
		return 0
	end
	return record.data.SoulShards
end

function PlayerData.AddShards(player: Player, amount: number)
	if amount ~= amount or amount == math.huge or amount == -math.huge then
		return
	end

	local record = records[player]
	if not record then
		return
	end

	local delta = math.floor(amount)
	if delta == 0 then
		return
	end

	local updated = math.max(0, record.data.SoulShards + delta)
	record.data.SoulShards = updated
	if record.shardsValue.Parent then
		record.shardsValue.Value = updated
	end
end

function PlayerData.SavePlayer(player: Player)
	local record = records[player]
	if not record then
		return
	end

	if not record.isLoaded then
		return
	end

	local store = dataStore
	if not store then
		return
	end

	local key = getPlayerKey(player)
	local payload: PlayerProfile = {
		SoulShards = record.data.SoulShards,
	}

	local success, err = pcall(function()
		store:SetAsync(key, payload)
	end)

	if not success then
		warn(`[PlayerData] Gagal menyimpan data {player.Name} ({key}): {tostring(err)}`)
	end
end

function PlayerData.Init()
	if isInitialized then
		return
	end
	isInitialized = true

	local ok, storeOrErr = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)

	if ok then
		dataStore = storeOrErr :: DataStore
	else
		warn(`[PlayerData] Gagal mengakses DataStore "{DATASTORE_NAME}": {tostring(storeOrErr)}. Mode fallback aktif.`)
	end

	local addedConn = Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(loadPlayer, player)
	end)
	table.insert(connections, addedConn)

	local removingConn = Players.PlayerRemoving:Connect(function(player: Player)
		PlayerData.SavePlayer(player)
		records[player] = nil
	end)
	table.insert(connections, removingConn)

	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayer, player)
	end

	game:BindToClose(function()
		local remaining = 0
		for player in records do
			remaining += 1
			task.spawn(function()
				PlayerData.SavePlayer(player)
				remaining -= 1
			end)
		end

		local deadline = os.clock() + 5
		while remaining > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerData
