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
}

export type VisitorProfile = {
	uid: string,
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
	consequenceIfAccepted: "None" | "WeirdEvent" | "KurirDrain" | "JumpscareKill",
	causesCctvGlitch: boolean?,
	cctvHintText: string?,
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
	local pick = ((index - 1) % 9) + 1

	if pick == 1 then
		local r = CampusDatabase.PeminjamanRuangan[1]
		return {
			uid = nextUid(),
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = r.peminjam,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Mahasiswa): KTM dan jadwal peminjaman R.204 cocok dengan data komputer.",
		}
	elseif pick == 2 then
		local r = CampusDatabase.PenghuniAsrama[1]
		return {
			uid = nextUid(),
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = r.nama,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = r.kamar,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = r.penanggungJawab,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Mahasiswa Organisasi): Nama PJ, NIM, dan jadwal rapat HMIF cocok dengan komputer.",
		}
	elseif pick == 4 then
		local r = CampusDatabase.DosenDanStaf[1]
		return {
			uid = nextUid(),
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
				cardType = "ID Dosen / Staf",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = r.nama,
				nomorId = r.idStaf,
				labelNomorId = "NIP",
				prodiAtauUnit = r.unit,
				angkatanAtauRuang = r.ruang,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Dosen): NIP dan jadwal lembur Dr. Hendra Wijaya cocok dengan Tab Dosen & Staf.",
		}
	elseif pick == 5 then
		local r = CampusDatabase.DosenDanStaf[2]
		return {
			uid = nextUid(),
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
				cardType = "ID Dosen / Staf",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = r.nama,
				nomorId = r.idStaf,
				labelNomorId = "ID Staf",
				prodiAtauUnit = r.unit,
				angkatanAtauRuang = r.ruang,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Staf Kampus): ID Staf Pak Slamet Riyadi terdaftar resmi di Tab Dosen & Staf.",
		}
	elseif pick == 6 then
		local anak = CampusDatabase.PenghuniAsrama[3]
		return {
			uid = nextUid(),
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
				cardType = "KTP (Kartu Tanda Penduduk)",
				institusi = "PROVINSI KALIMANTAN TIMUR",
				nama = "Suryo Setiawan",
				nomorId = "6471051405750003",
				labelNomorId = "NIK",
				prodiAtauUnit = "Wali Mahasiswa (" .. anak.nama .. ")",
				angkatanAtauRuang = "Tujuan: " .. anak.kamar,
				masaBerlaku = "Seumur Hidup",
				cardCount = 1,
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
				cardType = "KTP / ID Kurir Ekspedisi",
				institusi = "PROVINSI KALIMANTAN TIMUR",
				nama = "Budi Santoso",
				nomorId = p.idPetugas,
				labelNomorId = "NIK",
				prodiAtauUnit = "Kurir Ekspedisi Resmi",
				angkatanAtauRuang = "Tujuan: Lab Elektronika Gd. E",
				masaBerlaku = p.masaBerlaku,
				cardCount = 1,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Kurir): Nama kurir dan penerima paket (Ilham Saputra) terdaftar resmi di Tab 5.",
		}
	elseif pick == 8 then
		local t = CampusDatabase.PaketDanPerbaikan[2]
		return {
			uid = nextUid(),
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
				cardType = "ID Staf / Teknisi Kampus",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = "Agus Pratama",
				nomorId = t.idPetugas,
				labelNomorId = "ID Teknisi",
				prodiAtauUnit = "Unit Teknisi & Sarpras",
				angkatanAtauRuang = t.penerima,
				masaBerlaku = t.masaBerlaku,
				cardCount = 1,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Teknisi): ID Teknisi TEK-ITK-108 dan surat tugas perbaikan AC Ruang Server cocok dengan Tab 5.",
		}
	else
		local k = CampusDatabase.JadwalKegiatan[1]
		return {
			uid = nextUid(),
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
				cardType = "KTP (Tamu Kampus / Alumni)",
				institusi = "PROVINSI KALIMANTAN TIMUR",
				nama = "Rangga Saputra",
				nomorId = "6471021908010005",
				labelNomorId = "NIK",
				prodiAtauUnit = "Tamu Undangan HMIF ITK",
				angkatanAtauRuang = "Tujuan: " .. k.ruang .. " (PJ: " .. k.penanggungJawab .. ")",
				masaBerlaku = "Seumur Hidup",
				cardCount = 1,
			},
			isAnomaly = false,
			consequenceIfAccepted = "None",
			explanation = "Pengunjung Normal (Tamu Kampus): Diizinkan memakai KTP dan terdaftar sebagai tamu undangan rapat HMIF di Tab 3.",
		}
	end
