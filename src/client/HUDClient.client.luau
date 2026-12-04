--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes") :: ModuleScript)

local localPlayer = Players.LocalPlayer :: Player
local playerGui = localPlayer:WaitForChild("PlayerGui")

-- Palet warna Dark Gothic
local COLOR_BG = Color3.fromRGB(20, 18, 24) -- #141218
local COLOR_BG_DEEP = Color3.fromRGB(11, 9, 14)
local COLOR_GOLD = Color3.fromRGB(201, 164, 92) -- #C9A45C
local COLOR_BLOOD = Color3.fromRGB(168, 36, 43) -- #A8242B
local COLOR_DEFEAT = Color3.fromRGB(215, 55, 62)
local COLOR_TEXT = Color3.fromRGB(242, 237, 228) -- #F2EDE4
local COLOR_MUTED = Color3.fromRGB(180, 170, 155)

local function applyCorner(parent: GuiObject, radiusPx: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function applyGoldStroke(parent: GuiObject, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR_GOLD
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0.15
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

-- ScreenGui Utama
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AshboundHUD"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 5
screenGui.Parent = playerGui

-- 1. Panel Atas Tengah (Wave & State)
local topPanel = Instance.new("Frame")
topPanel.Name = "WavePanel"
topPanel.AnchorPoint = Vector2.new(0.5, 0)
topPanel.Position = UDim2.new(0.5, 0, 0, 18)
topPanel.Size = UDim2.fromOffset(330, 68)
topPanel.BackgroundColor3 = COLOR_BG
topPanel.BackgroundTransparency = 0.16
topPanel.BorderSizePixel = 0
topPanel.Parent = screenGui
applyCorner(topPanel, 8)
applyGoldStroke(topPanel, 1.5, 0.2)

local stateTitleLabel = Instance.new("TextLabel")
stateTitleLabel.Name = "StateTitle"
stateTitleLabel.Size = UDim2.new(1, -20, 0, 32)
stateTitleLabel.Position = UDim2.new(0, 10, 0, 8)
stateTitleLabel.BackgroundTransparency = 1
stateTitleLabel.Font = Enum.Font.Merriweather
stateTitleLabel.Text = "SANCTUM IDLE"
stateTitleLabel.TextColor3 = COLOR_GOLD
stateTitleLabel.TextSize = 22
stateTitleLabel.Parent = topPanel

local stateSubLabel = Instance.new("TextLabel")
stateSubLabel.Name = "StateSubtitle"
stateSubLabel.Size = UDim2.new(1, -20, 0, 22)
stateSubLabel.Position = UDim2.new(0, 10, 0, 38)
stateSubLabel.BackgroundTransparency = 1
stateSubLabel.Font = Enum.Font.GothamMedium
stateSubLabel.Text = "Tekan START RUN untuk memulai"
stateSubLabel.TextColor3 = COLOR_TEXT
stateSubLabel.TextSize = 14
stateSubLabel.Parent = topPanel

-- 2. Panel Kiri Bawah (HP Bar & Soul Shards)
local statusPanel = Instance.new("Frame")
statusPanel.Name = "StatusPanel"
statusPanel.AnchorPoint = Vector2.new(0, 1)
statusPanel.Position = UDim2.new(0, 22, 1, -22)
statusPanel.Size = UDim2.fromOffset(296, 98)
statusPanel.BackgroundColor3 = COLOR_BG
statusPanel.BackgroundTransparency = 0.16
statusPanel.BorderSizePixel = 0
statusPanel.Parent = screenGui
applyCorner(statusPanel, 8)
applyGoldStroke(statusPanel, 1.5, 0.2)

local hpTrack = Instance.new("Frame")
hpTrack.Name = "HealthTrack"
hpTrack.Position = UDim2.new(0, 14, 0, 14)
hpTrack.Size = UDim2.new(1, -28, 0, 28)
hpTrack.BackgroundColor3 = COLOR_BG_DEEP
hpTrack.BorderSizePixel = 0
hpTrack.ClipsDescendants = true
hpTrack.Parent = statusPanel
applyCorner(hpTrack, 6)
applyGoldStroke(hpTrack, 1, 0.4)

local hpFill = Instance.new("Frame")
hpFill.Name = "HealthFill"
hpFill.Size = UDim2.new(1, 0, 1, 0)
hpFill.BackgroundColor3 = COLOR_BLOOD
hpFill.BorderSizePixel = 0
hpFill.Parent = hpTrack
applyCorner(hpFill, 5)

local hpTextLabel = Instance.new("TextLabel")
hpTextLabel.Name = "HealthText"
hpTextLabel.Size = UDim2.new(1, 0, 1, 0)
hpTextLabel.BackgroundTransparency = 1
hpTextLabel.Font = Enum.Font.GothamBold
hpTextLabel.Text = "HP 100 / 100"
hpTextLabel.TextColor3 = COLOR_TEXT
hpTextLabel.TextStrokeTransparency = 0.4
hpTextLabel.TextSize = 14
hpTextLabel.ZIndex = 2
hpTextLabel.Parent = hpTrack

local shardsLabel = Instance.new("TextLabel")
shardsLabel.Name = "SoulShardsLabel"
shardsLabel.Position = UDim2.new(0, 14, 0, 50)
shardsLabel.Size = UDim2.new(1, -28, 0, 22)
shardsLabel.BackgroundTransparency = 1
shardsLabel.Font = Enum.Font.GothamBold
shardsLabel.Text = "Soul Shards: 0"
shardsLabel.TextColor3 = COLOR_GOLD
shardsLabel.TextSize = 15
shardsLabel.TextXAlignment = Enum.TextXAlignment.Left
shardsLabel.Parent = statusPanel

local controlsHintLabel = Instance.new("TextLabel")
controlsHintLabel.Name = "ControlsHint"
controlsHintLabel.Position = UDim2.new(0, 14, 0, 72)
controlsHintLabel.Size = UDim2.new(1, -28, 0, 18)
controlsHintLabel.BackgroundTransparency = 1
controlsHintLabel.Font = Enum.Font.Gotham
controlsHintLabel.Text = "[Shift / Q] Dash  •  Auto-Cast Aktif saat Wave"
controlsHintLabel.TextColor3 = COLOR_MUTED
controlsHintLabel.TextSize = 11
controlsHintLabel.TextXAlignment = Enum.TextXAlignment.Left
controlsHintLabel.Parent = statusPanel

-- 3. Tombol START RUN (Bawah Tengah, tampil hanya saat LOBBY_WAIT)
local startButton = Instance.new("TextButton")
startButton.Name = "StartRunButton"
startButton.AnchorPoint = Vector2.new(0.5, 1)
startButton.Position = UDim2.new(0.5, 0, 1, -34)
startButton.Size = UDim2.fromOffset(236, 54)
startButton.BackgroundColor3 = Color3.fromRGB(48, 20, 26)
startButton.BackgroundTransparency = 0.08
startButton.BorderSizePixel = 0
startButton.Font = Enum.Font.Merriweather
startButton.Text = "START RUN"
startButton.TextColor3 = COLOR_TEXT
startButton.TextSize = 22
startButton.AutoButtonColor = true
startButton.Visible = true
startButton.Parent = screenGui
applyCorner(startButton, 8)
applyGoldStroke(startButton, 2, 0.05)

-- 4. Overlay Ringkasan Akhir Ronde (VICTORY / GAME_OVER)
local summaryOverlay = Instance.new("Frame")
summaryOverlay.Name = "RunSummaryOverlay"
summaryOverlay.Size = UDim2.fromScale(1, 1)
summaryOverlay.BackgroundColor3 = Color3.fromRGB(8, 6, 12)
summaryOverlay.BackgroundTransparency = 0.45
summaryOverlay.BorderSizePixel = 0
summaryOverlay.Visible = false
summaryOverlay.ZIndex = 10
summaryOverlay.Parent = screenGui

local summaryCard = Instance.new("Frame")
summaryCard.Name = "SummaryCard"
summaryCard.AnchorPoint = Vector2.new(0.5, 0.5)
summaryCard.Position = UDim2.fromScale(0.5, 0.46)
summaryCard.Size = UDim2.fromOffset(420, 220)
summaryCard.BackgroundColor3 = COLOR_BG
summaryCard.BackgroundTransparency = 0.06
summaryCard.BorderSizePixel = 0
summaryCard.ZIndex = 11
summaryCard.Parent = summaryOverlay
applyCorner(summaryCard, 10)
applyGoldStroke(summaryCard, 2, 0.1)

local summaryTitle = Instance.new("TextLabel")
summaryTitle.Name = "SummaryTitle"
summaryTitle.Position = UDim2.new(0, 20, 0, 24)
summaryTitle.Size = UDim2.new(1, -40, 0, 46)
summaryTitle.BackgroundTransparency = 1
summaryTitle.Font = Enum.Font.Merriweather
summaryTitle.Text = "SANCTUM CLEARED"
summaryTitle.TextColor3 = COLOR_GOLD
summaryTitle.TextSize = 32
summaryTitle.ZIndex = 12
summaryTitle.Parent = summaryCard

local summaryWaveLabel = Instance.new("TextLabel")
summaryWaveLabel.Name = "SummaryWave"
summaryWaveLabel.Position = UDim2.new(0, 20, 0, 86)
summaryWaveLabel.Size = UDim2.new(1, -40, 0, 30)
summaryWaveLabel.BackgroundTransparency = 1
summaryWaveLabel.Font = Enum.Font.GothamSemibold
summaryWaveLabel.Text = "Wave Tercapai: 5"
summaryWaveLabel.TextColor3 = COLOR_TEXT
summaryWaveLabel.TextSize = 18
summaryWaveLabel.ZIndex = 12
summaryWaveLabel.Parent = summaryCard

local summaryShardsLabel = Instance.new("TextLabel")
summaryShardsLabel.Name = "SummaryShards"
summaryShardsLabel.Position = UDim2.new(0, 20, 0, 122)
summaryShardsLabel.Size = UDim2.new(1, -40, 0, 30)
summaryShardsLabel.BackgroundTransparency = 1
summaryShardsLabel.Font = Enum.Font.GothamBold
summaryShardsLabel.Text = "Soul Shards Didapat: +0"
summaryShardsLabel.TextColor3 = COLOR_GOLD
summaryShardsLabel.TextSize = 19
summaryShardsLabel.ZIndex = 12
summaryShardsLabel.Parent = summaryCard

local summaryFooterLabel = Instance.new("TextLabel")
summaryFooterLabel.Name = "SummaryFooter"
summaryFooterLabel.Position = UDim2.new(0, 20, 1, -38)
summaryFooterLabel.Size = UDim2.new(1, -40, 0, 22)
summaryFooterLabel.BackgroundTransparency = 1
summaryFooterLabel.Font = Enum.Font.Gotham
summaryFooterLabel.Text = "Kembali ke Sanctum..."
summaryFooterLabel.TextColor3 = COLOR_MUTED
summaryFooterLabel.TextSize = 13
summaryFooterLabel.ZIndex = 12
summaryFooterLabel.Parent = summaryCard

-- Sinkronisasi HP Karakter (termasuk saat respawn)
local healthConnections: { RBXScriptConnection } = {}

local function disconnectHealthConnections()
	for _, conn in healthConnections do
		conn:Disconnect()
	end
	table.clear(healthConnections)
end

local function updateHealthDisplay(humanoid: Humanoid)
	local maxHp = math.max(1, humanoid.MaxHealth)
	local hp = math.clamp(humanoid.Health, 0, maxHp)
	local ratio = math.clamp(hp / maxHp, 0, 1)

	hpFill.Size = UDim2.new(ratio, 0, 1, 0)
	hpTextLabel.Text = `HP {math.ceil(hp)} / {math.ceil(maxHp)}`
end

local function bindCharacter(character: Model)
	disconnectHealthConnections()

	local humanoid = character:WaitForChild("Humanoid", 5)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end

	updateHealthDisplay(humanoid)

	table.insert(
		healthConnections,
		humanoid.HealthChanged:Connect(function()
			updateHealthDisplay(humanoid)
		end)
	)

	table.insert(
		healthConnections,
		humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
			updateHealthDisplay(humanoid)
		end)
	)
end

if localPlayer.Character then
	task.spawn(bindCharacter, localPlayer.Character)
end
localPlayer.CharacterAdded:Connect(function(character: Model)
	bindCharacter(character)
end)

-- Sinkronisasi leaderstats.SoulShards
local shardsConnection: RBXScriptConnection? = nil

local function bindShardsValue(shardsObj: Instance)
	if not shardsObj:IsA("IntValue") then
		return
	end

	if shardsConnection then
		shardsConnection:Disconnect()
		shardsConnection = nil
	end

	shardsLabel.Text = `Soul Shards: {shardsObj.Value}`
	shardsConnection = shardsObj.Changed:Connect(function(newValue: number)
		shardsLabel.Text = `Soul Shards: {newValue}`
	end)
end

local function bindLeaderstats(folder: Instance)
	if not folder:IsA("Folder") then
		return
	end

	local existingShards = folder:FindFirstChild("SoulShards")
	if existingShards then
		bindShardsValue(existingShards)
	end

	folder.ChildAdded:Connect(function(child: Instance)
		if child.Name == "SoulShards" then
			bindShardsValue(child)
		end
	end)
end

local existingLeaderstats = localPlayer:FindFirstChild("leaderstats")
if existingLeaderstats then
	bindLeaderstats(existingLeaderstats)
end
localPlayer.ChildAdded:Connect(function(child: Instance)
	if child.Name == "leaderstats" then
		bindLeaderstats(child)
	end
end)

-- Tombol Start Run + Anti Double-Click
local isStartPending = false

startButton.MouseButton1Click:Connect(function()
	if isStartPending or not startButton.Visible then
		return
	end

	isStartPending = true
	startButton.Active = false
	startButton.Text = "MEMULAI..."
	Remotes.StartRun:FireServer()

	-- Fallback jika permintaan ditolak server (misal state sudah berubah)
	task.delay(2, function()
		if isStartPending and startButton.Visible then
			isStartPending = false
			startButton.Active = true
			startButton.Text = "START RUN"
		end
	end)
end)

-- Event Perubahan State & Wave
Remotes.WaveStateChanged.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end

	local data = payload :: { [string]: unknown }
	local state = data.state
	local wave = if type(data.wave) == "number" then data.wave else 0
	local totalWaves = if type(data.totalWaves) == "number" then data.totalWaves else 5
	local remaining = if type(data.enemiesRemaining) == "number" then data.enemiesRemaining else 0

	if state == "LOBBY_WAIT" then
		stateTitleLabel.Text = "SANCTUM IDLE"
		stateTitleLabel.TextColor3 = COLOR_GOLD
		stateSubLabel.Text = "Tekan START RUN untuk memulai"

		isStartPending = false
		startButton.Active = true
		startButton.Text = "START RUN"
		startButton.Visible = true
		summaryOverlay.Visible = false
	elseif state == "WAVE_ACTIVE" then
		stateTitleLabel.Text = `WAVE {wave} / {totalWaves}`
		stateTitleLabel.TextColor3 = COLOR_TEXT
		stateSubLabel.Text = `Musuh Tersisa: {remaining}`

		isStartPending = false
		startButton.Visible = false
		summaryOverlay.Visible = false
	elseif state == "BUFF_SELECT" then
		stateTitleLabel.Text = "PILIH BERKAH ARCANE"
		stateTitleLabel.TextColor3 = COLOR_GOLD
		stateSubLabel.Text = `Wave {wave} selesai — pilih 1 kartu`

		startButton.Visible = false
		summaryOverlay.Visible = false
	elseif state == "ROUND_END" then
		stateTitleLabel.Text = "RONDE BERAKHIR"
		stateTitleLabel.TextColor3 = COLOR_GOLD
		stateSubLabel.Text = "Menyimpan progres Soul Shards..."

		startButton.Visible = false
	end
end)

-- Event Ringkasan Akhir Ronde
Remotes.RunEnded.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end

	local data = payload :: { [string]: unknown }
	local result = data.result
	local waveReached = if type(data.waveReached) == "number" then data.waveReached else 0
	local shardsEarned = if type(data.shardsEarned) == "number" then data.shardsEarned else 0

	if result == "VICTORY" then
		summaryTitle.Text = "SANCTUM CLEARED"
		summaryTitle.TextColor3 = COLOR_GOLD
	else
		summaryTitle.Text = "YOU FALLEN"
		summaryTitle.TextColor3 = COLOR_DEFEAT
	end

	summaryWaveLabel.Text = `Wave Tercapai: {waveReached}`
	summaryShardsLabel.Text = `Soul Shards Didapat: +{shardsEarned}`
	summaryOverlay.Visible = true
end)
