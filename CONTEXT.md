# CONTEXT.md — Ashbound Sanctum (Project Handoff & State)

## 1. Status Terkini
- **Milestone Aktif:** `v0.5a` selesai (Fix arah hadap monster via `AlignOrientation` + `facingOffsetDeg`, pencahayaan **Moonlit Gothic** + auto-lighting prop `GothicPillar`/`ArcaneAltar`, rebalance 5 wave & musuh lama, serta musuh baru ranged `RuneCultist` & mini-boss `SanctumWarden` dengan VFX/camera shake). Selanjutnya: `v0.5b` (model 3D senjata & animasi prosedural karakter).
- **Workflow:** Solo dev (vibe coding). Planner di chat, eksekutor kode di AGY CLI, sinkronisasi via Rojo (`default.project.json` dengan `$ignoreUnknownInstances: true`), aset 3D/map di Roblox Studio + Blender Portable.
- **Konsep Game:** Dark Gothic Arcane Arena Wave Roguelite (kiting, Dash, 5 Wave, pilih 1 dari 3 kartu buff tiap wave, mata uang permanen `SoulShards`).

## 2. Roadmap Pengembangan
- [x] **v0.1 (MVP):** Core loop 5 wave, auto-cast `RunicLantern`, 2 musuh greybox, 6 kartu buff, Dash, HUD & Buff UI.
- [x] **v0.2 (Jalur A — Selesai):**
  - [x] `v0.2a`: Sistem upgrade permanen (`SoulShards`), penyimpanan unlock/equip senjata di DataStore, dan UI Sanctum Shop (khusus `LOBBY_WAIT`).
  - [x] `v0.2b`: Senjata melee pertama **Blood Scythe** (`attackType = "MeleeArc"`, Cone/Arc check di Server, sinergi 6 buff + VFX tebasan sabit merah `"MeleeSlash"`).
  - [x] `v0.2c`: Refactor UI `Sanctum Shop` menjadi panel persegi panjang dengan menu kategori (Permanent Upgrade, Senjata, dan slot siap ekspansi untuk Skin Senjata).
- [x] **v0.3 (Jalur C — Selesai):** Game feel / Juice (`SoundConfig.luau` plug-and-play SFX, Hit Flash `Highlight`, Floating Damage & Heal Numbers berwarna per tipe, Trauma Camera Shake, Player Damage Vignette, & EnemyDeath Burst di `JuiceClient.client.luau`).
- [x] **v0.4 (Jalur B — Selesai):**
  - [x] `v0.4a`: Atmosfer pencahayaan Dark Gothic otomatis (`AtmosphereSetup.luau`), polesan non-destruktif arena greybox, dan auto-rig/weld model `.glb` multi-mesh di `EnemySpawner.luau`.
  - [x] `v0.4b`: Impor aset low-poly Dark Gothic dari Blender (`.glb`) ke `ServerStorage.EnemyTemplates` & prop arena (`ArcaneAltar`, `GothicPillar`, dll.).
- [ ] **v0.5 (Polish Gameplay, Visual & Variasi Musuh — Sedang Dikerjakan):**
  - [x] `v0.5a`: Fix arah hadap monster (`AlignOrientation` + `facingOffsetDeg`), tuning pencahayaan **Moonlit Gothic** + auto-lighting prop arena (`GothicPillar`, `ArcaneAltar`), rebalance 5 wave & stat musuh, serta tambah musuh ranged `RuneCultist` (proyektil raycasted terhadap pilar/dinding) & mini-boss `SanctumWarden` (AoE slam ber-telegraph 0.9s + VFX + camera shake).
  - [ ] `v0.5b`: Model 3D senjata di karakter & animasi prosedural karakter.

## 3. Arsitektur File & API Publik Saat Ini (`v0.5a`)