end

function VisitorGenerator.CreateAnomalyVisitor(index: number): VisitorProfile
	local pick = ((index - 1) % 8) + 1

	if pick == 1 then
		local r = CampusDatabase.PeminjamanRuangan[1]
		return {
			uid = nextUid(),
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = "Dimas Anggara",
				nomorId = "11231099",
				labelNomorId = "NIM",
				prodiAtauUnit = "Teknik Mesin",
				angkatanAtauRuang = "Angkatan 2023",
				masaBerlaku = "Agu 2027",
				cardCount = 1,
				mutatedNomorId = "11990000",
				mutatedProdi = "Teknik Gaib",
			},
			isAnomaly = true,
			anomalyType = "Mahasigma",
			consequenceIfAccepted = "WeirdEvent",
			explanation = "Anomali Mahasigma: NIM (11231099) & Prodi (Teknik Mesin) tidak cocok dengan komputer (11231019 - Informatika) dan berubah saat kartu dibuka ulang.",
		}
	elseif pick == 2 then
		local r = CampusDatabase.PenghuniAsrama[2]
		return {
			uid = nextUid(),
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = r.nama,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = r.kamar,
				masaBerlaku = r.masaBerlaku,
				cardCount = 1,
			},
			relatedDormCode = "B-201",
			isAnomaly = true,
			anomalyType = "Mimic",
			consequenceIfAccepted = "JumpscareKill",
			explanation = "Anomali Mimic: Di komputer & saat nomor 201 (Kamar B-201) ditelepon, Nadia Putri yang asli sedang berada di dalam kamarnya sejak pukul 20:00!",
		}
	elseif pick == 3 then
		return {
			uid = nextUid(),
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = "Bambang Prakoso",
				nomorId = "11179999",
				labelNomorId = "NIM",
				prodiAtauUnit = "Teknik Santai",
				angkatanAtauRuang = "Angkatan 2017",
				masaBerlaku = "Agu 2021",
				cardCount = 1,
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
				cardType = "KTM (Diserahkan 3 Kartu Sekaligus)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = r.peminjam,
				nomorId = r.nim,
				labelNomorId = "NIM",
				prodiAtauUnit = r.prodi,
				angkatanAtauRuang = "Angkatan " .. r.angkatan,
				masaBerlaku = r.masaBerlaku,
				cardCount = 3,
			},
			isAnomaly = true,
			anomalyType = "The Void",
			consequenceIfAccepted = "WeirdEvent",
			cctvHintText = "⚠️ [CCTV 1]: Bayangan pengunjung di loket tampak berlipat ganda & memanjang tidak wajar!",
			explanation = "Anomali The Void: Mengeluarkan 3 kartu identitas sekaligus dan terdeteksi bayangan hitam tidak wajar pada CCTV 1.",
		}
	elseif pick == 5 then
		return {
			uid = nextUid(),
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KEGELAPAN",
				nama = "Aldo Wijaya",
				nomorId = "99241088",
				labelNomorId = "NIM",
				prodiAtauUnit = "Teknik Misteri",
				angkatanAtauRuang = "Angkatan 2024",
				masaBerlaku = "Agu 2028",
				cardCount = 1,
			},
			isAnomaly = true,
			anomalyType = "Salah Kampus",
			consequenceIfAccepted = "WeirdEvent",
			explanation = "Anomali Salah Kampus: Institusi pada kartu tertulis 'Institut Teknologi Kegelapan' dan tujuan Gedung Z tidak ada di ITK.",
		}
	elseif pick == 6 then
		return {
			uid = nextUid(),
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
				cardType = "ID Dosen / Staf",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = "Prof. Suryo",
				nomorId = "NIP-00000000",
				labelNomorId = "NIP",
				prodiAtauUnit = "Fakultas Malam",
				angkatanAtauRuang = "Ruang Hutan Belakang",
				masaBerlaku = "Des 1999",
				cardCount = 1,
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
				cardType = "KTP / ID Kurir Ekspedisi",
				institusi = "EKSPEDISI TENGAH MALAM",
				nama = "Kurir #000",
				nomorId = "RESI-666-VOID",
				labelNomorId = "No. Resi",
				prodiAtauUnit = "Pengirim: Hutan Belakang",
				angkatanAtauRuang = "Penerima: Satpam Jaga Malam",
				masaBerlaku = "Des 2020",
				cardCount = 1,
			},
			isAnomaly = true,
			anomalyType = "Kurir Gaib",
			consequenceIfAccepted = "KurirDrain",
			explanation = "Anomali Kurir Gaib: Paket tidak terdaftar di Tab 5 Paket & Perbaikan dan menguras -15 Sanity jika diterima.",
		}
	else
		return {
			uid = nextUid(),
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
				cardType = "KTM (Kartu Tanda Mahasiswa)",
				institusi = "INSTITUT TEKNOLOGI KALIMANTAN",
				nama = "Raka Pratama",
				nomorId = "11180000",
				labelNomorId = "NIM",
				prodiAtauUnit = "Informatika",
				angkatanAtauRuang = "Angkatan 2018",
				masaBerlaku = "Agu 2022",
				cardCount = 1,
			},
			isAnomaly = true,
			anomalyType = "Panitia Stres",
			consequenceIfAccepted = "JumpscareKill",
			explanation = "Anomali Agresif (Panitia Stres): KTM sudah kedaluwarsa (Agu 2022), tidak terdaftar di jadwal kegiatan malam, dan menunjukkan perilaku agresif.",
		}
	end
