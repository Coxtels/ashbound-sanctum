--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes") :: ModuleScript)
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig") :: ModuleScript)
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig") :: ModuleScript)

type ClientProfile = {
	SoulShards: number,
	Upgrades: { [string]: number },
	UnlockedWeapons: { [string]: boolean },
	EquippedWeapon: string,
}

type UpgradeRowWidgets = {
	levelLabel: TextLabel,
	bonusLabel: TextLabel,
	buyButton: TextButton,
}

type WeaponRowWidgets = {
	actionButton: TextButton,
}

local localPlayer = Players.LocalPlayer :: Player
local playerGui = localPlayer:WaitForChild("PlayerGui")

-- Palet warna Dark Gothic (serasi dengan HUDClient & BuffUIClient)
local COLOR_BG = Color3.fromRGB(20, 18, 24) -- #141218
local COLOR_ROW_BG = Color3.fromRGB(28, 24, 34)
local COLOR_GOLD = Color3.fromRGB(201, 164, 92) -- #C9A45C
local COLOR_CRIMSON_BTN = Color3.fromRGB(64, 24, 32)
local COLOR_EQUIPPED_BTN = Color3.fromRGB(48, 42, 26)
local COLOR_DISABLED_BTN = Color3.fromRGB(38, 36, 44)
local COLOR_TEXT = Color3.fromRGB(242, 237, 228) -- #F2EDE4
local COLOR_MUTED = Color3.fromRGB(175, 165, 152)

