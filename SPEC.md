# SPEC.md — Ashbound Sanctum (MVP v0.1)

## 1. Gambaran Proyek
- **Judul Sementara:** Ashbound Sanctum
- **Genre:** Dark Gothic Arcane Arena Wave Roguelite
- **Workflow:** Partially Managed Rojo (seluruh kode Luau dikelola di `src/` via Rojo + Git; map, lighting, dan model 3D dikelola di Roblox Studio).
- **Target MVP v0.1:** 1 arena datar (greybox), 1 senjata sihir awal, 2 tipe musuh, 6 kartu buff (*Arcane Boons*), 5 wave, dan simpan mata uang permanen (`SoulShards`).

## 2. Batasan Ketat (OUT OF SCOPE untuk v0.1)
AGY CLI DILARANG membuat fitur berikut sebelum v0.1 stabil dan lulus playtest:
- Jangan membuat senjata melee (disiapkan di struktur data untuk v0.2, belum diimplementasi).
- Jangan membuat map lobi terpisah, toko upgrade permanen, sistem party/matchmaking, atau animasi rigging kompleks.
- Jangan membuat objek 3D permanen di `Workspace` lewat skrip jika sudah ada di Studio (gunakan kontrak hierarki di Bagian 4).

## 3. Aturan Arsitektur & Coding (Hard Rules)
1. **Server-Authoritative:** Seluruh perhitungan HP, damage, wave, spawn musuh, validasi pilihan kartu buff, dan `SoulShards` WAJIB berjalan di Server (`src/server`). Client (`src/client`) hanya mengirim input (`Dash`, `SelectBuff`, `StartRun`) dan menampilkan UI/VFX.
2. **Data-Driven:** Seluruh angka balancing (stat senjata, stat musuh, komposisi wave, nilai buff) WAJIB berada di `ModuleScript` dalam `src/shared/`.
3. **Siap Ekspansi Senjata (v0.2 Ready):** Struktur `WeaponConfig.luau` harus memiliki field `attackType` (`"Projectile"` untuk v0.1; disiapkan menerima `"MeleeArc"` di v0.2) agar penambahan melee nanti tidak merombak sistem wave dan buff.
4. **Standar Luau Modern:** Gunakan `--!strict`, gunakan `task.wait` / `task.spawn` / `task.delay` (dilarang memakai `wait()` atau `spawn()` lama), dan pastikan setiap `RBXScriptConnection` dibersihkan saat ronde reset atau pemain keluar.
5. **Satu Modul per Tugas:** Kerjakan hanya fase yang diminta pengguna; jangan mengubah file di luar fase aktif tanpa izin.

## 4. Struktur Folder Rojo & Kontrak Hierarki Studio

### Mapping Rojo (`src/`)
- `src/shared/` -> `ReplicatedStorage.Shared`
  - `WeaponConfig.luau` — Data senjata (`RunicLantern`, `BloodScythe` beserta `unlockCost`, `description`, dan `arcAngle`).
  - `UpgradeConfig.luau` — Data 3 upgrade permanen (`Vitality`, `ArcaneMight`, `Swiftness`, maks level 5) + helper `GetCost` & `GetBonus`.
  - `EnemyConfig.luau` — Data 2 tipe musuh (`HollowThrall`, `AshWraith`).
  - `WaveConfig.luau` — Daftar 5 wave (komposisi musuh & interval spawn).
  - `BuffConfig.luau` — Daftar 6 kartu *Arcane Boons*.
  - `SoundConfig.luau` — Daftar slot SFX plug-and-play (`SoundDef` dengan `id`, `volume`, `pitchMin`, `pitchMax`) + helper `Get`.
  - `Remotes.luau` — Pembuat & pengakses terpusat `RemoteEvent` di `ReplicatedStorage.Remotes` (termasuk remote toko & sinkronisasi profil `v0.2a`).
