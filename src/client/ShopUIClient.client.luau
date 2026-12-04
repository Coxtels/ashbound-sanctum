--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes") :: ModuleScript)
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig") :: ModuleScript)
local WeaponConfig = require(Shared:WaitForChild("WeaponConfig") :: ModuleScript)

type ShopTabId = "Upgrades" | "Weapons" | "Skins"

type TabConfig = {
	id: ShopTabId,
	label: string,
	headerTitle: string,
	headerSubtitle: string,
}

type TabButtonWidgets = {
	button: TextButton,
	accentBar: Frame,
	label: TextLabel,
}

type ClientProfile = {
	SoulShards: number,
	Upgrades: { [string]: number },
	UnlockedWeapons: { [string]: boolean },
	EquippedWeapon: string,
}

local localPlayer = Players.LocalPlayer :: Player
local playerGui = localPlayer:WaitForChild("PlayerGui")

-- Palet warna Dark Gothic konsisten dengan HUDClient & BuffUIClient
local COLOR_BG_MAIN = Color3.fromRGB(20, 18, 24) -- #141218
local COLOR_BG_SIDEBAR = Color3.fromRGB(15, 13, 19)
local COLOR_SURFACE = Color3.fromRGB(29, 25, 36) -- #1D1924
local COLOR_SURFACE_HOVER = Color3.fromRGB(38, 33, 48)
local COLOR_GOLD = Color3.fromRGB(201, 164, 92) -- #C9A45C
local COLOR_BLOOD = Color3.fromRGB(168, 36, 43) -- #A8242B
local COLOR_BLOOD_DARK = Color3.fromRGB(78, 24, 30)
local COLOR_EQUIPPED_BG = Color3.fromRGB(48, 42, 26)
local COLOR_DISABLED_BG = Color3.fromRGB(38, 35, 45)
local COLOR_TEXT = Color3.fromRGB(242, 237, 228) -- #F2EDE4
local COLOR_MUTED = Color3.fromRGB(172, 162, 148)

local ACTION_DEBOUNCE = 0.25

-- Daftar konfigurasi tab sidebar (mudah diperluas di update mendatang)
local TAB_CONFIGS: { TabConfig } = {
	{
		id = "Upgrades",
		label = "Permanent Upgrade",
		headerTitle = "PERMANENT UPGRADE",
		headerSubtitle = "Tingkatkan statistik dasar secara permanen untuk setiap run.",
	},
	{
		id = "Weapons",
		label = "Senjata",
		headerTitle = "ARSENAL SENJATA",
		headerSubtitle = "Buka dan pilih senjata utama untuk menghadapi gelombang musuh.",
	},
	{
		id = "Skins",
		label = "Skins",
		headerTitle = "WEAPON SKINS",
		headerSubtitle = "Kustomisasi visual senjata Dark Gothic milikmu.",
	},
}

