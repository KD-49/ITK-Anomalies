--!strict
-- InventoryShopService.luau
-- Service Server untuk mengelola:
-- 1. Ekonomi Coins & Toko Warung Malam (hanya buka setelah shift selesai / fase Result).
-- 2. Revisi item Warung Malam: Kopi (+35% Sanity, 75 Coins), Teh (+15% Sanity, 35 Coins),
--    Mie (+20% Sanity, 45 Coins), Pentungan Warung (1x Pakai mengusir anomali agresif, 65 Coins).
-- 3. Fasilitas Pos Satpam:
--    - Dispenser Air Putih: Gratis, +5% Sanity, Cooldown 1 Menit (60 detik).
--    - Mesin Kopi Pos: Terkunci / harus bayar menggunakan Robux (+35% Sanity).
--    - Pentungan Pos Satpam (Robux): Memberikan 3x Pakai (3 kali mengusir anomali agresif).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local SanityService = require(script.Parent:WaitForChild("SanityService"))

local InventoryShopService = {}

local coins: number = GameConfig.SCORING.STARTING_COINS -- 0 di awal permainan

-- Catatan: untuk Pentungan, angka di inventoryCounts.Pentungan menyimpan jumlah sisa pemakaian (1x dari Warung, 3x dari Robux Pos)
local inventoryCounts: { [string]: number } = {
	Kopi = 0,
	Teh = 0,
	Mie = 0,
	Pentungan = 0,
}

local shopStock: { [string]: number } = {
	Kopi = 3,
	Teh = 2,
	Mie = 1,
	Pentungan = 1,
}

local cooldownEndsAt: { [string]: number } = {
	Kopi = 0,
	Teh = 0,
	Mie = 0,
	Pentungan = 0,
}

local waterCooldownEndsAt: number = 0
local lastFeedbackMessage: string = ""
local feedbackSeq: number = 0
local processedReceipts: { [string]: boolean } = {}

local function setFeedbackInternal(msg: string)
	lastFeedbackMessage = msg
	if msg ~= "" then
		feedbackSeq += 1
	end
end

function InventoryShopService.ResetForShift(isNewGame: boolean)
	lastFeedbackMessage = ""

	if isNewGame then
		coins = GameConfig.SCORING.STARTING_COINS -- 0 Coins di awal Shift 1
		inventoryCounts = {
			Kopi = 0,
			Teh = 0,
			Mie = 0,
			Pentungan = 0,
		}
		cooldownEndsAt = {
			Kopi = 0,
			Teh = 0,
			Mie = 0,
			Pentungan = 0,
		}
		waterCooldownEndsAt = 0
	end

	-- Stok Warung Malam diacak setiap selesai shift (Pentungan Warung selalu stok 1 untuk 1x pakai)
	shopStock = {
		Kopi = math.random(2, 3),
		Teh = math.random(1, 2),
		Mie = math.random(1, 2),
		Pentungan = 1,
	}
end

function InventoryShopService.GetCoins(): number
	return coins
end

function InventoryShopService.AddCoins(amount: number)
	if type(amount) ~= "number" or amount ~= amount then
		return
	end
	coins = math.max(0, coins + amount)
end

function InventoryShopService.SetFeedback(msg: string)
	setFeedbackInternal(msg)
end

-- Minum Air Putih dari Dispenser Pos Satpam (+5% Sanity, Cooldown 60 detik / 1 menit)
function InventoryShopService.DrinkWaterFromDispenser(): (boolean, string)
	local now = os.clock()
	if now < waterCooldownEndsAt then
		local rem = math.ceil(waterCooldownEndsAt - now)
		setFeedbackInternal(string.format(
			"💧 Dispenser Air Putih masih mengisi ulang (Tunggu %d detik lagi)!",
			rem
		))
		return false, lastFeedbackMessage
	end

	waterCooldownEndsAt = now + GameConfig.FACILITY.WATER_DISPENSER_COOLDOWN
	SanityService.AddSanity(GameConfig.FACILITY.WATER_DISPENSER_RESTORE)
	setFeedbackInternal(string.format(
		"💧 Minum Air Putih dari Dispenser (+%d%% Sanity, Cooldown 1 Menit).",
		GameConfig.FACILITY.WATER_DISPENSER_RESTORE
	))
	return true, lastFeedbackMessage
end