### `src/shared/` (`ReplicatedStorage.Shared`)
- `WeaponConfig.luau`: Tipe `AttackType ("Projectile" | "MeleeArc")`, `WeaponDef` (`unlockCost`, `description`, `arcAngle?`), `WeaponList`, `Weapons`. Berisi `RunicLantern` (`unlockCost = 0`) & `BloodScythe` (`MeleeArc`, `unlockCost = 80`, `damage = 28`, `range = 14`, `arcAngle = 110`).
- `UpgradeConfig.luau`: 3 upgrade permanen maks Lv 5 (`Vitality` +20 Max HP, `ArcaneMight` +15% Base Damage, `Swiftness` +1.5 WalkSpeed) + helper `Get`, `GetCost`, `GetBonus`.
- `EnemyConfig.luau`: Tipe `EnemyBehaviorType ("MeleeChase" | "RangedKite" | "Boss")` & `EnemyDef` dengan `facingOffsetDeg` (default `180` untuk konvensi glTF `-Y` -> `+Z` ke Roblox `-Z`), `behaviorType`, serta parameter opsional ranged/boss (`preferredRange`, `projectileDamage`, `projectileSpeed`, `fireCooldown`, `slamCooldown`, `slamRadius`, `slamDamage`, `scaleMultiplier`). Berisi 4 musuh: `HollowThrall` (60 HP, speed 11.5, 14 dmg, 6 shards), `AshWraith` (35 HP, speed 19, 18 dmg, 12 shards), `RuneCultist` (45 HP, speed 10, ranged 34 studs, 16 proj dmg, 15 shards), dan `SanctumWarden` (Boss 380 HP, speed 12.5, scale 1.8x, AoE slam 28 dmg radius 15 tiap 5.5s, 45 shards).
- `WaveConfig.luau`: Progresi 5 Wave yang direbalance (`TotalWaves = 5`): Wave 1 (7 Thrall), Wave 2 (8 Thrall, 4 Wraith), Wave 3 (8 Thrall, 5 Wraith, 3 Cultist), Wave 4 (10 Thrall, 7 Wraith, 5 Cultist), Wave 5 Boss Wave (1 `SanctumWarden`, 8 Thrall, 6 Wraith, 4 Cultist, bonus clear +75 shards).
- `BuffConfig.luau`: 6 kartu buff (`ChainSigil`, `CrimsonNova`, `TwinCast`, `PhantomStep`, `SoulSiphon`, `FrenzyChant`).
- `SoundConfig.luau`: 11 slot SFX plug-and-play berstatus `table.freeze` (`ProjectileCast`, `MeleeSlash`, `Hit`, `EnemyDeath`, `CrimsonNova`, `ChainSigil`, `Dash`, `Heal`, `PlayerHit`, `BuffSelect`, `ShopBuy`) dengan `id = ""` aman + helper `Get`.
- `Remotes.luau`: 11 `RemoteEvent` di `ReplicatedStorage.Remotes` (`StartRun`, `RequestDash`, `SelectBuff`, `OfferBuffs`, `WaveStateChanged`, `RunEnded`, `VfxEvent`, `RequestBuyUpgrade`, `RequestUnlockWeapon`, `RequestEquipWeapon`, `ProfileUpdated`).

### `src/server/` (`ServerScriptService.Server`)
- `ServerMain.server.luau`: Entry point inisialisasi urutan `Remotes` -> `AtmosphereSetup` -> `PlayerData` -> `EnemySpawner` -> `CombatServer` -> `RoundManager`.
- `AtmosphereSetup.luau`: Konfigurasi `Lighting` bernuansa **Moonlit Gothic** (`ClockTime = 0.8`, `Brightness = 2.1`, `Atmosphere`, `BloomEffect`, `ColorCorrectionEffect`), polesan non-destruktif arena greybox (`lantai-kotak` Cobblestone, `Walls` Slate, sembunyikan `SpawnPoints`, `PointLight` pada `PlayerSpawn`), serta **Auto-Lighting Prop Arena** idempoten (`"AutoPropLight"`) pada `Workspace.Arena.Props` untuk prop yang mengandung `"GothicPillar"` dan `"ArcaneAltar"`. Publik: `Init`.
- `PlayerData.luau`: DataStore `"AshboundSanctum_v1"` (key `"User_" .. UserId`), profil `{ SoulShards, Upgrades, UnlockedWeapons, EquippedWeapon }` dengan merge aman untuk data lama v0.1, `leaderstats.SoulShards`, `pcall` fallback aman (`isLoaded`), dan broadcast `ProfileUpdated`. Publik: `Init`, `GetProfile`, `GetShards`, `AddShards`, `SpendShards`, `BuyUpgrade`, `UnlockWeapon`, `EquipWeapon`, `GetUpgradeLevel`, `GetEquippedWeaponId`, `SavePlayer`.
- `EnemySpawner.luau`: Mendukung template Blender `.glb` multi-mesh dari `ServerStorage.EnemyTemplates` (auto-rig `HumanoidRootPart` + `WeldConstraint` + `Humanoid`) dan fallback placeholder kubus (termasuk `scaleMultiplier` & BillboardGui emas `"[BOSS] Sanctum Warden"` untuk Boss). Menggunakan `Attachment` + `AlignOrientation` (`OneAttachment`, `MaxTorque = 100000`, `Responsiveness = 18`) agar semua musuh selalu menghadap pemain dengan offset `facingOffsetDeg`. Mendukung 3 AI: `MeleeChase`, `RangedKite` (`RuneCultist`: jaga jarak `preferredRange`, mundur pelan `< 14` studs, tembak proyektil server-authoritative di `Heartbeat` yang cek raycast terhadap `Arena.Props` & `Arena.Walls`), dan `Boss` (`SanctumWarden`: AoE slam setiap `slamCooldown` saat jarak `<= 22` studs dengan telegraph `0.9s` dan hormati `IsInvulnerable`). `ClearAllEnemies()` membersihkan semua musuh, proyektil musuh aktif, dan timer slam boss tanpa sisa. Publik: `Init`, `SpawnEnemy`, `GetActiveEnemies`, `GetActiveEnemyCount`, `ClearAllEnemies`, `SetOnEnemyDied`.
- `CombatServer.luau`: Auto-cast via Heartbeat mendukung `"Projectile"` (`RunicLantern`) dan `"MeleeArc"` (`BloodScythe` dengan server-authoritative cone/arc check `110°` + point-blank `<= 3.5` studs, arah sweep bolak-balik `1/-1`, follow-up slash `TwinCast` `0.14s` 70% dmg, dan 1x pantulan `ChainSigil` per ayunan), membaca `ArcaneMight` & `GetEquippedWeaponId` dari `PlayerData`, dukung 6 buff penuh, validasi Dash 2.5s + kebal 0.25s, dan hook `SetOnEnemyDiedHook`. Publik: `Init`, `SetCombatEnabled`, `AddBuff`, `ResetPlayerCombatState`, `GetPlayerBuffs`, `SetOnEnemyDiedHook`.
- `RoundManager.luau`: State machine (`"LOBBY_WAIT" | "WAVE_ACTIVE" | "BUFF_SELECT" | "ROUND_END"`) dengan `runId` unik, anti-spoof validasi buff, teleport ke `PlayerSpawn`, terapkan bonus permanen `Vitality` & `Swiftness` saat `StartRun` (dan saat beli di lobi), serta handler transaksi toko (`RequestBuyUpgrade`, `RequestUnlockWeapon`, `RequestEquipWeapon`) khusus saat `"LOBBY_WAIT"`. Publik: `Init`, `GetState`.

