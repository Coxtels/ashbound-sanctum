--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BuffConfig = require(Shared:WaitForChild("BuffConfig") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Remotes") :: ModuleScript)

local localPlayer = Players.LocalPlayer :: Player
local playerGui = localPlayer:WaitForChild("PlayerGui")

-- Palet warna Dark Gothic (serasi dengan HUDClient)
local COLOR_BG = Color3.fromRGB(20, 18, 24) -- #141218
local COLOR_CARD_HOVER = Color3.fromRGB(34, 28, 42)
local COLOR_GOLD = Color3.fromRGB(201, 164, 92) -- #C9A45C
local COLOR_TEXT = Color3.fromRGB(242, 237, 228) -- #F2EDE4
local COLOR_MUTED = Color3.fromRGB(185, 175, 160)
local COLOR_CTA = Color3.fromRGB(56, 24, 32)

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

-- ScreenGui Buff Popup
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AshboundBuffUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 10
screenGui.Enabled = false
screenGui.Parent = playerGui

local backdrop = Instance.new("Frame")
backdrop.Name = "Backdrop"
backdrop.Size = UDim2.fromScale(1, 1)
backdrop.BackgroundColor3 = Color3.fromRGB(10, 8, 14)
backdrop.BackgroundTransparency = 0.32
backdrop.BorderSizePixel = 0
backdrop.Parent = screenGui

local contentRoot = Instance.new("Frame")
contentRoot.Name = "ContentRoot"
contentRoot.AnchorPoint = Vector2.new(0.5, 0.5)
contentRoot.Position = UDim2.fromScale(0.5, 0.5)
contentRoot.Size = UDim2.new(0.92, 0, 0.78, 0)
contentRoot.BackgroundTransparency = 1
contentRoot.Parent = backdrop

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MaxSize = Vector2.new(900, 480)
sizeConstraint.Parent = contentRoot

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "TitleLabel"
titleLabel.Position = UDim2.new(0, 0, 0, 0)
titleLabel.Size = UDim2.new(1, 0, 0, 42)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.Merriweather
titleLabel.Text = "PILIH 1 ARCANE BOON"
titleLabel.TextColor3 = COLOR_GOLD
titleLabel.TextSize = 30
titleLabel.Parent = contentRoot

local timerLabel = Instance.new("TextLabel")
timerLabel.Name = "TimerLabel"
timerLabel.Position = UDim2.new(0, 0, 0, 44)
timerLabel.Size = UDim2.new(1, 0, 0, 24)
timerLabel.BackgroundTransparency = 1
timerLabel.Font = Enum.Font.GothamSemibold
timerLabel.Text = "Waktu tersisa: 15 detik"
timerLabel.TextColor3 = COLOR_TEXT
timerLabel.TextSize = 15
timerLabel.Parent = contentRoot

local cardsContainer = Instance.new("Frame")
cardsContainer.Name = "CardsContainer"
cardsContainer.Position = UDim2.new(0, 0, 0, 84)
cardsContainer.Size = UDim2.new(1, 0, 1, -92)
cardsContainer.BackgroundTransparency = 1
cardsContainer.Parent = contentRoot

local cardsLayout = Instance.new("UIListLayout")
cardsLayout.FillDirection = Enum.FillDirection.Horizontal
cardsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
cardsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
cardsLayout.Padding = UDim.new(0, 16)
cardsLayout.SortOrder = Enum.SortOrder.LayoutOrder
cardsLayout.Parent = cardsContainer

local hasSelected = false
local countdownThread: thread? = nil
local cardConnections: { RBXScriptConnection } = {}

local function clearCards()
	for _, conn in cardConnections do
		conn:Disconnect()
	end
	table.clear(cardConnections)

	for _, child in cardsContainer:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function closeBuffUI()
	if countdownThread then
		local threadToCancel = countdownThread
		countdownThread = nil
		if coroutine.running() ~= threadToCancel then
			task.cancel(threadToCancel)
		end
	end

	clearCards()
	screenGui.Enabled = false
end

local function createBuffCard(
	layoutOrder: number,
	buffId: string,
	nameText: string,
	descText: string,
	currentStacks: number,
	maxStacks: number
)
	local card = Instance.new("TextButton")
	card.Name = `BuffCard_{buffId}`
	card.LayoutOrder = layoutOrder
	card.Size = UDim2.new(0.31, 0, 0.92, 0)
	card.BackgroundColor3 = COLOR_BG
	card.BackgroundTransparency = 0.06
	card.BorderSizePixel = 0
	card.Text = ""
	card.AutoButtonColor = false
	card.Parent = cardsContainer
	applyCorner(card, 10)
	applyGoldStroke(card, 1.8, 0.15)

	local cardMaxSize = Instance.new("UISizeConstraint")
	cardMaxSize.MaxSize = Vector2.new(270, 320)
	cardMaxSize.MinSize = Vector2.new(140, 200)
	cardMaxSize.Parent = card

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 16)
	padding.PaddingBottom = UDim.new(0, 14)
	padding.PaddingLeft = UDim.new(0, 14)
	padding.PaddingRight = UDim.new(0, 14)
	padding.Parent = card

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "BuffName"
	nameLabel.Size = UDim2.new(1, 0, 0, 34)
	nameLabel.Position = UDim2.new(0, 0, 0, 0)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.Merriweather
	nameLabel.Text = nameText
	nameLabel.TextColor3 = COLOR_GOLD
	nameLabel.TextScaled = true
	nameLabel.Parent = card

	local nameConstraint = Instance.new("UITextSizeConstraint")
	nameConstraint.MaxTextSize = 22
	nameConstraint.MinTextSize = 14
	nameConstraint.Parent = nameLabel

	local stackLabel = Instance.new("TextLabel")
	stackLabel.Name = "StackInfo"
	stackLabel.Size = UDim2.new(1, 0, 0, 22)
	stackLabel.Position = UDim2.new(0, 0, 0, 38)
	stackLabel.BackgroundTransparency = 1
	stackLabel.Font = Enum.Font.GothamBold
	stackLabel.Text = if currentStacks > 0
		then `Stack: {currentStacks} / {maxStacks}  →  {currentStacks + 1}`
		else `Berkah Baru  (Maks {maxStacks})`
	stackLabel.TextColor3 = COLOR_MUTED
	stackLabel.TextSize = 12
	stackLabel.Parent = card

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.Position = UDim2.new(0, 0, 0, 68)
	divider.BackgroundColor3 = COLOR_GOLD
	divider.BackgroundTransparency = 0.65
	divider.BorderSizePixel = 0
	divider.Parent = card

	local descLabel = Instance.new("TextLabel")
	descLabel.Name = "Description"
	descLabel.Position = UDim2.new(0, 0, 0, 80)
	descLabel.Size = UDim2.new(1, 0, 1, -134)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.Text = descText
	descLabel.TextColor3 = COLOR_TEXT
	descLabel.TextWrapped = true
	descLabel.TextSize = 14
	descLabel.TextYAlignment = Enum.TextYAlignment.Top
	descLabel.Parent = card

	local selectBadge = Instance.new("TextLabel")
	selectBadge.Name = "SelectBadge"
	selectBadge.AnchorPoint = Vector2.new(0.5, 1)
	selectBadge.Position = UDim2.new(0.5, 0, 1, 0)
	selectBadge.Size = UDim2.new(1, 0, 0, 38)
	selectBadge.BackgroundColor3 = COLOR_CTA
	selectBadge.BorderSizePixel = 0
	selectBadge.Font = Enum.Font.GothamBold
	selectBadge.Text = "PILIH"
	selectBadge.TextColor3 = COLOR_TEXT
	selectBadge.TextSize = 14
	selectBadge.Parent = card
	applyCorner(selectBadge, 6)
	applyGoldStroke(selectBadge, 1, 0.35)

	table.insert(
		cardConnections,
		card.MouseEnter:Connect(function()
			if not hasSelected then
				card.BackgroundColor3 = COLOR_CARD_HOVER
			end
		end)
	)

	table.insert(
		cardConnections,
		card.MouseLeave:Connect(function()
			card.BackgroundColor3 = COLOR_BG
		end)
	)

	table.insert(
		cardConnections,
		card.MouseButton1Click:Connect(function()
			if hasSelected then
				return
			end
			hasSelected = true
			Remotes.SelectBuff:FireServer(buffId)
			closeBuffUI()
		end)
	)