-- Konfirmasi pembelian Kopi di Mesin Kopi Pos Satpam (Wajib bayar menggunakan Robux, tidak bisa gratis)
function InventoryShopService.InteractCoffeeMachineRobux(player: Player): (boolean, string)
	local productId = GameConfig.FACILITY.COFFEE_ROBUX_PRODUCT_ID
	if productId and productId > 0 then
		pcall(function()
			MarketplaceService:PromptProductPurchase(player, productId)
		end)
		setFeedbackInternal(string.format(
			"💎 Membuka pembayaran Roblox (%d Robux) untuk Kopi Ekspres (+35%% Sanity)...",
			GameConfig.FACILITY.COFFEE_ROBUX_PRICE
		))
		return true, lastFeedbackMessage
	end
	setFeedbackInternal(string.format(
		"🔒 Pembelian gagal: Kopi Mesin Pos wajib dibeli dengan %d Robux (Developer Product Robux belum aktif). Minum Air Putih di Dispenser untuk +5%% Sanity gratis!",
		GameConfig.FACILITY.COFFEE_ROBUX_PRICE
	))
	return false, lastFeedbackMessage
end

-- Konfirmasi pembelian Pentungan Taktis (3x Pakai) di Pos Satpam (Wajib bayar menggunakan Robux, tidak bisa gratis)
function InventoryShopService.BuyPentunganRobux(player: Player): (boolean, string)
	local currentPentungan = inventoryCounts.Pentungan or 0
	if currentPentungan >= GameConfig.ITEMS.Pentungan.maxCarry then
		setFeedbackInternal(string.format(
			"🏏 Pentungan Satpam sudah penuh (%d/%d Pakai).",
			currentPentungan,
			GameConfig.ITEMS.Pentungan.maxCarry
		))
		return false, lastFeedbackMessage
	end

	local productId = GameConfig.FACILITY.PENTUNGAN_ROBUX_PRODUCT_ID
	if productId and productId > 0 then
		pcall(function()
			MarketplaceService:PromptProductPurchase(player, productId)
		end)
		setFeedbackInternal(string.format(
			"💎 Membuka pembayaran Roblox (%d Robux) untuk Pentungan Taktis (%dx Pakai)...",
			GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE,
			GameConfig.FACILITY.PENTUNGAN_ROBUX_USES
		))
		return true, lastFeedbackMessage
	end

	setFeedbackInternal(string.format(
		"🔒 Pembelian gagal: Pentungan Taktis Pos (%dx Pakai) wajib dibeli dengan %d Robux (Developer Product Robux belum aktif). Kamu bisa beli Pentungan 1x Pakai dengan Coins di Warung Malam selesai shift!",
		GameConfig.FACILITY.PENTUNGAN_ROBUX_USES,
		GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE
	))
	return false, lastFeedbackMessage
end

-- Handler resmi saat transaksi Developer Product Robux berhasil dibayar
function InventoryShopService.GrantVerifiedRobuxPurchase(playerId: number, productId: number, purchaseId: string?): boolean
	if not Players:GetPlayerByUserId(playerId) then
		return false
	end
	if type(purchaseId) == "string" and purchaseId ~= "" then
		if processedReceipts[purchaseId] then
			return true
		end
	end

	if productId > 0 and productId == GameConfig.FACILITY.COFFEE_ROBUX_PRODUCT_ID then
		if type(purchaseId) == "string" and purchaseId ~= "" then
			processedReceipts[purchaseId] = true
		end
		SanityService.AddSanity(GameConfig.ITEMS.Kopi.sanityRestore)
		setFeedbackInternal("☕ [ROBUX] Kopi Ekspres berhasil dibeli (+35% Sanity)!")
		return true
	elseif productId > 0 and productId == GameConfig.FACILITY.PENTUNGAN_ROBUX_PRODUCT_ID then
		if type(purchaseId) == "string" and purchaseId ~= "" then
			processedReceipts[purchaseId] = true
		end
		local maxCarry = GameConfig.ITEMS.Pentungan.maxCarry
		inventoryCounts.Pentungan = math.min(maxCarry, (inventoryCounts.Pentungan or 0) + GameConfig.FACILITY.PENTUNGAN_ROBUX_USES)
		setFeedbackInternal(string.format(
			"🏏 [ROBUX] Pentungan Taktis Satpam aktif (%dx Pakai mengusir Anomali Agresif)!",
			inventoryCounts.Pentungan
		))
		return true
	end
	return false
end

