--!strict
-- VisitorGenerator.luau
-- Utilitas pembuat profil pengunjung lengkap:
-- 1. Mendukung 9 Tipe Pengunjung Normal & 8 Jenis Anomali MVP.
-- 2. Pilihan ke-3 "Ajukan Pertanyaan" memiliki 3 Sub-Pilihan: Penampilan, Gerak-gerik, dan Suara (tanpa Kondisi).
-- 3. Daftar pengunjung diacak penuh (Full Random) setiap shift dimulai agar pemain tidak bisa menebak urutan.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CampusDatabase = require(Shared:WaitForChild("Config"):WaitForChild("CampusDatabase"))

local VisitorGenerator = {}

export type CardData = {
	cardType: string,
	institusi: string,
	nama: string,
	nomorId: string,
	labelNomorId: string,
	prodiAtauUnit: string,
	angkatanAtauRuang: string,
	masaBerlaku: string,
	cardCount: number?,
	hasWatermark: boolean?,
	mutatedNomorId: string?,
	mutatedProdi: string?,
}

export type QuirkSubOption = {
	question: string,
	response: string,
}

export type ClientCardData = {
	cardType: string,
	institusi: string,
	nama: string,
	nomorId: string,
	labelNomorId: string,
	prodiAtauUnit: string,
	angkatanAtauRuang: string,
	masaBerlaku: string,
	cardCount: number?,
	hasWatermark: boolean?,
}

export type ClientVisitorProfile = {
	uid: string,
	visitorType: string,
	displayName: string,
	greeting: string,
	cardQuestion: string,
	cardResponse: string,
	reasonQuestion: string,
	reasonResponse: string,
	findingNote: string,
	quirkQuestion: string,
	quirkResponse: string,
	quirkSubOptions: {
		Penampilan: QuirkSubOption,
		GerakGerik: QuirkSubOption,
		Suara: QuirkSubOption,
	},
	card: ClientCardData?,
	relatedDormCode: string?,
	cctvHintText: string?,
	cctvBlackBody: boolean?,
}

export type ShiftAsramaRecord = {
	nama: string,
	nim: string,
	prodi: string,
	kamar: string,
	kodeKamar: string,
	nomorTelepon: string,
	masaBerlaku: string,
	keterangan: string,
	statusTeleponDefault: string,
	pesanTeleponDefault: string,
}

export type ShiftPinjamRuangRecord = {
	peminjam: string,
	nim: string,
	prodi: string,
	ruang: string,
	jam: string,
	keperluan: string,
}

export type ShiftKegiatanRecord = {
	organisasi: string,
	penanggungJawab: string,
	nim: string,
	ruang: string,
	jam: string,
	tamuUndangan: string,
}

export type ShiftDosenStafRecord = {
	nama: string,
	idStaf: string,
	unit: string,
	ruang: string,
	jadwal: string,
}

export type ShiftPaketTeknisiRecord = {
	kategori: string,
	petugas: string,
	idPetugas: string,
	penerima: string,
	detail: string,
}

export type ShiftCampusData = {
	PenghuniAsrama: { ShiftAsramaRecord },
	PeminjamanRuangan: { ShiftPinjamRuangRecord },
	JadwalKegiatan: { ShiftKegiatanRecord },
	DosenDanStaf: { ShiftDosenStafRecord },
	PaketDanPerbaikan: { ShiftPaketTeknisiRecord },
}

export type VisitorProfile = {
	uid: string,
	templateKey: string?,
	visitorType: string,
	displayName: string,
	shirtColor: Color3,
	greeting: string,

	-- 1. Minta Kartu Identitas
	cardQuestion: string,
	cardResponse: string,

	-- 2. Tanya Tujuan
	reasonQuestion: string,
	reasonResponse: string,
	findingNote: string,

	-- 3. Ajukan Pertanyaan (3 Sub-Pilihan: Penampilan, Gerak-gerik, Suara)
	quirkQuestion: string,
	quirkResponse: string,
	quirkSubOptions: {
		Penampilan: QuirkSubOption,
		GerakGerik: QuirkSubOption,
		Suara: QuirkSubOption,
	},

	card: CardData,
	relatedDormCode: string?,

	-- Rahasia Server
	isAnomaly: boolean,
	anomalyType: string?,
	consequenceIfAccepted: "None" | "WeirdEvent" | "KurirDrain" | "BlackoutTrigger" | "JumpscareKill",
	causesCctvGlitch: boolean?,
	cctvHintText: string?,
	cctvBlackBody: boolean?,
	explanation: string,
}

local counter = 0
local function nextUid(): string
	counter += 1
	return "NPC_" .. tostring(counter)
end

local function buildQuirkSubs(
	penampilanQ: string,
	penampilanA: string,
	gerakQ: string,
	gerakA: string,
	suaraQ: string,
	suaraA: string
)
	return {
		Penampilan = { question = penampilanQ, response = penampilanA },
		GerakGerik = { question = gerakQ, response = gerakA },
		Suara = { question = suaraQ, response = suaraA },
	}
end