local function applyCorner(parent: GuiObject, radiusPx: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function applyGoldStroke(parent: GuiObject, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR_GOLD
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0.18
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

local function createDefaultClientProfile(): ClientProfile
	local upgrades: { [string]: number } = {}
	for _, upgradeDef in UpgradeConfig.UpgradeList do
		upgrades[upgradeDef.id] = 0
	end

	local unlocked: { [string]: boolean } = {}
	for _, weaponDef in WeaponConfig.WeaponList do
		if weaponDef.unlockCost <= 0 then
			unlocked[weaponDef.id] = true
		end
	end
	unlocked[WeaponConfig.DefaultWeaponId] = true

	return {
		SoulShards = 0,
		Upgrades = upgrades,
		UnlockedWeapons = unlocked,
		EquippedWeapon = WeaponConfig.DefaultWeaponId,
	}
end

local currentProfile: ClientProfile = createDefaultClientProfile()
local isLobbyWait = true

-- ScreenGui Sanctum Shop
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AshboundShopUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 8
screenGui.Parent = playerGui

-- Tombol SANCTUM SHOP di Kanan Bawah (tampil hanya saat LOBBY_WAIT)
local openShopButton = Instance.new("TextButton")
openShopButton.Name = "OpenShopButton"
openShopButton.AnchorPoint = Vector2.new(1, 1)
openShopButton.Position = UDim2.new(1, -22, 1, -22)
openShopButton.Size = UDim2.fromOffset(196, 52)
openShopButton.BackgroundColor3 = COLOR_BG
openShopButton.BackgroundTransparency = 0.08
openShopButton.BorderSizePixel = 0
openShopButton.Font = Enum.Font.Merriweather
openShopButton.Text = "SANCTUM SHOP"
openShopButton.TextColor3 = COLOR_GOLD
openShopButton.TextSize = 18
openShopButton.AutoButtonColor = true
openShopButton.Visible = true
openShopButton.Parent = screenGui
applyCorner(openShopButton, 8)
applyGoldStroke(openShopButton, 1.8, 0.1)

-- Backdrop & Panel Modal Toko
local modalBackdrop = Instance.new("Frame")
modalBackdrop.Name = "ShopBackdrop"
modalBackdrop.Size = UDim2.fromScale(1, 1)
modalBackdrop.BackgroundColor3 = Color3.fromRGB(8, 6, 12)
modalBackdrop.BackgroundTransparency = 0.35
modalBackdrop.BorderSizePixel = 0
modalBackdrop.Visible = false
modalBackdrop.Parent = screenGui

local modalPanel = Instance.new("Frame")
modalPanel.Name = "ShopModal"
modalPanel.AnchorPoint = Vector2.new(0.5, 0.5)
modalPanel.Position = UDim2.fromScale(0.5, 0.5)
modalPanel.Size = UDim2.new(0.88, 0, 0.82, 0)
modalPanel.BackgroundColor3 = COLOR_BG
modalPanel.BackgroundTransparency = 0.04
modalPanel.BorderSizePixel = 0
modalPanel.Parent = modalBackdrop
applyCorner(modalPanel, 10)
applyGoldStroke(modalPanel, 2, 0.1)

local modalSizeConstraint = Instance.new("UISizeConstraint")
modalSizeConstraint.MaxSize = Vector2.new(720, 560)
modalSizeConstraint.MinSize = Vector2.new(340, 320)
modalSizeConstraint.Parent = modalPanel

-- Header Modal
local headerFrame = Instance.new("Frame")
headerFrame.Name = "Header"
headerFrame.Size = UDim2.new(1, 0, 0, 62)
headerFrame.BackgroundTransparency = 1
headerFrame.Parent = modalPanel

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "Title"
titleLabel.Position = UDim2.new(0, 20, 0, 10)
titleLabel.Size = UDim2.new(0.5, 0, 0, 28)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.Merriweather
titleLabel.Text = "SANCTUM SHOP"
titleLabel.TextColor3 = COLOR_GOLD
titleLabel.TextSize = 24
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = headerFrame

local shardsBalanceLabel = Instance.new("TextLabel")
shardsBalanceLabel.Name = "ShardsBalance"
shardsBalanceLabel.Position = UDim2.new(0, 20, 0, 38)
shardsBalanceLabel.Size = UDim2.new(0.6, 0, 0, 20)
shardsBalanceLabel.BackgroundTransparency = 1
shardsBalanceLabel.Font = Enum.Font.GothamBold
shardsBalanceLabel.Text = "Soul Shards: 0"
shardsBalanceLabel.TextColor3 = COLOR_TEXT
shardsBalanceLabel.TextSize = 14
shardsBalanceLabel.TextXAlignment = Enum.TextXAlignment.Left
shardsBalanceLabel.Parent = headerFrame

local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.AnchorPoint = Vector2.new(1, 0.5)
closeButton.Position = UDim2.new(1, -16, 0.5, 0)
closeButton.Size = UDim2.fromOffset(36, 36)
closeButton.BackgroundColor3 = COLOR_CRIMSON_BTN
closeButton.BorderSizePixel = 0
closeButton.Font = Enum.Font.GothamBold
closeButton.Text = "X"
closeButton.TextColor3 = COLOR_TEXT
closeButton.TextSize = 16
closeButton.AutoButtonColor = true
closeButton.Parent = headerFrame
applyCorner(closeButton, 6)
applyGoldStroke(closeButton, 1.2, 0.25)

local headerDivider = Instance.new("Frame")
headerDivider.Name = "HeaderDivider"
headerDivider.Position = UDim2.new(0, 16, 0, 64)
headerDivider.Size = UDim2.new(1, -32, 0, 1)
headerDivider.BackgroundColor3 = COLOR_GOLD
headerDivider.BackgroundTransparency = 0.65
headerDivider.BorderSizePixel = 0
headerDivider.Parent = modalPanel

-- Scrollable Content
local contentScroll = Instance.new("ScrollingFrame")
contentScroll.Name = "ShopContent"
contentScroll.Position = UDim2.new(0, 16, 0, 74)
contentScroll.Size = UDim2.new(1, -32, 1, -90)
contentScroll.BackgroundTransparency = 1
contentScroll.BorderSizePixel = 0
contentScroll.ScrollBarThickness = 6
contentScroll.ScrollBarImageColor3 = COLOR_GOLD
contentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
contentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
contentScroll.Parent = modalPanel

local contentLayout = Instance.new("UIListLayout")
contentLayout.FillDirection = Enum.FillDirection.Vertical
contentLayout.Padding = UDim.new(0, 10)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = contentScroll

local contentPadding = Instance.new("UIPadding")
contentPadding.PaddingRight = UDim.new(0, 8)
contentPadding.PaddingBottom = UDim.new(0, 8)
contentPadding.Parent = contentScroll

local function addSectionHeader(text: string, layoutOrder: number)
	local label = Instance.new("TextLabel")
	label.Name = `Section_{layoutOrder}`
	label.LayoutOrder = layoutOrder
	label.Size = UDim2.new(1, 0, 0, 26)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Merriweather
	label.Text = text
	label.TextColor3 = COLOR_GOLD
	label.TextSize = 18
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = contentScroll
end

local function formatUpgradeBonus(upgradeId: string, unit: string, level: number): string
	local bonus = UpgradeConfig.GetBonus(upgradeId, level)
	if upgradeId == "ArcaneMight" then
		return `Bonus saat ini: +{math.round(bonus * 100)}% Base Damage`
	elseif upgradeId == "Swiftness" then
		return `Bonus saat ini: +{string.format("%.1f", bonus)} WalkSpeed`
	else
		return `Bonus saat ini: +{math.floor(bonus)} {unit}`
	end
end

-- Bangun Bagian 1: UPGRADES
local upgradeWidgets: { [string]: UpgradeRowWidgets } = {}
local nextOrder = 1

addSectionHeader("PERMANENT UPGRADES", nextOrder)
nextOrder += 1

for _, upgradeDef in UpgradeConfig.UpgradeList do
	local row = Instance.new("Frame")
	row.Name = `UpgradeRow_{upgradeDef.id}`
	row.LayoutOrder = nextOrder
	row.Size = UDim2.new(1, 0, 0, 74)
	row.BackgroundColor3 = COLOR_ROW_BG
	row.BorderSizePixel = 0
	row.Parent = contentScroll
	applyCorner(row, 8)
	applyGoldStroke(row, 1, 0.5)
	nextOrder += 1

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "UpgradeName"
	nameLabel.Position = UDim2.new(0, 14, 0, 8)
	nameLabel.Size = UDim2.new(1, -170, 0, 22)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = upgradeDef.name
	nameLabel.TextColor3 = COLOR_TEXT
	nameLabel.TextSize = 16
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Parent = row

	local levelLabel = Instance.new("TextLabel")
	levelLabel.Name = "LevelLabel"
	levelLabel.Position = UDim2.new(0, 14, 0, 30)
	levelLabel.Size = UDim2.new(1, -170, 0, 18)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = Enum.Font.GothamSemibold
	levelLabel.Text = `Lv 0/{upgradeDef.maxLevel}`
	levelLabel.TextColor3 = COLOR_GOLD
	levelLabel.TextSize = 13
	levelLabel.TextXAlignment = Enum.TextXAlignment.Left
	levelLabel.Parent = row

	local bonusLabel = Instance.new("TextLabel")
	bonusLabel.Name = "BonusLabel"
	bonusLabel.Position = UDim2.new(0, 14, 0, 48)
	bonusLabel.Size = UDim2.new(1, -170, 0, 18)
	bonusLabel.BackgroundTransparency = 1
	bonusLabel.Font = Enum.Font.Gotham
	bonusLabel.Text = formatUpgradeBonus(upgradeDef.id, upgradeDef.unit, 0)
	bonusLabel.TextColor3 = COLOR_MUTED
	bonusLabel.TextSize = 12
	bonusLabel.TextXAlignment = Enum.TextXAlignment.Left
	bonusLabel.Parent = row

	local buyButton = Instance.new("TextButton")
	buyButton.Name = "BuyButton"
	buyButton.AnchorPoint = Vector2.new(1, 0.5)
	buyButton.Position = UDim2.new(1, -12, 0.5, 0)
	buyButton.Size = UDim2.fromOffset(132, 40)
	buyButton.BackgroundColor3 = COLOR_CRIMSON_BTN
	buyButton.BorderSizePixel = 0
	buyButton.Font = Enum.Font.GothamBold
	buyButton.Text = `BELI ({upgradeDef.baseCost})`
	buyButton.TextColor3 = COLOR_TEXT
	buyButton.TextSize = 14
	buyButton.AutoButtonColor = true
	buyButton.Parent = row
	applyCorner(buyButton, 6)
	applyGoldStroke(buyButton, 1.2, 0.25)

	buyButton.MouseButton1Click:Connect(function()
		if not isLobbyWait or not buyButton.Active then
			return
		end
		Remotes.RequestBuyUpgrade:FireServer(upgradeDef.id)
	end)

	upgradeWidgets[upgradeDef.id] = {
		levelLabel = levelLabel,
		bonusLabel = bonusLabel,
		buyButton = buyButton,
	}
end

-- Bangun Bagian 2: ARSENAL (SENJATA)
local weaponWidgets: { [string]: WeaponRowWidgets } = {}

addSectionHeader("ARSENAL (SENJATA)", nextOrder)
nextOrder += 1

for _, weaponDef in WeaponConfig.WeaponList do
	local row = Instance.new("Frame")
	row.Name = `WeaponRow_{weaponDef.id}`
	row.LayoutOrder = nextOrder
	row.Size = UDim2.new(1, 0, 0, 82)
	row.BackgroundColor3 = COLOR_ROW_BG
	row.BorderSizePixel = 0
	row.Parent = contentScroll
	applyCorner(row, 8)
	applyGoldStroke(row, 1, 0.5)
	nextOrder += 1

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "WeaponName"
	nameLabel.Position = UDim2.new(0, 14, 0, 8)
	nameLabel.Size = UDim2.new(1, -170, 0, 22)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = `{weaponDef.name}  [{weaponDef.attackType}]`
	nameLabel.TextColor3 = COLOR_TEXT
	nameLabel.TextSize = 15
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Parent = row

	local statsLabel = Instance.new("TextLabel")
	statsLabel.Name = "StatsLabel"
	statsLabel.Position = UDim2.new(0, 14, 0, 30)
	statsLabel.Size = UDim2.new(1, -170, 0, 16)
	statsLabel.BackgroundTransparency = 1
	statsLabel.Font = Enum.Font.GothamSemibold
	statsLabel.Text = `DMG {weaponDef.damage}  •  Jeda {weaponDef.fireRate}s  •  Jarak {weaponDef.range}`
	statsLabel.TextColor3 = COLOR_GOLD
	statsLabel.TextSize = 12
	statsLabel.TextXAlignment = Enum.TextXAlignment.Left
	statsLabel.Parent = row

	local descLabel = Instance.new("TextLabel")
	descLabel.Name = "DescriptionLabel"
	descLabel.Position = UDim2.new(0, 14, 0, 48)
	descLabel.Size = UDim2.new(1, -170, 0, 28)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.Gotham
	descLabel.Text = weaponDef.description
	descLabel.TextColor3 = COLOR_MUTED
	descLabel.TextSize = 11
	descLabel.TextWrapped = true
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.TextYAlignment = Enum.TextYAlignment.Top
	descLabel.Parent = row

	local actionButton = Instance.new("TextButton")
	actionButton.Name = "ActionButton"
	actionButton.AnchorPoint = Vector2.new(1, 0.5)
	actionButton.Position = UDim2.new(1, -12, 0.5, 0)
	actionButton.Size = UDim2.fromOffset(132, 40)
	actionButton.BackgroundColor3 = COLOR_CRIMSON_BTN
	actionButton.BorderSizePixel = 0
	actionButton.Font = Enum.Font.GothamBold
	actionButton.Text = "EQUIP"
	actionButton.TextColor3 = COLOR_TEXT
	actionButton.TextSize = 14
	actionButton.AutoButtonColor = true
	actionButton.Parent = row
	applyCorner(actionButton, 6)
	applyGoldStroke(actionButton, 1.2, 0.25)

	actionButton.MouseButton1Click:Connect(function()
		if not isLobbyWait or not actionButton.Active then
			return
		end

		if currentProfile.EquippedWeapon == weaponDef.id then
			return
		elseif currentProfile.UnlockedWeapons[weaponDef.id] == true then
			Remotes.RequestEquipWeapon:FireServer(weaponDef.id)
		else
			Remotes.RequestUnlockWeapon:FireServer(weaponDef.id)
		end
	end)

	weaponWidgets[weaponDef.id] = {
		actionButton = actionButton,
	}
end

local function refreshShopUI()
	local shards = currentProfile.SoulShards
	shardsBalanceLabel.Text = `Soul Shards: {shards}`

	for _, upgradeDef in UpgradeConfig.UpgradeList do
		local widgets = upgradeWidgets[upgradeDef.id]
		if not widgets then
			continue
		end

		local level = currentProfile.Upgrades[upgradeDef.id] or 0
		widgets.levelLabel.Text = `Lv {level}/{upgradeDef.maxLevel}`
		widgets.bonusLabel.Text = formatUpgradeBonus(upgradeDef.id, upgradeDef.unit, level)

		local nextCost = UpgradeConfig.GetCost(upgradeDef.id, level)
		if not nextCost then
			widgets.buyButton.Text = "MAX"
			widgets.buyButton.Active = false
			widgets.buyButton.BackgroundColor3 = COLOR_EQUIPPED_BTN
			widgets.buyButton.TextColor3 = COLOR_GOLD
		elseif shards >= nextCost then
			widgets.buyButton.Text = `BELI ({nextCost})`
			widgets.buyButton.Active = true
			widgets.buyButton.BackgroundColor3 = COLOR_CRIMSON_BTN
			widgets.buyButton.TextColor3 = COLOR_TEXT
		else
			widgets.buyButton.Text = `BELI ({nextCost})`
			widgets.buyButton.Active = false
			widgets.buyButton.BackgroundColor3 = COLOR_DISABLED_BTN
			widgets.buyButton.TextColor3 = COLOR_MUTED
		end
	end

	for _, weaponDef in WeaponConfig.WeaponList do
		local widgets = weaponWidgets[weaponDef.id]
		if not widgets then
			continue
		end

		local isEquipped = currentProfile.EquippedWeapon == weaponDef.id
		local isUnlocked = currentProfile.UnlockedWeapons[weaponDef.id] == true

		if isEquipped then
			widgets.actionButton.Text = "EQUIPPED"
			widgets.actionButton.Active = false
			widgets.actionButton.BackgroundColor3 = COLOR_EQUIPPED_BTN
			widgets.actionButton.TextColor3 = COLOR_GOLD
		elseif isUnlocked then
			widgets.actionButton.Text = "EQUIP"
			widgets.actionButton.Active = true
			widgets.actionButton.BackgroundColor3 = COLOR_CRIMSON_BTN
			widgets.actionButton.TextColor3 = COLOR_TEXT
		else
			local cost = weaponDef.unlockCost
			widgets.actionButton.Text = `UNLOCK ({cost})`
			if shards >= cost then
				widgets.actionButton.Active = true
				widgets.actionButton.BackgroundColor3 = COLOR_CRIMSON_BTN
				widgets.actionButton.TextColor3 = COLOR_TEXT
			else
				widgets.actionButton.Active = false
				widgets.actionButton.BackgroundColor3 = COLOR_DISABLED_BTN
				widgets.actionButton.TextColor3 = COLOR_MUTED
			end
		end
	end
end

-- Buka / Tutup Modal Toko
openShopButton.MouseButton1Click:Connect(function()
	if not isLobbyWait then
		return
	end
	refreshShopUI()
	modalBackdrop.Visible = not modalBackdrop.Visible
end)

closeButton.MouseButton1Click:Connect(function()
	modalBackdrop.Visible = false
end)

-- Sinkronisasi profil dari server
Remotes.ProfileUpdated.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end

	local data = payload :: { [string]: unknown }
	local updated = createDefaultClientProfile()

	if type(data.SoulShards) == "number" then
		updated.SoulShards = math.max(0, math.floor(data.SoulShards))
	end

	if type(data.Upgrades) == "table" then
		local rawUpgrades = data.Upgrades :: { [string]: unknown }
		for _, upgradeDef in UpgradeConfig.UpgradeList do
			local lvl = rawUpgrades[upgradeDef.id]
			if type(lvl) == "number" then
				updated.Upgrades[upgradeDef.id] = math.clamp(math.floor(lvl), 0, upgradeDef.maxLevel)
			end
		end
	end

	if type(data.UnlockedWeapons) == "table" then
		local rawUnlocked = data.UnlockedWeapons :: { [string]: unknown }
		for _, weaponDef in WeaponConfig.WeaponList do
			if rawUnlocked[weaponDef.id] == true or weaponDef.unlockCost <= 0 then
				updated.UnlockedWeapons[weaponDef.id] = true
			end
		end
	end
	updated.UnlockedWeapons[WeaponConfig.DefaultWeaponId] = true

	if type(data.EquippedWeapon) == "string" and WeaponConfig.Get(data.EquippedWeapon) then
		updated.EquippedWeapon = data.EquippedWeapon
	end

	currentProfile = updated
	refreshShopUI()
end)

-- Tutup & sembunyikan tombol toko saat keluar dari LOBBY_WAIT
Remotes.WaveStateChanged.OnClientEvent:Connect(function(payload: unknown)
	if type(payload) ~= "table" then
		return
	end

	local data = payload :: { [string]: unknown }
	isLobbyWait = (data.state == "LOBBY_WAIT")
	openShopButton.Visible = isLobbyWait

	if not isLobbyWait then
		modalBackdrop.Visible = false
	end
end)

refreshShopUI()
