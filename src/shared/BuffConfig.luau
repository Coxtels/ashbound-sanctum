--!strict

export type BuffParams = { [string]: number }

export type BuffDef = {
	id: string,
	name: string,
	description: string,
	maxStacks: number,
	params: BuffParams,
}

local BuffList: { BuffDef } = {
	{
		id = "ChainSigil",
		name = "Chain Sigil",
		description = "Proyektil memantul ke 1 musuh terdekat lain dalam radius 14 studs (70% damage).",
		maxStacks = 3,
		params = {
			bounceCount = 1,
			bounceRadius = 14,
			damageMultiplier = 0.7,
		},
	},
	{
		id = "CrimsonNova",
		name = "Crimson Nova",
		description = "Musuh yang mati meledak, memberi 18 damage area dalam radius 10 studs.",
		maxStacks = 3,
		params = {
			damage = 18,
			radius = 10,
		},
	},
	{
		id = "TwinCast",
		name = "Twin Cast",
		description = "Menembakkan +1 proyektil tambahan dengan sudut sebar 15 derajat.",
		maxStacks = 3,
		params = {
			extraProjectiles = 1,
			spreadAngleDegrees = 15,
		},
	},
	{
		id = "PhantomStep",
		name = "Phantom Step",
		description = "Saat Dash, meninggalkan zona api selama 3 detik yang memberi 10 damage/detik ke musuh yang menginjaknya.",
		maxStacks = 3,
		params = {
			duration = 3,
			damagePerSecond = 10,
			zoneRadius = 6,
		},
	},
	{
		id = "SoulSiphon",
		name = "Soul Siphon",
		description = "Setiap 5 kill memulihkan 15 HP pemain (tidak melebihi MaxHealth).",
		maxStacks = 3,
		params = {
			killsRequired = 5,
			healAmount = 15,
		},
	},
	{
		id = "FrenzyChant",
		name = "Frenzy Chant",
		description = "Mengurangi jeda tembak (fireRate) sebesar 25%.",
		maxStacks = 3,
		params = {
			fireRateReduction = 0.25,
		},
	},
}

local Buffs: { [string]: BuffDef } = {}

for _, buffDef in BuffList do
	table.freeze(buffDef.params)
	table.freeze(buffDef)
	Buffs[buffDef.id] = buffDef
end
table.freeze(BuffList)
table.freeze(Buffs)

local BuffConfig = {}
BuffConfig.Buffs = Buffs
BuffConfig.BuffList = BuffList

function BuffConfig.Get(buffId: string): BuffDef?
	return Buffs[buffId]
end

table.freeze(BuffConfig)

return BuffConfig
