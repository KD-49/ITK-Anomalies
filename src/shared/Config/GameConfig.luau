--!strict
-- GameConfig.luau
-- Konfigurasi utama permainan ITK Anomalies:
-- 1. Progresi jumlah pengunjung bertahap: Shift 1 = 2 orang, Shift 2 & 3 = 4 orang, Shift 4+ = 6 orang
-- 2. Katalog Item Toko & Pos Satpam (Inventori maks 6 slot tanpa tumpuk):
--    Air Putih (+5% Sanity, gratis dari Galon Dispenser Pos CD 60 dtk atau 20 Coins di Toko),
--    Teh Hangat (+15% Sanity), Mie (+20% Sanity), Kopi Hitam (+35% Sanity),
--    Pentungan (1x pakai usir anomali agresif), serta fasilitas Robux Pos Satpam.

local GameConfig = {}

GameConfig.SHIFT = {
	START_HOUR = 22, -- Shift mulai pukul 22:00 WITA
	END_HOUR = 6, -- Shift berakhir pukul 06:00 WITA
	NEXT_VISITOR_DELAY = 3.5, -- Jeda detik sebelum pengunjung berikutnya datang
	BLACKOUT_TIME_LIMIT = 45, -- Batas waktu hitung mundur (detik) perbaikan gardu sebelum terkena Jumpscare Anomali
}

-- Jumlah pengunjung bertahap sesuai shift:
-- Shift 1 (Perkenalan) = 2 pengunjung
-- Shift 2 & Shift 3 = 4 pengunjung
-- Shift 4, 5, dan seterusnya = 6 pengunjung
function GameConfig.GetVisitorsForShift(shiftNumber: number): number
	if shiftNumber <= 1 then
		return 2
	elseif shiftNumber <= 3 then
		return 4
	else
		return 6
	end
end

GameConfig.SANITY = {
	MAX = 100,
	INITIAL = 100,
	DECISION_COST = 1,
	ANOMALY_INDICATOR_COST = 5,
	CCTV_GLITCH_COST = 3,
	BLACKOUT_INITIAL_COST = 5,
	BLACKOUT_TICK_COST = 1,
	BLACKOUT_TICK_INTERVAL = 1.5,
	KURIR_GAIB_COST = 15,
	AGGRESSIVE_HIT_COST = 8,
	REPAIR_BONUS = 5,
	WATER_DISPENSER_RESTORE = 5, -- Minum Air Putih di Pos Satpam: +5 Sanity
	WATER_DISPENSER_COOLDOWN = 60, -- Cooldown Air Putih: 60 detik (1 menit)
}

GameConfig.SCORING = {
	STARTING_COINS = 0, -- Di awal Shift 1 coins masih 0 (baru didapat setelah shift selesai)
	BASE_SALARY = 80,
	CORRECT_DECISION = 5,
	ANOMALY_PASSED = -10,
	NORMAL_REJECTED = -4,
	RANK_S_BONUS = 50,
	RANK_A_BONUS = 25,
	MIN_SALARY = 50,
}

-- ID Developer Product / GamePass Robux untuk Mesin Kopi & Pentungan 3x Pakai di Pos Satpam
GameConfig.ROBUX_PRODUCTS = {
	COFFEE_MACHINE_DEV_PRODUCT_ID = 3747348865,
	PENTUNGAN_3X_DEV_PRODUCT_ID = 3747349073,
	COFFEE_ROBUX_PRICE_TEXT = "75 Robux",
	PENTUNGAN_3X_ROBUX_PRICE_TEXT = "145 Robux",
}

-- Fasilitas di dalam Pos Satpam (Dispenser Air, Mesin Kopi Robux, Pentungan Robux)
GameConfig.FACILITY = {
	WATER_DISPENSER_RESTORE = 5, -- +5 Sanity sekali minum
	WATER_DISPENSER_COOLDOWN = 60, -- 1 menit
	COFFEE_ROBUX_PRODUCT_ID = 3747348865, -- Kopi
	COFFEE_ROBUX_PRICE = 75,
	PENTUNGAN_ROBUX_PRODUCT_ID = 3747349073, -- Tongkat satpam
	PENTUNGAN_ROBUX_PRICE = 145,
	PENTUNGAN_ROBUX_USES = 3,
}