function VisitorGenerator.CreateNormalVisitor(index: number): VisitorProfile
	local pick = ((index - 1) % 13) + 1

	if pick == 1 then
		local r = CampusDatabase.PeminjamanRuangan[1]
		return {
			uid = nextUid(),
			templateKey = "N_DIMAS",
			visitorType = "Mahasiswa",
			displayName = r.peminjam,
			shirtColor = r.warnaBaju,
			greeting = "Malam, Pak. Saya mau ambil laptop dan lanjut tugas sebentar di " .. r.ruang .. ".",
			cardQuestion = "Boleh saya periksa kartu identitasnya terlebih dahulu?",
			cardResponse = "Ini KTM saya, Pak. Silakan dicek.",
			reasonQuestion = "Malam-malam begini mau ke ruangan mana dan ada keperluan apa ya?",
			reasonResponse = "Saya sudah izin pinjam " .. r.ruang .. " untuk jam " .. r.jam .. " buat kompilasi tugas proyek, Pak.",
			findingNote = "Mengaku " .. r.peminjam .. " (izin R.204)",
			quirkQuestion = "Kamu kok pucat banget malam ini?",
			quirkResponse = "Hehe iya Pak, saya kurang tidur karena ngejar laporan praktikum dari kemarin sore.",
			quirkSubOptions = buildQuirkSubs(
				"Kamu kok pucat banget malam ini?",
				"Hehe, begadang ngerjain laporan praktikum dari kemarin sore, Pak.",
				"Kenapa jalannya agak pelan begitu?",
				"Kaki saya agak pegal Pak habis duduk ngoding seharian.",
				"Tadi suara dengung apa itu?",
				"Oh, itu notifikasi getar HP saya di saku, Pak."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.peminjam,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Mahasiswa): KTM dan jadwal peminjaman R.204 cocok dengan data komputer.",
		}
	elseif pick == 2 then
		local r = CampusDatabase.PenghuniAsrama[1]
		return {
			uid = nextUid(),
			templateKey = "N_RIZKY",
			visitorType = "Penghuni Asrama",
			displayName = r.nama,
			shirtColor = r.warnaBaju,
			greeting = "Permisi Pak, saya anak asrama kamar " .. r.kamar .. ", baru balik beli makan.",
			cardQuestion = "Tolong tunjukkan KTM-nya dulu ya.",
			cardResponse = "Siap Pak, ini KTM saya.",
			reasonQuestion = "Kamar nomor berapa dan habis dari mana tadi malam-malam?",
			reasonResponse = "Tadi jam 21:45 saya sudah izin keluar beli makan malam di depan, sekarang mau balik ke " .. r.kamar .. " (No. Telp 101).",
			findingNote = "Penghuni " .. r.kamar .. " (No. Telp 101)",
			quirkQuestion = "Kenapa dari tadi kamu berdiri sambil menggigil begitu?",
			quirkResponse = "Angin malam di Karang Joang dingin banget Pak, saya cuma lupa pakai jaket tadi waktu keluar.",
			quirkSubOptions = buildQuirkSubs(
				"Kenapa kamu kelihatan menggigil begitu?",
				"Angin malam Karang Joang dingin banget Pak, saya lupa bawa jaket.",
				"Kenapa kamu menenteng kantong plastik terburu-buru?",
				"Ini bungkusan nasi goreng saya Pak, takut keburu dingin.",
				"Suara keroncongan apa barusan?",
				"Hehe perut saya lapar banget Pak belum makan dari sore."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.nama,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = r.kamar,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			relatedDormCode = "A-101",
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Penghuni Asrama): KTM cocok dengan Rizky Pratama (A-101, Telp 101) yang tercatat izin keluar.",
		}
	elseif pick == 3 then
		local r = CampusDatabase.JadwalKegiatan[1]
		return {
			uid = nextUid(),
			templateKey = "N_KEVIN",
			visitorType = "Mahasiswa Organisasi",
			displayName = r.penanggungJawab,
			shirtColor = r.warnaBaju,
			greeting = "Malam Pak, saya dari " .. r.organisasi .. ", ada jadwal rapat malam ini.",
			cardQuestion = "Bisa lihat kartu identitas mahasiswanya?",
			cardResponse = "Ini KTM saya Pak, saya penanggung jawab rapat malam ini.",
			reasonQuestion = "Rapat organisasi apa, di ruang berapa, dan mulai jam berapa?",
			reasonResponse = "Kami dari " .. r.organisasi .. " ada " .. r.kegiatan .. " di " .. r.ruang .. " pukul " .. r.jam .. ", Pak.",
			findingNote = "PJ " .. r.organisasi .. " di " .. r.ruang,
			quirkQuestion = "Suara kamu terdengar agak serak?",
			quirkResponse = "Oh, ini gara-gara kebanyakan bicara waktu memimpin rapat sore tadi Pak.",
			quirkSubOptions = buildQuirkSubs(
				"Kelihatannya kamu bawa banyak berkas?",
				"Iya Pak, ini berkas LPJ kegiatan himpunan buat dibahas di rapat.",
				"Kenapa berdiri agak gelisah?",
				"Teman-teman pengurus sudah nunggu di ruang B-102 Pak.",
				"Suara kamu kok agak serak?",
				"Kebanyakan bicara waktu mimpin forum sore tadi, Pak."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.penanggungJawab,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Mahasiswa Organisasi): Nama PJ, NIM, dan jadwal rapat HMIF cocok dengan komputer.",
		}
	elseif pick == 4 then
		local r = CampusDatabase.DosenDanStaf[1]
		return {
			uid = nextUid(),
			templateKey = "N_HENDRA",
			visitorType = "Dosen",
			displayName = r.nama,
			shirtColor = r.warnaBaju,
			greeting = "Selamat malam, Pak. Saya mau ambil berkas ujian di ruang dosen.",
			cardQuestion = "Selamat malam Pak, mohon izin memeriksa kartu identitas dosennya.",
			cardResponse = "Silakan Pak Satpam, ini kartu identitas dosen saya.",
			reasonQuestion = "Menuju ruang dosen di gedung mana dan ada jadwal apa malam ini, Pak?",
			reasonResponse = "Ruangan saya di " .. r.ruang .. ", jadwal lembur saya tercatat sampai pukul 23:30.",
			findingNote = "Dosen " .. r.nama .. " (" .. r.ruang .. ")",
			quirkQuestion = "Kelihatannya Bapak agak terburu-buru?",
			quirkResponse = "Tidak apa-apa Pak Satpam, saya hanya ingin cepat mengambil naskah soal UTS untuk besok pagi.",
			quirkSubOptions = buildQuirkSubs(
				"Bapak masih rapi sekali malam-malam begini?",
				"Baru selesai acara makan malam fakultas langsung mampir ke kampus, Pak.",
				"Kelihatannya Bapak agak terburu-buru?",
				"Iya, mau cepat ambil berkas soal UTS supaya bisa istirahat di rumah.",
				"Suara Bapak terdengar pelan?",
				"Sudah malam Pak Satpam, tidak enak kalau bicara keras-keras."
			),
			card = {
				cardType = "Kartu Tanda Pengenal Pegawai",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.nama,
				nomorId = r.idStaf,
				labelNomorId = "NIP",
				prodiAtauUnit = r.unit,
				angkatanAtauRuang = r.ruang,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Dosen): NIP dan jadwal lembur Dr. Hendra Wijaya cocok dengan Tab Dosen & Staf.",
		}
	elseif pick == 5 then
		local r = CampusDatabase.DosenDanStaf[2]
		return {
			uid = nextUid(),
			templateKey = "N_SLAMET",
			visitorType = "Staf Kampus",
			displayName = r.nama,
			shirtColor = r.warnaBaju,
			greeting = "Malam, Pak. Saya dari unit kebersihan, kebagian jadwal lembur malam ini.",
			cardQuestion = "Boleh lihat ID Staf kampusnya dulu, Pak?",
			cardResponse = "Ini ID Staf saya, Pak Satpam.",
			reasonQuestion = "Disuruh siapa dan bagian kerjanya di gedung mana malam ini?",
			reasonResponse = "Jadwal rutin dari Unit Sarpras Pak, bagian bersih-bersih di " .. r.ruang .. " jam 22:00 sampai 04:00.",
			findingNote = "Staf " .. r.nama .. " (" .. r.ruang .. ")",
			quirkQuestion = "Kenapa Bapak kelihatan berkeringat malam-malam?",
			quirkResponse = "Habis angkut peralatan pel dan ember dari gudang depan Pak, lumayan berat.",
			quirkSubOptions = buildQuirkSubs(
				"Seragam Bapak agak basah kena keringat?",
				"Iya Pak, habis angkut peralatan kebersihan dari gudang depan.",
				"Kenapa jalannya agak membungkuk?",
				"Pinggang agak pegal biasa faktor umur, Pak Satpam.",
				"Suara gemerincing apa di kantong Bapak?",
				"Oh, itu gantungan kunci gudang alat kebersihan."
			),
			card = {
				cardType = "Kartu Tanda Pengenal Pegawai",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.nama,
				nomorId = r.idStaf,
				labelNomorId = "ID Staf",
				prodiAtauUnit = r.unit,
				angkatanAtauRuang = r.ruang,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Staf Kampus): ID Staf Pak Slamet Riyadi terdaftar resmi di Tab Dosen & Staf.",
		}
	elseif pick == 6 then
		local anak = CampusDatabase.PenghuniAsrama[3]
		return {
			uid = nextUid(),
			templateKey = "N_SURYO",
			visitorType = "Orang Tua / Wali",
			displayName = "Pak Suryo Setiawan",
			shirtColor = Color3.fromRGB(110, 85, 65),
			greeting = "Malam, Pak Satpam. Saya mau jenguk dan antar obat buat anak saya di asrama, katanya lagi sakit.",
			cardQuestion = "Boleh saya periksa KTP Bapak terlebih dahulu?",
			cardResponse = "Silakan Pak, ini KTP saya. Saya orang tua mahasiswa asrama.",
			reasonQuestion = "Nama anaknya siapa dan tinggal di kamar asrama nomor berapa, Pak?",
			reasonResponse = "Anak saya namanya " .. anak.nama .. ", di " .. anak.kamar .. " (No. Telp 104). Bisa ditelepon kamarnya kalau mau konfirmasi, Pak.",
			findingNote = "Wali dari " .. anak.nama .. " (Telp Kamar: 104)",
			quirkQuestion = "Bapak kelihatan cemas sekali, dari mana tadi Pak?",
			quirkResponse = "Dari apotek Balikpapan Kota Pak, khawatir karena Bagas kabari demam tinggi sejak sore.",
			quirkSubOptions = buildQuirkSubs(
				"Bapak kelihatan cemas sekali?",
				"Khawatir sama anak saya Bagas yang lagi demam di kamar A-104, Pak.",
				"Kenapa mengetuk-ngetuk meja loket terus?",
				"Maaf Pak, saya ingin cepat mengantar obat turun panas ini ke anak saya.",
				"Suara kantong kresek apa itu Pak?",
				"Ini bungkusan obat dari apotek dan bubur hangat buat Bagas."
			),
			card = {
				cardType = "Kartu Tanda Penduduk",
				institusi = "Republik Indonesia",
				nama = "Suryo Setiawan",
				nomorId = "6471051405750003",
				labelNomorId = "NIK",
				prodiAtauUnit = "Wali Mahasiswa (" .. anak.nama .. ")",
				angkatanAtauRuang = "Tujuan: " .. anak.kamar,
				masaBerlaku = "Seumur Hidup",
				cardCount = 1,
				hasWatermark = true,
			},
			relatedDormCode = "A-104",
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Orang Tua/Wali): Tujuan menjenguk Bagas Setiawan di A-104 (Telp 104) sesuai data Asrama.",
		}
	elseif pick == 7 then
		local p = CampusDatabase.PaketDanPerbaikan[1]
		return {
			uid = nextUid(),
			templateKey = "N_BUDI",
			visitorType = "Kurir",
			displayName = "Budi Santoso",
			shirtColor = p.warnaBaju,
			greeting = "Paket, Pak! Ada paket komponen elektronik buat mahasiswa di Lab Elektronika.",
			cardQuestion = "Boleh periksa kartu identitas kurir atau KTP-nya dulu?",
			cardResponse = "Siap Pak Satpam, ini KTP dan resi pengantaran saya.",
			reasonQuestion = "Paketnya buat siapa dan alamat penerimanya di gedung mana?",
			reasonResponse = "Penerimanya " .. p.penerima .. ", isinya " .. p.detail .. ".",
			findingNote = "Kurir Budi Santoso -> " .. p.penerima,
			quirkQuestion = "Jaket kurir kamu basah kena gerimis?",
			quirkResponse = "Iya Pak, tadi di jalan Soekarno-Hatta sempat gerimis tipis.",
			quirkSubOptions = buildQuirkSubs(
				"Jaket kurir kamu basah kena gerimis?",
				"Iya Pak, tadi di jalan Soekarno-Hatta sempat gerimis tipis.",
				"Kenapa kotak paketnya dipegang hati-hati banget?",
				"Isinya komponen mikrokontroler Arduino Pak, takut pecah kalau terguncang.",
				"Suara notifikasi apa itu?",
				"Oh, itu aplikasi kurir di HP saya bunyi."
			),
			card = {
				cardType = "Kartu Tanda Penduduk",
				institusi = "Republik Indonesia",
				nama = "Budi Santoso",
				nomorId = p.idPetugas,
				labelNomorId = "NIK",
				prodiAtauUnit = "Kurir Ekspedisi Resmi",
				angkatanAtauRuang = "Tujuan: Lab Elektronika Gd. E",
				masaBerlaku = p.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Kurir): Nama kurir dan penerima paket (Ilham Saputra) terdaftar resmi di Tab 5.",
		}
	elseif pick == 8 then
		local t = CampusDatabase.PaketDanPerbaikan[2]
		return {
			uid = nextUid(),
			templateKey = "N_AGUS",
			visitorType = "Teknisi",
			displayName = "Agus Pratama",
			shirtColor = t.warnaBaju,
			greeting = "Malam, Pak. Ada laporan AC Ruang Server bermasalah, saya disuruh cek malam ini.",
			cardQuestion = "Tolong tunjukkan ID Teknisi dan surat tugasnya, Pak.",
			cardResponse = "Ini ID Teknisi Sarpras saya beserta nomor surat tugasnya, Pak.",
			reasonQuestion = "Perbaikan di gedung mana dan nomor surat tugasnya berapa?",
			reasonResponse = "Di " .. t.penerima .. " Pak, " .. t.detail .. ".",
			findingNote = "Teknisi Agus Pratama -> " .. t.penerima,
			quirkQuestion = "Tas peralatan yang Bapak bawa kelihatan berat sekali?",
			quirkResponse = "Iya Pak, isinya manifold freon dan kunci-kunci buat bongkar unit AC sentral.",
			quirkSubOptions = buildQuirkSubs(
				"Seragam teknisi Bapak ada noda oli sedikit?",
				"Tadi sore habis servis kompresor AC di gedung rektorat, Pak.",
				"Kenapa jalannya agak miring ke kanan?",
				"Menyeimbangkan tas perkakas besi di bahu kiri saya, Pak.",
				"Bunyi berdengung apa dari tas Bapak?",
				"Oh, multimeter digital saya lupa dimatikan tombolnya."
			),
			card = {
				cardType = "Kartu Tanda Pengenal Pegawai",
				institusi = "Institut Teknologi Kalimantan",
				nama = "Agus Pratama",
				nomorId = t.idPetugas,
				labelNomorId = "ID Teknisi",
				prodiAtauUnit = "Unit Teknisi & Sarpras",
				angkatanAtauRuang = t.penerima,
				masaBerlaku = t.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Teknisi): ID Teknisi TEK-ITK-108 dan surat tugas perbaikan AC Ruang Server cocok dengan Tab 5.",
		}
	elseif pick == 9 then
		local k = CampusDatabase.JadwalKegiatan[1]
		return {
			uid = nextUid(),
			templateKey = "N_RANGGA",
			visitorType = "Tamu Kampus",
			displayName = "Rangga Saputra",
			shirtColor = Color3.fromRGB(70, 95, 115),
			greeting = "Malam, Pak. Saya alumni yang diundang jadi pembicara tamu di rapat evaluasi HMIF.",
			cardQuestion = "Boleh saya lihat KTP atau kartu identitas tamunya?",
			cardResponse = "Silakan Pak, karena saya alumni/tamu saya pakai KTP.",
			reasonQuestion = "Mau ketemu siapa dan acaranya di ruangan mana?",
			reasonResponse = "Diundang oleh PJ " .. k.penanggungJawab .. " untuk acara " .. k.kegiatan .. " di " .. k.ruang .. " jam " .. k.jam .. ".",
			findingNote = "Tamu Alumni Rangga Saputra (HMIF B-102)",
			quirkQuestion = "Kenapa memakai KTP bukan KTM?",
			quirkResponse = "Saya sudah lulus tahun lalu Pak, malam ini diundang pengurus HMIF buat sharing evaluasi.",
			quirkSubOptions = buildQuirkSubs(
				"Pakaian kamu rapi seperti pekerja kantoran?",
				"Iya Pak, saya baru pulang kerja dari kantor langsung mampir ke kampus ITK.",
				"Kenapa melihat-lihat ke arah gedung terus?",
				"Kangen suasana kampus malam hari Pak, sudah setahun sejak lulus.",
				"Tadi suara dering apa?",
				"Kevin Sanjaya barusan chat menanyakan apakah saya sudah sampai di gerbang."
			),
			card = {
				cardType = "Kartu Tanda Penduduk",
				institusi = "Republik Indonesia",
				nama = "Rangga Saputra",
				nomorId = "6471021908010005",
				labelNomorId = "NIK",
				prodiAtauUnit = "Tamu Undangan HMIF ITK",
				angkatanAtauRuang = "Tujuan: " .. k.ruang,
				masaBerlaku = "Seumur Hidup",
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Tamu Kampus): Diizinkan memakai KTP dan terdaftar sebagai tamu undangan rapat HMIF di Tab 3.",
		}
	elseif pick == 10 then
		local r = CampusDatabase.PeminjamanRuangan[3]
		return {
			uid = nextUid(),
			templateKey = "N_SITI",
			visitorType = "Mahasiswa",
			displayName = r.peminjam,
			shirtColor = r.warnaBaju,
			greeting = "Malam Pak, saya mau lanjut mengerjakan maket studio sebentar di " .. r.ruang .. ".",
			cardQuestion = "Boleh saya periksa KTM-nya dulu?",
			cardResponse = "Ini KTM saya, Pak Satpam.",
			reasonQuestion = "Ada jadwal peminjaman studio sampai jam berapa malam ini?",
			reasonResponse = "Saya sudah terdaftar pinjam " .. r.ruang .. " jam " .. r.jam .. " untuk menyelesaikan maket tata kota.",
			findingNote = "Mengaku " .. r.peminjam .. " (" .. r.ruang .. ")",
			quirkQuestion = "Kenapa membawa tabung gambar besar sekali?",
			quirkResponse = "Isinya kertas kalkir dan papan maket studio PWK, Pak.",
			quirkSubOptions = buildQuirkSubs(
				"Jari tangan kamu ada bekas lem semua?",
				"Hehe iya Pak, seharian merakit maket bangunan pakai lem kayu.",
				"Kenapa jalannya hati-hati sekali?",
				"Takut gulungan kertas gambar di tabung ini tertekuk, Pak.",
				"Suara gemerisik apa dari tas kamu?",
				"Itu penggaris besi dan cutter maket saya, Pak."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.peminjam,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Mahasiswa): KTM dan jadwal peminjaman Studio Gambar Siti Nurhaliza sesuai data komputer.",
		}
	elseif pick == 11 then
		local r = CampusDatabase.PenghuniAsrama[4]
		return {
			uid = nextUid(),
			templateKey = "N_AULIA",
			visitorType = "Penghuni Asrama",
			displayName = r.nama,
			shirtColor = r.warnaBaju,
			greeting = "Permisi Pak, saya baru selesai rapat kepanitiaan, mau kembali ke " .. r.kamar .. ".",
			cardQuestion = "Tolong tunjukkan KTM-nya dulu ya.",
			cardResponse = "Silakan Pak, ini KTM saya.",
			reasonQuestion = "Tadi izin kegiatan sampai jam berapa dan di kamar berapa?",
			reasonResponse = "Saya penghuni " .. r.kamar .. " (No. Telp 105), tadi sudah izin rapat kepanitiaan sampai pukul 23:30.",
			findingNote = "Penghuni " .. r.kamar .. " (No. Telp 105)",
			quirkQuestion = "Kelihatannya kamu mengantuk sekali?",
			quirkResponse = "Iya Pak, bahasan rapat kepanitiaannya panjang banget dari habis Isya.",
			quirkSubOptions = buildQuirkSubs(
				"Mata kamu kelihatan sayu mengantuk?",
				"Iya Pak, rapat kepanitiaannya baru saja bubar.",
				"Kenapa memeluk map dokumen terus?",
				"Ini catatan notulensi divisi acara supaya tidak tercecer, Pak.",
				"Suara menguap barusan?",
				"Maaf Pak, sudah tidak sabar istirahat di kamar B-105."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.nama,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = r.kamar,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			relatedDormCode = "B-105",
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Penghuni Asrama): KTM cocok dengan Aulia Rahma (B-105, Telp 105) yang tercatat izin rapat.",
		}
	elseif pick == 12 then
		local r = CampusDatabase.JadwalKegiatan[2]
		return {
			uid = nextUid(),
			templateKey = "N_REZA",
			visitorType = "Mahasiswa Organisasi",
			displayName = r.penanggungJawab,
			shirtColor = r.warnaBaju,
			greeting = "Malam Pak, saya PJ " .. r.organisasi .. ", mau cek persiapan panggung di " .. r.ruang .. ".",
			cardQuestion = "Boleh saya cek KTM penanggung jawabnya?",
			cardResponse = "Siap Pak, ini KTM saya.",
			reasonQuestion = "Kegiatan apa dan sampai jam berapa di Auditorium?",
			reasonResponse = "Persiapan logistik " .. r.organisasi .. " di " .. r.ruang .. " jam " .. r.jam .. ", Pak.",
			findingNote = "PJ " .. r.organisasi .. " (" .. r.ruang .. ")",
			quirkQuestion = "Kenapa membawa gulungan lakban hitam banyak sekali?",
			quirkResponse = "Buat merapikan jalur kabel sound system di panggung Auditorium, Pak.",
			quirkSubOptions = buildQuirkSubs(
				"Kaos kepanitiaan kamu agak berdebu?",
				"Habis angkat properti dekorasi panggung dari gudang himpunan, Pak.",
				"Kenapa mengecek jam tangan terus?",
				"Teman-teman divisi perlengkapan sudah menunggu di pintu Auditorium.",
				"Suara walkie-talkie dari saku kamu?",
				"Iya Pak, HT koordinasi panitia Dies Natalis."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.penanggungJawab,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Mahasiswa Organisasi): Reza Mahendra terdaftar resmi sebagai PJ Panitia Dies Natalis ITK.",
		}
	else
		local r = CampusDatabase.PeminjamanRuangan[2]
		return {
			uid = nextUid(),
			templateKey = "N_ILHAM",
			visitorType = "Mahasiswa",
			displayName = r.peminjam,
			shirtColor = r.warnaBaju,
			greeting = "Malam Pak, saya mau lanjut praktikum mikrokontroler di " .. r.ruang .. ".",
			cardQuestion = "Silakan tunjukkan KTM-nya terlebih dahulu.",
			cardResponse = "Ini KTM saya, Pak.",
			reasonQuestion = "Ada jadwal peminjaman lab sampai jam berapa?",
			reasonResponse = "Saya terdaftar di " .. r.ruang .. " pukul " .. r.jam .. " untuk uji rangkaian sensor.",
			findingNote = "Mengaku " .. r.peminjam .. " (" .. r.ruang .. ")",
			quirkQuestion = "Kotak kecil apa yang kamu pegang itu?",
			quirkResponse = "Kotak komponen resistor dan papan breadboard praktikum saya, Pak.",
			quirkSubOptions = buildQuirkSubs(
				"Kacamata kamu agak berembun?",
				"Habis kena angin malam naik motor dari kos, Pak.",
				"Kenapa memegang kotak plastik itu erat-erat?",
				"Supaya pin IC mikrokontroler di dalamnya tidak bengkok, Pak.",
				"Bunyi klik-klik apa itu?",
				"Saya cuma menekan tutup kotak komponen plastik ini, Pak."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.peminjam,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Mahasiswa): KTM dan peminjaman Lab Elektronika Ilham Saputra cocok dengan data komputer.",
		}
	end
