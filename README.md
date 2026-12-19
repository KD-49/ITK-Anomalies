# ITK-Anomalies

Game horor investigasi shift malam di Pos Satpam Utama **Institut Teknologi Kalimantan (ITK)** berbasis **Roblox Luau** dan **Rojo**, dirancang untuk bermain **Solo maupun Multiplayer (hingga 4 pemain)** dengan arsitektur modular **Services & Controllers**.

---

## Fitur Utama

### 1. Mode Multiplayer (1–4 Pemain) & Resource Mandiri
- **Tim Satpam hingga 4 pemain** dalam satu sesi dengan panel status tim di HUD (menampilkan Sanity, status Sekarat, dan timer Respawn tiap rekan).
- **Sanity masing-masing**: setiap pemain mengelola kondisi mental (0–100%) sendiri saat menghadapi kegelapan, gangguan CCTV, dan anomali.
- **Dispenser Air Putih Bersama**: galon dispenser gratis di Pos Satpam berbagi cooldown **60 detik**, sehingga tim harus saling berkoordinasi dalam membagi resource.
- **Coins Permanen (`DataStoreService`) & Ekonomi Ketat**:
  - Setiap pemain mengumpulkan dan membelanjakan **Coins masing-masing**.
  - Saldo Coins **tersimpan permanen** walau pemain menyerah, keluar game, Game Over, atau kembali ke Lobby.
  - Perolehan Coins per shift diseimbangkan agar ketat dan strategis (`Base Salary 25`, `Correct +3`, `Rank S +20`, `Rank A +10`, `Min 10`).

### 2. Pemeriksaan Pengunjung, Interkom & Fasilitas Pos Satpam
- **Alur Shift 1–5**: Buka Gerbang Utama (`Tahan E`) → periksa pengunjung satu per satu hingga pukul `06:00 WITA`.
- **9 Tipe Pengunjung & 8 Jenis Anomali**: verifikasi KTM/KTP (bisa diperbesar), tanya tujuan & 3 sub-pertanyaan (*Penampilan, Gerak-gerik, Suara*), cocokkan di **Laptop Data Kampus (5 tab + pencarian)**, pantau **5 Kamera CCTV** (termasuk Reset CCTV saat glitch), dan cek **Ceklis Catatan Shift**.
- **Interkom Asrama (Keyboard + Maks. 3 Angka)**: saat panel Interkom terbuka, pemain dapat langsung mengetik angka `0–9` (keyboard utama / Numpad), `Backspace` untuk menghapus, dan `Enter` untuk memanggil — dibatasi maksimal **3 digit**.
- **Gardu Listrik (`Transformator`)**: saat mati lampu (*Blackout*), perbaiki **Mini-Game Sambung 6 Kabel Warna** sebelum hitung mundur habis.
- **Toko Warung Malam & Hotbar 6 Slot Non-Stacking**: Air Putih (`+5%`), Teh Hangat (`+15%`), Mie (`+20%`), Kopi Hitam (`+35%`), dan Pentungan Satpam (`1x` tangkis anomali agresif), plus fasilitas Robux di Pos Satpam.

### 3. Mekanik Anomali Agresif, Sekarat & Revive Kopi (Mode Shift)
- Jika **Anomali Agresif** lolos masuk, ia hanya mengunci dan menyerang **1 orang pemain** lalu **menghilang** (dapat ditangkis dengan **Pentungan** dari jarak dekat).
- Korban yang terserang masuk status **Sekarat** di tempat dan tidak bisa bangkit sendiri:
  - Rekan tim yang masih hidup harus menghampiri badannya dan tekan **`[E]`**.
  - Jika memiliki **Kopi Hitam**, 1 Kopi dikonsumsi untuk langsung menghidupkan teman.
  - Jika tidak memiliki Kopi, muncul konfirmasi pembelian **Kopi via Robux** (`75 Robux`) yang langsung menghidupkan teman setelah pembayaran berhasil.
- **Game Over** hanya terjadi jika seluruh pemain sekarat/mati.

### 4. Investigasi Akhir Shift 5 — Anomali OwO Pintar & Respawn 30 Detik
- Di penghujung Shift 5, tim naik **Motor Patroli** menuju **Gedung A** atau **Gedung B** untuk menemukan **1 Kunci Ruangan** & **3 Barang Bukti** lalu kabur kembali ke motor.
- **AI Anomali OwO Cerdas**:
  - Dimulai dengan **berpatroli jalan biasa** mengelilingi gedung sebelum melihat pemain.
  - Baru berteriak dan **berlari mengejar** ketika mendeteksi pemain melalui penglihatan (Line-of-Sight) atau jarak dekat; jika kehilangan jejak, ia memeriksa lokasi terakhir lalu kembali patroli.
  - Dilengkapi sensor **5-Ray Spatial Steering** + `PathfindingService` (`Path.Blocked`) + pemulihan anti-nyangkut agar memahami rintangan sekitar dan tidak menyangkut di furnitur.
