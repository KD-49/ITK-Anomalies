--!strict
-- GameConfig.luau
-- Konfigurasi utama permainan ITK Anomalies:
-- 1. Progresi jumlah pengunjung bertahap: Shift 1 = 2 orang, Shift 2 = 4 orang, Shift 3+ = 6 orang
-- 2. Revisi item Warung Malam: Kopi (+35 Sanity, lebih mahal), Teh (+15 Sanity, lebih mahal), Mie (+20 Sanity),
--    Pentungan Warung (1x pakai usir anomali agresif), Pentungan Robux Pos Satpam (3x pakai),
--    Mesin Kopi Pos (khusus Robux), dan Dispenser Air Putih Pos (+5 Sanity gratis, Cooldown 60 detik).

local GameConfig = {}

GameConfig.SHIFT = {
	START_HOUR = 22, -- Shift mulai pukul 22:00 WITA
	END_HOUR = 6, -- Shift berakhir pukul 06:00 WITA
	NEXT_VISITOR_DELAY = 3.5, -- Jeda detik sebelum pengunjung berikutnya datang
	BLACKOUT_TIME_LIMIT = 45, -- Batas waktu hitung mundur (detik) perbaikan gardu sebelum terkena Jumpscare Anomali
}

-- Jumlah pengunjung bertahap sesuai shift:
-- Shift 1 (Perkenalan) = 2 pengunjung
-- Shift 2 = 4 pengunjung
-- Shift 3, 4, 5, dan seterusnya = 6 pengunjung
function GameConfig.GetVisitorsForShift(shiftNumber: number): number
	if shiftNumber <= 1 then
		return 2
	elseif shiftNumber == 2 then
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
	COFFEE_MACHINE_DEV_PRODUCT_ID = 0, -- Isi ID Developer Product Robux jika sudah dipublikasikan
	PENTUNGAN_3X_DEV_PRODUCT_ID = 0,
	COFFEE_ROBUX_PRICE_TEXT = "25 Robux",
	PENTUNGAN_3X_ROBUX_PRICE_TEXT = "49 Robux",
}

-- Fasilitas di dalam Pos Satpam (Dispenser Air, Mesin Kopi Robux, Pentungan Robux)
GameConfig.FACILITY = {
	WATER_DISPENSER_RESTORE = 5, -- +5 Sanity sekali minum
	WATER_DISPENSER_COOLDOWN = 60, -- 1 menit
	COFFEE_ROBUX_PRODUCT_ID = GameConfig.ROBUX_PRODUCTS.COFFEE_MACHINE_DEV_PRODUCT_ID,
	COFFEE_ROBUX_PRICE = 25,
	PENTUNGAN_ROBUX_PRODUCT_ID = GameConfig.ROBUX_PRODUCTS.PENTUNGAN_3X_DEV_PRODUCT_ID,
	PENTUNGAN_ROBUX_PRICE = 49,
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

-- Katalog Item Warung Malam (Urutan berdasarkan pemulihan Sanity: Teh +15, Mie +20, Kopi +35, dan Pentungan 1x pakai)
local kopiDef: ItemDefinition = {
	id = "Kopi",
	slot = 1,
	name = "Kopi Hitam",
	icon = "☕",
	price = 75, -- Dimahalkan karena memulihkan +35 Sanity
	sanityRestore = 35,
	cooldown = 60,
	maxCarry = 3,
	shopMaxStock = 2,
	description = "Memulihkan +35% Sanity (Cooldown 60 dtk).",
}

local tehDef: ItemDefinition = {
	id = "Teh",
	slot = 2,
	name = "Teh Hangat",
	icon = "🍵",
	price = 35, -- Dimahalkan karena memulihkan +15 Sanity
	sanityRestore = 15,
	cooldown = 45,
	maxCarry = 2,
	shopMaxStock = 2,
	description = "Memulihkan +15% Sanity (Cooldown 45 dtk).",
}

local mieDef: ItemDefinition = {
	id = "Mie",
	slot = 3,
	name = "Mie Cup",
	icon = "🍜",
	price = 45,
	sanityRestore = 20,
	cooldown = 90,
	maxCarry = 2,
	shopMaxStock = 1,
	description = "Memulihkan +20% Sanity (Cooldown 90 dtk).",
}

local pentunganDef: ItemDefinition = {
	id = "Pentungan",
	slot = 4,
	name = "Pentungan",
	icon = "🏏",
	price = 65,
	sanityRestore = 0,
	cooldown = 25,
	maxCarry = 3,
	shopMaxStock = 1,
	description = "Mengusir 1 kali serangan Anomali Agresif (Di Pos Satpam bisa beli 3x pakai dengan Robux).",
}

GameConfig.ITEMS = {
	Kopi = kopiDef,
	Teh = tehDef,
	Mie = mieDef,
	Pentungan = pentunganDef,
}

local ITEM_BY_ID: { [string]: ItemDefinition } = {
	Kopi = kopiDef,
	Teh = tehDef,
	Mie = mieDef,
	Pentungan = pentunganDef,
}

GameConfig.ITEM_SLOT_ORDER = { "Kopi", "Teh", "Mie", "Pentungan" }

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
