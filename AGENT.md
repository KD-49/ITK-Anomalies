# AGENT.md — Panduan & Aturan Pengembangan ITK-Anomalies

Dokumen ini berisi aturan wajib, arsitektur inti, dan daftar pemeriksaan (*guardrails*) agar setiap perubahan kode pada **ITK-Anomalies** (Roblox + Luau + Rojo) tidak menyebabkan *compile error*, pemain *stuck* tidak bisa bergerak, kebocoran data, atau ketidakkonsistenan UI.

---

## 1. Aturan Kritis Luau & Roblox (Wajib Dicek Sebelum Selesai)

### 1.1 Batas Keras 200 Variabel `local` Luau (`Local variable limit of 200 exceeded`)
- **Insiden sebelumnya**: `UIController.luau` menembus 210 variabel `local` di *top-level chunk* sehingga ditolak compiler Luau Roblox saat `require()`. Akibatnya Lobby UI tidak pernah muncul sementara server sudah mengunci `WalkSpeed = 0` di fase `Lobby` → pemain *stuck* tidak bisa bergerak maupun memulai game.
- **Aturan Wajib**:
  1. Jumlah deklarasi `local` di **top-level** file mana pun **HARUS `< 170`** (batas keras Luau = `200`).
  2. Jumlah deklarasi `local` aktif di dalam **satu fungsi** (mis. `UIController.Init`, `startOwOChase`) **HARUS `< 120`** (gabungan outer + inner block aktif harus jauh di bawah `200`).
  3. Kelompokkan referensi UI & state ke dalam tabel terstruktur (contoh: `extraUi`, `extraState`, `reportUi`, `robuxUi`) daripada membuat puluhan `local` terpisah.
  4. Bungkus bagian inisialisasi UI besar di dalam blok `do ... end` atau pisahkan ke fungsi helper agar register lokal dilepas segera setelah selesai dipakai.

### 1.2 `rojo build` TIDAK Memvalidasi Syntax atau Limit Luau
- `rojo build` dan `rojo sourcemap` hanya memaketkan file `.luau` dan `.rbxmx` — **tidak** menjalankan compiler Luau.
- **Pemeriksaan Wajib** sebelum mengakhiri tugas:
  1. Jalankan audit jumlah variabel `local` (top-level & per-fungsi) pada semua file `.luau` yang diubah.
  2. Pastikan semua pemanggilan lintas-service (`SanityService`, `InventoryShopService`, `AnomalyService`, `VisitorService`, `Shift5InvestigationService`, `ShiftService`) cocok jumlah dan tipe parameternya.
  3. Validasi XML untuk setiap `.rbxmx` yang diubah (`Shift5CutsceneAndHudGui.rbxmx`, `ITKAnomaliesGui.rbxmx`).
  4. Jalankan `.\rojo.exe sourcemap -o sourcemap.json` dan `.\rojo.exe build` untuk memastikan struktur project valid.
  5. Pastikan tidak ada circular `require()` antar service di `src/server/Services/` maupun antar controller di `src/client/Controllers/`.

### 1.3 Pencegahan Pemain *Stuck* (Client-Server Movement Lock)
- Di fase `Lobby` dan `GameOver`, server mengunci pergerakan melalui `EnvironmentService.SetPlayersMovementLocked(true)`.
- Jika client gagal menginisialisasi `UIController`, pemain akan terjebak dengan `WalkSpeed = 0` tanpa UI Lobby.
- **Aturan Wajib**:
  1. Setiap `WaitForChild(...)` di `UIController.Init()` harus merujuk ke nama instance yang **benar-benar ada** di `src/startergui/ITKAnomaliesGui.rbxmx`.
  2. Saat `EnvironmentService.SetPlayersMovementLocked(false)` dipanggil, pastikan juga `HumanoidRootPart.Anchored = false`, `Humanoid.PlatformStand = false`, `Humanoid.Sit = false`, `WalkSpeed = 16`, dan `JumpPower = 50`.
  3. Saat keluar dari fase `Lobby` / `GameOver` / `Downed` / `Shift5Respawn`, pastikan `CameraController.StopLobbyCamera()` dan `CameraController.StopAttackCutscene()` mengembalikan `CameraType = Enum.CameraType.Custom`.

---

## 2. Arsitektur & Invarian Gameplay

