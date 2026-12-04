--!strict

export type UpgradeDef = {
	id: string,
	name: string,
	description: string,
	maxLevel: number,
	baseCost: number,
	costStep: number,
	bonusPerLevel: number,
	unit: string,
}

local UpgradeList: { UpgradeDef } = {
	{
		id = "Vitality",
		name = "Vitality",
		description = "Meningkatkan Max HP permanen (+20 Max HP per level).",
		maxLevel = 5,
		baseCost = 25,
		costStep = 25,
		bonusPerLevel = 20,
		unit = "Max HP",
	},
	{
		id = "ArcaneMight",
		name = "Arcane Might",
		description = "Meningkatkan Base Damage senjata permanen (+15% per level).",
		maxLevel = 5,
		baseCost = 30,
		costStep = 30,
		bonusPerLevel = 0.15,
		unit = "% Damage",
	},
	{
		id = "Swiftness",
		name = "Swiftness",
		description = "Meningkatkan kecepatan gerak permanen (+1.5 WalkSpeed per level).",
		maxLevel = 5,
		baseCost = 25,
		costStep = 25,
		bonusPerLevel = 1.5,
		unit = "WalkSpeed",
	},
}

local Upgrades: { [string]: UpgradeDef } = {}

for _, upgradeDef in UpgradeList do
	table.freeze(upgradeDef)
	Upgrades[upgradeDef.id] = upgradeDef
end
table.freeze(UpgradeList)
table.freeze(Upgrades)

local UpgradeConfig = {}
UpgradeConfig.Upgrades = Upgrades
UpgradeConfig.UpgradeList = UpgradeList

function UpgradeConfig.Get(upgradeId: string): UpgradeDef?
	return Upgrades[upgradeId]
end

function UpgradeConfig.GetCost(upgradeId: string, currentLevel: number): number?
	local upgradeDef = Upgrades[upgradeId]
	if not upgradeDef then
		return nil
	end

	local clampedLevel = math.max(0, math.floor(currentLevel))
	if clampedLevel >= upgradeDef.maxLevel then
		return nil
	end

	return upgradeDef.baseCost + (clampedLevel * upgradeDef.costStep)
end

function UpgradeConfig.GetBonus(upgradeId: string, level: number): number
	local upgradeDef = Upgrades[upgradeId]
	if not upgradeDef then
		return 0
	end

	local clampedLevel = math.clamp(math.floor(level), 0, upgradeDef.maxLevel)
	return clampedLevel * upgradeDef.bonusPerLevel
end

table.freeze(UpgradeConfig)

return UpgradeConfig
