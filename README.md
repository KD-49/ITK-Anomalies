# ITK-Anomalies (Modular Services & Controllers Architecture)

Game horor investigasi shift malam di Pos Satpam Utama **Institut Teknologi Kalimantan (ITK)** dengan arsitektur modular **Services & Controllers** berbasis **Rojo**.

## Fitur yang Sudah Diimplementasikan (Seluruh Fitur Pos Satpam GDD)

1. **Alur Shift, Pembukaan Gerbang & Kedatangan Pengunjung**:
   - Tutorial pembukaan 2 daun pintu Gerbang Utama ITK (`Tahan E` 1,5 detik + panah & *beam* kuning).
   - 5 pengunjung datang satu per satu tiap shift dengan model **Avatar R6 manusia lengkap**, animasi langkah kaki/tangan, dan **penghindaran pemain (*player avoidance*)** agar NPC berjalan memutar jika dihalangi pemain.
2. **9 Tipe Pengunjung & 8 Jenis Anomali MVP (GDD Bab 3.2, 4.2, 4.3, 10.1)**:
   - **9 Tipe Pengunjung**: *Mahasiswa, Penghuni Asrama, Mahasiswa Organisasi, Dosen, Staf Kampus, Orang Tua/Wali, Kurir, Teknisi, Tamu Kampus*.
   - **8 Jenis Anomali MVP**: *Mahasigma* (kartu berubah saat dibuka ulang), *Mimic* (menyamar jadi penghuni asrama yang sebenarnya ada di kamar), *Kating Kentut*, *The Void* (menyerahkan 3 kartu sekaligus & terlihat di CCTV 1), *Salah Kampus*, *Dosen Gaib* (memicu gangguan statik CCTV), *Kurir Gaib* (menguras `-15 Sanity` jika paket diterima), dan *Panitia Stres* (anomali agresif).
3. **Dialog 3 Pilihan Utama + 4 Sub-Pilihan "Tanya Hal Janggal" (GDD Bab 3.2)**:
   - *1. Minta Kartu Identitas*, *2. Tanya Tujuan*, dan *3. Tanya Hal Janggal* yang membuka 4 sub-pertanyaan: **Penampilan**, **Gerak-gerik**, **Suara**, dan **Kondisi**.
4. **Pemeriksaan Kartu Identitas (KTM / KTP / ID Staf — GDD Bab 3.3)**:
   - Dilengkapi tombol **Zoom / Perbesar**, pembanding **Logo Resmi ITK**, dan tombol penanda **`Foto ✓/!`**, **`Logo ✓/!`**, **`Data ✓/!`** yang terhubung langsung ke Ceklis.
5. **Ceklis Pemeriksaan 10 Item & Catatan Temuan Otomatis (GDD Bab 3.4 & FR-14, FR-21)**:
   - Muncul di sisi kiri layar saat pengunjung tiba di loket (bisa dilipat/dibuka).
   - Tercentang otomatis saat pemain melakukan aksi pemeriksaan, serta bisa diklik untuk menandai **`[✓ COCOK]`** atau **`[! JANGGAL]`**.
   - Mencatat temuan penting secara otomatis di bagian **Catatan Temuan**.
6. **Laptop Data Kampus 5 Tab Lengkap + Fitur Cari Nama/NIM (GDD Bab 3.5 & FR-20)**:
   - *1. Penghuni Asrama*, *2. Peminjaman Ruangan*, *3. Jadwal Kegiatan Malam*, *4. Dosen & Staf*, dan *5. Paket & Teknisi*, dilengkapi kotak pencarian (*search bar*).
7. **Telepon Interkom Asrama (`landline phone` — GDD Bab 3.5 & FR-25)**:
   - Berinteraksi dengan objek 3D `landline phone` di meja depan pos (atau tombol pintas **`📞 Telepon Asrama`**) untuk menghubungi kamar `A-101`, `B-201`, `A-104`, dan `B-105`.
   - Memutar dering telepon dan menampilkan respons penghuni kamar (diangkat & ada di kamar, tidak diangkat/di luar, atau konfirmasi orang tua menjenguk).
8. **Toko Warung Malam, Ekonomi Coins, Hotbar Inventory (Slot 1–4) & Mesin Kopi (`Coffee Machine`)**:
   - Pemain mendapatkan gaji **Coins** (termasuk bonus peringkat `S` `+50` / `A` `+25`) untuk membeli **Kopi Pos (`+5 Sanity`)**, **Teh Hangat (`+8 Sanity`)**, **Mie Cup Malam (`+20 Sanity`)**, dan **Pentungan Satpam** (alat pertahanan diri penangkis serangan anomali agresif) di **Warung Malam** dengan stok acak tiap shift.
   - Objek 3D `Coffee Machine` di dalam pos dapat digunakan untuk menyeduh Kopi gratis maks 3x per shift.
   - Item digunakan lewat **Hotbar Inventory** di bawah layar (klik atau tekan tombol angka `1`–`4`).
9. **Saklar Lampu Pos (`LightSwitch` — GDD Bab 5.2 & FR-29)**:
   - Berinteraksi dengan `LightSwitch` di dinding pos mematikan/menyalakan lampu pos; mematikan lampu saat ada pengunjung di loket membuat pengunjung pergi dan dihitung **Terlewat (`-6 Coins`)**.
10. **Gardu Listrik (`Workspace.Furnitur.Transformator`), Highlight & Mini-Game Sambung Kabel + Gangguan & Reset CCTV (`FR-24`)**:
    - Saat listrik padam (*Blackout*), lampu pos mati, Laptop terkunci, CCTV menampilkan `"NO SIGNAL"`, dan Gardu Listrik `Transformator` menyala dengan **Highlight Kuning (`GarduHighlight`)** untuk diperbaiki lewat **Mini-Game Sambung Kabel 4 Warna**.
    - Saat CCTV mengalami gangguan frekuensi statik, pemain dapat memulihkannya lewat tombol **`🔧 Reset & Pulihkan Sinyal CCTV`**.
11. **Sanity System Persisten, Efek Vignette `< 30%` (`FR-27`), Rekor Shift & Pengaturan (`FR-47`)**:
    - Sanity bertahan antar shift, menampilkan efek *vignette* merah saat di bawah `30%`, dan dilengkapi menu **Pengaturan (`⚙️`)** untuk mengatur volume serta opsi **Kurangi Efek Flash & Jumpscare**.