end

function VisitorGenerator.CreateAnomalyVisitor(index: number): VisitorProfile
	local pick = ((index - 1) % 9) + 1

	if pick == 1 then
		local r = CampusDatabase.PeminjamanRuangan[1]
		return {
			uid = nextUid(),
			templateKey = "A_MAHASIGMA",
			visitorType = "Mahasiswa",
			displayName = r.peminjam,
			shirtColor = Color3.fromRGB(45, 75, 130),
			greeting = "Malam, Pak. Mau ambil laptop yang ketinggalan di lab.",
			cardQuestion = "Boleh saya periksa kartu identitasnya terlebih dahulu?",
			cardResponse = "Ini KTM saya, Pak.",
			reasonQuestion = "Malam-malam begini mau ke ruangan mana dan atas nama siapa?",
			reasonResponse = "Mau ke Lab Terpadu Lt. 2 (R.204), atas nama Dimas Anggara.",
			findingNote = "Mengaku Dimas Anggara (R.204)",
			quirkQuestion = "Dari tadi saya perhatikan tatapan kamu kosong dan tidak berkedip sama sekali?",
			quirkResponse = "Berkedip? Oh... maaf Pak, saya lupa kalau manusia biasa harus sering berkedip saat berbicara.",
			quirkSubOptions = buildQuirkSubs(
				"Kamu kok pucat banget dan tidak berkedip?",
				"Pucat? Saya... memang begini dari dulu, Pak. Saya lupa manusia harus berkedip.",
				"Kenapa jalannya kaku sekali seperti melayang?",
				"Begini lebih cepat sampai ke dalam gedung, Pak.",
				"Tadi suara bisikan apa itu?",
				"Suara apa? Saya tidak dengar apa-apa."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = "Dimas Anggara",
				nomorId = "11231099",
				labelNomorId = "NIM",
				prodiAtauUnit = "Teknik Mesin",
				angkatanAtauRuang = "Angkatan 2023",
				masaBerlaku = "Agu 2027",
				cardCount = 1,
				hasWatermark = false,
				mutatedNomorId = "11990000",
				mutatedProdi = "Teknik Gaib",
			},
			isAnomaly = true,
			anomalyType = "Mahasigma",
			consequenceIfAccepted = "WeirdEvent",
			cctvBlackBody = true,
			cctvHintText = "[CCTV 1]: Tubuh pengunjung tampak hitam pekat seluruh badan di rekaman kamera!",
			explanation = "Anomali Mahasigma: NIM (11231099) & Prodi (Teknik Mesin) tidak cocok dengan komputer (11231019 - Informatika), tidak memiliki logo transparan di kartu, berubah saat dibuka ulang, dan tampak hitam satu badan di CCTV.",
		}
	elseif pick == 2 then
		local r = CampusDatabase.PenghuniAsrama[2]
		return {
			uid = nextUid(),
			templateKey = "A_MIMIC",
			visitorType = "Penghuni Asrama",
			displayName = r.nama,
			shirtColor = r.warnaBaju,
			greeting = "Pak, saya anak asrama kamar B-201, tadi habis keluar beli makan.",
			cardQuestion = "Tolong tunjukkan KTM-nya dulu ya.",
			cardResponse = "Ini KTM saya, Pak.",
			reasonQuestion = "Mau kembali ke kamar asrama nomor berapa?",
			reasonResponse = "Saya Nadia Putri, mau balik ke kamar Asrama Putri B-201 (No. Telp 201).",
			findingNote = "Mengaku Nadia Putri (Kamar B-201, No. Telp 201)",
			quirkQuestion = "Cara bicara dan senyummu kelihatan kaku sekali, kamu benar Nadia penghuni kamar B-201?",
			quirkResponse = "Saya benar Nadia dari kamar B-201... wajah dan suara ini sudah saya tiru dengan pas kok, Pak.",
			quirkSubOptions = buildQuirkSubs(
				"Wajah kamu di loket kok kelihatan kaku sekali?",
				"Masa sih Pak? Padahal wajah ini sudah saya tiru semirip mungkin lho.",
				"Kenapa leher kamu miring terus dari tadi?",
				"Tulang leher ini masih belum pas posisinya, Pak.",
				"Kenapa nada bicara kamu datar tanpa intonasi?",
				"Saya sedang melatih pita suara manusia supaya terdengar ramah."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.nama,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = r.kamar,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
				hasWatermark = true,
			},
			relatedDormCode = "B-201",
			isAnomaly = true,
			anomalyType = "Mimic",
			consequenceIfAccepted = "JumpscareKill",
			cctvBlackBody = true,
			cctvHintText = "[CCTV 1]: Sosok di depan loket terlihat hitam pekat satu badan di kamera pengawas!",
			explanation = "Anomali Mimic: Di komputer & saat nomor 201 (Kamar B-201) ditelepon, Nadia Putri yang asli sedang berada di dalam kamarnya sejak pukul 20:00, serta tampak hitam satu badan di CCTV!",
		}
	elseif pick == 3 then
		return {
			uid = nextUid(),
			templateKey = "A_KATING",
			visitorType = "Mahasiswa Organisasi",
			displayName = "Bambang Prakoso",
			shirtColor = Color3.fromRGB(90, 95, 50),
			greeting = "Malam Pak... *prrrt*... eh maaf Pak, saya kating panitia mau rapat malam di Gedung C.",
			cardQuestion = "Bisa lihat kartu identitas mahasiswanya?",
			cardResponse = "Ini KTM saya Pak, saya kating angkatan tua.",
			reasonQuestion = "Organisasi apa dan rapat di ruangan mana malam ini?",
			reasonResponse = "Rapat Himpunan Begadang di Gedung C Ruang C-999 jam 23:30, Pak... *prrrt*.",
			findingNote = "Mengaku Bambang (Rapat Gedung C-999)",
			quirkQuestion = "Tadi suara kentut apa itu? Bau belerang lagi!",
			quirkResponse = "Suara apa Pak? Saya tidak dengar apa-apa kok... *prrrt*... mungkin suara angin hutan belakang Pak!",
			quirkSubOptions = buildQuirkSubs(
				"Kenapa wajah kamu merah menahan sesuatu?",
				"Tidak menahan apa-apa kok Pak, cuma masuk angin sedikit.",
				"Kenapa jalan kamu menjepit begitu?",
				"Celana saya kekecilan Pak... *prrrt*.",
				"Tadi jelas-jelas suara kentut keras banget dari kamu!",
				"Bukan saya Pak! Itu suara engsel gerbang Bapak yang berkarat!"
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = "Bambang Prakoso",
				nomorId = "11179999",
				labelNomorId = "NIM",
				prodiAtauUnit = "Teknik Santai",
				angkatanAtauRuang = "Angkatan 2017",
				masaBerlaku = "Agu 2021",
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = true,
			anomalyType = "Kating Kentut",
			consequenceIfAccepted = "WeirdEvent",
			explanation = "Anomali Kating Kentut: Mengeluarkan suara/gelagat tidak wajar, KTM kedaluwarsa (Agu 2021), dan kegiatan di Gedung C-999 tidak terdaftar.",
		}
	elseif pick == 4 then
		local r = CampusDatabase.PeminjamanRuangan[2]
		return {
			uid = nextUid(),
			templateKey = "A_VOID",
			visitorType = "Mahasiswa",
			displayName = r.peminjam,
			shirtColor = Color3.fromRGB(25, 28, 35),
			greeting = "Malam, Pak. Saya mau masuk ke Lab Elektronika Gedung E.",
			cardQuestion = "Tolong tunjukkan kartu identitasnya dulu.",
			cardResponse = "Silakan pilih salah satu dari tiga kartu ini, Pak... semuanya milik saya.",
			reasonQuestion = "Ada keperluan apa di Lab Elektronika?",
			reasonResponse = "Praktikum mikrokontroler jam 20:00 sampai 23:00 di Lab Elektronika Gedung E.",
			findingNote = "Mengaku Ilham Saputra (Lab Elektronika)",
			quirkQuestion = "Kenapa kamu menyerahkan tiga kartu identitas sekaligus?!",
			quirkResponse = "Karena di dalam tubuh ini kami memang bertiga, Pak Satpam.",
			quirkSubOptions = buildQuirkSubs(
				"Kenapa bayangan tubuhmu gelap pekat sekali?",
				"Cahaya lampu pos Bapak tidak bisa menembus tubuh saya.",
				"Gerakan tangan kamu tadi seperti berbayang ganda?",
				"Mata Bapak saja yang lelah melihat kegelapan.",
				"Kenapa suara kamu bergema seperti suara banyak orang?",
				"Kami berbicara bersamaan supaya Bapak jelas mendengar."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = r.peminjam,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 3,
				hasWatermark = true,
			},
			isAnomaly = true,
			anomalyType = "The Void",
			consequenceIfAccepted = "WeirdEvent",
			cctvBlackBody = true,
			cctvHintText = "[CCTV 1]: Tubuh pengunjung tampak hitam pekat satu badan dengan bayangan berlipat ganda!",
			explanation = "Anomali The Void: Mengeluarkan 3 kartu identitas sekaligus dan terdeteksi hitam satu badan pada CCTV 1.",
		}
	elseif pick == 5 then
		return {
			uid = nextUid(),
			templateKey = "A_SALAHKAMPUS",
			visitorType = "Mahasiswa Organisasi",
			displayName = "Aldo Wijaya",
			shirtColor = Color3.fromRGB(135, 50, 50),
			greeting = "Permisi Pak, kami ada rapat panitia malam ini, boleh masuk?",
			cardQuestion = "Bisa lihat kartu identitas mahasiswanya?",
			cardResponse = "Ini kartu mahasiswa saya, Pak.",
			reasonQuestion = "Rapat organisasi apa dan di gedung mana?",
			reasonResponse = "Mau rapat di Gedung Z Ruang Bawah Tanah jam 23:00, Pak.",
			findingNote = "Mengaku Aldo Wijaya (Rapat Gedung Z)",
			quirkQuestion = "Jaket almamater yang kamu pakai warnanya beda sendiri, kamu yakin mahasiswa ITK?",
			quirkResponse = "Loh, bukannya ini kampus Institut Teknologi Kegelapan ya Pak? Kok gedungnya beda sama di peta saya?",
			quirkSubOptions = buildQuirkSubs(
				"Logo di kartu dan jaket almamater kamu kok warnanya merah gelap?",
				"Ini almamater resmi Institut Teknologi Kegelapan, Pak.",
				"Kenapa kamu kebingungan melihat papan nama gerbang?",
				"Perasaan tadi waktu naik motor tulisannya bukan Kalimantan...",
				"Suara gumaman apa yang kamu baca dari peta itu?",
				"Saya lagi baca peta menuju Gedung Z lantai bawah tanah."
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kegelapan",
				nama = "Aldo Wijaya",
				nomorId = "99241088",
				labelNomorId = "NIM",
				prodiAtauUnit = "Teknik Misteri",
				angkatanAtauRuang = "Angkatan 2024",
				masaBerlaku = "Agu 2028",
				cardCount = 1,
				hasWatermark = false,
			},
			isAnomaly = true,
			anomalyType = "Salah Kampus",
			consequenceIfAccepted = "WeirdEvent",
			explanation = "Anomali Salah Kampus: Institusi pada kartu tertulis 'Institut Teknologi Kegelapan', tidak ada logo transparan resmi, dan tujuan Gedung Z tidak ada di ITK.",
		}
	elseif pick == 6 then
		return {
			uid = nextUid(),
			templateKey = "A_DOSENGAIB",
			visitorType = "Dosen",
			displayName = "Prof. Suryo",
			shirtColor = Color3.fromRGB(55, 60, 65),
			greeting = "Selamat malam... Saya harus mengajar kelas malam di laboratorium lama...",
			cardQuestion = "Mohon izin memeriksa kartu identitas dosennya, Pak.",
			cardResponse = "Kartu saya... sudah dicetak sejak kampus ini belum dibangun.",
			reasonQuestion = "Mengajar di ruangan mana tengah malam begini, Pak?",
			reasonResponse = "Kelas malam pukul 00:00 di Ruang Kuliah Hutan Belakang... mahasiswanya sudah menunggu.",
			findingNote = "Mengaku Prof. Suryo (NIP-00000000)",
			quirkQuestion = "Kenapa saat Bapak datang monitor CCTV di belakang langsung berdesis statik?!",
			quirkResponse = "Kamera elektronik tidak pernah suka merekam kehadiran saya, Pak Satpam.",
			quirkSubOptions = buildQuirkSubs(
				"Pakaian Bapak terlihat kusam seperti dari puluhan tahun lalu?",
				"Mode pakaian tidak penting bagi pengajar abadi, Pak.",
				"Kenapa kaki Bapak hampir tidak menyentuh aspal jalan?",
				"Aspal ini baru dibangun di atas jalur jalan saya dulu.",
				"Suara statik radio apa yang keluar dari sekitar tubuh Bapak?",
				"Itu gangguan frekuensi dari monitor CCTV Bapak di ruang belakang."
			),
			card = {
				cardType = "Kartu Tanda Pengenal Pegawai",
				institusi = "Institut Teknologi Kalimantan",
				nama = "Prof. Suryo",
				nomorId = "NIP-00000000",
				labelNomorId = "NIP",
				prodiAtauUnit = "Fakultas Malam",
				angkatanAtauRuang = "Ruang Hutan Belakang",
				masaBerlaku = "Des 1999",
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = true,
			anomalyType = "Dosen Gaib",
			consequenceIfAccepted = "WeirdEvent",
			causesCctvGlitch = true,
			cctvHintText = "⚠️ [GANGGUAN CCTV]: Sinyal kamera terganggu elektromagnetik sejak pengunjung ini tiba!",
			explanation = "Anomali Dosen Gaib: NIP-00000000 tidak terdaftar di Tab Dosen & Staf, masa berlaku Des 1999, dan memicu gangguan sinyal CCTV.",
		}
	elseif pick == 7 then
		return {
			uid = nextUid(),
			templateKey = "A_KURIRGAIB",
			visitorType = "Kurir",
			displayName = "Kurir Malam",
			shirtColor = Color3.fromRGB(60, 45, 55),
			greeting = "Paket, Pak... Ada kiriman kotak hitam khusus buat penjaga pos malam ini.",
			cardQuestion = "Mana kartu identitas atau resi pengirimannya?",
			cardResponse = "Ini kartu pengantarnya Pak... tanda tangani saja dan terima paketnya.",
			reasonQuestion = "Paket ini dari siapa dan siapa nama penerimanya di jadwal paket?",
			reasonResponse = "Tidak perlu cek Tab Paket di laptop Pak... paket ini memang dikirim khusus dari hutan belakang untuk Bapak.",
			findingNote = "Kurir membawa Paket Hitam untuk Satpam Pos",
			quirkQuestion = "Kenapa dari dalam kotak paket itu terdengar suara detak dan bau amis?!",
			quirkResponse = "Jangan dikocok Pak... isinya mudah marah kalau belum dibuka di dalam pos.",
			quirkSubOptions = buildQuirkSubs(
				"Kenapa topi kurir kamu menutupi seluruh mata?",
				"Saya tidak butuh mata untuk mengantar paket ke pos ini.",
				"Kenapa kotak paketnya bergerak-gerak sendiri?",
				"Isinya hanya tidak sabar ingin bertemu Bapak.",
				"Suara garukan kuku apa dari dalam kardus paket itu?!",
				"Bukan apa-apa Pak, terima saja paketnya sekarang."
			),
			card = {
				cardType = "Kartu Tanda Penduduk",
				institusi = "Ekspedisi Tengah Malam",
				nama = "Kurir #000",
				nomorId = "RESI-666-VOID",
				labelNomorId = "No. Resi",
				prodiAtauUnit = "Pengirim: Hutan Belakang",
				angkatanAtauRuang = "Penerima: Satpam Jaga Malam",
				masaBerlaku = "Des 2020",
				cardCount = 1,
				hasWatermark = false,
			},
			isAnomaly = true,
			anomalyType = "Kurir Gaib",
			consequenceIfAccepted = "KurirDrain",
			explanation = "Anomali Kurir Gaib: Paket tidak terdaftar di Tab 5 Paket & Perbaikan, kartu kedaluwarsa (Des 2020) tanpa logo transparan, dan menguras -15 Sanity jika diterima.",
		}
	elseif pick == 8 then
		return {
			uid = nextUid(),
			templateKey = "A_PANITIASTRES",
			visitorType = "Mahasiswa Organisasi",
			displayName = "Raka Pratama",
			shirtColor = Color3.fromRGB(145, 40, 40),
			greeting = "PAK!! CEPAT BUKA GERBANGNYA SEKARANG!! ACARA SAYA SUDAH BERANTAKAN!!",
			cardQuestion = "Tenang dulu, tunjukkan kartu identitasnya.",
			cardResponse = "INI KARTU SAYA!! JANGAN LAMA-LAMA PERIKSANYA PAK!!",
			reasonQuestion = "Ada kegiatan apa malam-malam begini berteriak di depan pos?",
			reasonResponse = "LPJ SAYA BELUM REVISI!! RUNDOWN ACARA HILANG!! SAYA HARUS MASUK KE SEMUA GEDUNG SEKARANG!!",
			findingNote = "Mengaku Raka Pratama (NIM 11180000)",
			quirkQuestion = "Kenapa kamu berteriak keras sekali dan tanganmu gemetar seperti mau menyerang?!",
			quirkResponse = "JANGAN BANYAK TANYA PAK SATPAM!! BUKA GERBANGNYA KALAU BAPAK MASIH INGIN SELAMAT MALAM INI!!",
			quirkSubOptions = buildQuirkSubs(
				"Mata kamu melotot merah dan urat lehermu menegang?!",
				"SAYA TIDAK TIDUR EMPAT HARI GARA-GARA KEPANITIAAN INI PAK!!",
				"Kenapa kamu memukul-mukul kaca loket pos satpam?!",
				"KARENA BAPAK TERLALU BANYAK TANYA!! CEPAT BUKA!!",
				"Kenapa suara teriakan kamu memekakkan telinga sekali?!",
				"BIAR SEMUA ORANG DI KAMPUS INI DENGAR STRESNYA SAYA!!"
			),
			card = {
				cardType = "Kartu Tanda Mahasiswa",
				institusi = "Institut Teknologi Kalimantan",
				nama = "Raka Pratama",
				nomorId = "11180000",
				labelNomorId = "NIM",
				prodiAtauUnit = "Informatika",
				angkatanAtauRuang = "Angkatan 2018",
				masaBerlaku = "Agu 2022",
				cardCount = 1,
				hasWatermark = true,
			},
			isAnomaly = true,
			anomalyType = "Panitia Stres",
			consequenceIfAccepted = "JumpscareKill",
			explanation = "Anomali Agresif (Panitia Stres): KTM sudah kedaluwarsa (Agu 2022), tidak terdaftar di jadwal kegiatan malam, dan menunjukkan perilaku agresif.",
		}
	else
		return {
			uid = nextUid(),
			templateKey = "A_TEKNISIPALSU",
			visitorType = "Teknisi",
			displayName = "Rudi Hartono",
			shirtColor = Color3.fromRGB(48, 66, 82),
			greeting = "Malam, Pak. Saya teknisi listrik darurat, diminta cek Gardu Listrik & Panel Utama Pos malam ini.",
			cardQuestion = "Tolong tunjukkan ID Teknisi dan surat tugasnya terlebih dahulu, Pak.",
			cardResponse = "Ini kartu pengenal teknisi saya, Pak. Saya cuma butuh masuk sebentar ke area panel listrik.",
			reasonQuestion = "Perbaikan bagian mana dan apakah sudah tercatat di daftar teknisi malam ini?",
			reasonResponse = "Cuma memutus lalu menyambung ulang kabel Gardu Listrik Utama pos, Pak. Tidak usah dicek di laptop, ini perintah mendadak.",
			findingNote = "Mengaku Teknisi Rudi Hartono (Gardu Listrik Utama)",
			quirkQuestion = "Kenapa di sekitar Bapak tercium bau kabel terbakar dan membawa tang pemotong besar?",
			quirkResponse = "Namanya juga kerja di gardu listrik, Pak... sebentar lagi lampu pos ini memang waktunya dipadamkan.",
			quirkSubOptions = buildQuirkSubs(
				"Kartu pengenal Bapak kok agak pudar dan tanggal berlakunya sudah lewat?",
				"Oh, itu cuma kartu lama yang belum sempat saya cetak ulang di kantor pusat.",
				"Kenapa Bapak terus melirik ke arah kotak Gardu Listrik di luar pos?",
				"Saya hanya memastikan kabel mana yang paling cepat diputus begitu gerbang dibuka.",
				"Tadi Bapak bergumam soal memadamkan listrik pos?",
				"Bukan apa-apa Pak, cuma menguji apakah cadangan listrik pos Bapak masih berfungsi."
			),
			card = {
				cardType = "Kartu Tanda Pengenal Pegawai",
				institusi = "Institut Teknologi Kalimantan",
				nama = "Rudi Hartono",
				nomorId = "TEK-ITK-999",
				labelNomorId = "ID Teknisi",
				prodiAtauUnit = "Teknisi Listrik",
				angkatanAtauRuang = "Gardu Listrik Utama",
				masaBerlaku = "Des 2022",
				cardCount = 1,
				hasWatermark = false,
			},
			isAnomaly = true,
			anomalyType = "Teknisi Palsu",
			consequenceIfAccepted = "BlackoutTrigger",
			explanation = "Anomali Teknisi Palsu: ID TEK-ITK-999 tidak terdaftar di Tab 5 Paket & Teknisi, kartu tanpa logo transparan resmi dan sudah kedaluwarsa (Des 2022), serta menyabotase Gardu Listrik saat diterima masuk.",
		}
	end
end

local function buildShiftCampusDataForVisitors(visitors: { VisitorProfile }): ShiftCampusData
	local keysPresent: { [string]: boolean } = {}
	for _, v in ipairs(visitors) do
		if v.templateKey then
			keysPresent[v.templateKey] = true
		end
	end

	local asramaList: { ShiftAsramaRecord } = {}
	local pinjamList: { ShiftPinjamRuangRecord } = {}
	local kegiatanList: { ShiftKegiatanRecord } = {}
	local dosenStafList: { ShiftDosenStafRecord } = {}
	local paketList: { ShiftPaketTeknisiRecord } = {}

	local addedAsrama: { [string]: boolean } = {}
	local addedPinjam: { [string]: boolean } = {}
	local addedKegiatan: { [string]: boolean } = {}
	local addedDosenStaf: { [string]: boolean } = {}
	local addedPaket: { [string]: boolean } = {}

	local function addAsramaByIndex(idx: number)
		local r = CampusDatabase.PenghuniAsrama[idx]
		if r and not addedAsrama[r.kodeKamar] then
			addedAsrama[r.kodeKamar] = true
			table.insert(asramaList, {
				nama = r.nama,
				nim = r.nim,
				prodi = r.prodi,
				kamar = r.kamar,
				kodeKamar = r.kodeKamar,
				nomorTelepon = r.nomorTelepon,
				masaBerlaku = r.masaBerlaku,
				keterangan = r.keterangan,
				statusTeleponDefault = r.statusTeleponDefault,
				pesanTeleponDefault = r.pesanTeleponDefault,
			})
		end
	end

	local function addPinjamByIndex(idx: number)
		local r = CampusDatabase.PeminjamanRuangan[idx]
		if r and not addedPinjam[r.nim] then
			addedPinjam[r.nim] = true
			table.insert(pinjamList, {
				peminjam = r.peminjam,
				nim = r.nim,
				prodi = r.prodi,
				ruang = r.ruang,
				jam = r.jam,
				keperluan = r.keperluan,
			})
		end
	end

	local function addKegiatanByIndex(idx: number, includeRanggaGuest: boolean)
		local r = CampusDatabase.JadwalKegiatan[idx]
		if r and not addedKegiatan[r.organisasi] then
			addedKegiatan[r.organisasi] = true
			local tamuText = r.tamuUndangan or "Tidak ada tamu luar"
			if idx == 1 and not includeRanggaGuest then
				tamuText = "Tidak ada tamu luar"
			end
			table.insert(kegiatanList, {
				organisasi = r.organisasi,
				penanggungJawab = r.penanggungJawab,
				nim = r.nim,
				ruang = r.ruang,
				jam = r.jam,
				tamuUndangan = tamuText,
			})
		end
	end

	local function addDosenStafByIndex(idx: number)
		local r = CampusDatabase.DosenDanStaf[idx]
		if r and not addedDosenStaf[r.idStaf] then
			addedDosenStaf[r.idStaf] = true
			table.insert(dosenStafList, {
				nama = r.nama,
				idStaf = r.idStaf,
				unit = r.unit,
				ruang = r.ruang,
				jadwal = r.jadwal,
			})
		end
	end

	local function addPaketByIndex(idx: number)
		local r = CampusDatabase.PaketDanPerbaikan[idx]
		if r and not addedPaket[r.idPetugas] then
			addedPaket[r.idPetugas] = true
			table.insert(paketList, {
				kategori = r.kategori,
				petugas = r.petugas,
				idPetugas = r.idPetugas,
				penerima = r.penerima,
				detail = r.detail,
			})
		end
	end

	local function countTotalCampusRecords(): number
		return #asramaList + #pinjamList + #kegiatanList + #dosenStafList + #paketList
	end

	local ranggaComing = keysPresent["N_RANGGA"] == true
	for _, v in ipairs(visitors) do
		local k = v.templateKey
		if k == "N_DIMAS" or k == "A_MAHASIGMA" then
			addPinjamByIndex(1)
		elseif k == "N_RIZKY" then
			addAsramaByIndex(1)
		elseif k == "A_MIMIC" then
			addAsramaByIndex(2)
		elseif k == "N_SURYO" then
			addAsramaByIndex(3)
		elseif k == "N_AULIA" then
			addAsramaByIndex(4)
		elseif k == "N_KEVIN" or k == "N_RANGGA" then
			addKegiatanByIndex(1, ranggaComing)
		elseif k == "N_REZA" then
			addKegiatanByIndex(2, false)
		elseif k == "N_HENDRA" then
			addDosenStafByIndex(1)
		elseif k == "N_SLAMET" then
			addDosenStafByIndex(2)
		elseif k == "N_BUDI" then
			addPaketByIndex(1)
		elseif k == "N_AGUS" then
			addPaketByIndex(2)
		elseif k == "N_SITI" then
			addPinjamByIndex(3)
		elseif k == "N_ILHAM" or k == "A_VOID" then
			addPinjamByIndex(2)
		end
	end

	-- Pastikan untuk setiap anomali non-peniru tetap ada data pembanding resmi di kategori yang relevan
	-- sehingga jumlah Data Kampus selalu mengikuti jumlah pengunjung yang akan datang!
	local targetTotal = #visitors
	for _, v in ipairs(visitors) do
		if countTotalCampusRecords() >= targetTotal then
			break
		end
		local k = v.templateKey
		if k == "A_DOSENGAIB" then
			for idx = 1, #CampusDatabase.DosenDanStaf do
				local before = countTotalCampusRecords()
				addDosenStafByIndex(idx)
				if countTotalCampusRecords() > before then
					break
				end
			end
		elseif k == "A_TEKNISIPALSU" then
			local before = countTotalCampusRecords()
			addPaketByIndex(2)
			if countTotalCampusRecords() == before then
				addPaketByIndex(1)
			end
		elseif k == "A_KURIRGAIB" then
			local before = countTotalCampusRecords()
			addPaketByIndex(1)
			if countTotalCampusRecords() == before then
				addPaketByIndex(2)
			end
		elseif k == "A_KATING" or k == "A_SALAHKAMPUS" or k == "A_PANITIASTRES" then
			local addedOne = false
			for idx = 1, #CampusDatabase.JadwalKegiatan do
				local before = countTotalCampusRecords()
				addKegiatanByIndex(idx, ranggaComing)
				if countTotalCampusRecords() > before then
					addedOne = true
					break
				end
			end
			if not addedOne then
				for idx = 1, #CampusDatabase.PeminjamanRuangan do
					local before = countTotalCampusRecords()
					addPinjamByIndex(idx)
					if countTotalCampusRecords() > before then
						break
					end
				end
			end
		end
	end

	-- Jika jumlah data masih kurang dari jumlah pengunjung, lengkapi secara acak dari entri resmi yang belum dipakai
	if countTotalCampusRecords() < targetTotal then
		type PoolEntry = { cat: string, idx: number }
		local unusedPool: { PoolEntry } = {}
		for idx, r in ipairs(CampusDatabase.PenghuniAsrama) do
			if not addedAsrama[r.kodeKamar] then
				table.insert(unusedPool, { cat = "Asrama", idx = idx })
			end
		end
		for idx, r in ipairs(CampusDatabase.PeminjamanRuangan) do
			if not addedPinjam[r.nim] then
				table.insert(unusedPool, { cat = "Pinjam", idx = idx })
			end
		end
		for idx, r in ipairs(CampusDatabase.JadwalKegiatan) do
			if not addedKegiatan[r.organisasi] then
				table.insert(unusedPool, { cat = "Kegiatan", idx = idx })
			end
		end
		for idx, r in ipairs(CampusDatabase.DosenDanStaf) do
			if not addedDosenStaf[r.idStaf] then
				table.insert(unusedPool, { cat = "DosenStaf", idx = idx })
			end
		end
		for idx, r in ipairs(CampusDatabase.PaketDanPerbaikan) do
			if not addedPaket[r.idPetugas] then
				table.insert(unusedPool, { cat = "Paket", idx = idx })
			end
		end
		for i = #unusedPool, 2, -1 do
			local j = math.random(1, i)
			unusedPool[i], unusedPool[j] = unusedPool[j], unusedPool[i]
		end
		for _, entry in ipairs(unusedPool) do
			if countTotalCampusRecords() >= targetTotal then
				break
			end
			if entry.cat == "Asrama" then
				addAsramaByIndex(entry.idx)
			elseif entry.cat == "Pinjam" then
				addPinjamByIndex(entry.idx)
			elseif entry.cat == "Kegiatan" then
				addKegiatanByIndex(entry.idx, ranggaComing)
			elseif entry.cat == "DosenStaf" then
				addDosenStafByIndex(entry.idx)
			elseif entry.cat == "Paket" then
				addPaketByIndex(entry.idx)
			end
		end
	end

	return {
		PenghuniAsrama = asramaList,
		PeminjamanRuangan = pinjamList,
		JadwalKegiatan = kegiatanList,
		DosenDanStaf = dosenStafList,
		PaketDanPerbaikan = paketList,
	}
end

function VisitorGenerator.GenerateShiftRoster(count: number, shiftNum: number?): ({ VisitorProfile }, ShiftCampusData)
	local anomalyPool = { 1, 2, 3, 4, 5, 6, 7, 8, 9 }
	for i = #anomalyPool, 2, -1 do
		local j = math.random(1, i)
		anomalyPool[i], anomalyPool[j] = anomalyPool[j], anomalyPool[i]
	end

	local currentShift = shiftNum or 1
	local anomalyTargetCount = 0
	if currentShift <= 1 then
		anomalyTargetCount = 0
	elseif currentShift == 2 or count == 3 then
		anomalyTargetCount = 1
	elseif currentShift == 3 or count == 4 then
		anomalyTargetCount = math.random(1, 2)
	else
		anomalyTargetCount = math.random(2, 3)
	end

	local chosenAnomalies: { VisitorProfile } = {}
	local blockedNormalPicks: { [number]: boolean } = {}
	for i = 1, anomalyTargetCount do
		local aPick = anomalyPool[((i - 1) % #anomalyPool) + 1]
		local aProf = VisitorGenerator.CreateAnomalyVisitor(aPick)
		table.insert(chosenAnomalies, aProf)
		-- Hindari pengunjung asli dan penirunya datang bersamaan di shift yang sama
		if aPick == 1 then
			blockedNormalPicks[1] = true -- Dimas Anggara
		elseif aPick == 4 then
			blockedNormalPicks[13] = true -- Ilham Saputra
		end
	end

	local normalPool: { number } = {}
	for nPick = 1, 13 do
		if not blockedNormalPicks[nPick] then
			table.insert(normalPool, nPick)
		end
	end
	for i = #normalPool, 2, -1 do
		local j = math.random(1, i)
		normalPool[i], normalPool[j] = normalPool[j], normalPool[i]
	end

	local normalTargetCount = math.max(0, count - #chosenAnomalies)
	local combined: { VisitorProfile } = {}
	for _, aProf in ipairs(chosenAnomalies) do
		table.insert(combined, aProf)
	end
	for i = 1, normalTargetCount do
		local nPick = normalPool[((i - 1) % #normalPool) + 1]
		table.insert(combined, VisitorGenerator.CreateNormalVisitor(nPick))
	end

	-- Acak urutan kedatangan pengunjung di shift ini
	for i = #combined, 2, -1 do
		local j = math.random(1, i)
		combined[i], combined[j] = combined[j], combined[i]
	end

	local shiftCampusData = buildShiftCampusDataForVisitors(combined)
	return combined, shiftCampusData
end

function VisitorGenerator.GenerateShiftList(count: number, shiftNum: number?): { VisitorProfile }
	local list, _ = VisitorGenerator.GenerateShiftRoster(count, shiftNum)
	return list
end

local function copyQuirkSubOptions(src: {
	Penampilan: QuirkSubOption,
	GerakGerik: QuirkSubOption,
	Suara: QuirkSubOption,
})
	return {
		Penampilan = { question = src.Penampilan.question, response = src.Penampilan.response },
		GerakGerik = { question = src.GerakGerik.question, response = src.GerakGerik.response },
		Suara = { question = src.Suara.question, response = src.Suara.response },
	}
end

local function copySanitizedCard(card: CardData): ClientCardData
	return {
		cardType = card.cardType,
		institusi = card.institusi,
		nama = card.nama,
		nomorId = card.nomorId,
		labelNomorId = card.labelNomorId,
		prodiAtauUnit = card.prodiAtauUnit,
		angkatanAtauRuang = card.angkatanAtauRuang,
		masaBerlaku = card.masaBerlaku,
		cardCount = card.cardCount,
		hasWatermark = card.hasWatermark,
	}
end

function VisitorGenerator.SanitizeForClient(v: VisitorProfile, includeCard: boolean?): ClientVisitorProfile
	local cardCopy: ClientCardData? = if includeCard then copySanitizedCard(v.card) else nil
	return {
		uid = v.uid,
		visitorType = v.visitorType,
		displayName = v.displayName,
		greeting = v.greeting,
		cardQuestion = v.cardQuestion,
		cardResponse = v.cardResponse,
		reasonQuestion = v.reasonQuestion,
		reasonResponse = v.reasonResponse,
		findingNote = v.findingNote,
		quirkQuestion = v.quirkQuestion,
		quirkResponse = v.quirkResponse,
		quirkSubOptions = copyQuirkSubOptions(v.quirkSubOptions),
		card = cardCopy,
		relatedDormCode = v.relatedDormCode,
		cctvHintText = v.cctvHintText,
		cctvBlackBody = v.cctvBlackBody,
	}
end

return VisitorGenerator