### 2.1 Multiplayer (1–4 Pemain)
- Konfigurasi batas pemain: `GameConfig.MULTIPLAYER.MAX_PLAYERS = 4` (harus juga diset `Max Players = 4` di Roblox Place Settings).
- **`StateSync` bersifat per-pemain** (`ShiftService.BroadcastState()` memanggil `FireClient(player, payload)`), mengirimkan `sanity`, `inventoryShop`, `isDowned`, dan `totalCoinsNow` milik pemain tersebut + ringkasan `partyMembers`.
- **Sanity per-pemain** (`SanityService.luau`): setiap pemain mengelola Sanity (0–100%) masing-masing.
- **Galon Dispenser Air Putih berbagi cooldown 60 detik** (`sharedWaterCooldownEndsAt`) agar tim harus berbagi resource.

### 2.2 Persistensi Coins (`DataStoreService`)
- Coins masing-masing pemain disimpan permanen di `ITK_Anomalies_PlayerCoins_v1` (`InventoryShopService.luau`).
- **JANGAN PERNAH** me-reset Coins saat `StartShift(isNewGame = true)`, `GameOver`, `RetryShift`, atau `EnterLobby`.
- **JANGAN PERNAH** menimpa DataStore dengan `0` sebelum `dataLoaded == true` (kecuali `dirty == true`).
- Semua pemanggilan `DataStoreService` wajib dibungkus `pcall` agar aman di Roblox Studio walau API Services belum aktif.
- Perolehan Coins tiap shift dijaga tetap ketat (ekonomi di `GameConfig.SCORING`).

### 2.3 Mode Shift — Anomali Agresif, Sekarat & Revive Kopi
- Anomali agresif (`JumpscareKill`) hanya boleh mengunci dan menyerang **SATU** pemain hidup lalu langsung **menghilang** (`activeNpc:Destroy()`).
- Korban menjadi **Sekarat** di tempat (`downedPlayers[victim] = true`) dengan `ProximityPrompt` (`E`) pada badannya:
  - Teman hidup yang membawa `Kopi` → konsumsi 1 `Kopi` dan hidupkan korban.
  - Teman hidup tanpa `Kopi` → buka `ROBUX_CONFIRM` (`itemType = "ReviveCoffee"`, `targetUserId = victim.UserId`) agar setelah beli via Robux langsung menghidupkan teman.
- Hanya picu **Game Over** jika seluruh pemain di server sudah sekarat/mati (`countAlivePlayersInShift() <= 0`).

### 2.4 Shift 5 — AI Anomali OwO & Respawn 30 Detik
- **AI State Machine** (`Shift5InvestigationService.luau`):
  - Mulai dengan `Patrol` (jalan biasa `PATROL_SPEED`, animasi jalan) berkeliling titik gedung terpilih.
  - Beralih ke `Chase` (`CHASE_SPEED`, animasi lari) hanya saat melihat pemain (kerucut pandang + Line-of-Sight) atau mendengar pemain terlalu dekat.
  - Jika kehilangan pandangan, beralih ke `Investigate` menuju `lastSeenPos`, lalu kembali `Patrol`.
  - Gunakan **5-Ray Spatial Steering** + `PathfindingService` (`Path.Blocked`) + hitbox HRP ramping + pemulihan anti-nyangkut agar tidak menabrak/nyangkut di furnitur.
- **Respawn 30 Detik**:
  - Jika 1 pemain tertangkap OwO sementara masih ada rekan tim yang hidup → tampilkan cutscene `"Sorry ye"` khusus ke korban + cooldown tunggu **30 detik**, lalu respawn di pintu masuk gedung.
  - Jika **semua** pemain mati → **Game Over** dengan **2 pilihan** (`Ulangi permainan` dan `Kembali ke Lobby`).

---

## 3. Standar Desain UI (Anti AI Slop)