end

Remotes.OfferBuffs.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end

	local data = payload :: { [string]: unknown }
	local rawCards = data.cards
	if type(rawCards) ~= "table" then
		return
	end

	local timeoutSeconds = if type(data.timeout) == "number" then math.max(1, math.floor(data.timeout)) else 15

	closeBuffUI()
	hasSelected = false

	local cardList = rawCards :: { unknown }
	for index, entry in cardList do
		local buffId: string? = nil
		local currentStacks = 0
		local fallbackName = ""
		local fallbackDesc = ""
		local fallbackMax = 3

		if type(entry) == "string" then
			buffId = entry
		elseif type(entry) == "table" then
			local entryMap = entry :: { [string]: unknown }
			if type(entryMap.id) == "string" then
				buffId = entryMap.id
			end
			if type(entryMap.currentStacks) == "number" then
				currentStacks = entryMap.currentStacks
			end
			if type(entryMap.name) == "string" then
				fallbackName = entryMap.name
			end
			if type(entryMap.description) == "string" then
				fallbackDesc = entryMap.description
			end
			if type(entryMap.maxStacks) == "number" then
				fallbackMax = entryMap.maxStacks
			end
		end

		if not buffId then
			continue
		end

		local buffDef = BuffConfig.Get(buffId)
		local nameText = if buffDef then buffDef.name else fallbackName
		local descText = if buffDef then buffDef.description else fallbackDesc
		local maxStacks = if buffDef then buffDef.maxStacks else fallbackMax

		createBuffCard(index, buffId, nameText, descText, currentStacks, maxStacks)
	end

	timerLabel.Text = `Waktu tersisa: {timeoutSeconds} detik`
	screenGui.Enabled = true

	countdownThread = task.spawn(function()
		local remaining = timeoutSeconds
		while remaining > 0 and screenGui.Enabled and not hasSelected do
			timerLabel.Text = `Waktu tersisa: {remaining} detik`
			task.wait(1)
			remaining -= 1
		end
		if screenGui.Enabled and not hasSelected then
			timerLabel.Text = "Memilih kartu secara acak..."
		end
	end)
end)

Remotes.WaveStateChanged.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end

	local data = payload :: { [string]: unknown }
	if data.state ~= "BUFF_SELECT" then
		closeBuffUI()
	end
end)

Remotes.RunEnded.OnClientEvent:Connect(function()
	closeBuffUI()
end)
