--!strict

export type SoundDef = {
	id: string,
	volume: number,
	pitchMin: number,
	pitchMax: number,
}

-- Isi field `id` dengan format "rbxassetid://<AssetId>" dari Roblox Toolbox.
-- Selama `id == ""`, JuiceClient akan melewatinya secara diam-diam tanpa error.
local Sounds: { [string]: SoundDef } = {
	-- Suara letupan/tembakan bola sihir ringan saat RunicLantern menembak
	ProjectileCast = {
		id = "",
		volume = 0.45,
		pitchMin = 0.94,
		pitchMax = 1.08,
	},
	-- Suara ayunan sabit tajam / whoosh berat untuk BloodScythe
	MeleeSlash = {
		id = "",
		volume = 0.6,
		pitchMin = 0.9,
		pitchMax = 1.1,
	},
	-- Suara hantaman / impact singkat saat proyektil atau tebasan mengenai musuh
	Hit = {
		id = "",
		volume = 0.5,
		pitchMin = 0.92,
		pitchMax = 1.12,
	},
	-- Suara pecahan/lenyap bernuansa gothic saat musuh tumbang
	EnemyDeath = {
		id = "",
		volume = 0.6,
		pitchMin = 0.88,
		pitchMax = 1.06,
	},
	-- Suara ledakan energi merah bergema untuk buff CrimsonNova
	CrimsonNova = {
		id = "",
		volume = 0.75,
		pitchMin = 0.9,
		pitchMax = 1.05,
	},
	-- Suara sambaran petir arcane cepat untuk pantulan ChainSigil
	ChainSigil = {
		id = "",
		volume = 0.55,
		pitchMin = 0.98,
		pitchMax = 1.16,
	},
	-- Suara hembusan angin/bayangan singkat saat pemain melakukan Dash
	Dash = {
		id = "",
		volume = 0.55,
		pitchMin = 0.95,
		pitchMax = 1.1,
	},
	-- Suara chime lembut / pemulihan energi saat SoulSiphon memulihkan HP
	Heal = {
		id = "",
		volume = 0.6,
		pitchMin = 0.96,
		pitchMax = 1.06,
	},
	-- Suara dentuman/luka berat saat pemain terkena serangan musuh
	PlayerHit = {
		id = "",
		volume = 0.7,
		pitchMin = 0.9,
		pitchMax = 1.04,
	},
	-- Suara konfirmasi magis saat memilih kartu Arcane Boon
	BuffSelect = {
		id = "",
		volume = 0.65,
		pitchMin = 0.98,
		pitchMax = 1.04,
	},
	-- Suara koin/segel tempa saat membeli upgrade atau senjata di Sanctum Shop
	ShopBuy = {
		id = "",
		volume = 0.65,
		pitchMin = 0.96,
		pitchMax = 1.05,
	},
}

for _, soundDef in Sounds do
	table.freeze(soundDef)
end
table.freeze(Sounds)

local SoundConfig = {}
SoundConfig.Sounds = Sounds

function SoundConfig.Get(soundKey: string): SoundDef?
	return Sounds[soundKey]
end

table.freeze(SoundConfig)

return SoundConfig
