--!strict
-- InventoryShopService.luau
-- Service Server untuk mengelola:
-- 1. Ekonomi Coins & Toko (5 item: Air Putih, Teh Hangat, Kopi Hitam, Mie, Pentungan).
-- 2. Inventori Hotbar dibatasi maksimal 6 slot dan item TIDAK bisa ditumpuk (1 item per slot).
-- 3. Pemain wajib memilih/memegang slot item terlebih dahulu di tangan sebelum menggunakannya.
-- 4. Fasilitas Pos Satpam:
--    - Galon Dispenser Air Putih: Gratis memberikan 1 item Air Putih (+5% Sanity) ke inventori, Cooldown 60 detik.
--    - Mesin Kopi Pos (Robux): +35% Sanity langsung.
--    - Pentungan Taktis Pos (Robux): Memberikan hingga 3 unit Pentungan ke slot inventori yang kosong.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local SanityService = require(script.Parent:WaitForChild("SanityService"))

local InventoryShopService = {}

local MAX_SLOTS: number = GameConfig.INVENTORY_MAX_SLOTS -- 6 slot tanpa tumpuk

local coins: number = GameConfig.SCORING.STARTING_COINS

-- Array 1..6: setiap indeks menyimpan itemId tunggal atau nil (tanpa tumpuk / non-stacking)
local inventorySlots: { [number]: string? } = {}
local equippedSlotIndex: number? = nil

local shopStock: { [string]: number } = {
	AirPutih = 2,
	Teh = 2,
	Kopi = 2,
	Mie = 2,
	Pentungan = 2,
}