- **Cooldown Respawn 30 Detik (Multiplayer)**:
  - Jika satu pemain tertangkap OwO sementara masih ada teman yang bertahan, pemain tersebut masuk cooldown **30 detik** sebelum hidup kembali di pintu masuk gedung.
  - Jika **semua** pemain tertangkap/mati → **Game Over** dengan 2 pilihan: **Ulangi permainan** atau **Kembali ke Lobby**.

### 5. UI Konsisten, Game Over Dinamis & Menu Pengaturan In-Game
- Seluruh UI (Lobby, Pengaturan, Tujuan Investigasi, Barang & Bukti, Jurnal, Overlay Multiplayer) konsisten dengan tema asli **ITK Anomalies** (Teal `#165063`, bingkai garis putih ornamental, font *Merriweather* & *RobotoMono*, serta kertas catatan klasik untuk Jurnal/Ceklis).
- **Layar Game Over dinamis**: ukuran lebar & tinggi kartu menyesuaikan panjang teks deskripsi agar rapi tanpa ruang kosong berlebih.
- **Menu Pengaturan (In-Game & Lobby)**:
  - Atur **Volume Lagu (BGM)** (`-`, bar persentase, `+`, dan Bisukan/Nyalakan).
  - Tombol **Kembali ke Lobby** yang dapat digunakan kapan saja meskipun sedang berada di tengah shift.

---

## Kontrol Permainan

| Tombol | Fungsi |
| :--- | :--- |
| `W A S D` + `Left Shift` | Bergerak & berlari (*sprint*) |
| `E` | Interaksi objek (Gerbang, Loket, Laptop, Interkom, CCTV, Dispenser, Gardu, Motor, Bukti) & hidupkan teman yang sekarat |
| `0 – 9`, `Backspace`, `Enter` | Ketik & panggil 3 digit nomor kamar saat panel **Interkom** terbuka |
| `1 – 6` | Pegang / simpan item dari Hotbar Inventori |
| `Klik Kiri` / `F` | Gunakan item yang sedang dipegang (Minum / Makan / Ayunkan Pentungan) |
| `Panah Kiri / Kanan` | Ganti kamera CCTV |
| `J` | Buka / tutup Catatan Investigasi Shift 5 |
| `Right Shift` / `Left Alt` | Kunci / bebaskan kursor mouse |
| `Esc` / `Q` | Tutup panel UI aktif |

---

## Struktur Proyek

```text
ITK-Anomalies/
├── AGENT.md                        # Aturan & guardrail pengembangan (wajib dibaca kontributor/AI)
├── default.project.json            # Konfigurasi pemetaan Rojo
├── audio_assets/                   # Aset audio MP3 Shift 5 (Memory of Me, Sorry Ye, soundboard OwO)
├── src/
│   ├── client/
│   │   ├── init.client.luau
│   │   └── Controllers/            # Audio, Camera, Interaction, Shift5Cutscene, UI
│   ├── server/
│   │   ├── init.server.luau
│   │   ├── Builders/               # CampusBuilder, GedungABuilder, GedungBBuilder, BuildingKit
│   │   └── Services/               # Shift, Sanity, InventoryShop, Anomaly, Visitor, Environment, Investigation, Shift5
│   ├── shared/                     # GameConfig, CampusDatabase, MapWaypoints, RemoteNames, Utilities
│   └── startergui/                 # ITKAnomaliesGui.rbxmx & Shift5CutsceneAndHudGui.rbxmx
└── testplay/                       # File place Roblox Studio untuk pengujian
```

---

## Setup & Pengujian di Roblox Studio

1. **Sinkronisasi Rojo**:
   ```powershell
   .\rojo.exe serve
   ```
   Lalu hubungkan plugin **Rojo** di Roblox Studio ke `localhost:34872`.
2. **Pengaturan Place di Roblox Studio / Creator Hub**:
   - **Maximum Players**: set ke **`4`** (Place Settings → Permissions / Players) untuk mendukung multiplayer hingga 4 pemain.
   - **DataStore API**: aktifkan **Game Settings → Security → Enable Studio Access to API Services** agar Coins tersimpan permanen saat pengujian di Studio.
3. **Panduan Kontributor**: baca [AGENT.md](AGENT.md) sebelum melakukan perubahan kode agar tidak melanggar batas compiler Luau maupun invarian gameplay.
