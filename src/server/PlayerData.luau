--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local UpgradeConfig = require(ReplicatedStorage.Shared.UpgradeConfig)
local WeaponConfig = require(ReplicatedStorage.Shared.WeaponConfig)

export type PlayerProfile = {
	SoulShards: number,
	Upgrades: { [string]: number },
	UnlockedWeapons: { [string]: boolean },
	EquippedWeapon: string,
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

local function createDefaultProfile(): PlayerProfile
	local upgrades: { [string]: number } = {}
	for _, upgradeDef in UpgradeConfig.UpgradeList do
		upgrades[upgradeDef.id] = 0
	end

	local unlockedWeapons: { [string]: boolean } = {}
	for _, weaponDef in WeaponConfig.WeaponList do
		if weaponDef.unlockCost <= 0 then
			unlockedWeapons[weaponDef.id] = true
		end
	end
	unlockedWeapons[WeaponConfig.DefaultWeaponId] = true

	return {
		SoulShards = 0,
		Upgrades = upgrades,
		UnlockedWeapons = unlockedWeapons,
		EquippedWeapon = WeaponConfig.DefaultWeaponId,
	}
end

local function cloneProfile(profile: PlayerProfile): PlayerProfile
	local upgradesCopy: { [string]: number } = {}
	for id, level in profile.Upgrades do
		upgradesCopy[id] = level
	end

	local weaponsCopy: { [string]: boolean } = {}
	for id, unlocked in profile.UnlockedWeapons do
		weaponsCopy[id] = unlocked
	end

	return {
		SoulShards = profile.SoulShards,
		Upgrades = upgradesCopy,
		UnlockedWeapons = weaponsCopy,
		EquippedWeapon = profile.EquippedWeapon,
	}
end

local function mergeLoadedProfile(rawData: unknown): PlayerProfile
	local merged = createDefaultProfile()
	if type(rawData) ~= "table" then
		return merged
	end

	local rawMap = rawData :: { [string]: unknown }

	if type(rawMap.SoulShards) == "number" then
		merged.SoulShards = math.max(0, math.floor(rawMap.SoulShards))
	end

	if type(rawMap.Upgrades) == "table" then
		local rawUpgrades = rawMap.Upgrades :: { [string]: unknown }
		for _, upgradeDef in UpgradeConfig.UpgradeList do
			local savedLevel = rawUpgrades[upgradeDef.id]
			if type(savedLevel) == "number" then
				merged.Upgrades[upgradeDef.id] = math.clamp(math.floor(savedLevel), 0, upgradeDef.maxLevel)
			end
		end
	end

	if type(rawMap.UnlockedWeapons) == "table" then
		local rawUnlocked = rawMap.UnlockedWeapons :: { [string]: unknown }
		for _, weaponDef in WeaponConfig.WeaponList do
			if rawUnlocked[weaponDef.id] == true or weaponDef.unlockCost <= 0 then
				merged.UnlockedWeapons[weaponDef.id] = true
			end
		end
	end
	merged.UnlockedWeapons[WeaponConfig.DefaultWeaponId] = true

	if type(rawMap.EquippedWeapon) == "string" then
		local savedWeaponId = rawMap.EquippedWeapon
		if WeaponConfig.Get(savedWeaponId) and merged.UnlockedWeapons[savedWeaponId] == true then
			merged.EquippedWeapon = savedWeaponId
		end
	end

	return merged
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

local function notifyProfileUpdated(player: Player)
	local record = records[player]
	if not record or not player.Parent then
		return
	end
	Remotes.ProfileUpdated:FireClient(player, cloneProfile(record.data))
end

local function loadPlayer(player: Player)
	if records[player] then
		return
	end

	local shardsValue = createLeaderstats(player)
	local record: PlayerRecord = {
		data = createDefaultProfile(),
		isLoaded = false,
		shardsValue = shardsValue,
	}
	records[player] = record

	local store = dataStore
	if not store then
		warn(`[PlayerData] DataStore tidak tersedia; menggunakan profil default untuk {player.Name} (tidak akan menimpa data saat keluar).`)
		notifyProfileUpdated(player)
		task.delay(1, function()
			notifyProfileUpdated(player)
		end)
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
		warn(`[PlayerData] Gagal memuat data {player.Name} ({key}): {tostring(result)}. Menggunakan profil default tanpa menimpa data asli.`)
		notifyProfileUpdated(player)
		task.delay(1, function()
			notifyProfileUpdated(player)
		end)
		return
	end

	if result ~= nil and type(result) ~= "table" then
		warn(`[PlayerData] Format data tidak dikenali untuk {player.Name}; mereset ke profil default.`)
	end

	-- Gabungkan profil hasil load dengan SoulShards yang mungkin sempat ditambahkan saat proses load
	local pendingEarned = record.data.SoulShards
	local merged = mergeLoadedProfile(result)
	merged.SoulShards += pendingEarned

	record.data = merged
	record.shardsValue.Value = record.data.SoulShards
	record.isLoaded = true

	notifyProfileUpdated(player)
	task.delay(1, function()
		notifyProfileUpdated(player)
	end)
end

local PlayerData = {}

function PlayerData.GetProfile(player: Player): PlayerProfile?
	local record = records[player]
	if not record then
		return nil
	end
	return cloneProfile(record.data)
end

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
	notifyProfileUpdated(player)
end

function PlayerData.SpendShards(player: Player, amount: number): boolean
	if amount ~= amount or amount == math.huge or amount == -math.huge then
		return false
	end

	local record = records[player]
	if not record then
		return false
	end

	local cost = math.floor(amount)
	if cost <= 0 then
		return false
	end

	if record.data.SoulShards < cost then
		return false
	end

	record.data.SoulShards -= cost
	if record.shardsValue.Parent then
		record.shardsValue.Value = record.data.SoulShards
	end
	notifyProfileUpdated(player)
	return true
end

function PlayerData.GetUpgradeLevel(player: Player, upgradeId: string): number
	local record = records[player]
	if not record then
		return 0
	end
	return record.data.Upgrades[upgradeId] or 0
end

function PlayerData.GetEquippedWeaponId(player: Player): string
	local record = records[player]
	if not record then
		return WeaponConfig.DefaultWeaponId
	end
	return record.data.EquippedWeapon
end

function PlayerData.BuyUpgrade(player: Player, upgradeId: string): (boolean, string)
	local record = records[player]
	if not record then
		return false, "Profil pemain belum siap."
	end

	local upgradeDef = UpgradeConfig.Get(upgradeId)
	if not upgradeDef then
		return false, "Upgrade tidak ditemukan."
	end

	local currentLevel = record.data.Upgrades[upgradeId] or 0
	if currentLevel >= upgradeDef.maxLevel then
		return false, "Upgrade sudah mencapai level maksimum."
	end

	local cost = UpgradeConfig.GetCost(upgradeId, currentLevel)
	if not cost then
		return false, "Biaya upgrade tidak valid."
	end

	if record.data.SoulShards < cost then
		return false, "SoulShards tidak cukup."
	end

	record.data.SoulShards -= cost
	record.data.Upgrades[upgradeId] = currentLevel + 1
	if record.shardsValue.Parent then
		record.shardsValue.Value = record.data.SoulShards
	end

	notifyProfileUpdated(player)
	return true, `Upgrade {upgradeDef.name} naik ke Lv {currentLevel + 1}.`
end

function PlayerData.UnlockWeapon(player: Player, weaponId: string): (boolean, string)
	local record = records[player]
	if not record then
		return false, "Profil pemain belum siap."
	end

	local weaponDef = WeaponConfig.Get(weaponId)
	if not weaponDef then
		return false, "Senjata tidak ditemukan."
	end

	if record.data.UnlockedWeapons[weaponId] == true then
		return false, "Senjata sudah dimiliki."
	end

	local cost = math.max(0, math.floor(weaponDef.unlockCost))
	if record.data.SoulShards < cost then
		return false, "SoulShards tidak cukup."
	end

	record.data.SoulShards -= cost
	record.data.UnlockedWeapons[weaponId] = true
	if record.shardsValue.Parent then
		record.shardsValue.Value = record.data.SoulShards
	end

	notifyProfileUpdated(player)
	return true, `Senjata {weaponDef.name} berhasil dibuka.`
end

function PlayerData.EquipWeapon(player: Player, weaponId: string): (boolean, string)
	local record = records[player]
	if not record then
		return false, "Profil pemain belum siap."
	end

	local weaponDef = WeaponConfig.Get(weaponId)
	if not weaponDef then
		return false, "Senjata tidak ditemukan."
	end

	if record.data.UnlockedWeapons[weaponId] ~= true then
		return false, "Senjata belum dibuka."
	end

	if record.data.EquippedWeapon == weaponId then
		return false, "Senjata sudah dipakai."
	end

	record.data.EquippedWeapon = weaponId
	notifyProfileUpdated(player)
	return true, `Senjata {weaponDef.name} dipakai.`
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
	local payload = cloneProfile(record.data)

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