-- Pengaturan cutscene serangan Anomali Agresif
GameConfig.CHASE = {
	REVEAL_DURATION = 1.4, -- detik anomali menoleh pelan ke arah pemain sebelum mengejar
	START_SPEED = 12, -- kecepatan awal mengejar (stud/detik)
	MAX_SPEED = 30, -- kecepatan maksimum
	ACCELERATION = 9, -- pertambahan kecepatan per detik
	CATCH_DISTANCE = 2.8, -- jarak dianggap tertangkap
	MAX_CHASE_TIME = 6, -- batas waktu kejar
	CAUGHT_TO_GAMEOVER_DELAY = 1.9, -- durasi jumpscare sebelum layar Game Over
}

-- Pengaturan pengejaran Anomali OwO pada akhir Shift 5 (Gedung A / Gedung B)
GameConfig.SHIFT5_OWO = {
	PLAYER_WALK_SPEED = 16,
	PLAYER_SPRINT_SPEED = 23.5, -- Kecepatan lari pemain saat menahan Shift
	CHASE_SPEED = 20.5, -- Lebih cepat dari jalan biasa (16), tapi pemain bisa kabur dengan lari (Shift)
	CATCH_DISTANCE = 3.6, -- Jarak horizontal tertangkap
	CATCH_MAX_Y_DIFF = 4.8, -- Maks selisih tinggi agar tidak menembus lantai
	START_GRACE_SECONDS = 2.0, -- Jeda singkat setelah teleport sebelum OwO mulai berlari
	CAUGHT_TO_GAMEOVER_DELAY = 2.4, -- Durasi cutscene + audio "Sorry ye" sebelum Game Over
	SOUNDBOARD_INITIAL_DELAY_MIN = 8, -- Jeda awal sebelum soundboard pertama (detik)
	SOUNDBOARD_INITIAL_DELAY_MAX = 14,
	SOUNDBOARD_INTERVAL_MIN = 14, -- Jeda antar soundboard saat mengejar (detik)
	SOUNDBOARD_INTERVAL_MAX = 24,
}

-- Konfigurasi Audio Shift 5 (Isi rbxassetid:// setelah upload 5 file MP3 di folder audio_assets/ ke Asset Manager Roblox,
-- ATAU taruh objek Sound di SoundService dengan nama: MemoryOfMe, SorryYe, HeyAntekAntekAsing, HidupJokowi, RakyatDesaDolar)
GameConfig.SHIFT5_AUDIO = {
	-- Lagu utama "Memory of Me" (diputar pelan selama shift biasa, dan sedikit lebih jelas saat investigasi/dikejar OwO)
	MEMORY_OF_ME_ID = "",
	SHIFT_BGM_VOLUME = 0.24,
	MEMORY_OF_ME_VOLUME = 0.40,

	-- Suara pertama kali OwO melihat pemain: "Hey antek-antek asing!"
	ANTEK_ASING_ID = "",
	ANTEK_ASING_VOLUME = 1.0,

	-- Khusus audio "Sorry ye" — HANYA diputar saat pemain tertangkap oleh Anomali OwO!
	SORRY_YE_ID = "",
	SORRY_YE_VOLUME = 1.0,

	-- Soundboard acak di sela-sela pengejaran (TIDAK termasuk "Sorry ye")
	SOUNDBOARD_VOLUME = 0.92,
	SOUNDBOARD_IDS = {
		HidupJokowi = "", -- "HIDUP JOKOWI!"
		AntekAsing = "", -- "HAI! Antek-antek asing!"
		RakyatDesaDolar = "", -- "Orang rakyat di desa gak pakai dolar kok"
	},
}