local function applyCorner(parent: GuiObject, radiusPx: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function applyStroke(parent: GuiObject, color: Color3, thickness: number, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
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

	local initialShards = 0
	local leaderstats = localPlayer:FindFirstChild("leaderstats")
	if leaderstats then
		local shardsObj = leaderstats:FindFirstChild("SoulShards")
		if shardsObj and shardsObj:IsA("IntValue") then
			initialShards = math.max(0, shardsObj.Value)
		end
	end

	return {
		SoulShards = initialShards,
		Upgrades = upgrades,
		UnlockedWeapons = unlocked,
		EquippedWeapon = WeaponConfig.DefaultWeaponId,
	}
end

local currentProfile: ClientProfile = createDefaultClientProfile()
local activeTabId: ShopTabId = "Upgrades"
local isLobbyWait = true
local lastActionTime = 0
local contentConnections: { RBXScriptConnection } = {}

local function canTriggerAction(): boolean
	if not isLobbyWait then
		return false
	end
	local now = os.clock()
	if (now - lastActionTime) < ACTION_DEBOUNCE then
		return false
	end
	lastActionTime = now
	return true
end

local function formatUpgradeBonus(upgradeId: string, unit: string, level: number): string
	local bonus = UpgradeConfig.GetBonus(upgradeId, level)
	if upgradeId == "ArcaneMight" then
		return `Bonus Aktif: +{math.round(bonus * 100)}% Base Damage`
	elseif upgradeId == "Swiftness" then
		return `Bonus Aktif: +{string.format("%.1f", bonus)} WalkSpeed`
	else
		return `Bonus Aktif: +{math.floor(bonus)} {unit}`
	end
end

local function formatWeaponTypeLabel(attackType: string): string
	if attackType == "MeleeArc" then
		return "Melee"
	end
	return "Ranged"
end

-- ScreenGui Utama Sanctum Shop
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "AshboundShopUI"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = 8
screenGui.Parent = playerGui

-- Tombol SANCTUM SHOP (kanan bawah, tampil hanya saat LOBBY_WAIT)
local openShopButton = Instance.new("TextButton")
openShopButton.Name = "OpenShopButton"
openShopButton.AnchorPoint = Vector2.new(1, 1)
openShopButton.Position = UDim2.new(1, -22, 1, -22)
openShopButton.Size = UDim2.fromOffset(196, 52)
openShopButton.BackgroundColor3 = COLOR_BG_MAIN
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
applyStroke(openShopButton, COLOR_GOLD, 1.8, 0.1)

-- Backdrop Gelap Semi-Transparan
local modalBackdrop = Instance.new("Frame")
modalBackdrop.Name = "ShopBackdrop"
modalBackdrop.Size = UDim2.fromScale(1, 1)
modalBackdrop.BackgroundColor3 = Color3.fromRGB(8, 6, 12)
modalBackdrop.BackgroundTransparency = 0.35
modalBackdrop.BorderSizePixel = 0
modalBackdrop.Visible = false
modalBackdrop.Parent = screenGui

-- Panel Utama Persegi Panjang di Tengah Layar
local modalPanel = Instance.new("Frame")
modalPanel.Name = "ShopModal"
modalPanel.AnchorPoint = Vector2.new(0.5, 0.5)
modalPanel.Position = UDim2.fromScale(0.5, 0.5)
modalPanel.Size = UDim2.fromScale(0.68, 0.65)
modalPanel.BackgroundColor3 = COLOR_BG_MAIN
modalPanel.BackgroundTransparency = 0.03
modalPanel.BorderSizePixel = 0
modalPanel.ClipsDescendants = true
modalPanel.Parent = modalBackdrop
applyCorner(modalPanel, 10)
applyStroke(modalPanel, COLOR_GOLD, 2, 0.12)

local modalSizeConstraint = Instance.new("UISizeConstraint")
modalSizeConstraint.MinSize = Vector2.new(520, 360)
modalSizeConstraint.MaxSize = Vector2.new(860, 540)
modalSizeConstraint.Parent = modalPanel

-- Header Bar (Atas Panel)
local headerBar = Instance.new("Frame")
headerBar.Name = "HeaderBar"
headerBar.Size = UDim2.new(1, 0, 0, 58)
headerBar.BackgroundColor3 = COLOR_BG_SIDEBAR
headerBar.BorderSizePixel = 0
headerBar.Parent = modalPanel

local titleLabel = Instance.new("TextLabel")
titleLabel.Name = "TitleLabel"
titleLabel.Position = UDim2.new(0, 20, 0, 0)
titleLabel.Size = UDim2.new(0.45, 0, 1, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Font = Enum.Font.Merriweather
titleLabel.Text = "SANCTUM SHOP"
titleLabel.TextColor3 = COLOR_GOLD
titleLabel.TextSize = 23
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = headerBar

local closeButton = Instance.new("TextButton")
closeButton.Name = "CloseButton"
closeButton.AnchorPoint = Vector2.new(1, 0.5)
closeButton.Position = UDim2.new(1, -14, 0.5, 0)
closeButton.Size = UDim2.fromOffset(34, 34)
closeButton.BackgroundColor3 = COLOR_BLOOD_DARK
closeButton.BorderSizePixel = 0
closeButton.Font = Enum.Font.GothamBold
closeButton.Text = "X"
closeButton.TextColor3 = COLOR_TEXT
closeButton.TextSize = 15
closeButton.AutoButtonColor = true
closeButton.Parent = headerBar
applyCorner(closeButton, 6)
applyStroke(closeButton, COLOR_GOLD, 1.2, 0.3)

local balancePill = Instance.new("Frame")
balancePill.Name = "ShardsBalancePill"
balancePill.AnchorPoint = Vector2.new(1, 0.5)
balancePill.Position = UDim2.new(1, -60, 0.5, 0)
balancePill.Size = UDim2.fromOffset(190, 34)
balancePill.BackgroundColor3 = COLOR_SURFACE
balancePill.BorderSizePixel = 0
balancePill.Parent = headerBar
applyCorner(balancePill, 6)
applyStroke(balancePill, COLOR_GOLD, 1.2, 0.35)

local shardsBalanceLabel = Instance.new("TextLabel")
shardsBalanceLabel.Name = "ShardsBalanceLabel"
shardsBalanceLabel.Size = UDim2.new(1, -16, 1, 0)
shardsBalanceLabel.Position = UDim2.new(0, 8, 0, 0)
shardsBalanceLabel.BackgroundTransparency = 1
shardsBalanceLabel.Font = Enum.Font.GothamBold
shardsBalanceLabel.Text = "Soul Shards: 0"
shardsBalanceLabel.TextColor3 = COLOR_GOLD
shardsBalanceLabel.TextSize = 14
shardsBalanceLabel.TextXAlignment = Enum.TextXAlignment.Center
shardsBalanceLabel.Parent = balancePill

local headerDivider = Instance.new("Frame")
headerDivider.Name = "HeaderDivider"
headerDivider.Position = UDim2.new(0, 0, 0, 58)
headerDivider.Size = UDim2.new(1, 0, 0, 1)
headerDivider.BackgroundColor3 = COLOR_GOLD
headerDivider.BackgroundTransparency = 0.55
headerDivider.BorderSizePixel = 0
headerDivider.Parent = modalPanel

-- Body 2 Kolom (Sidebar Kiri 26% + Konten Kanan 74%)
local bodyFrame = Instance.new("Frame")
bodyFrame.Name = "BodyFrame"
bodyFrame.Position = UDim2.new(0, 0, 0, 59)
bodyFrame.Size = UDim2.new(1, 0, 1, -59)
bodyFrame.BackgroundTransparency = 1
bodyFrame.Parent = modalPanel

-- Kolom Kiri: Sidebar Kategori
local sidebarFrame = Instance.new("Frame")
sidebarFrame.Name = "Sidebar"
sidebarFrame.Size = UDim2.new(0.26, 0, 1, 0)
sidebarFrame.BackgroundColor3 = COLOR_BG_SIDEBAR
sidebarFrame.BorderSizePixel = 0
sidebarFrame.Parent = bodyFrame

local sidebarPadding = Instance.new("UIPadding")
sidebarPadding.PaddingTop = UDim.new(0, 14)
sidebarPadding.PaddingBottom = UDim.new(0, 14)
sidebarPadding.PaddingLeft = UDim.new(0, 10)
sidebarPadding.PaddingRight = UDim.new(0, 10)
sidebarPadding.Parent = sidebarFrame

local sidebarLayout = Instance.new("UIListLayout")
sidebarLayout.FillDirection = Enum.FillDirection.Vertical
sidebarLayout.Padding = UDim.new(0, 8)
sidebarLayout.SortOrder = Enum.SortOrder.LayoutOrder
sidebarLayout.Parent = sidebarFrame

local sidebarDivider = Instance.new("Frame")
sidebarDivider.Name = "SidebarDivider"
sidebarDivider.Position = UDim2.new(0.26, 0, 0, 0)
sidebarDivider.Size = UDim2.new(0, 1, 1, 0)
sidebarDivider.BackgroundColor3 = COLOR_GOLD
sidebarDivider.BackgroundTransparency = 0.65
sidebarDivider.BorderSizePixel = 0
sidebarDivider.Parent = bodyFrame

-- Kolom Kanan: Area Konten Tab Aktif
local contentArea = Instance.new("Frame")
contentArea.Name = "ContentArea"
contentArea.Position = UDim2.new(0.26, 1, 0, 0)
contentArea.Size = UDim2.new(0.74, -1, 1, 0)
contentArea.BackgroundTransparency = 1
contentArea.Parent = bodyFrame

local sectionHeaderFrame = Instance.new("Frame")
sectionHeaderFrame.Name = "SectionHeader"
sectionHeaderFrame.Size = UDim2.new(1, 0, 0, 56)
sectionHeaderFrame.BackgroundTransparency = 1
sectionHeaderFrame.Parent = contentArea

local sectionTitleLabel = Instance.new("TextLabel")
sectionTitleLabel.Name = "SectionTitle"
sectionTitleLabel.Position = UDim2.new(0, 18, 0, 10)
sectionTitleLabel.Size = UDim2.new(1, -36, 0, 24)
sectionTitleLabel.BackgroundTransparency = 1
sectionTitleLabel.Font = Enum.Font.Merriweather
sectionTitleLabel.Text = "PERMANENT UPGRADE"
sectionTitleLabel.TextColor3 = COLOR_GOLD
sectionTitleLabel.TextSize = 18
sectionTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
sectionTitleLabel.Parent = sectionHeaderFrame

local sectionSubtitleLabel = Instance.new("TextLabel")
sectionSubtitleLabel.Name = "SectionSubtitle"
sectionSubtitleLabel.Position = UDim2.new(0, 18, 0, 34)
sectionSubtitleLabel.Size = UDim2.new(1, -36, 0, 18)
sectionSubtitleLabel.BackgroundTransparency = 1
sectionSubtitleLabel.Font = Enum.Font.Gotham
sectionSubtitleLabel.Text = ""
sectionSubtitleLabel.TextColor3 = COLOR_MUTED
sectionSubtitleLabel.TextSize = 12
sectionSubtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
sectionSubtitleLabel.Parent = sectionHeaderFrame

local contentScroll = Instance.new("ScrollingFrame")
contentScroll.Name = "ContentScroll"
contentScroll.Position = UDim2.new(0, 0, 0, 56)
contentScroll.Size = UDim2.new(1, 0, 1, -56)
contentScroll.BackgroundTransparency = 1
contentScroll.BorderSizePixel = 0
contentScroll.ScrollBarThickness = 5
contentScroll.ScrollBarImageColor3 = COLOR_GOLD
contentScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
contentScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
contentScroll.Parent = contentArea

local contentPadding = Instance.new("UIPadding")
contentPadding.PaddingTop = UDim.new(0, 4)
contentPadding.PaddingBottom = UDim.new(0, 16)
contentPadding.PaddingLeft = UDim.new(0, 18)
contentPadding.PaddingRight = UDim.new(0, 18)
contentPadding.Parent = contentScroll

local contentLayout = Instance.new("UIListLayout")
contentLayout.FillDirection = Enum.FillDirection.Vertical
contentLayout.Padding = UDim.new(0, 10)
contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
contentLayout.Parent = contentScroll

local function clearContentCards()
	for _, conn in contentConnections do
		conn:Disconnect()
	end
	table.clear(contentConnections)

	for _, child in contentScroll:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function renderUpgradesTab()
	local shards = currentProfile.SoulShards

	for index, upgradeDef in UpgradeConfig.UpgradeList do
		local level = currentProfile.Upgrades[upgradeDef.id] or 0
		local nextCost = UpgradeConfig.GetCost(upgradeDef.id, level)

		local card = Instance.new("Frame")
		card.Name = `UpgradeCard_{upgradeDef.id}`
		card.LayoutOrder = index
		card.Size = UDim2.new(1, 0, 0, 92)
		card.BackgroundColor3 = COLOR_SURFACE
		card.BorderSizePixel = 0
		card.Parent = contentScroll
		applyCorner(card, 8)
		applyStroke(card, COLOR_GOLD, 1, 0.55)

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "UpgradeName"
		nameLabel.Position = UDim2.new(0, 14, 0, 10)
		nameLabel.Size = UDim2.new(1, -240, 0, 22)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.Text = upgradeDef.name
		nameLabel.TextColor3 = COLOR_TEXT
		nameLabel.TextSize = 16
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = card

		local levelBadge = Instance.new("TextLabel")
		levelBadge.Name = "LevelBadge"
		levelBadge.Position = UDim2.new(1, -226, 0, 10)
		levelBadge.Size = UDim2.fromOffset(72, 22)
		levelBadge.BackgroundColor3 = COLOR_BG_MAIN
		levelBadge.BorderSizePixel = 0
		levelBadge.Font = Enum.Font.GothamBold
		levelBadge.Text = `Lv {level} / {upgradeDef.maxLevel}`
		levelBadge.TextColor3 = COLOR_GOLD
		levelBadge.TextSize = 12
		levelBadge.Parent = card
		applyCorner(levelBadge, 5)
		applyStroke(levelBadge, COLOR_GOLD, 1, 0.45)

		local descLabel = Instance.new("TextLabel")
		descLabel.Name = "Description"
		descLabel.Position = UDim2.new(0, 14, 0, 35)
		descLabel.Size = UDim2.new(1, -166, 0, 28)
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.Gotham
		descLabel.Text = upgradeDef.description
		descLabel.TextColor3 = COLOR_MUTED
		descLabel.TextSize = 12
		descLabel.TextWrapped = true
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.Parent = card

		local bonusLabel = Instance.new("TextLabel")
		bonusLabel.Name = "BonusLabel"
		bonusLabel.Position = UDim2.new(0, 14, 1, -24)
		bonusLabel.Size = UDim2.new(1, -166, 0, 18)
		bonusLabel.BackgroundTransparency = 1
		bonusLabel.Font = Enum.Font.GothamSemibold
		bonusLabel.Text = formatUpgradeBonus(upgradeDef.id, upgradeDef.unit, level)
		bonusLabel.TextColor3 = COLOR_GOLD
		bonusLabel.TextSize = 12
		bonusLabel.TextXAlignment = Enum.TextXAlignment.Left
		bonusLabel.Parent = card

		local buyButton = Instance.new("TextButton")
		buyButton.Name = "BuyButton"
		buyButton.AnchorPoint = Vector2.new(1, 0.5)
		buyButton.Position = UDim2.new(1, -14, 0.5, 0)
		buyButton.Size = UDim2.fromOffset(128, 42)
		buyButton.BorderSizePixel = 0
		buyButton.Font = Enum.Font.GothamBold
		buyButton.TextSize = 14
		buyButton.AutoButtonColor = true
		buyButton.Parent = card
		applyCorner(buyButton, 6)

		if not nextCost then
			buyButton.Text = "MAX"
			buyButton.Active = false
			buyButton.AutoButtonColor = false
			buyButton.BackgroundColor3 = COLOR_EQUIPPED_BG
			buyButton.TextColor3 = COLOR_GOLD
			applyStroke(buyButton, COLOR_GOLD, 1.2, 0.2)
		elseif shards >= nextCost then
			buyButton.Text = `BELI ({nextCost})`
			buyButton.Active = true
			buyButton.BackgroundColor3 = COLOR_BLOOD
			buyButton.TextColor3 = COLOR_TEXT
			applyStroke(buyButton, COLOR_GOLD, 1.2, 0.2)

			local clickConn = buyButton.MouseButton1Click:Connect(function()
				if not canTriggerAction() then
					return
				end
				Remotes.RequestBuyUpgrade:FireServer(upgradeDef.id)
			end)
			table.insert(contentConnections, clickConn)
		else
			buyButton.Text = `BELI ({nextCost})`
			buyButton.Active = false
			buyButton.AutoButtonColor = false
			buyButton.BackgroundColor3 = COLOR_DISABLED_BG
			buyButton.TextColor3 = COLOR_MUTED
			applyStroke(buyButton, COLOR_GOLD, 1, 0.7)
		end
	end
end

local function renderWeaponsTab()
	local shards = currentProfile.SoulShards

	for index, weaponDef in WeaponConfig.WeaponList do
		local isEquipped = currentProfile.EquippedWeapon == weaponDef.id
		local isUnlocked = currentProfile.UnlockedWeapons[weaponDef.id] == true
		local typeLabelText = formatWeaponTypeLabel(weaponDef.attackType)

		local card = Instance.new("Frame")
		card.Name = `WeaponCard_{weaponDef.id}`
		card.LayoutOrder = index
		card.Size = UDim2.new(1, 0, 0, 102)
		card.BackgroundColor3 = COLOR_SURFACE
		card.BorderSizePixel = 0
		card.Parent = contentScroll
		applyCorner(card, 8)
		applyStroke(card, COLOR_GOLD, if isEquipped then 1.6 else 1, if isEquipped then 0.2 else 0.55)

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "WeaponName"
		nameLabel.Position = UDim2.new(0, 14, 0, 10)
		nameLabel.Size = UDim2.new(1, -240, 0, 22)
		nameLabel.BackgroundTransparency = 1
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.Text = weaponDef.name
		nameLabel.TextColor3 = COLOR_TEXT
		nameLabel.TextSize = 16
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.Parent = card

		local typeBadge = Instance.new("TextLabel")
		typeBadge.Name = "TypeBadge"
		typeBadge.Position = UDim2.new(1, -226, 0, 10)
		typeBadge.Size = UDim2.fromOffset(72, 22)
		typeBadge.BackgroundColor3 = if weaponDef.attackType == "MeleeArc" then COLOR_BLOOD_DARK else COLOR_BG_MAIN
		typeBadge.BorderSizePixel = 0
		typeBadge.Font = Enum.Font.GothamBold
		typeBadge.Text = typeLabelText
		typeBadge.TextColor3 = COLOR_TEXT
		typeBadge.TextSize = 11
		typeBadge.Parent = card
		applyCorner(typeBadge, 5)
		applyStroke(typeBadge, COLOR_GOLD, 1, 0.45)

		local statsLabel = Instance.new("TextLabel")
		statsLabel.Name = "StatsLabel"
		statsLabel.Position = UDim2.new(0, 14, 0, 35)
		statsLabel.Size = UDim2.new(1, -166, 0, 18)
		statsLabel.BackgroundTransparency = 1
		statsLabel.Font = Enum.Font.GothamSemibold
		statsLabel.Text = `Damage: {weaponDef.damage}  •  Fire Rate: {weaponDef.fireRate}s  •  Range: {weaponDef.range}`
		statsLabel.TextColor3 = COLOR_GOLD
		statsLabel.TextSize = 12
		statsLabel.TextXAlignment = Enum.TextXAlignment.Left
		statsLabel.Parent = card

		local descLabel = Instance.new("TextLabel")
		descLabel.Name = "Description"
		descLabel.Position = UDim2.new(0, 14, 0, 56)
		descLabel.Size = UDim2.new(1, -166, 0, 36)
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.Gotham
		descLabel.Text = weaponDef.description
		descLabel.TextColor3 = COLOR_MUTED
		descLabel.TextSize = 12
		descLabel.TextWrapped = true
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.Parent = card

		local actionButton = Instance.new("TextButton")
		actionButton.Name = "ActionButton"
		actionButton.AnchorPoint = Vector2.new(1, 0.5)
		actionButton.Position = UDim2.new(1, -14, 0.5, 0)
		actionButton.Size = UDim2.fromOffset(128, 42)
		actionButton.BorderSizePixel = 0
		actionButton.Font = Enum.Font.GothamBold
		actionButton.TextSize = 14
		actionButton.AutoButtonColor = true
		actionButton.Parent = card
		applyCorner(actionButton, 6)

		if isEquipped then
			actionButton.Text = "EQUIPPED"
			actionButton.Active = false
			actionButton.AutoButtonColor = false
			actionButton.BackgroundColor3 = COLOR_EQUIPPED_BG
			actionButton.TextColor3 = COLOR_GOLD
			applyStroke(actionButton, COLOR_GOLD, 1.3, 0.15)
		elseif isUnlocked then
			actionButton.Text = "EQUIP"
			actionButton.Active = true
			actionButton.BackgroundColor3 = COLOR_BLOOD
			actionButton.TextColor3 = COLOR_TEXT
			applyStroke(actionButton, COLOR_GOLD, 1.2, 0.2)

			local clickConn = actionButton.MouseButton1Click:Connect(function()
				if not canTriggerAction() then
					return
				end
				Remotes.RequestEquipWeapon:FireServer(weaponDef.id)
			end)
			table.insert(contentConnections, clickConn)
		else
			local cost = weaponDef.unlockCost
			actionButton.Text = `UNLOCK ({cost})`
			if shards >= cost then
				actionButton.Active = true
				actionButton.BackgroundColor3 = COLOR_BLOOD
				actionButton.TextColor3 = COLOR_TEXT
				applyStroke(actionButton, COLOR_GOLD, 1.2, 0.2)

				local clickConn = actionButton.MouseButton1Click:Connect(function()
					if not canTriggerAction() then
						return
					end
					Remotes.RequestUnlockWeapon:FireServer(weaponDef.id)
				end)
				table.insert(contentConnections, clickConn)
			else
				actionButton.Active = false
				actionButton.AutoButtonColor = false
				actionButton.BackgroundColor3 = COLOR_DISABLED_BG
				actionButton.TextColor3 = COLOR_MUTED
				applyStroke(actionButton, COLOR_GOLD, 1, 0.7)
			end
		end
	end
end

local function renderSkinsTab()
	local placeholderCard = Instance.new("Frame")
	placeholderCard.Name = "SkinsPlaceholder"
	placeholderCard.LayoutOrder = 1
	placeholderCard.Size = UDim2.new(1, 0, 0, 230)
	placeholderCard.BackgroundColor3 = COLOR_SURFACE
	placeholderCard.BorderSizePixel = 0
	placeholderCard.Parent = contentScroll
	applyCorner(placeholderCard, 10)
	applyStroke(placeholderCard, COLOR_GOLD, 1.2, 0.45)

	local heading = Instance.new("TextLabel")
	heading.Name = "Heading"
	heading.AnchorPoint = Vector2.new(0.5, 0)
	heading.Position = UDim2.new(0.5, 0, 0, 42)
	heading.Size = UDim2.new(1, -40, 0, 34)
	heading.BackgroundTransparency = 1
	heading.Font = Enum.Font.Merriweather
	heading.Text = "WEAPON SKINS"
	heading.TextColor3 = COLOR_TEXT
	heading.TextSize = 24
	heading.Parent = placeholderCard

	local badge = Instance.new("TextLabel")
	badge.Name = "ComingSoonBadge"
	badge.AnchorPoint = Vector2.new(0.5, 0)
	badge.Position = UDim2.new(0.5, 0, 0, 88)
	badge.Size = UDim2.fromOffset(156, 32)
	badge.BackgroundColor3 = COLOR_EQUIPPED_BG
	badge.BorderSizePixel = 0
	badge.Font = Enum.Font.GothamBold
	badge.Text = "COMING SOON"
	badge.TextColor3 = COLOR_GOLD
	badge.TextSize = 13
	badge.Parent = placeholderCard
	applyCorner(badge, 6)
	applyStroke(badge, COLOR_GOLD, 1.3, 0.2)

	local desc = Instance.new("TextLabel")
	desc.Name = "PlaceholderDesc"
	desc.AnchorPoint = Vector2.new(0.5, 0)
	desc.Position = UDim2.new(0.5, 0, 0, 138)
	desc.Size = UDim2.new(0.82, 0, 0, 56)
	desc.BackgroundTransparency = 1
	desc.Font = Enum.Font.Gotham
	desc.Text = "Koleksi skin senjata eksklusif untuk Runic Lantern, Blood Scythe, dan arsenal lainnya akan hadir di update mendatang."
	desc.TextColor3 = COLOR_MUTED
	desc.TextSize = 13
	desc.TextWrapped = true
	desc.Parent = placeholderCard
end

local tabButtons: { [ShopTabId]: TabButtonWidgets } = {}

local function getTabConfig(tabId: ShopTabId): TabConfig
	for _, cfg in TAB_CONFIGS do
		if cfg.id == tabId then
			return cfg
		end
	end
	return TAB_CONFIGS[1]
end

local function updateSidebarHighlight()
	for _, cfg in TAB_CONFIGS do
		local widgets = tabButtons[cfg.id]
		if not widgets then
			continue
		end

		local isActive = (cfg.id == activeTabId)
		widgets.accentBar.Visible = isActive
		widgets.button.BackgroundColor3 = if isActive then COLOR_SURFACE else COLOR_BG_MAIN
		widgets.button.BackgroundTransparency = if isActive then 0 else 0.35
		widgets.label.TextColor3 = if isActive then COLOR_GOLD else COLOR_TEXT
		widgets.label.Font = if isActive then Enum.Font.GothamBold else Enum.Font.GothamMedium
	end
end

local function renderActiveTab()
	shardsBalanceLabel.Text = `Soul Shards: {currentProfile.SoulShards}`

	local cfg = getTabConfig(activeTabId)
	sectionTitleLabel.Text = cfg.headerTitle
	sectionSubtitleLabel.Text = cfg.headerSubtitle

	updateSidebarHighlight()
	clearContentCards()

	if activeTabId == "Upgrades" then
		renderUpgradesTab()
	elseif activeTabId == "Weapons" then
		renderWeaponsTab()
	elseif activeTabId == "Skins" then
		renderSkinsTab()
	end
end

local function selectTab(tabId: ShopTabId)
	activeTabId = tabId
	contentScroll.CanvasPosition = Vector2.new(0, 0)
	renderActiveTab()
end

-- Bangun Tombol Tab Sidebar dari TAB_CONFIGS
for index, cfg in TAB_CONFIGS do
	local tabBtn = Instance.new("TextButton")
	tabBtn.Name = `Tab_{cfg.id}`
	tabBtn.LayoutOrder = index
	tabBtn.Size = UDim2.new(1, 0, 0, 44)
	tabBtn.BackgroundColor3 = COLOR_BG_MAIN
	tabBtn.BackgroundTransparency = 0.35
	tabBtn.BorderSizePixel = 0
	tabBtn.Text = ""
	tabBtn.AutoButtonColor = false
	tabBtn.Parent = sidebarFrame
	applyCorner(tabBtn, 7)

	local accentBar = Instance.new("Frame")
	accentBar.Name = "ActiveAccent"
	accentBar.Position = UDim2.new(0, 0, 0.14, 0)
	accentBar.Size = UDim2.new(0, 4, 0.72, 0)
	accentBar.BackgroundColor3 = COLOR_GOLD
	accentBar.BorderSizePixel = 0
	accentBar.Visible = false
	accentBar.Parent = tabBtn
	applyCorner(accentBar, 2)

	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "TabLabel"
	textLabel.Position = UDim2.new(0, 14, 0, 0)
	textLabel.Size = UDim2.new(1, -20, 1, 0)
	textLabel.BackgroundTransparency = 1
	textLabel.Font = Enum.Font.GothamMedium
	textLabel.Text = cfg.label
	textLabel.TextColor3 = COLOR_TEXT
	textLabel.TextSize = 14
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	textLabel.TextTruncate = Enum.TextTruncate.AtEnd
	textLabel.Parent = tabBtn

	tabBtn.MouseEnter:Connect(function()
		if activeTabId ~= cfg.id then
			tabBtn.BackgroundColor3 = COLOR_SURFACE_HOVER
			tabBtn.BackgroundTransparency = 0.15
		end
	end)

	tabBtn.MouseLeave:Connect(function()
		if activeTabId ~= cfg.id then
			tabBtn.BackgroundColor3 = COLOR_BG_MAIN
			tabBtn.BackgroundTransparency = 0.35
		end
	end)

	tabBtn.MouseButton1Click:Connect(function()
		if activeTabId ~= cfg.id then
			selectTab(cfg.id)
		end
	end)

	tabButtons[cfg.id] = {
		button = tabBtn,
		accentBar = accentBar,
		label = textLabel,
	}
end

-- Buka / Tutup Modal Sanctum Shop
openShopButton.MouseButton1Click:Connect(function()
	if not isLobbyWait then
		return
	end

	if modalBackdrop.Visible then
		modalBackdrop.Visible = false
	else
		-- Default tab saat toko dibuka dari tertutup adalah Permanent Upgrade
		activeTabId = "Upgrades"
		contentScroll.CanvasPosition = Vector2.new(0, 0)
		renderActiveTab()
		modalBackdrop.Visible = true
	end
end)

closeButton.MouseButton1Click:Connect(function()
	modalBackdrop.Visible = false
end)

-- Sinkronisasi profil dari server TANPA mereset tab yang sedang dibuka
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
	renderActiveTab()
end)

-- Tutup & sembunyikan tombol toko otomatis jika state keluar dari LOBBY_WAIT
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

renderActiveTab()
