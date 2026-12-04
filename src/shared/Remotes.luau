--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

export type RemotesMap = {
	StartRun: RemoteEvent,
	RequestDash: RemoteEvent,
	SelectBuff: RemoteEvent,
	OfferBuffs: RemoteEvent,
	WaveStateChanged: RemoteEvent,
	RunEnded: RemoteEvent,
	VfxEvent: RemoteEvent,
	RequestBuyUpgrade: RemoteEvent,
	RequestUnlockWeapon: RemoteEvent,
	RequestEquipWeapon: RemoteEvent,
	ProfileUpdated: RemoteEvent,
}

local REMOTES_FOLDER_NAME = "Remotes"

local function getOrCreateFolder(): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(REMOTES_FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			return existing
		end

		local folder = Instance.new("Folder")
		folder.Name = REMOTES_FOLDER_NAME
		folder.Parent = ReplicatedStorage
		return folder
	else
		local folder = ReplicatedStorage:WaitForChild(REMOTES_FOLDER_NAME)
		if not folder:IsA("Folder") then
			error(`Expected ReplicatedStorage.{REMOTES_FOLDER_NAME} to be a Folder`)
		end
		return folder
	end
end

local function getOrCreateRemoteEvent(folder: Folder, eventName: string): RemoteEvent
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(eventName)
		if existing and existing:IsA("RemoteEvent") then
			return existing
		end

		local remoteEvent = Instance.new("RemoteEvent")
		remoteEvent.Name = eventName
		remoteEvent.Parent = folder
		return remoteEvent
	else
		local remoteEvent = folder:WaitForChild(eventName)
		if not remoteEvent:IsA("RemoteEvent") then
			error(`Expected RemoteEvent "{eventName}" inside {folder:GetFullName()}`)
		end
		return remoteEvent
	end
end

local remotesFolder = getOrCreateFolder()

local Remotes: RemotesMap = {
	StartRun = getOrCreateRemoteEvent(remotesFolder, "StartRun"),
	RequestDash = getOrCreateRemoteEvent(remotesFolder, "RequestDash"),
	SelectBuff = getOrCreateRemoteEvent(remotesFolder, "SelectBuff"),
	OfferBuffs = getOrCreateRemoteEvent(remotesFolder, "OfferBuffs"),
	WaveStateChanged = getOrCreateRemoteEvent(remotesFolder, "WaveStateChanged"),
	RunEnded = getOrCreateRemoteEvent(remotesFolder, "RunEnded"),
	VfxEvent = getOrCreateRemoteEvent(remotesFolder, "VfxEvent"),
	RequestBuyUpgrade = getOrCreateRemoteEvent(remotesFolder, "RequestBuyUpgrade"),
	RequestUnlockWeapon = getOrCreateRemoteEvent(remotesFolder, "RequestUnlockWeapon"),
	RequestEquipWeapon = getOrCreateRemoteEvent(remotesFolder, "RequestEquipWeapon"),
	ProfileUpdated = getOrCreateRemoteEvent(remotesFolder, "ProfileUpdated"),
}

table.freeze(Remotes)

return Remotes