- `src/server/` -> `ServerScriptService.Server`
  - `ServerMain.server.luau` — Entry point server tunggal yang menginisialisasi `Remotes` dan seluruh modul server.
  - `PlayerData.luau` — ModuleScript `leaderstats` (`SoulShards`) + `DataStoreService` (wajib ada `pcall` fallback aman jika API Studio mati).
  - `EnemySpawner.luau` — ModuleScript spawner musuh dari titik spawn + AI kejar sederhana & contact damage menuju pemain terdekat.
  - `CombatServer.luau` — ModuleScript auto-cast proyektil & tebasan melee (`Projectile` + `MeleeArc`), validasi cooldown Dash, perhitungan damage (termasuk `ArcaneMight`) & sinergi 6 buff aktif.
  - `RoundManager.luau` — ModuleScript state machine ronde (`LOBBY_WAIT` -> `WAVE_ACTIVE` -> `BUFF_SELECT` -> `ROUND_END` / `VICTORY` / `GAME_OVER`).
- `src/client/` -> `StarterPlayer.StarterPlayerScripts.Client`
  - `MovementClient.client.luau` — Input tombol Dash (`LeftShift` atau `Q`) + dorongan dash lokal setelah konfirmasi server.
  - `VfxClient.client.luau` — Renderer VFX client-side untuk `VfxEvent` (`Projectile`, `Hit`, `ChainSigil`, `CrimsonNova`, `Dash`, `FireZone`, `MeleeSlash`).
  - `HUDClient.client.luau` — Tampilan HP, Wave saat ini, sisa musuh, SoulShards, dan tombol `Start Run`.
  - `BuffUIClient.client.luau` — Popup pilih 1 dari 3 kartu buff acak setelah wave selesai.
  - `ShopUIClient.client.luau` — UI `SANCTUM SHOP` (khusus `LOBBY_WAIT`) untuk beli upgrade permanen serta unlock/equip senjata.
  - `JuiceClient.client.luau` — Pengelola Game Feel / Juice (Hit Flash `Highlight`, Floating Damage/Heal Numbers, Trauma Camera Shake, Damage Vignette, EnemyDeath Burst, dan Plug-and-Play SFX).

### Kontrak Hierarki di Roblox Studio (Greybox v0.1)
Kode Server mengacu pada nama objek berikut di Studio:
- `Workspace.Arena.SpawnPoints` — Folder berisi minimal 4 `BasePart` transparan (`Anchored = true`, `CanCollide = false`) sebagai titik muncul musuh.
- `Workspace.Arena.PlayerSpawn` — `SpawnLocation` atau `Part` di tengah arena untuk posisi mulai pemain.
- `ServerStorage.EnemyTemplates` — (Opsional) Folder berisi model `HollowThrall` dan `AshWraith`. Jika belum ada saat greybox, `EnemySpawner` membuat Rig/Part kubus placeholder sederhana lengkap dengan `Humanoid` agar game langsung bisa dites.

## 5. Spesifikasi Gameplay v0.1

### Core Loop & State Machine
1. **LOBBY_WAIT:** Pemain spawn di arena dalam kondisi aman, muncul tombol UI `Start Run`.
2. **WAVE_ACTIVE:** Musuh muncul bertahap sesuai `WaveConfig`. Senjata menembak otomatis ke musuh terdekat dalam jangkauan. Pemain fokus kiting & memakai Dash (cooldown 2.5 detik, dorongan kecepatan singkat + kebal damage 0.25 detik).
3. **BUFF_SELECT:** Saat semua musuh di wave gugur (kecuali Wave 5), Server mengacak 3 kartu unik dari `BuffConfig` dan mengirimnya ke Client. Setelah pemain memilih (atau timeout 15 detik memilih acak), lanjut ke wave berikutnya.
4. **VICTORY / GAME_OVER:** Jika Wave 5 selesai atau HP pemain menyentuh 0, tampilkan ringkasan (Wave tercapai & total `SoulShards` didapat), simpan `SoulShards` ke data permanen, bersihkan semua musuh & buff sementara, lalu kembali ke `LOBBY_WAIT`.

