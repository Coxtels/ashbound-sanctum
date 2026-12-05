--!strict

export type WaveEnemyEntry = {
	enemyId: string,
	count: number,
}

export type WaveDef = {
	waveNumber: number,
	spawnInterval: number,
	clearBonusShards: number,
	enemies: { WaveEnemyEntry },
}

local Waves: { WaveDef } = {
	{
		waveNumber = 1,
		spawnInterval = 1.2,
		clearBonusShards = 0,
		enemies = {
			{ enemyId = "HollowThrall", count = 7 },
		},
	},
	{
		waveNumber = 2,
		spawnInterval = 1.05,
		clearBonusShards = 0,
		enemies = {
			{ enemyId = "HollowThrall", count = 8 },
			{ enemyId = "AshWraith", count = 4 },
		},
	},
	{
		waveNumber = 3,
		spawnInterval = 0.95,
		clearBonusShards = 0,
		enemies = {
			{ enemyId = "HollowThrall", count = 8 },
			{ enemyId = "AshWraith", count = 5 },
			{ enemyId = "RuneCultist", count = 3 },
		},
	},
	{
		waveNumber = 4,
		spawnInterval = 0.85,
		clearBonusShards = 0,
		enemies = {
			{ enemyId = "HollowThrall", count = 10 },
			{ enemyId = "AshWraith", count = 7 },
			{ enemyId = "RuneCultist", count = 5 },
		},
	},
	{
		waveNumber = 5,
		spawnInterval = 0.8,
		clearBonusShards = 75,
		enemies = {
			{ enemyId = "SanctumWarden", count = 1 },
			{ enemyId = "HollowThrall", count = 8 },
			{ enemyId = "AshWraith", count = 6 },
			{ enemyId = "RuneCultist", count = 4 },
		},
	},
}

for _, waveDef in Waves do
	for _, entry in waveDef.enemies do
		table.freeze(entry)
	end
	table.freeze(waveDef.enemies)
	table.freeze(waveDef)
end
table.freeze(Waves)

local WaveConfig = {}
WaveConfig.Waves = Waves
WaveConfig.TotalWaves = #Waves

function WaveConfig.GetWave(waveNumber: number): WaveDef?
	return Waves[waveNumber]
end

function WaveConfig.GetTotalEnemyCount(waveDef: WaveDef): number
	local total = 0
	for _, entry in waveDef.enemies do
		total += entry.count
	end
	return total
end

table.freeze(WaveConfig)

return WaveConfig
