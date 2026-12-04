--!strict

export type AttackType = "Projectile" | "MeleeArc"

export type WeaponDef = {
	id: string,
	name: string,
	description: string,
	attackType: AttackType,
	damage: number,
	fireRate: number,
	range: number,
	projectileSpeed: number,
	unlockCost: number,
	arcAngle: number?,
}

local WeaponList: { WeaponDef } = {
	{
		id = "RunicLantern",
		name = "Runic Lantern",
		description = "Lentera sihir yang menembakkan proyektil arcane otomatis ke musuh terdekat.",
		attackType = "Projectile",
		damage = 15,
		fireRate = 0.8,
		range = 45,
		projectileSpeed = 65,
		unlockCost = 0,
	},
	{
		id = "BloodScythe",
		name = "Blood Scythe",
		description = "Tebasan sabit busur lebar yang menghantam semua musuh di depanmu.",
		attackType = "MeleeArc",
		damage = 28,
		fireRate = 0.75,
		range = 14,
		projectileSpeed = 0,
		unlockCost = 80,
		arcAngle = 110,
	},
}

local Weapons: { [string]: WeaponDef } = {}

for _, weaponDef in WeaponList do
	table.freeze(weaponDef)
	Weapons[weaponDef.id] = weaponDef
end
table.freeze(WeaponList)
table.freeze(Weapons)

local WeaponConfig = {}
WeaponConfig.DefaultWeaponId = "RunicLantern"
WeaponConfig.Weapons = Weapons
WeaponConfig.WeaponList = WeaponList

function WeaponConfig.Get(weaponId: string): WeaponDef?
	return Weapons[weaponId]
end

table.freeze(WeaponConfig)

return WeaponConfig