end

-- Mengacak urutan dan tipe pengunjung sepenuhnya setiap shift dimulai agar pemain tidak bisa menebak pola
-- Khusus Shift 1 (Perkenalan): TIDAK ADA pengunjung anomali (0 anomali, semuanya pengunjung normal).
function VisitorGenerator.GenerateShiftList(count: number, shiftNum: number?): { VisitorProfile }
	local normalPool = { 1, 2, 3, 4, 5, 6, 7, 8, 9 }
	local anomalyPool = { 1, 2, 3, 4, 5, 6, 7, 8 }

	-- Acak urutan pool normal & anomali (Fisher-Yates shuffle)
	for i = #normalPool, 2, -1 do
		local j = math.random(1, i)
		normalPool[i], normalPool[j] = normalPool[j], normalPool[i]
	end
	for i = #anomalyPool, 2, -1 do
		local j = math.random(1, i)
		anomalyPool[i], anomalyPool[j] = anomalyPool[j], anomalyPool[i]
	end

	-- Khusus Shift 1 tidak ada pengunjung anomali (0 anomali)
	local currentShift = shiftNum or 1
	local anomalyTargetCount = 0
	if currentShift <= 1 then
		anomalyTargetCount = 0 -- Shift 1 (Perkenalan): 0 Anomali (semua pengunjung normal)
	elseif currentShift == 2 or count <= 4 then
		anomalyTargetCount = math.random(1, 2) -- Shift 2 (4 pengunjung: 1-2 Anomali)
	else
		anomalyTargetCount = math.random(2, 3) -- Shift 3+ (6 pengunjung: 2-3 Anomali)
	end
	local slotIsAnomaly: { boolean } = {}
	for i = 1, count do
		slotIsAnomaly[i] = (i <= anomalyTargetCount)
	end
	for i = count, 2, -1 do
		local j = math.random(1, i)
		slotIsAnomaly[i], slotIsAnomaly[j] = slotIsAnomaly[j], slotIsAnomaly[i]
	end

	local list: { VisitorProfile } = {}
	local nIdx = 1
	local aIdx = 1
	for i = 1, count do
		if slotIsAnomaly[i] then
			table.insert(list, VisitorGenerator.CreateAnomalyVisitor(anomalyPool[aIdx]))
			aIdx = (aIdx % #anomalyPool) + 1
		else
			table.insert(list, VisitorGenerator.CreateNormalVisitor(normalPool[nIdx]))
			nIdx = (nIdx % #normalPool) + 1
		end
	end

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
	}
end

return VisitorGenerator