-- Membeli item dari Warung Malam (Hanya saat fase Result / Lobby selesai shift)
function InventoryShopService.BuyItem(itemId: string): (boolean, string)
	local itemDef = GameConfig.GetItemDef(itemId)
	if not itemDef then
		return false, "Item tidak ditemukan."
	end

	local stock = shopStock[itemId] or 0
	if stock <= 0 then
		setFeedbackInternal("Stok " .. itemDef.name .. " di Warung Malam sudah habis!")
		return false, lastFeedbackMessage
	end

	local currentCarry = inventoryCounts[itemId] or 0
	-- Khusus Pentungan yang dibeli di Warung Malam hanya bisa dibeli untuk 1 kali pakai (1x)
	local maxAllowedInWarung = if itemId == "Pentungan" then 1 else itemDef.maxCarry
	if currentCarry >= maxAllowedInWarung then
		if itemId == "Pentungan" then
			setFeedbackInternal("Pentungan Warung Malam hanya bisa dibawa 1x pakai (Beli versi 3x pakai dengan Robux di Pos Satpam).")
		else
			setFeedbackInternal("Tas untuk " .. itemDef.name .. " sudah penuh (Maks " .. tostring(itemDef.maxCarry) .. ").")
		end
		return false, lastFeedbackMessage
	end

	if coins < itemDef.price then
		setFeedbackInternal(string.format("Coins tidak cukup! Harga %s: %d Coins.", itemDef.name, itemDef.price))
		return false, lastFeedbackMessage
	end

	coins = math.max(0, coins - itemDef.price)
	shopStock[itemId] = math.max(0, stock - 1)
	inventoryCounts[itemId] = currentCarry + 1
	if itemId == "Pentungan" then
		setFeedbackInternal(string.format(
			"🛒 Berhasil membeli Pentungan (1x Pakai mengusir Anomali Agresif, -%d Coins)!",
			itemDef.price
		))
	else
		setFeedbackInternal(string.format(
			"🛒 Berhasil membeli %s (+%d%% Sanity, -%d Coins)!",
			itemDef.name,
			itemDef.sanityRestore,
			itemDef.price
		))
	end
	return true, lastFeedbackMessage
end

function InventoryShopService.UseItem(itemId: string): (boolean, string)
	local itemDef = GameConfig.GetItemDef(itemId)
	if not itemDef then
		return false, "Item tidak valid."
	end

	local count = inventoryCounts[itemId] or 0
	if count <= 0 then
		return false, ""
	end

	local now = os.clock()
	local cdEnd = cooldownEndsAt[itemId] or 0
	if now < cdEnd then
		local rem = math.ceil(cdEnd - now)
		setFeedbackInternal(string.format("%s masih cooldown (%d detik lagi)!", itemDef.name, rem))
		return false, lastFeedbackMessage
	end

	if itemId == "Pentungan" then
		setFeedbackInternal(string.format(
			"🏏 Pentungan Satpam siap (%dx Pakai tersisa)! Otomatis menangkis serangan Anomali Agresif.",
			count
		))
		return true, lastFeedbackMessage
	end

	inventoryCounts[itemId] = math.max(0, count - 1)
	cooldownEndsAt[itemId] = now + itemDef.cooldown
	SanityService.AddSanity(itemDef.sanityRestore)
	setFeedbackInternal(string.format(
		"%s Mengonsumsi %s (+%d%% Sanity)!",
		itemDef.icon,
		itemDef.name,
		itemDef.sanityRestore
	))
	return true, lastFeedbackMessage
end

function InventoryShopService.TryDefendWithPentungan(attackerName: string): boolean
	local count = inventoryCounts.Pentungan or 0
	local now = os.clock()
	if count > 0 and now >= (cooldownEndsAt.Pentungan or 0) then
		inventoryCounts.Pentungan = math.max(0, count - 1)
		cooldownEndsAt.Pentungan = now + GameConfig.ITEMS.Pentungan.cooldown
		setFeedbackInternal(string.format(
			"🏏 PENTUNGAN DIGUNAKAN! Berhasil mengusir serangan %s (-%d%% Sanity, sisa %dx pakai)!",
			attackerName,
			GameConfig.SANITY.AGGRESSIVE_HIT_COST,
			inventoryCounts.Pentungan
		))
		SanityService.ReduceSanity(GameConfig.SANITY.AGGRESSIVE_HIT_COST)
		return true
	end
	return false
end

function InventoryShopService.GetClientState(): any
	local now = os.clock()
	local slots = {}
	for idx, itemId in ipairs(GameConfig.ITEM_SLOT_ORDER) do
		local def = GameConfig.GetItemDef(itemId)
		if def then
			local cdRem = math.max(0, math.ceil((cooldownEndsAt[itemId] or 0) - now))
			table.insert(slots, {
				slot = idx,
				id = itemId,
				name = def.name,
				icon = def.icon,
				price = def.price,
				sanityRestore = def.sanityRestore,
				maxCarry = def.maxCarry,
				description = def.description,
				count = math.max(0, inventoryCounts[itemId] or 0),
				shopStock = math.max(0, shopStock[itemId] or 0),
				cooldownRemaining = cdRem,
			})
		end
	end

	local waterCdRem = math.max(0, math.ceil(waterCooldownEndsAt - now))

	return {
		coins = coins,
		feedbackMessage = lastFeedbackMessage,
		feedbackSeq = feedbackSeq,
		waterCooldownRemaining = waterCdRem,
		slots = slots,
	}
end

return InventoryShopService