local cooldownEndsAt: { [string]: number } = {
	AirPutih = 0,
	Teh = 0,
	Kopi = 0,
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

local function findFirstEmptySlot(): number?
	for i = 1, MAX_SLOTS do
		if inventorySlots[i] == nil then
			return i
		end
	end
	return nil
end

local function countFilledSlots(): number
	local n = 0
	for i = 1, MAX_SLOTS do
		if inventorySlots[i] ~= nil then
			n += 1
		end
	end
	return n
end

local function countItemInSlots(targetId: string): number
	local n = 0
	for i = 1, MAX_SLOTS do
		if inventorySlots[i] == targetId then
			n += 1
		end
	end
	return n
end

local function normalizeEquippedSlot()
	if equippedSlotIndex ~= nil then
		if equippedSlotIndex < 1 or equippedSlotIndex > MAX_SLOTS or inventorySlots[equippedSlotIndex] == nil then
			equippedSlotIndex = nil
		end
	end
end

function InventoryShopService.ResetForShift(isNewGame: boolean)
	lastFeedbackMessage = ""

	if isNewGame then
		coins = GameConfig.SCORING.STARTING_COINS
		inventorySlots = {}
		equippedSlotIndex = nil
		cooldownEndsAt = {
			AirPutih = 0,
			Teh = 0,
			Kopi = 0,
			Mie = 0,
			Pentungan = 0,
		}
		waterCooldownEndsAt = 0
	else
		normalizeEquippedSlot()
	end

	-- Stok Toko diacak ulang setiap pergantian shift
	shopStock = {
		AirPutih = 2,
		Teh = math.random(1, 2),
		Kopi = 2,
		Mie = math.random(1, 2),
		Pentungan = math.random(1, 2),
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

function InventoryShopService.SetEquippedSlot(slotIndex: number?): boolean
	if slotIndex == nil or slotIndex <= 0 then
		equippedSlotIndex = nil
		return true
	end
	local idx = math.floor(slotIndex)
	if idx < 1 or idx > MAX_SLOTS then
		return false
	end
	if inventorySlots[idx] == nil then
		if equippedSlotIndex == idx then
			equippedSlotIndex = nil
		end
		return false
	end
	equippedSlotIndex = idx
	return true
end

function InventoryShopService.GetEquippedSlot(): (number?, string?)
	normalizeEquippedSlot()
	if equippedSlotIndex == nil then
		return nil, nil
	end
	return equippedSlotIndex, inventorySlots[equippedSlotIndex]
end

-- Ambil Air Putih dari Galon Dispenser Pos Satpam -> Masuk sebagai item AirPutih di inventori (CD Dispenser 60 detik)
function InventoryShopService.DrinkWaterFromDispenser(): (boolean, string)
	local emptySlot = findFirstEmptySlot()
	if not emptySlot then
		setFeedbackInternal(string.format(
			"Inventori penuh (%d/%d)! Gunakan item terlebih dahulu sebelum mengambil Air Putih.",
			MAX_SLOTS,
			MAX_SLOTS
		))
		return false, lastFeedbackMessage
	end

	local now = os.clock()
	if now < waterCooldownEndsAt then
		local rem = math.ceil(waterCooldownEndsAt - now)
		setFeedbackInternal(string.format(
			"Galon Dispenser Air Putih masih mengisi ulang (Tunggu %d detik lagi)!",
			rem
		))
		return false, lastFeedbackMessage
	end

	waterCooldownEndsAt = now + GameConfig.FACILITY.WATER_DISPENSER_COOLDOWN
	inventorySlots[emptySlot] = "AirPutih"
	setFeedbackInternal(string.format(
		"Air Putih diambil ke Slot %d! Pegang dari Hotbar [%d] lalu gunakan untuk +5%% Sanity.",
		emptySlot,
		emptySlot
	))
	return true, lastFeedbackMessage
end

-- Konfirmasi pembelian Kopi di Mesin Kopi Pos Satpam (Wajib bayar menggunakan Robux)
function InventoryShopService.InteractCoffeeMachineRobux(player: Player): (boolean, string)
	local productId = GameConfig.FACILITY.COFFEE_ROBUX_PRODUCT_ID
	if productId and productId > 0 then
		pcall(function()
			MarketplaceService:PromptProductPurchase(player, productId)
		end)
		setFeedbackInternal(string.format(
			"Membuka pembayaran Roblox (%d Robux) untuk Kopi Ekspres (+35%% Sanity)...",
			GameConfig.FACILITY.COFFEE_ROBUX_PRICE
		))
		return true, lastFeedbackMessage
	end
	setFeedbackInternal(string.format(
		"Pembelian gagal: Kopi Mesin Pos wajib dibeli dengan %d Robux (Developer Product belum aktif). Ambil Air Putih gratis di Dispenser atau beli di Toko!",
		GameConfig.FACILITY.COFFEE_ROBUX_PRICE
	))
	return false, lastFeedbackMessage
end

-- Konfirmasi pembelian Pentungan Taktis di Pos Satpam (Robux)
function InventoryShopService.BuyPentunganRobux(player: Player): (boolean, string)
	if not findFirstEmptySlot() then
		setFeedbackInternal(string.format(
			"Inventori penuh (%d/%d)! Kosongkan slot sebelum membeli Pentungan.",
			MAX_SLOTS,
			MAX_SLOTS
		))
		return false, lastFeedbackMessage
	end

	local productId = GameConfig.FACILITY.PENTUNGAN_ROBUX_PRODUCT_ID
	if productId and productId > 0 then
		pcall(function()
			MarketplaceService:PromptProductPurchase(player, productId)
		end)
		setFeedbackInternal(string.format(
			"Membuka pembayaran Roblox (%d Robux) untuk Pentungan Taktis...",
			GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE
		))
		return true, lastFeedbackMessage
	end

	setFeedbackInternal(string.format(
		"Pembelian gagal: Pentungan Taktis Pos wajib dibeli dengan %d Robux (Developer Product belum aktif). Kamu bisa membeli Pentungan menggunakan Coins di Toko!",
		GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE
	))
	return false, lastFeedbackMessage
end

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
		setFeedbackInternal("[ROBUX] Kopi Ekspres berhasil dibeli (+35% Sanity)!")
		return true
	elseif productId > 0 and productId == GameConfig.FACILITY.PENTUNGAN_ROBUX_PRODUCT_ID then
		if type(purchaseId) == "string" and purchaseId ~= "" then
			processedReceipts[purchaseId] = true
		end
		local added = 0
		for _ = 1, GameConfig.FACILITY.PENTUNGAN_ROBUX_USES do
			local emp = findFirstEmptySlot()
			if not emp then
				break
			end
			inventorySlots[emp] = "Pentungan"
			added += 1
		end
		setFeedbackInternal(string.format(
			"[ROBUX] %d Pentungan Taktis ditambahkan ke inventori!",
			math.max(1, added)
		))
		return true
	end
	return false
end

-- Membeli item dari Toko (Setiap pembelian mengisi 1 slot kosong; maks 6 slot tanpa tumpuk)
function InventoryShopService.BuyItem(itemId: string): (boolean, string)
	local itemDef = GameConfig.GetItemDef(itemId)
	if not itemDef then
		return false, "Item tidak ditemukan di Toko."
	end

	local stock = shopStock[itemId] or 0
	if stock <= 0 then
		setFeedbackInternal("Stok " .. itemDef.name .. " di Toko sudah habis!")
		return false, lastFeedbackMessage
	end

	local emptySlot = findFirstEmptySlot()
	if not emptySlot then
		setFeedbackInternal(string.format(
			"Inventori penuh (%d/%d)! Item tidak bisa ditumpuk, gunakan item yang ada terlebih dahulu.",
			MAX_SLOTS,
			MAX_SLOTS
		))
		return false, lastFeedbackMessage
	end

	if coins < itemDef.price then
		setFeedbackInternal(string.format("Coins tidak cukup! Harga %s di Toko: %d Coins.", itemDef.name, itemDef.price))
		return false, lastFeedbackMessage
	end

	coins = math.max(0, coins - itemDef.price)
	shopStock[itemId] = math.max(0, stock - 1)
	inventorySlots[emptySlot] = itemId

	if itemId == "Pentungan" then
		setFeedbackInternal(string.format(
			"Berhasil membeli Pentungan di Toko (Slot %d, -%d Coins)!",
			emptySlot,
			itemDef.price
		))
	else
		setFeedbackInternal(string.format(
			"Berhasil membeli %s di Toko (+%d%% Sanity, Slot %d, -%d Coins)!",
			itemDef.name,
			itemDef.sanityRestore,
			emptySlot,
			itemDef.price
		))
	end
	return true, lastFeedbackMessage
end

function InventoryShopService.UseEquippedItem(): (boolean, string)
	normalizeEquippedSlot()
	local eqSlot = equippedSlotIndex
	local itemId = if eqSlot then inventorySlots[eqSlot] else nil
	if not eqSlot or not itemId then
		setFeedbackInternal("Pegang item terlebih dahulu dari Hotbar (1-6) sebelum menggunakannya!")
		return false, lastFeedbackMessage
	end

	local itemDef = GameConfig.GetItemDef(itemId)
	if not itemDef then
		return false, "Item tidak valid."
	end

	local now = os.clock()
	local cdEnd = cooldownEndsAt[itemId] or 0
	if now < cdEnd then
		local rem = math.ceil(cdEnd - now)
		setFeedbackInternal(string.format("%s masih cooldown (%d detik lagi)!", itemDef.name, rem))
		return false, lastFeedbackMessage
	end

	if itemId == "Pentungan" then
		setFeedbackInternal("Pentungan diayunkan! Tahan di tangan atau ayunkan saat Anomali Agresif mengejar.")
		return true, lastFeedbackMessage
	end

	-- Habiskan 1 slot item yang sedang dipegang (tidak menumpuk)
	inventorySlots[eqSlot] = nil
	equippedSlotIndex = nil
	cooldownEndsAt[itemId] = now + itemDef.cooldown
	SanityService.AddSanity(itemDef.sanityRestore)
	setFeedbackInternal(string.format(
		"Mengonsumsi %s (+%d%% Sanity)!",
		itemDef.name,
		itemDef.sanityRestore
	))
	return true, lastFeedbackMessage
end

-- Kompatibilitas pemanggilan lama UseItem
function InventoryShopService.UseItem(_itemId: string): (boolean, string)
	return InventoryShopService.UseEquippedItem()
end

function InventoryShopService.TryDefendWithPentungan(attackerName: string): boolean
	normalizeEquippedSlot()
	local eqSlot = equippedSlotIndex
	local eqId = if eqSlot then inventorySlots[eqSlot] else nil
	local now = os.clock()
	if eqSlot and eqId == "Pentungan" and now >= (cooldownEndsAt.Pentungan or 0) then
		inventorySlots[eqSlot] = nil
		equippedSlotIndex = nil
		cooldownEndsAt.Pentungan = now + GameConfig.ITEMS.Pentungan.cooldown
		setFeedbackInternal(string.format(
			"PENTUNGAN DIGUNAKAN! Berhasil mengusir serangan %s (-%d%% Sanity)!",
			attackerName,
			GameConfig.SANITY.AGGRESSIVE_HIT_COST
		))
		SanityService.ReduceSanity(GameConfig.SANITY.AGGRESSIVE_HIT_COST)
		return true
	end
	return false
end

function InventoryShopService.GetClientState(): any
	local now = os.clock()
	normalizeEquippedSlot()

	local hotbar = {}
	for slotIdx = 1, MAX_SLOTS do
		local itemId = inventorySlots[slotIdx]
		local def = if itemId then GameConfig.GetItemDef(itemId) else nil
		local cdRem = if itemId then math.max(0, math.ceil((cooldownEndsAt[itemId] or 0) - now)) else 0
		table.insert(hotbar, {
			slot = slotIdx,
			itemId = itemId,
			name = if def then def.name else nil,
			cooldownRemaining = cdRem,
		})
	end

	local shopItems = {}
	for idx, itemId in ipairs(GameConfig.SHOP_ITEM_ORDER) do
		local def = GameConfig.GetItemDef(itemId)
		if def then
			local cdRem = math.max(0, math.ceil((cooldownEndsAt[itemId] or 0) - now))
			table.insert(shopItems, {
				slot = idx,
				id = itemId,
				name = def.name,
				icon = def.icon,
				price = def.price,
				sanityRestore = def.sanityRestore,
				description = def.description,
				ownedCount = countItemInSlots(itemId),
				shopStock = math.max(0, shopStock[itemId] or 0),
				cooldownRemaining = cdRem,
			})
		end
	end

	local waterCdRem = math.max(0, math.ceil(waterCooldownEndsAt - now))
	local eqId = if equippedSlotIndex then inventorySlots[equippedSlotIndex] else nil

	return {
		coins = coins,
		maxSlots = MAX_SLOTS,
		filledSlots = countFilledSlots(),
		equippedSlot = equippedSlotIndex,
		equippedItemId = eqId,
		feedbackMessage = lastFeedbackMessage,
		feedbackSeq = feedbackSeq,
		waterCooldownRemaining = waterCdRem,
		hotbarSlots = hotbar,
		shopItems = shopItems,
	}
end

return InventoryShopService