-- Paket Koin Robux di Toko:
GameConfig.COIN_PACKS = {
	CoinPackSmall = { productId = 3747348372, coins = 100, price = 49 }, -- kumpulan koin
	CoinPackMedium = { productId = 3747340377, coins = 500, price = 199 }, -- Tumpukan koin
	CoinPackLarge = { productId = 3747348716, coins = 1000, price = 260 }, -- Kotak penuh koin
}

GameConfig.INVENTORY_MAX_SLOTS = 6

export type ItemDefinition = {
	id: string,
	slot: number,
	name: string,
	icon: string,
	price: number,
	sanityRestore: number,
	cooldown: number,
	maxCarry: number,
	shopMaxStock: number,
	description: string,
}

-- Katalog Item Toko & Dispenser Pos Satpam (Sesuai desain Toko: Air Putih, Teh Hangat, Kopi Hitam, Mie, Pentungan)
local airPutihDef: ItemDefinition = {
	id = "AirPutih",
	slot = 1,
	name = "Air Putih",
	icon = "💧",
	price = 20,
	sanityRestore = 5,
	cooldown = 15,
	maxCarry = 6,
	shopMaxStock = 2,
	description = "Memulihkan +5% Sanity (Bisa diambil gratis di Galon Dispenser Pos).",
}

local tehDef: ItemDefinition = {
	id = "Teh",
	slot = 2,
	name = "Teh Hangat",
	icon = "🍵",
	price = 45,
	sanityRestore = 15,
	cooldown = 45,
	maxCarry = 6,
	shopMaxStock = 2,
	description = "Memulihkan +15% Sanity (Cooldown 45 dtk).",
}

local kopiDef: ItemDefinition = {
	id = "Kopi",
	slot = 3,
	name = "Kopi Hitam",
	icon = "☕",
	price = 95,
	sanityRestore = 35,
	cooldown = 60,
	maxCarry = 6,
	shopMaxStock = 2,
	description = "Memulihkan +35% Sanity (Cooldown 60 dtk).",
}

local mieDef: ItemDefinition = {
	id = "Mie",
	slot = 4,
	name = "Mie",
	icon = "🍜",
	price = 65,
	sanityRestore = 20,
	cooldown = 90,
	maxCarry = 6,
	shopMaxStock = 2,
	description = "Memulihkan +20% Sanity (Cooldown 90 dtk).",
}

local pentunganDef: ItemDefinition = {
	id = "Pentungan",
	slot = 5,
	name = "Pentungan",
	icon = "🏏",
	price = 300,
	sanityRestore = 0,
	cooldown = 25,
	maxCarry = 6,
	shopMaxStock = 2,
	description = "Menyerang / mengusir 1 kali serangan Anomali Agresif.",
}

GameConfig.ITEMS = {
	AirPutih = airPutihDef,
	Kopi = kopiDef,
	Teh = tehDef,
	Mie = mieDef,
	Pentungan = pentunganDef,
}

local ITEM_BY_ID: { [string]: ItemDefinition } = {
	AirPutih = airPutihDef,
	Kopi = kopiDef,
	Teh = tehDef,
	Mie = mieDef,
	Pentungan = pentunganDef,
}

GameConfig.SHOP_ITEM_ORDER = { "AirPutih", "Teh", "Kopi", "Mie", "Pentungan" }
GameConfig.ITEM_SLOT_ORDER = GameConfig.SHOP_ITEM_ORDER

function GameConfig.GetItemDef(itemId: string): ItemDefinition?
	return ITEM_BY_ID[itemId]
end

function GameConfig.CalculateRank(accuracyPercent: number, anomaliesPassed: number): string
	if accuracyPercent >= 95 and anomaliesPassed == 0 then
		return "S"
	elseif accuracyPercent >= 85 then
		return "A"
	elseif accuracyPercent >= 70 then
		return "B"
	elseif accuracyPercent >= 50 then
		return "C"
	else
		return "D"
	end
end

return GameConfig
