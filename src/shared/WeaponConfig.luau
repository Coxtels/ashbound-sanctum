--!strict

export type AttackType = "Projectile" | "MeleeArc"

export type WeaponDef = {
	id: string,
	name: string,
	attackType: AttackType,
	damage: number,
	fireRate: number,
	range: number,
	projectileSpeed: number,
}

local Weapons: { [string]: WeaponDef } = {
	RunicLantern = {
		id = "RunicLantern",
		name = "Runic Lantern",
		attackType = "Projectile",
		damage = 15,
		fireRate = 0.8,
		range = 45,
		projectileSpeed = 65,
	},
}

for _, weaponDef in Weapons do
	table.freeze(weaponDef)
end
table.freeze(Weapons)

local WeaponConfig = {}
WeaponConfig.DefaultWeaponId = "RunicLantern"
WeaponConfig.Weapons = Weapons

function WeaponConfig.Get(weaponId: string): WeaponDef?
	return Weapons[weaponId]
end

table.freeze(WeaponConfig)

return WeaponConfig