### `src/client/` (`StarterPlayer.StarterPlayerScripts.Client`)
- `MovementClient.client.luau`: Dash via `LeftShift` / `Q` (`LinearVelocity` mode Plane, ~65 studs/s selama 0.2s).
- `VfxClient.client.luau`: Efek lokal di `Workspace.ClientVfx` (`Projectile`, `Hit`, `ChainSigil`, `CrimsonNova`, `Dash`, `FireZone`, `MeleeSlash`, `EnemyProjectile` bola neon merah-magenta dengan raycast ringan terhadap pilar/dinding, `BossSlamTelegraph` cincin peringatan merah mengisi 0.9s di lantai, dan `BossSlamImpact` gelombang kejut merah-emas).
- `HUDClient.client.luau`: `AshboundHUD` tema Dark Gothic (`#141218`, `#C9A45C`, `#A8242B`, `#F2EDE4`).
- `BuffUIClient.client.luau`: `AshboundBuffUI` popup 3 kartu buff + countdown 15 detik.
- `ShopUIClient.client.luau`: `AshboundShopUI` tombol `SANCTUM SHOP` kanan bawah (khusus `LOBBY_WAIT`) + panel modal persegi panjang terpusat (`0.68 x 0.65`, `MinSize 520x360`, `MaxSize 860x540`) dengan layout 2 kolom: sidebar kategori (`Permanent Upgrade`, `Senjata`, `Skins` Coming Soon) berbasis tabel konfigurasi tab + konten kanan `ScrollingFrame`, sinkron `ProfileUpdated` tanpa reset tab aktif, dan debounce klik.
- `JuiceClient.client.luau`: `AshboundJuiceUI` + sistem umpan balik client-side (`SHAKE_ENABLED`, `FLASH_ENABLED`, `SFX_ENABLED`): Enemy Hit Flash (`Highlight` reuse), Floating Damage/Heal Numbers (`Projectile`/`Melee`/`Chain`/`Nova`/`Fire`/`Heal`), Trauma Camera Shake via `Humanoid.CameraOffset` (termasuk `+0.5` saat `BossSlamImpact`), Player Damage Vignette, EnemyDeath Shard Burst, dan Plug-and-Play Audio via `SoundConfig`.

## 4. Kontrak Hierarki Roblox Studio
- `Workspace.Arena.lantai-kotak` (Part, Anchored)
- `Workspace.Arena.PlayerSpawn` (Satu-satunya `SpawnLocation` di map)
- `Workspace.Arena.Walls` (Folder 4 Part dinding — dipakai juga sebagai halangan raycast proyektil musuh)
- `Workspace.Arena.Props` (Folder prop arena opsional berisi model/part `GothicPillar`, `ArcaneAltar`, dll. — dipakai untuk auto-lighting & cover raycast proyektil musuh)
- `Workspace.Arena.SpawnPoints` (Folder berisi `SP1`–`SP4` bertipe `Part` biasa, BUKAN `SpawnLocation`)
- `Workspace.Arena.ActiveEnemies` (Otomatis dibuat skrip)
- `ServerStorage.EnemyTemplates` (Folder opsional berisi template `.glb` untuk `HollowThrall`, `AshWraith`, `RuneCultist`, `SanctumWarden`)

## 5. Aturan Keras untuk Planner & AGY CLI
1. Semua kode memakai `--!strict`, Luau modern (`task.wait`/`task.spawn`/`task.delay`), dan bersih dari memory leak.
2. Wajib **Server-Authoritative** dan **Data-Driven** (angka balancing di `src/shared/`).
3. Kerjakan bertahap (satu sub-fase per prompt) dan perbarui file `CONTEXT.md` ini tiap selesai 1 milestone.