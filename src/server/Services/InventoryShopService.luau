--!strict
-- InventoryShopService.luau
-- Service Server untuk mengelola ekonomi & inventori per-pemain (Multiplayer hingga 4 pemain):
-- 1. Coins masing-masing pemain TERSIMPAN PERMANEN via DataStore (tetap ada walau keluar game / game over / kembali ke lobby).
-- 2. Pembelian item di Toko menggunakan Coins masing-masing & masuk ke Inventori masing-masing (maks 6 slot tanpa tumpuk).
-- 3. Galon Dispenser Air Putih di Pos Satpam memiliki cooldown BERSAMA (60 detik) sehingga pemain harus berbagi & bekerja sama.
-- 4. Mendukung pembelian Kopi via Robux (Mesin Kopi maupun Revive teman yang sekarat).

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local SanityService = require(script.Parent:WaitForChild("SanityService"))

local InventoryShopService = {}

local HELD_WATER_MODEL_NAME = "_ITK_HeldWaterBottle"
local HELD_KEY_MODEL_NAME = "_ITK_HeldKeyModel"
local MAX_SLOTS: number = GameConfig.INVENTORY_MAX_SLOTS -- 6 slot tanpa tumpuk
local COIN_DATASTORE_NAME = "ITK_Anomalies_PlayerCoins_v1"

local coinDataStore: GlobalDataStore? = nil
do
	local ok, ds = pcall(function()
		return DataStoreService:GetDataStore(COIN_DATASTORE_NAME)
	end)
	if ok and ds then
		coinDataStore = ds
	end
end

type PlayerInventoryData = {
	coins: number,
	dataLoaded: boolean,
	dirty: boolean,
	inventorySlots: { [number]: string? },
	equippedSlotIndex: number?,
	shopStock: { [string]: number },
	cooldownEndsAt: { [string]: number },
	lastFeedbackMessage: string,
	feedbackSeq: number,
}

local playerDataMap: { [Player]: PlayerInventoryData } = {}
local memoryCoinFallback: { [number]: number } = {} -- Backup memori jika Studio belum mengaktifkan API DataStore
local pendingReviveTargetByRescuer: { [number]: number } = {} -- [rescuerUserId] = victimUserId
local onRobuxReviveCallback: ((rescuer: Player, victimUserId: number) -> boolean)? = nil

-- Cooldown Galon Dispenser Air Putih BERSAMA (semua pemain berbagi galon fisik yang sama di Pos Satpam!)
local sharedWaterCooldownEndsAt: number = 0
local processedReceipts: { [string]: boolean } = {}
local bindToCloseRegistered = false

local function makeFreshShopStock(): { [string]: number }
	return {
		AirPutih = 2,
		Teh = math.random(1, 2),
		Kopi = 2,
		Mie = math.random(1, 2),
		Pentungan = math.random(1, 2),
	}
end

local function makeFreshCooldowns(): { [string]: number }
	return {
		AirPutih = 0,
		Teh = 0,
		Kopi = 0,
		Mie = 0,
		Pentungan = 0,
	}
end

local function getOrCreateData(player: Player): PlayerInventoryData
	local existing = playerDataMap[player]
	if existing then
		return existing
	end
	local cachedCoins = memoryCoinFallback[player.UserId]
	local fresh: PlayerInventoryData = {
		coins = if type(cachedCoins) == "number" then math.max(0, math.floor(cachedCoins)) else GameConfig.SCORING.STARTING_COINS,
		dataLoaded = false,
		dirty = false,
		inventorySlots = {},
		equippedSlotIndex = nil,
		shopStock = makeFreshShopStock(),
		cooldownEndsAt = makeFreshCooldowns(),
		lastFeedbackMessage = "",
		feedbackSeq = 0,
	}
	playerDataMap[player] = fresh
	return fresh
end

local function findWaterBottleTemplate(): Instance?
	local furnitur = Workspace:FindFirstChild("Furnitur")
	if furnitur then
		local wb = furnitur:FindFirstChild("WaterBottle", true)
		if wb then
			return wb
		end
	end
	return Workspace:FindFirstChild("WaterBottle", true)
end

local function clearHeldVisualFromCharacter(character: Model?)
	if not character then
		return
	end
	for _, modelName in ipairs({ HELD_WATER_MODEL_NAME, HELD_KEY_MODEL_NAME }) do
		local existing = character:FindFirstChild(modelName)
		if existing then
			existing:Destroy()
		end
	end
end

