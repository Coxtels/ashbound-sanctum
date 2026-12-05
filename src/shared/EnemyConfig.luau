--!strict

export type EnemyBehaviorType = "MeleeChase" | "RangedKite" | "Boss"

export type EnemyDef = {
	id: string,
	name: string,
	maxHealth: number,
	walkSpeed: number,
	contactDamage: number,
	attackCooldown: number,
	rewardShards: number,
	placeholderColor: Color3,
	-- Offset rotasi sumbu Y (derajat) untuk menyelaraskan arah depan model .glb.
	-- Default 180 sesuai konvensi ekspor Blender (-Y) -> glTF (+Z) ke arah depan Roblox (-Z).
	-- Jika model menghadap belakang atau samping saat playtest, cukup ubah ke 0, 180, 90, atau -90.
	facingOffsetDeg: number,
	behaviorType: EnemyBehaviorType,
	preferredRange: number?,
	projectileDamage: number?,
	projectileSpeed: number?,
	fireCooldown: number?,
	slamCooldown: number?,
	slamRadius: number?,
	slamDamage: number?,
	scaleMultiplier: number?,
}

local Enemies: { [string]: EnemyDef } = {
	HollowThrall = {
		id = "HollowThrall",
		name = "Hollow Thrall",
		maxHealth = 60,
		walkSpeed = 11.5,
		contactDamage = 14,
		attackCooldown = 0.9,
		rewardShards = 6,
		placeholderColor = Color3.fromRGB(75, 75, 80),
		facingOffsetDeg = 0,
		behaviorType = "MeleeChase",
	},
	AshWraith = {
		id = "AshWraith",
		name = "Ash Wraith",
		maxHealth = 35,
		walkSpeed = 19,
		contactDamage = 18,
		attackCooldown = 0.75,
		rewardShards = 12,
		placeholderColor = Color3.fromRGB(130, 25, 30),
		facingOffsetDeg = 0,
		behaviorType = "MeleeChase",
	},
	RuneCultist = {
		id = "RuneCultist",
		name = "Rune Cultist",
		maxHealth = 45,
		walkSpeed = 10,
		contactDamage = 10,
		attackCooldown = 1.0,
		rewardShards = 15,
		placeholderColor = Color3.fromRGB(115, 45, 165),
		facingOffsetDeg = 180,
		behaviorType = "RangedKite",
		preferredRange = 34,
		projectileDamage = 16,
		projectileSpeed = 32,
		fireCooldown = 2.4,
	},
	SanctumWarden = {
		id = "SanctumWarden",
		name = "Sanctum Warden",
		maxHealth = 380,
		walkSpeed = 12.5,
		contactDamage = 24,
		attackCooldown = 0.95,
		rewardShards = 45,
		placeholderColor = Color3.fromRGB(175, 125, 40),
		facingOffsetDeg = 180,
		behaviorType = "Boss",
		scaleMultiplier = 1.8,
		slamCooldown = 5.5,
		slamRadius = 15,
		slamDamage = 28,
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