Seluruh UI baru maupun revisi WAJIB mengikuti bahasa visual asli `ITKAnomaliesGui.rbxmx`:
- **Panel Utama** (Lobby, Pengaturan, Tujuan Investigasi, Barang & Bukti, Game Over, Overlay Multiplayer):
  - Latar **Deep Teal** `RGB(22, 80, 99)` (`#165063`), kotak dalam **Dark Teal** `RGB(11, 54, 71)` (`#0B3647`), tombol sekunder `RGB(0, 43, 63)`, tombol utama **Ice White** `RGB(242, 252, 255)` dengan teks `RGB(12, 62, 82)`.
  - Bingkai garis putih tipis ornamental (`TopEdge`, `BottomEdge`, `LeftEdge`, `RightEdge` + 4 sudut kotak `CornerTL/TR/BL/BR`) — **hindari** kartu dark-slate sudut membulat besar dengan border neon/amber generik.
  - Font utama **Merriweather** (Bold/Regular) & angka/kode **RobotoMono**.
- **Panel Catatan / Ceklis / Jurnal**:
  - Kertas krem klasik `RGB(239, 219, 194)` dengan border tinta hitam `RGB(24, 20, 18)` (3px) dan font `ComicNeueAngular` / `Merriweather` / `RobotoMono`.
- **Interkom**: Mendukung input keyboard `0–9` / Numpad, `Backspace`, `Enter`, dan dibatasi **maksimal 3 angka**.
- **Game Over**: Lebar & tinggi kartu + `QuoteBar` menyesuaikan panjang teks secara dinamis via `TextService:GetTextSize`.
- **Menu Pengaturan**: Tersedia di HUD in-game (ikon kanan atas) dan Lobby dengan kontrol volume lagu (`-`, bar, `+`, Mute) serta tombol **Kembali ke Lobby** kapan saja.

---

## 4. Struktur Direktori Utama

```text
src/
├── client/
│   ├── init.client.luau
│   └── Controllers/
│       ├── AudioController.luau          # SFX, BGM Memory of Me, volume control, soundboard OwO
│       ├── CameraController.luau         # Kamera Lobby, CCTV, Cutscene serangan, FreeCursor
│       ├── InteractionController.luau    # Input keyboard/mouse, Interkom 0-9, Hotbar 1-6, Sprint
│       ├── Shift5CutsceneController.luau # HUD Tujuan & Barang/Bukti Shift 5, Jurnal, Cutscene
│       └── UIController.luau             # Bind ITKAnomaliesGui, Lobby, Pengaturan, Overlay MP
├── server/
│   ├── init.server.luau
│   ├── Builders/                         # Generator Gedung A, Gedung B, dan BuildingKit
│   └── Services/
│       ├── AnomalyService.luau           # Blackout, CCTV Glitch, konsekuensi anomali
│       ├── EnvironmentService.luau       # Gerbang, Gardu, Prompts Pos Satpam, Movement Lock
│       ├── InventoryShopService.luau     # DataStore Coins permanen, Toko & Hotbar per-pemain
│       ├── InvestigationService.luau     # Registrasi marker & catatan bukti gedung
│       ├── SanityService.luau            # Sanity 0-100% per-pemain
│       ├── Shift5InvestigationService.luau # Investigasi Gedung A/B, Smart OwO AI, Respawn 30s
│       ├── ShiftService.luau             # Siklus Shift, StateSync per-pemain, Downed/Revive
│       └── VisitorService.luau           # Spawn pengunjung, ceklis, telepon, kejaran 1 target
├── shared/
│   ├── Config/ (GameConfig.luau, CampusDatabase.luau)
│   ├── Constants/ (MapWaypoints.luau, RemoteNames.luau)
│   └── Utilities/ (R6AvatarBuilder.luau, VisitorGenerator.luau)
└── startergui/
    ├── ITKAnomaliesGui.rbxmx
    └── Shift5CutsceneAndHudGui.rbxmx
```

---

## 5. Checklist Uji Sebelum Commit / Publish

- [ ] Audit jumlah `local` di semua `.luau` (`top < 170`, `max_fn < 120`).
- [ ] Validasi XML semua file `.rbxmx` yang diubah.
- [ ] `.\rojo.exe sourcemap -o sourcemap.json` & `.\rojo.exe build` sukses (`exit code 0`).
- [ ] Uji Play di Roblox Studio: Lobby muncul tanpa error di Output, klik **Mulai Jaga** langsung melepas kamera Lobby dan karakter bisa berjalan (`WASD` + `Shift`).
- [ ] Uji Interkom (ketik 3 angka dari keyboard), Pengaturan (volume +/- & Kembali ke Lobby), Game Over (lebar dinamis & 2 tombol), dan DataStore Coins (tetap tersimpan setelah keluar/Game Over).