local function attachKeyVisualToCharacter(character: Model)
	clearHeldVisualFromCharacter(character)
	local handPart = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not (handPart and handPart:IsA("BasePart")) then
		return
	end

	local holder = Instance.new("Model")
	holder.Name = HELD_KEY_MODEL_NAME

	local goldColor = Color3.fromRGB(245, 196, 66)
	local function mkPart(pName: string, size: Vector3, offset: CFrame, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = pName
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.Color = goldColor
		p.Material = Enum.Material.Metal
		p.Reflectance = 0.25
		p.Anchored = false
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.CFrame = offset
		p.Parent = holder
		return p
	end

	local shaft = mkPart("KeyShaft", Vector3.new(0.1, 0.1, 1.05), CFrame.identity, nil)
	local ring = mkPart("KeyRing", Vector3.new(0.12, 0.44, 0.44), CFrame.new(0, 0, 0.62) * CFrame.Angles(0, 0, math.rad(90)), Enum.PartType.Cylinder)
	local tooth1 = mkPart("KeyTooth1", Vector3.new(0.1, 0.26, 0.12), CFrame.new(0, -0.16, -0.30), nil)
	local tooth2 = mkPart("KeyTooth2", Vector3.new(0.1, 0.20, 0.11), CFrame.new(0, -0.13, -0.46), nil)

	for _, sub in ipairs({ ring, tooth1, tooth2 }) do
		local w = Instance.new("WeldConstraint")
		w.Part0 = shaft
		w.Part1 = sub
		w.Parent = sub
	end

	holder.PrimaryPart = shaft
	holder.Parent = character

	local isR6Arm = handPart.Name == "Right Arm"
	local offsetCf = if isR6Arm
		then CFrame.new(0, -1.0, -0.42) * CFrame.Angles(math.rad(-10), 0, 0)
		else CFrame.new(0, -0.15, -0.36) * CFrame.Angles(math.rad(-10), 0, 0)

	holder:PivotTo(handPart.CFrame * offsetCf)

	local handWeld = Instance.new("WeldConstraint")
	handWeld.Name = "HeldKeyWeld"
	handWeld.Part0 = handPart
	handWeld.Part1 = shaft
	handWeld.Parent = shaft
end

local function attachWaterBottleVisualToCharacter(character: Model)
	clearHeldVisualFromCharacter(character)
	local handPart = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not (handPart and handPart:IsA("BasePart")) then
		return
	end

	local holder = Instance.new("Model")
	holder.Name = HELD_WATER_MODEL_NAME

	local template = findWaterBottleTemplate()
	local gripPart: BasePart? = nil

	if template then
		local cloned = template:Clone()
		cloned.Name = "WaterBottleVisual"
		for _, desc in ipairs(cloned:GetDescendants()) do
			if desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ProximityPrompt") or desc:IsA("ClickDetector") then
				desc:Destroy()
			elseif desc:IsA("BasePart") then
				desc.Anchored = false
				desc.CanCollide = false
				desc.CanTouch = false
				desc.CanQuery = false
				desc.Massless = true
			end
		end
		if cloned:IsA("Model") then
			local body = cloned:FindFirstChild("Bottle", true)
				or cloned.PrimaryPart
				or cloned:FindFirstChildWhichIsA("BasePart", true)
			if body and body:IsA("BasePart") then
				gripPart = body
				cloned.PrimaryPart = body
				for _, desc in ipairs(cloned:GetDescendants()) do
					if desc:IsA("BasePart") and desc ~= body then
						local w = Instance.new("WeldConstraint")
						w.Part0 = body
						w.Part1 = desc
						w.Parent = desc
					end
				end
			end
			cloned.Parent = holder
		elseif cloned:IsA("BasePart") then
			cloned.Anchored = false
			cloned.CanCollide = false
			cloned.CanTouch = false
			cloned.CanQuery = false
			cloned.Massless = true
			gripPart = cloned
			cloned.Parent = holder
		end
	end

	if not gripPart then
		local fb = Instance.new("Part")
		fb.Name = "BottleFallback"
		fb.Shape = Enum.PartType.Cylinder
		fb.Size = Vector3.new(1.05, 0.42, 0.42)
		fb.Color = Color3.fromRGB(165, 224, 255)
		fb.Material = Enum.Material.Glass
		fb.Transparency = 0.25
		fb.Anchored = false
		fb.CanCollide = false
		fb.CanTouch = false
		fb.CanQuery = false
		fb.Massless = true
		fb.Parent = holder
		gripPart = fb
	end

	local resolvedGrip = gripPart :: BasePart
	holder.PrimaryPart = resolvedGrip
	holder.Parent = character

	local isR6Arm = handPart.Name == "Right Arm"
	local offsetCf = if isR6Arm
		then CFrame.new(0, -1.05, -0.32) * CFrame.Angles(math.rad(-15), 0, 0)
		else CFrame.new(0, -0.18, -0.22) * CFrame.Angles(math.rad(-15), 0, 0)

	holder:PivotTo(handPart.CFrame * offsetCf)

	local handWeld = Instance.new("WeldConstraint")
	handWeld.Name = "HeldWaterWeld"
	handWeld.Part0 = handPart
	handWeld.Part1 = resolvedGrip
	handWeld.Parent = resolvedGrip
end

local function setPlayerFeedback(data: PlayerInventoryData, msg: string)
	data.lastFeedbackMessage = msg
	if msg ~= "" then
		data.feedbackSeq += 1
	end
end

local function findFirstEmptySlot(data: PlayerInventoryData): number?
	for i = 1, MAX_SLOTS do
		if data.inventorySlots[i] == nil then
			return i
		end
	end
	return nil
end

local function countFilledSlots(data: PlayerInventoryData): number
	local n = 0
	for i = 1, MAX_SLOTS do
		if data.inventorySlots[i] ~= nil then
			n += 1
		end
	end
	return n
end

local function countItemInSlots(data: PlayerInventoryData, targetId: string): number
	local n = 0
	for i = 1, MAX_SLOTS do
		if data.inventorySlots[i] == targetId then
			n += 1
		end
	end
	return n
end

local function normalizeEquippedSlot(data: PlayerInventoryData)
	local eq = data.equippedSlotIndex
	if eq ~= nil then
		if eq < 1 or eq > MAX_SLOTS or data.inventorySlots[eq] == nil then
			data.equippedSlotIndex = nil
		end
	end
end

-- =========================================================================
-- PERSISTENSI COINS PER PEMAIN (DataStore + In-Memory Fallback)
-- =========================================================================
local function saveCoinsForUserId(userId: number, coinAmount: number)
	local cleanCoins = math.max(0, math.floor(coinAmount))
	memoryCoinFallback[userId] = cleanCoins
	local ds = coinDataStore
	if not ds or userId <= 0 then
		return
	end
	local key = "Coins_" .. tostring(userId)
	local ok, err = pcall(function()
		ds:SetAsync(key, cleanCoins)
	end)
	if not ok and not RunService:IsStudio() then
		warn("[InventoryShopService] Gagal menyimpan Coins ke DataStore untuk UserId " .. tostring(userId) .. ": " .. tostring(err))
	end
end

function InventoryShopService.SavePlayerData(player: Player, isBlocking: boolean?)
	local data = playerDataMap[player]
	if not data then
		return
	end
	-- Jangan timpa DataStore dengan 0 jika data awal belum selesai dimuat dan belum ada perubahan
	if not data.dataLoaded and not data.dirty then
		return
	end
	data.dirty = false
	local userId = player.UserId
	local amount = data.coins
	memoryCoinFallback[userId] = amount
	if isBlocking then
		saveCoinsForUserId(userId, amount)
	else
		task.spawn(saveCoinsForUserId, userId, amount)
	end
end

function InventoryShopService.SaveAllPlayersData(isBlocking: boolean?)
	for _, player in ipairs(Players:GetPlayers()) do
		InventoryShopService.SavePlayerData(player, isBlocking)
	end
end

function InventoryShopService.LoadPlayerData(player: Player, onLoadedCallback: (() -> ())?)
	local data = getOrCreateData(player)
	if not bindToCloseRegistered then
		bindToCloseRegistered = true
		game:BindToClose(function()
			InventoryShopService.SaveAllPlayersData(true)
		end)
	end

	local ds = coinDataStore
	if not ds or player.UserId <= 0 then
		data.dataLoaded = true
		if onLoadedCallback then
			onLoadedCallback()
		end
		return
	end

	task.spawn(function()
		local key = "Coins_" .. tostring(player.UserId)
		local ok, savedVal = pcall(function()
			return ds:GetAsync(key)
		end)
		if not player.Parent then
			return
		end
		local currentData = playerDataMap[player]
		if not currentData then
			return
		end
		if ok and type(savedVal) == "number" and savedVal == savedVal then
			local savedCoins = math.max(0, math.floor(savedVal))
			-- Jika pemain sudah menerima coin sebelum DataStore selesai load, tambahkan ke saldo tersimpan
			if currentData.dirty then
				currentData.coins = savedCoins + currentData.coins
			else
				currentData.coins = math.max(savedCoins, currentData.coins)
			end
			memoryCoinFallback[player.UserId] = currentData.coins
		end
		currentData.dataLoaded = true
		if onLoadedCallback then
			onLoadedCallback()
		end
	end)
end

function InventoryShopService.RemovePlayer(player: Player)
	InventoryShopService.SavePlayerData(player, false)
	pendingReviveTargetByRescuer[player.UserId] = nil
	playerDataMap[player] = nil
end

function InventoryShopService.SetOnRobuxReviveGranted(callback: ((rescuer: Player, victimUserId: number) -> boolean)?)
	onRobuxReviveCallback = callback
end

function InventoryShopService.SyncHeldVisualForPlayer(player: Player)
	local data = getOrCreateData(player)
	normalizeEquippedSlot(data)
	local eqId = if data.equippedSlotIndex then data.inventorySlots[data.equippedSlotIndex] else nil
	local char = player.Character
	if char then
		if eqId == "AirPutih" then
			attachWaterBottleVisualToCharacter(char)
		elseif eqId == "Kunci" then
			attachKeyVisualToCharacter(char)
		else
			clearHeldVisualFromCharacter(char)
		end
	end
end

function InventoryShopService.ResetForShift(isNewGame: boolean)
	if isNewGame then
		sharedWaterCooldownEndsAt = 0
	end

	for _, player in ipairs(Players:GetPlayers()) do
		local data = getOrCreateData(player)
		data.lastFeedbackMessage = ""
		-- PENTING: Coins TIDAK PERNAH di-reset saat NewGame / Retry / GameOver! Coins tersimpan permanen per pemain.
		if isNewGame then
			data.inventorySlots = {}
			data.equippedSlotIndex = nil
			data.cooldownEndsAt = makeFreshCooldowns()
		else
			normalizeEquippedSlot(data)
		end
		data.shopStock = makeFreshShopStock()
		InventoryShopService.SyncHeldVisualForPlayer(player)
	end
end

function InventoryShopService.ClearAllEquippedSlots()
	for _, player in ipairs(Players:GetPlayers()) do
		local data = playerDataMap[player]
		if data then
			data.equippedSlotIndex = nil
			InventoryShopService.SyncHeldVisualForPlayer(player)
		end
	end
end

function InventoryShopService.GetCoins(player: Player?): number
	if player then
		return getOrCreateData(player).coins
	end
	local first = Players:GetPlayers()[1]
	if first then
		return getOrCreateData(first).coins
	end
	return GameConfig.SCORING.STARTING_COINS
end

function InventoryShopService.AddCoins(player: Player, amount: number)
	if not player or not player.Parent then
		return
	end
	if type(amount) ~= "number" or amount ~= amount then
		return
	end
	local data = getOrCreateData(player)
	data.coins = math.max(0, math.floor(data.coins + amount))
	data.dirty = true
	memoryCoinFallback[player.UserId] = data.coins
	InventoryShopService.SavePlayerData(player, false)
end

function InventoryShopService.AddCoinsToAllPlayers(amount: number)
	for _, player in ipairs(Players:GetPlayers()) do
		InventoryShopService.AddCoins(player, amount)
	end
end

function InventoryShopService.SetFeedback(msg: string, targetPlayer: Player?)
	if targetPlayer then
		local data = getOrCreateData(targetPlayer)
		setPlayerFeedback(data, msg)
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local data = getOrCreateData(player)
		setPlayerFeedback(data, msg)
	end
end

function InventoryShopService.HasItem(player: Player, itemId: string): boolean
	local data = getOrCreateData(player)
	for i = 1, MAX_SLOTS do
		if data.inventorySlots[i] == itemId then
			return true
		end
	end
	return false
end

function InventoryShopService.IsHoldingItem(player: Player, itemId: string): boolean
	local data = getOrCreateData(player)
	normalizeEquippedSlot(data)
	local eq = data.equippedSlotIndex
	return eq ~= nil and data.inventorySlots[eq] == itemId
end

function InventoryShopService.GiveSpecialItem(player: Player, itemId: string, autoEquip: boolean?): (boolean, number?, string)
	local data = getOrCreateData(player)
	local emptySlot = findFirstEmptySlot(data)
	if not emptySlot then
		local msg = string.format(
			"Inventori penuh (%d/%d)! Kosongkan 1 slot terlebih dahulu untuk mengambil %s.",
			MAX_SLOTS,
			MAX_SLOTS,
			if itemId == "Kunci" then "Kunci" else itemId
		)
		setPlayerFeedback(data, msg)
		return false, nil, msg
	end
	data.inventorySlots[emptySlot] = itemId
	if autoEquip then
		data.equippedSlotIndex = emptySlot
		InventoryShopService.SyncHeldVisualForPlayer(player)
	end
	local def = GameConfig.GetItemDef(itemId)
	local itemName = if def then def.name else itemId
	local msg = string.format(
		"%s masuk ke Slot %d! Pegang dari Hotbar [%d] lalu tekan [E] di pintu terkunci.",
		itemName,
		emptySlot,
		emptySlot
	)
	setPlayerFeedback(data, msg)
	return true, emptySlot, msg
end

function InventoryShopService.RemoveItemFromAllPlayers(itemId: string)
	for _, player in ipairs(Players:GetPlayers()) do
		local data = playerDataMap[player]
		if data then
			local changed = false
			for i = 1, MAX_SLOTS do
				if data.inventorySlots[i] == itemId then
					data.inventorySlots[i] = nil
					if data.equippedSlotIndex == i then
						data.equippedSlotIndex = nil
					end
					changed = true
				end
			end
			if changed then
				InventoryShopService.SyncHeldVisualForPlayer(player)
			end
		end
	end
end

function InventoryShopService.ConsumeItemById(player: Player, itemId: string): boolean
	local data = getOrCreateData(player)
	normalizeEquippedSlot(data)
	-- Prioritaskan slot yang sedang dipegang jika cocok
	local eq = data.equippedSlotIndex
	if eq and data.inventorySlots[eq] == itemId then
		data.inventorySlots[eq] = nil
		data.equippedSlotIndex = nil
		InventoryShopService.SyncHeldVisualForPlayer(player)
		return true
	end
	for i = 1, MAX_SLOTS do
		if data.inventorySlots[i] == itemId then
			data.inventorySlots[i] = nil
			if data.equippedSlotIndex == i then
				data.equippedSlotIndex = nil
			end
			InventoryShopService.SyncHeldVisualForPlayer(player)
			return true
		end
	end
	return false
end

function InventoryShopService.SetEquippedSlot(player: Player, slotIndex: number?): boolean
	local data = getOrCreateData(player)
	if slotIndex == nil or slotIndex <= 0 then
		data.equippedSlotIndex = nil
		InventoryShopService.SyncHeldVisualForPlayer(player)
		return true
	end
	local idx = math.floor(slotIndex)
	if idx < 1 or idx > MAX_SLOTS then
		return false
	end
	if data.inventorySlots[idx] == nil then
		if data.equippedSlotIndex == idx then
			data.equippedSlotIndex = nil
		end
		InventoryShopService.SyncHeldVisualForPlayer(player)
		return false
	end
	data.equippedSlotIndex = idx
	InventoryShopService.SyncHeldVisualForPlayer(player)
	return true
end

function InventoryShopService.SetEquippedByItemId(player: Player, itemId: string?): boolean
	if not itemId or itemId == "" then
		return InventoryShopService.SetEquippedSlot(player, nil)
	end
	local data = getOrCreateData(player)
	for i = 1, MAX_SLOTS do
		if data.inventorySlots[i] == itemId then
			return InventoryShopService.SetEquippedSlot(player, i)
		end
	end
	return InventoryShopService.SetEquippedSlot(player, nil)
end

function InventoryShopService.GetEquippedSlot(player: Player): (number?, string?)
	local data = getOrCreateData(player)
	normalizeEquippedSlot(data)
	local eq = data.equippedSlotIndex
	if eq == nil then
		return nil, nil
	end
	return eq, data.inventorySlots[eq]
end

-- Ambil Air Putih dari Galon Dispenser Pos Satpam -> Cooldown BERSAMA 60 detik (multiplayer harus berbagi!)
function InventoryShopService.DrinkWaterFromDispenser(player: Player): (boolean, string)
	local data = getOrCreateData(player)
	local emptySlot = findFirstEmptySlot(data)
	if not emptySlot then
		setPlayerFeedback(
			data,
			string.format(
				"Inventori penuh (%d/%d)! Gunakan item terlebih dahulu sebelum mengambil Air Putih.",
				MAX_SLOTS,
				MAX_SLOTS
			)
		)
		return false, data.lastFeedbackMessage
	end

	local now = os.clock()
	if now < sharedWaterCooldownEndsAt then
		local rem = math.ceil(sharedWaterCooldownEndsAt - now)
		setPlayerFeedback(
			data,
			string.format("Galon Dispenser Air Putih masih mengisi ulang (Tunggu %d detik lagi)!", rem)
		)
		return false, data.lastFeedbackMessage
	end

	local waterCooldown = (GameConfig.FACILITY and GameConfig.FACILITY.WATER_DISPENSER_COOLDOWN)
		or GameConfig.SANITY.WATER_DISPENSER_COOLDOWN
		or 60
	sharedWaterCooldownEndsAt = now + waterCooldown
	data.inventorySlots[emptySlot] = "AirPutih"
	setPlayerFeedback(
		data,
		string.format(
			"Air Putih diambil ke Slot %d! Pegang dari Hotbar [%d] lalu klik untuk minum (+5%% Sanity).",
			emptySlot,
			emptySlot
		)
	)
	return true, data.lastFeedbackMessage
end

-- Pembelian Kopi di Mesin Kopi Pos Satpam (Robux)
function InventoryShopService.InteractCoffeeMachineRobux(player: Player): (boolean, string)
	local data = getOrCreateData(player)
	if not findFirstEmptySlot(data) then
		setPlayerFeedback(
			data,
			string.format("Inventori penuh (%d/%d)! Kosongkan slot sebelum membeli Kopi.", MAX_SLOTS, MAX_SLOTS)
		)
		return false, data.lastFeedbackMessage
	end
	pendingReviveTargetByRescuer[player.UserId] = nil
	local productId = GameConfig.FACILITY.COFFEE_ROBUX_PRODUCT_ID
	if productId and productId > 0 then
		pcall(function()
			MarketplaceService:PromptProductPurchase(player, productId)
		end)
		return true, ""
	end
	setPlayerFeedback(
		data,
		string.format(
			"Kopi Mesin Pos memerlukan %d Robux (Developer Product belum aktif).",
			GameConfig.FACILITY.COFFEE_ROBUX_PRICE
		)
	)
	return false, data.lastFeedbackMessage
end

-- Pembelian Kopi via Robux khusus untuk menghidupkan kembali teman yang sekarat!
function InventoryShopService.InteractReviveCoffeeRobux(rescuer: Player, targetUserId: number): (boolean, string)
	local data = getOrCreateData(rescuer)
	pendingReviveTargetByRescuer[rescuer.UserId] = targetUserId
	local productId = GameConfig.FACILITY.COFFEE_ROBUX_PRODUCT_ID
	if productId and productId > 0 then
		pcall(function()
			MarketplaceService:PromptProductPurchase(rescuer, productId)
		end)
		return true, ""
	end
	setPlayerFeedback(
		data,
		string.format(
			"Pembelian Kopi untuk menghidupkan teman memerlukan %d Robux (Developer Product belum aktif).",
			GameConfig.FACILITY.COFFEE_ROBUX_PRICE
		)
	)
	return false, data.lastFeedbackMessage
end

-- Konfirmasi pembelian Pentungan Taktis di Pos Satpam (Robux)
function InventoryShopService.BuyPentunganRobux(player: Player): (boolean, string)
	local data = getOrCreateData(player)
	if not findFirstEmptySlot(data) then
		setPlayerFeedback(
			data,
			string.format("Inventori penuh (%d/%d)! Kosongkan slot sebelum membeli Pentungan.", MAX_SLOTS, MAX_SLOTS)
		)
		return false, data.lastFeedbackMessage
	end

	local productId = GameConfig.FACILITY.PENTUNGAN_ROBUX_PRODUCT_ID
	if productId and productId > 0 then
		pcall(function()
			MarketplaceService:PromptProductPurchase(player, productId)
		end)
		setPlayerFeedback(
			data,
			string.format(
				"Membuka pembayaran Roblox (%d Robux) untuk Pentungan Taktis...",
				GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE
			)
		)
		return true, data.lastFeedbackMessage
	end

	setPlayerFeedback(
		data,
		string.format(
			"Pembelian gagal: Pentungan Taktis Pos wajib dibeli dengan %d Robux (Developer Product belum aktif).",
			GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE
		)
	)
	return false, data.lastFeedbackMessage
end

function InventoryShopService.GrantVerifiedRobuxPurchase(playerId: number, productId: number, purchaseId: string?): boolean
	local buyer = Players:GetPlayerByUserId(playerId)
	if not buyer then
		return false
	end
	if type(purchaseId) == "string" and purchaseId ~= "" then
		if processedReceipts[purchaseId] then
			return true
		end
	end

	local data = getOrCreateData(buyer)

	if productId > 0 and productId == GameConfig.FACILITY.COFFEE_ROBUX_PRODUCT_ID then
		if type(purchaseId) == "string" and purchaseId ~= "" then
			processedReceipts[purchaseId] = true
		end

		-- Jika dibeli untuk menghidupkan teman yang sekarat, langsung hidupkan teman tersebut!
		local pendingVictimId = pendingReviveTargetByRescuer[playerId]
		pendingReviveTargetByRescuer[playerId] = nil
		if pendingVictimId and onRobuxReviveCallback then
			local revived = onRobuxReviveCallback(buyer, pendingVictimId)
			if revived then
				return true
			end
		end

		local emp = findFirstEmptySlot(data)
		if emp then
			data.inventorySlots[emp] = "Kopi"
			setPlayerFeedback(data, string.format("Kopi Hitam masuk ke Slot %d inventori!", emp))
		else
			SanityService.AddSanity(buyer, GameConfig.ITEMS.Kopi.sanityRestore)
			setPlayerFeedback(data, "Inventori penuh, Kopi langsung diminum (+35% Sanity)!")
		end
		return true
	elseif productId > 0 and productId == GameConfig.FACILITY.PENTUNGAN_ROBUX_PRODUCT_ID then
		if type(purchaseId) == "string" and purchaseId ~= "" then
			processedReceipts[purchaseId] = true
		end
		local added = 0
		for _ = 1, GameConfig.FACILITY.PENTUNGAN_ROBUX_USES do
			local emp = findFirstEmptySlot(data)
			if not emp then
				break
			end
			data.inventorySlots[emp] = "Pentungan"
			added += 1
		end
		setPlayerFeedback(
			data,
			string.format("[ROBUX] %d Pentungan Taktis ditambahkan ke inventori!", math.max(1, added))
		)
		return true
	end

	if GameConfig.COIN_PACKS then
		for _, pack in pairs(GameConfig.COIN_PACKS) do
			if productId > 0 and productId == pack.productId then
				if type(purchaseId) == "string" and purchaseId ~= "" then
					processedReceipts[purchaseId] = true
				end
				InventoryShopService.AddCoins(buyer, pack.coins)
				setPlayerFeedback(data, string.format("[ROBUX] Berhasil membeli +%d Coins!", pack.coins))
				return true
			end
		end
	end
	return false
end

-- Membeli item dari Toko menggunakan Coins masing-masing pemain!
function InventoryShopService.BuyItem(player: Player, itemId: string): (boolean, string)
	local data = getOrCreateData(player)
	local itemDef = GameConfig.GetItemDef(itemId)
	if not itemDef then
		return false, "Item tidak ditemukan di Toko."
	end

	local stock = data.shopStock[itemId] or 0
	if stock <= 0 then
		setPlayerFeedback(data, "Stok " .. itemDef.name .. " di Toko sudah habis!")
		return false, data.lastFeedbackMessage
	end

	local emptySlot = findFirstEmptySlot(data)
	if not emptySlot then
		setPlayerFeedback(
			data,
			string.format(
				"Inventori penuh (%d/%d)! Item tidak bisa ditumpuk, gunakan item yang ada terlebih dahulu.",
				MAX_SLOTS,
				MAX_SLOTS
			)
		)
		return false, data.lastFeedbackMessage
	end

	if data.coins < itemDef.price then
		setPlayerFeedback(
			data,
			string.format("Coins tidak cukup! Harga %s di Toko: %d Coins.", itemDef.name, itemDef.price)
		)
		return false, data.lastFeedbackMessage
	end

	data.coins = math.max(0, data.coins - itemDef.price)
	data.dirty = true
	data.shopStock[itemId] = math.max(0, stock - 1)
	data.inventorySlots[emptySlot] = itemId
	InventoryShopService.SavePlayerData(player, false)

	if itemId == "Pentungan" then
		setPlayerFeedback(
			data,
			string.format("Berhasil membeli Pentungan di Toko (Slot %d, -%d Coins)!", emptySlot, itemDef.price)
		)
	else
		setPlayerFeedback(
			data,
			string.format(
				"Berhasil membeli %s di Toko (+%d%% Sanity, Slot %d, -%d Coins)!",
				itemDef.name,
				itemDef.sanityRestore,
				emptySlot,
				itemDef.price
			)
		)
	end
	return true, data.lastFeedbackMessage
end

function InventoryShopService.UseEquippedItem(player: Player): (boolean, string)
	local data = getOrCreateData(player)
	normalizeEquippedSlot(data)
	local eqSlot = data.equippedSlotIndex
	local itemId = if eqSlot then data.inventorySlots[eqSlot] else nil
	if not eqSlot or not itemId then
		setPlayerFeedback(data, "Pegang item terlebih dahulu dari Hotbar (1-6) sebelum menggunakannya!")
		return false, data.lastFeedbackMessage
	end

	local itemDef = GameConfig.GetItemDef(itemId)
	if not itemDef then
		return false, "Item tidak valid."
	end

	local now = os.clock()
	local cdEnd = data.cooldownEndsAt[itemId] or 0
	if now < cdEnd then
		local rem = math.ceil(cdEnd - now)
		setPlayerFeedback(data, string.format("%s masih cooldown (%d detik lagi)!", itemDef.name, rem))
		return false, data.lastFeedbackMessage
	end

	if itemId == "Pentungan" then
		return true, ""
	elseif itemId == "Kunci" then
		setPlayerFeedback(data, "Pegang Kunci di tangan lalu dekati pintu ruangan terkunci dan tekan [E] untuk membukanya!")
		return true, data.lastFeedbackMessage
	end

	-- Habiskan 1 slot item yang sedang dipegang (tidak menumpuk)
	data.inventorySlots[eqSlot] = nil
	data.equippedSlotIndex = nil
	InventoryShopService.SyncHeldVisualForPlayer(player)
	data.cooldownEndsAt[itemId] = now + itemDef.cooldown
	SanityService.AddSanity(player, itemDef.sanityRestore)
	setPlayerFeedback(data, string.format("Mengonsumsi %s (+%d%% Sanity)!", itemDef.name, itemDef.sanityRestore))
	return true, data.lastFeedbackMessage
end

function InventoryShopService.TryDefendWithPentungan(player: Player, attackerName: string): boolean
	local data = getOrCreateData(player)
	normalizeEquippedSlot(data)
	local eqSlot = data.equippedSlotIndex
	local eqId = if eqSlot then data.inventorySlots[eqSlot] else nil
	local now = os.clock()
	if eqSlot and eqId == "Pentungan" and now >= (data.cooldownEndsAt.Pentungan or 0) then
		data.inventorySlots[eqSlot] = nil
		data.equippedSlotIndex = nil
		InventoryShopService.SyncHeldVisualForPlayer(player)
		data.cooldownEndsAt.Pentungan = now + GameConfig.ITEMS.Pentungan.cooldown
		setPlayerFeedback(
			data,
			string.format(
				"PENTUNGAN DIGUNAKAN! Berhasil mengusir serangan %s (-%d%% Sanity)!",
				attackerName,
				GameConfig.SANITY.AGGRESSIVE_HIT_COST
			)
		)
		SanityService.ReduceSanity(player, GameConfig.SANITY.AGGRESSIVE_HIT_COST)
		return true
	end
	return false
end

function InventoryShopService.GetClientState(player: Player): any
	local data = getOrCreateData(player)
	local now = os.clock()
	normalizeEquippedSlot(data)

	local hotbar = {}
	for slotIdx = 1, MAX_SLOTS do
		local itemId = data.inventorySlots[slotIdx]
		local def = if itemId then GameConfig.GetItemDef(itemId) else nil
		local cdRem = if itemId then math.max(0, math.ceil((data.cooldownEndsAt[itemId] or 0) - now)) else 0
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
			local cdRem = math.max(0, math.ceil((data.cooldownEndsAt[itemId] or 0) - now))
			table.insert(shopItems, {
				slot = idx,
				id = itemId,
				name = def.name,
				icon = def.icon,
				price = def.price,
				sanityRestore = def.sanityRestore,
				description = def.description,
				ownedCount = countItemInSlots(data, itemId),
				shopStock = math.max(0, data.shopStock[itemId] or 0),
				cooldownRemaining = cdRem,
			})
		end
	end

	local waterCdRem = math.max(0, math.ceil(sharedWaterCooldownEndsAt - now))
	local eqId = if data.equippedSlotIndex then data.inventorySlots[data.equippedSlotIndex] else nil

	return {
		coins = data.coins,
		maxSlots = MAX_SLOTS,
		filledSlots = countFilledSlots(data),
		equippedSlot = data.equippedSlotIndex,
		equippedItemId = eqId,
		feedbackMessage = data.lastFeedbackMessage,
		feedbackSeq = data.feedbackSeq,
		waterCooldownRemaining = waterCdRem,
		hotbarSlots = hotbar,
		shopItems = shopItems,
	}
end

return InventoryShopService