### Senjata Awal (`WeaponConfig.luau`)
- **RunicLantern:** `attackType = "Projectile"`, `damage = 15`, `fireRate = 0.8` detik, `range = 45` studs, `projectileSpeed = 65` studs/detik. Auto-target musuh terdekat dalam radius `range`.

### Musuh Awal (`EnemyConfig.luau`)
| ID | Nama | HP | WalkSpeed | Contact Damage | Attack Cooldown | Reward SoulShards | Warna Greybox |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `HollowThrall` | Hollow Thrall | 45 | 9 | 10 | 1.0s | 5 | Abu Tua |
| `AshWraith` | Ash Wraith | 25 | 17 | 15 | 0.8s | 10 | Merah Gelap |

### Progresi 5 Wave (`WaveConfig.luau`)
- **Wave 1:** 5 `HollowThrall` (jeda spawn 1.5s)
- **Wave 2:** 6 `HollowThrall`, 2 `AshWraith` (jeda spawn 1.3s)
- **Wave 3:** 6 `HollowThrall`, 5 `AshWraith` (jeda spawn 1.1s)
- **Wave 4:** 10 `HollowThrall`, 6 `AshWraith` (jeda spawn 0.9s)
- **Wave 5:** 12 `HollowThrall`, 10 `AshWraith` (jeda spawn 0.8s, bonus clear +50 `SoulShards`)

### 6 Kartu Buff (`BuffConfig.luau`)
1. **ChainSigil:** Proyektil memantul ke 1 musuh terdekat lain dalam radius 14 studs (70% damage).
2. **CrimsonNova:** Musuh yang mati meledak, memberi 18 damage area dalam radius 10 studs.
3. **TwinCast:** Menembakkan +1 proyektil tambahan dengan sudut sebar 15 derajat.
4. **PhantomStep:** Saat Dash, meninggalkan zona api selama 3 detik yang memberi 10 damage/detik ke musuh yang menginjaknya.
5. **SoulSiphon:** Setiap 5 kill memulihkan 15 HP pemain (tidak melebihi MaxHealth).
6. **FrenzyChant:** Mengurangi jeda tembak (`fireRate`) sebesar 25%.

## 6. Urutan Implementasi Bertahap
- **Fase 1:** Buat seluruh modul di `src/shared/` (`WeaponConfig`, `EnemyConfig`, `WaveConfig`, `BuffConfig`, `Remotes`).
- **Fase 2:** Buat `PlayerData.luau` + `EnemySpawner.luau` + `ServerMain.server.luau` (uji spawn musuh & AI kejar).
- **Fase 3:** Buat `CombatServer.luau` + `MovementClient.client.luau` + `VfxClient.client.luau` (uji auto-cast proyektil, kill musuh, VFX, dan Dash).
- **Fase 4:** Buat `RoundManager.luau` + `HUDClient.client.luau` + `BuffUIClient.client.luau` (uji siklus penuh 5 wave & 6 kartu buff).
- **v0.2a:** Tambah `UpgradeConfig.luau`, data `BloodScythe` di `WeaponConfig.luau`, perluas profil & transaksi di `PlayerData.luau`, integrasi bonus permanen & transaksi lobi di `RoundManager.luau` & `CombatServer.luau`, serta `ShopUIClient.client.luau`.
- **v0.2b:** Implementasi cabang `"MeleeArc"` untuk `BloodScythe` di `CombatServer.luau` (server-authoritative cone/arc check + sinergi 6 buff termasuk follow-up slash `TwinCast` dan 1x pantulan `ChainSigil`) + VFX `"MeleeSlash"` di `VfxClient.client.luau`.
- **v0.3:** Tambah `SoundConfig.luau`, perluas payload VFX (`Hit` dengan `damage/enemyModel/damageTag`, `Heal`, `EnemyDeath`), dan buat `JuiceClient.client.luau` (Hit Flash, Floating Numbers, Trauma Camera Shake, Damage Vignette, EnemyDeath Burst, & Plug-and-Play SFX).