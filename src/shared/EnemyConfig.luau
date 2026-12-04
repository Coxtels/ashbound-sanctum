--!strict

export type EnemyDef = {
	id: string,
	name: string,
	maxHealth: number,
	walkSpeed: number,
	contactDamage: number,
	attackCooldown: number,
	rewardShards: number,
	placeholderColor: Color3,
}

local Enemies: { [string]: EnemyDef } = {
	HollowThrall = {
		id = "HollowThrall",
		name = "Hollow Thrall",
		maxHealth = 45,
		walkSpeed = 9,
		contactDamage = 10,
		attackCooldown = 1.0,
		rewardShards = 5,
		placeholderColor = Color3.fromRGB(75, 75, 80),
	},
	AshWraith = {
		id = "AshWraith",
		name = "Ash Wraith",
		maxHealth = 25,
		walkSpeed = 17,
		contactDamage = 15,
		attackCooldown = 0.8,
		rewardShards = 10,
		placeholderColor = Color3.fromRGB(130, 25, 30),
	},
}

for _, enemyDef in Enemies do
	table.freeze(enemyDef)
end
table.freeze(Enemies)

local EnemyConfig = {}
EnemyConfig.Enemies = Enemies

function EnemyConfig.Get(enemyId: string): EnemyDef?
	return Enemies[enemyId]
end

table.freeze(EnemyConfig)

return EnemyConfig
