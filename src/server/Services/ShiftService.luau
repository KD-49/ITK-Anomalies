--!strict
-- ShiftService.luau
-- Service Server utama yang mengoordinasikan siklus hidup shift (Shift Lifecycle):
-- 1. Mengatur fase shift: WaitingForGate -> Active -> Result / GameOver.
-- 2. Menghitung jam kerja malam (22:00 - 06:00), akurasi, peringkat (S/A/B/C/D), bonus peringkat, dan gaji coins.
-- 3. Mengoordinasikan Telepon Asrama (keypad landline phone), Toko Warung Malam (hanya buka selesai shift),
--    Hotbar Inventory, Ceklis Catatan Shift, serta Timer Mati Lampu (Jumpscare jika waktu habis).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local AnomalyService = require(script.Parent:WaitForChild("AnomalyService"))
local EnvironmentService = require(script.Parent:WaitForChild("EnvironmentService"))
local InventoryShopService = require(script.Parent:WaitForChild("InventoryShopService"))
local InvestigationService = require(script.Parent:WaitForChild("InvestigationService"))
local SanityService = require(script.Parent:WaitForChild("SanityService"))
local VisitorService = require(script.Parent:WaitForChild("VisitorService"))
local Shift5InvestigationService = require(script.Parent:WaitForChild("Shift5InvestigationService"))

local ShiftService = {}

type ShiftPhase = "Lobby" | "WaitingForGate" | "Active" | "Result" | "GameOver"

local stateSyncEvent: RemoteEvent? = nil
local openPanelEvent: RemoteEvent? = nil
local jumpscareEvent: RemoteEvent? = nil
local cutsceneEvent: RemoteEvent? = nil
local actionEvent: RemoteEvent? = nil

local shiftNumber = 1
local highestShiftRecord = 1
local phase: ShiftPhase = "Lobby"
local isTransitioning = false
local shiftSessionId = 0
local lastPhoneResponse = "Ketik 3 digit nomor telepon kamar asrama (lihat di Tab 1 Laptop) lalu tekan [📞 Panggil]."

local function getPhase(): ShiftPhase
	return phase
end

type WiringSession = {
	sessionId: string,
	player: Player,
	rightPerm: { number },
	connectedWires: { [number]: boolean },
	connectedCount: number,
}

local wiringSession: WiringSession? = nil
local wiringSessionSeq = 0
local playerLastActionAt: { [Player]: number } = {}

local stats = {
	totalVisitors = GameConfig.GetVisitorsForShift(1),
	totalAnomaliesInShift = 0,
	processed = 0,
	correct = 0,
	normalAccepted = 0,
	anomalyRejected = 0,
	anomalyPassed = 0,
	normalRejected = 0,
}

local shiftReport: { [string]: any }? = nil
local gameOverData: { [string]: any }? = nil

local function getClockString(): string
	local progress = math.clamp(stats.processed / math.max(1, stats.totalVisitors), 0, 1)
	local totalHours = 8 * progress
	local hour = (GameConfig.SHIFT.START_HOUR + math.floor(totalHours)) % 24
	local min = math.floor((totalHours % 1) * 60)
	return string.format("%02d:%02d", hour, min)
end

function ShiftService.BroadcastState()
	local payload = {
		phase = phase,
		shiftNumber = shiftNumber,
		highestShiftRecord = highestShiftRecord,
		clockText = getClockString(),
		visitorIndex = VisitorService.GetCurrentVisitorIndex(),
		totalVisitors = stats.totalVisitors,
		currentVisitor = VisitorService.GetClientVisitorData(),
		shiftReport = shiftReport,
		gameOverData = gameOverData,
		sanity = SanityService.GetSanity(),
		isBlackout = AnomalyService.IsBlackout(),
		blackoutRemainingSeconds = AnomalyService.GetBlackoutRemainingSeconds(),
		isCctvGlitched = AnomalyService.IsCctvGlitched(),
		lastPhoneResponse = lastPhoneResponse,
		campusData = VisitorService.GetShiftCampusData(),
		inventoryShop = InventoryShopService.GetClientState(),
		investigation = InvestigationService.GetProgressSummary(),
	}

	if stateSyncEvent then
		stateSyncEvent:FireAllClients(payload)
	end
end

local function createWiringSessionForPlayer(player: Player): WiringSession
	wiringSessionSeq += 1
	local perm = { 1, 2, 3, 4, 5, 6 }
	for i = 6, 2, -1 do
		local j = math.random(1, i)
		perm[i], perm[j] = perm[j], perm[i]
	end

	local session: WiringSession = {
		sessionId = string.format("WIRE_%d_%d", shiftSessionId, wiringSessionSeq),
		player = player,
		rightPerm = perm,
		connectedWires = {},
		connectedCount = 0,
	}
	wiringSession = session
	return session
end

local function triggerSanityDepletedGameOver()
	if phase == "GameOver" then
		return
	end
	phase = "GameOver"
	shiftSessionId += 1
	isTransitioning = false
	wiringSession = nil
	AnomalyService.ResetForShift(stats.totalVisitors)
	Shift5InvestigationService.Reset()
	VisitorService.CleanupAllVisitors()
	gameOverData = {
		shiftNumber = shiftNumber,
		killerName = "Kegelapan & Halusinasi",
		anomalyType = "Sanity Depleted (0%)",
		explanation = "Kondisi mental (Sanity) pemain habis hingga 0% karena tekanan anomali dan kegelapan pos satpam.",
	}
	if jumpscareEvent then
		jumpscareEvent:FireAllClients(gameOverData)
	end
	ShiftService.BroadcastState()
end

local function triggerBlackoutTimeoutGameOver()
	if phase == "GameOver" then
		return
	end
	phase = "GameOver"
	shiftSessionId += 1
	isTransitioning = false
	wiringSession = nil
	AnomalyService.ResetForShift(stats.totalVisitors)
	Shift5InvestigationService.Reset()
	VisitorService.CleanupAllVisitors()
	gameOverData = {
		shiftNumber = shiftNumber,
		killerName = "Anomali Kegelapan Gardu",
		anomalyType = "Waktu Perbaikan Habis",
		explanation = "Kamu gagal menyambungkan 6 kabel di Gardu Listrik sebelum hitung mundur habis, sehingga Anomali menyerang di tengah kegelapan!",
	}
	if jumpscareEvent then
		jumpscareEvent:FireAllClients(gameOverData)
	end
	ShiftService.BroadcastState()
end

local function finishShiftAndCalculateReport(investigationSummary: { [string]: any }?)
	phase = "Result"
	isTransitioning = false
	wiringSession = nil
	if shiftNumber > highestShiftRecord then
		highestShiftRecord = shiftNumber
	end
	AnomalyService.ResetForShift(stats.totalVisitors)
	EnvironmentService.SetGateOpen(false)

	local accuracy = math.floor((stats.correct / math.max(1, stats.totalVisitors)) * 100 + 0.5)
	local rank = GameConfig.CalculateRank(accuracy, stats.anomalyPassed)
	local rankBonus = if rank == "S"
		then GameConfig.SCORING.RANK_S_BONUS
		elseif rank == "A" then GameConfig.SCORING.RANK_A_BONUS
		else 0

	local salary = math.max(
		GameConfig.SCORING.MIN_SALARY,
		GameConfig.SCORING.BASE_SALARY
			+ (stats.correct * GameConfig.SCORING.CORRECT_DECISION)
			+ (stats.anomalyPassed * GameConfig.SCORING.ANOMALY_PASSED)
			+ (stats.normalRejected * GameConfig.SCORING.NORMAL_REJECTED)
			+ rankBonus
	)

	InventoryShopService.AddCoins(salary)

	shiftReport = {
		shiftNumber = shiftNumber,
		highestShiftRecord = highestShiftRecord,
		totalVisitors = stats.totalVisitors,
		totalAnomaliesInShift = stats.totalAnomaliesInShift,
		correct = stats.correct,
		normalAccepted = stats.normalAccepted,
		anomalyRejected = stats.anomalyRejected,
		anomalyPassed = stats.anomalyPassed,
		normalRejected = stats.normalRejected,
		accuracy = accuracy,
		rank = rank,
		rankBonus = rankBonus,
		salary = salary,
		totalCoinsNow = InventoryShopService.GetCoins(),
		investigationSummary = investigationSummary,
	}
	ShiftService.BroadcastState()
end

local function spawnNextVisitorInShift()
	if phase ~= "Active" or VisitorService.GetCurrentVisitor() ~= nil or isTransitioning or Shift5InvestigationService.IsActive() then
		return
	end

	if not VisitorService.HasRemainingVisitors() then
		if shiftNumber == 5 then
			Shift5InvestigationService.StartInvestigationPhase()
		else
			finishShiftAndCalculateReport()
		end
		return
	end

	VisitorService.SpawnNextVisitor(
		function(player: Player)
			if openPanelEvent then
				openPanelEvent:FireClient(player, RemoteNames.PANELS.LOKET)
			end
		end,
		function(arrivedProfile)
			if arrivedProfile.causesCctvGlitch then
				AnomalyService.TriggerCctvGlitch(function()
					ShiftService.BroadcastState()
				end)
			end
			ShiftService.BroadcastState()
		end
	)

	ShiftService.BroadcastState()
end

function ShiftService.EnterLobby()
	shiftSessionId += 1
	phase = "Lobby"
	isTransitioning = false
	wiringSession = nil
	shiftReport = nil
	gameOverData = nil

	AnomalyService.ResetForShift(stats.totalVisitors)
	Shift5InvestigationService.Reset()
	VisitorService.CleanupAllVisitors()
	InventoryShopService.SetEquippedSlot(nil)

	EnvironmentService.SetGateTutorialActive(false)
	EnvironmentService.SetGateOpen(false)
	EnvironmentService.SetPlayersMovementLocked(true)
	EnvironmentService.TeleportAllPlayersToPosSatpam()

	if openPanelEvent then
		openPanelEvent:FireAllClients(RemoteNames.PANELS.CLOSE_LOKET)
	end
	ShiftService.BroadcastState()
end

function ShiftService.StartShift(targetShift: number, options: { isNewGame: boolean?, isRetry: boolean? }?)
	local isNewGame = if options and options.isNewGame ~= nil then options.isNewGame else false
	local isRetry = if options and options.isRetry ~= nil then options.isRetry else false
	local wasInLobbyOrGameOver = (phase == "Lobby" or phase == "GameOver")

	shiftSessionId += 1
	shiftNumber = math.clamp(targetShift, 1, 5)
	if shiftNumber > highestShiftRecord then
		highestShiftRecord = shiftNumber
	end
	phase = "WaitingForGate"
	isTransitioning = false
	wiringSession = nil
	shiftReport = nil
	gameOverData = nil
	lastPhoneResponse = "Ketik 3 digit nomor telepon kamar asrama (lihat di Tab 1 Laptop) lalu tekan [📞 Panggil]."

	local visitorsForShift = GameConfig.GetVisitorsForShift(shiftNumber)

	SanityService.ResetForShift(isNewGame or isRetry)
	AnomalyService.ResetForShift(visitorsForShift)
	InventoryShopService.ResetForShift(isNewGame)
	InvestigationService.ResetForShift(isNewGame)
	Shift5InvestigationService.Reset()

	EnvironmentService.SetPlayersMovementLocked(false)
	if wasInLobbyOrGameOver or isNewGame or isRetry then
		EnvironmentService.TeleportAllPlayersToPosSatpam()
	end
	EnvironmentService.SetGateOpen(false)
	EnvironmentService.SetGateTutorialActive(true)

	local totalCount, anomalyCount = VisitorService.PrepareShiftVisitors(visitorsForShift, shiftNumber)

	stats = {
		totalVisitors = totalCount,
		totalAnomaliesInShift = anomalyCount,
		processed = 0,
		correct = 0,
		normalAccepted = 0,
		anomalyRejected = 0,
		anomalyPassed = 0,
		normalRejected = 0,
	}

	ShiftService.BroadcastState()
end

local function handleGateOpenedByPlayer()
	if phase ~= "WaitingForGate" then
		return
	end

	local mySessionId = shiftSessionId
	phase = "Active"
	EnvironmentService.SetGateTutorialActive(false)
	EnvironmentService.SetGateOpen(true)
	ShiftService.BroadcastState()

	task.delay(2.0, function()
		if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
			return
		end
		spawnNextVisitorInShift()
	end)
end

local function handleDecision(_player: Player, accept: boolean)
	local currentVis = VisitorService.GetCurrentVisitor()
	if phase ~= "Active" or not currentVis or not currentVis.arrivedAtLoket or isTransitioning then
		return
	end

	local mySessionId = shiftSessionId
	isTransitioning = true
	local activeVis = VisitorService.TakeCurrentVisitorForDecision()
	if not activeVis then
		isTransitioning = false
		return
	end

	local prof = activeVis.profile
	stats.processed += 1
	SanityService.ApplyDecisionCost()

	if mySessionId ~= shiftSessionId or getPhase() ~= "Active" or SanityService.GetSanity() <= 0 then
		triggerSanityDepletedGameOver()
		return
	end

	local function triggerTeknisiBlackout()
		task.delay(1.8, function()
			if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
				return
			end
			AnomalyService.TriggerBlackout(
				function()
					return mySessionId == shiftSessionId and getPhase() == "Active"
				end,
				function()
					if mySessionId == shiftSessionId then
						ShiftService.BroadcastState()
					end
				end,
				triggerSanityDepletedGameOver,
				triggerBlackoutTimeoutGameOver
			)
		end)
	end

	if openPanelEvent then
		openPanelEvent:FireAllClients(RemoteNames.PANELS.CLOSE_LOKET)
	end
	ShiftService.BroadcastState()

	if accept then
		if not prof.isAnomaly then
			stats.correct += 1
			stats.normalAccepted += 1
		else
			stats.anomalyPassed += 1

			local isLethal = AnomalyService.HandleAcceptedAnomaly(
				prof,
				activeVis.model,
				shiftNumber,
				function(cutsceneType: string, cutscenePayload: any)
					if mySessionId ~= shiftSessionId then
						return
					end
					if cutsceneEvent then
						cutsceneEvent:FireAllClients(cutsceneType, cutscenePayload)
					end
				end,
				function(killPayload: any)
					if mySessionId ~= shiftSessionId or getPhase() == "GameOver" then
						return
					end
					phase = "GameOver"
					shiftSessionId += 1
					isTransitioning = false
					wiringSession = nil
					AnomalyService.ResetForShift(stats.totalVisitors)
					VisitorService.CleanupAllVisitors()
					gameOverData = killPayload
					if jumpscareEvent then
						jumpscareEvent:FireAllClients(gameOverData)
					end
					ShiftService.BroadcastState()
				end,
				function()
					-- Jika pemain berhasil memukul mundur anomali agresif dengan Pentungan, lanjut ke pengunjung berikutnya!
					if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
						isTransitioning = false
						return
					end
					if SanityService.GetSanity() <= 0 then
						triggerSanityDepletedGameOver()
						return
					end
					task.delay(GameConfig.SHIFT.NEXT_VISITOR_DELAY, function()
						if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
							return
						end
						isTransitioning = false
						spawnNextVisitorInShift()
					end)
				end,
				function()
					if mySessionId ~= shiftSessionId then
						return
					end
					if SanityService.GetSanity() <= 0 then
						triggerSanityDepletedGameOver()
					else
						ShiftService.BroadcastState()
					end
				end
			)
			if isLethal then
				return
			end
			if mySessionId ~= shiftSessionId or getPhase() ~= "Active" or SanityService.GetSanity() <= 0 then
				triggerSanityDepletedGameOver()
				return
			end
			if prof.consequenceIfAccepted == "KurirDrain" then
				ShiftService.BroadcastState()
			elseif prof.consequenceIfAccepted == "BlackoutTrigger" then
				if not (shiftNumber == 5 and not VisitorService.HasRemainingVisitors()) then
					triggerTeknisiBlackout()
				end
			end
		end
	else
		if prof.isAnomaly then
			stats.correct += 1
			stats.anomalyRejected += 1
		else
			stats.normalRejected += 1
		end
	end

	VisitorService.DismissVisitor(activeVis.model, accept, function()
		if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
			return
		end
		task.delay(GameConfig.SHIFT.NEXT_VISITOR_DELAY, function()
			if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
				return
			end
			isTransitioning = false
			spawnNextVisitorInShift()
		end)
	end)
end

local function isValidWireIndex(v: any): boolean
	return type(v) == "number" and v >= 1 and v <= 6 and math.floor(v) == v
end

local function handleConnectWire(player: Player, payload: { [string]: any })
	if phase ~= "Active" or not AnomalyService.IsBlackout() then
		return
	end
	local session = wiringSession
	if not session or session.player ~= player then
		return
	end
	if type(payload.sessionId) ~= "string" or payload.sessionId ~= session.sessionId then
		return
	end
	local leftIdx = payload.leftIndex
	local rightIdx = payload.rightIndex
	if not isValidWireIndex(leftIdx) or not isValidWireIndex(rightIdx) then
		return
	end
	if session.rightPerm[rightIdx] ~= leftIdx then
		return
	end
	if not session.connectedWires[leftIdx] then
		session.connectedWires[leftIdx] = true
		session.connectedCount += 1
	end
end

local function handlePowerRepaired(player: Player, payload: { [string]: any })
	if phase ~= "Active" or not AnomalyService.IsBlackout() then
		return
	end
	local session = wiringSession
	if not session or session.player ~= player then
		return
	end
	if type(payload.sessionId) ~= "string" or payload.sessionId ~= session.sessionId then
		return
	end
	if session.connectedCount < 6 then
		return
	end
	for i = 1, 6 do
		if not session.connectedWires[i] then
			return
		end
	end

	wiringSession = nil
	AnomalyService.RestorePower(function()
		ShiftService.BroadcastState()
	end)
end

local function onClientAction(player: Player, actionType: string, rawPayload: any)
	if type(actionType) ~= "string" or #actionType > 40 then
		return
	end
	if rawPayload ~= nil and type(rawPayload) ~= "table" then
		return
	end

	local now = os.clock()
	local minInterval = if actionType == RemoteNames.ACTIONS.CONNECT_WIRE or actionType == RemoteNames.ACTIONS.EQUIP_ITEM
		then 0.02
		else 0.06
	local lastAt = playerLastActionAt[player] or 0
	if (now - lastAt) < minInterval then
		return
	end
	playerLastActionAt[player] = now

	local payload: { [string]: any } = if type(rawPayload) == "table" then rawPayload else {}

	if actionType == RemoteNames.ACTIONS.REQUEST_CARD then
		if phase == "Active" and VisitorService.MarkCardRequested() then
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.ASK_REASON then
		if phase == "Active" and VisitorService.MarkReasonAsked() then
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.ASK_QUIRK then
		local subCat = payload.subCategory
		if subCat ~= nil and type(subCat) ~= "string" then
			return
		end
		local validSub = subCat == nil or subCat == "" or subCat == "Penampilan" or subCat == "GerakGerik" or subCat == "Suara"
		if phase == "Active" and validSub and VisitorService.MarkQuirkAsked(subCat) then
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.DECISION then
		if type(payload.accept) ~= "boolean" then
			return
		end
		handleDecision(player, payload.accept)
	elseif actionType == RemoteNames.ACTIONS.START_GAME then
		if phase == "Lobby" or phase == "GameOver" or phase == "Result" then
			ShiftService.StartShift(1, { isNewGame = true, isRetry = false })
		end
	elseif actionType == RemoteNames.ACTIONS.CONTINUE_SHIFT then
		if phase == "Lobby" then
			ShiftService.StartShift(math.clamp(highestShiftRecord, 1, 5), { isNewGame = false, isRetry = true })
		end
	elseif actionType == RemoteNames.ACTIONS.RETURN_TO_LOBBY then
		ShiftService.EnterLobby()
	elseif actionType == RemoteNames.ACTIONS.NEXT_SHIFT then
		if phase == "Result" then
			if shiftNumber >= 5 then
				ShiftService.EnterLobby()
			else
				ShiftService.StartShift(shiftNumber + 1, { isNewGame = false, isRetry = false })
			end
		end
	elseif actionType == RemoteNames.ACTIONS.RETRY_SHIFT then
		if phase == "GameOver" then
			ShiftService.StartShift(shiftNumber, { isNewGame = false, isRetry = true })
		end
	elseif actionType == RemoteNames.ACTIONS.RESTART_GAME then
		if phase == "GameOver" or phase == "Result" then
			ShiftService.EnterLobby()
		end
	elseif actionType == RemoteNames.ACTIONS.CONNECT_WIRE then
		handleConnectWire(player, payload)
	elseif actionType == RemoteNames.ACTIONS.POWER_REPAIRED then
		handlePowerRepaired(player, payload)
	elseif actionType == RemoteNames.ACTIONS.CALL_DORM then
		if (phase == "Active" or phase == "WaitingForGate") and type(payload.roomCode) == "string" and #payload.roomCode <= 16 then
			local cleanCode = string.gsub(payload.roomCode, "%s+", "")
			if cleanCode == "505" then
				-- Easter Egg 505: langsung menuju penghujung Shift 5 (Jurnal Penyelidikan -> naik Motor ke Gedung)
				shiftSessionId += 1
				shiftNumber = 5
				phase = "Active"
				isTransitioning = false
				wiringSession = nil
				shiftReport = nil
				gameOverData = nil
				AnomalyService.ResetForShift(GameConfig.GetVisitorsForShift(5))
				VisitorService.CleanupAllVisitors()
				EnvironmentService.SetGateTutorialActive(false)
				EnvironmentService.SetGateOpen(true)
				EnvironmentService.SetPlayersMovementLocked(false)
				lastPhoneResponse = "SALURAN DARURAT 505 TERHUBUNG: Laporan anomali akhir Shift 5 diterima!"
				if openPanelEvent then
					openPanelEvent:FireAllClients(RemoteNames.PANELS.CLOSE_LOKET)
				end
				Shift5InvestigationService.StartInvestigationPhase()
				ShiftService.BroadcastState()
			elseif phase == "Active" then
				lastPhoneResponse = VisitorService.CallDormRoom(payload.roomCode)
				ShiftService.BroadcastState()
			else
				lastPhoneResponse = "Buka gerbang terlebih dahulu untuk mulai shift (atau hubungi 505 untuk saluran darurat Shift 5)."
				ShiftService.BroadcastState()
			end
		end
	elseif actionType == RemoteNames.ACTIONS.BUY_ITEM then
		if phase ~= "GameOver" and type(payload.itemId) == "string" and #payload.itemId <= 24 then
			InventoryShopService.BuyItem(payload.itemId)
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.EQUIP_ITEM then
		if phase ~= "GameOver" and phase ~= "Lobby" then
			local rawSlot = payload.slotIndex
			if type(rawSlot) == "number" then
				local targetSlot = if rawSlot >= 1 and rawSlot <= GameConfig.INVENTORY_MAX_SLOTS
					then math.floor(rawSlot)
					else nil
				InventoryShopService.SetEquippedSlot(targetSlot)
			elseif type(payload.itemId) == "string" then
				InventoryShopService.SetEquippedByItemId(payload.itemId)
			else
				InventoryShopService.SetEquippedSlot(nil)
			end
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.USE_ITEM then
		if phase == "Active" or phase == "WaitingForGate" then
			local _, eqId = InventoryShopService.GetEquippedSlot()
			if eqId == "Pentungan" and phase == "Active" and VisitorService.TryActivePentunganStrike() then
				ShiftService.BroadcastState()
			else
				InventoryShopService.UseEquippedItem()
				ShiftService.BroadcastState()
			end
		end
	elseif actionType == RemoteNames.ACTIONS.DRINK_WATER then
		if phase == "Active" or phase == "WaitingForGate" then
			InventoryShopService.DrinkWaterFromDispenser()
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.BUY_ROBUX_ITEM then
		if phase ~= "GameOver" and type(payload.itemType) == "string" then
			if payload.itemType == "CoffeeMachine" then
				InventoryShopService.InteractCoffeeMachineRobux(player)
				ShiftService.BroadcastState()
			elseif payload.itemType == "Pentungan3x" then
				InventoryShopService.BuyPentunganRobux(player)
				ShiftService.BroadcastState()
			end
		end
	elseif actionType == RemoteNames.ACTIONS.RESET_CCTV then
		if phase == "Active" and AnomalyService.IsCctvGlitched() and not AnomalyService.IsBlackout() then
			AnomalyService.ResetCctvGlitch(function()
				ShiftService.BroadcastState()
			end)
		end
	elseif actionType == RemoteNames.ACTIONS.TOGGLE_CHECKLIST then
		if phase == "Active" and type(payload.itemId) == "number" then
			local desiredStatus = if type(payload.desiredStatus) == "string" then payload.desiredStatus else nil
			if VisitorService.ToggleChecklistItemStatus(payload.itemId, desiredStatus) then
				ShiftService.BroadcastState()
			end
		end
	elseif actionType == RemoteNames.ACTIONS.COLLECT_EVIDENCE then
		if (phase == "Active" or phase == "WaitingForGate") and type(payload.evidenceId) == "string" then
			if InvestigationService.CollectEvidence(payload.evidenceId, player) then
				ShiftService.BroadcastState()
			end
		end
	elseif actionType == RemoteNames.ACTIONS.RECORD_FINDING then
		if phase == "Active" or phase == "WaitingForGate" then
			local building = if type(payload.building) == "string" then payload.building else "Pos Satpam"
			local title = if type(payload.title) == "string" then payload.title else ""
			local note = if type(payload.note) == "string" then payload.note else ""
			if InvestigationService.RecordFinding(player, building, title, note) then
				ShiftService.BroadcastState()
			end
		end
	end
end

local function setupRemotes()
	local existingFolder = ReplicatedStorage:FindFirstChild(RemoteNames.FOLDER_NAME)
	if existingFolder then
		existingFolder:Destroy()
	end

	local remotes = Instance.new("Folder")
	remotes.Name = RemoteNames.FOLDER_NAME
	remotes.Parent = ReplicatedStorage

	local syncEv = Instance.new("RemoteEvent")
	syncEv.Name = RemoteNames.EVENTS.STATE_SYNC
	syncEv.Parent = remotes
	stateSyncEvent = syncEv

	local openEv = Instance.new("RemoteEvent")
	openEv.Name = RemoteNames.EVENTS.OPEN_PANEL
	openEv.Parent = remotes
	openPanelEvent = openEv

	local jsEv = Instance.new("RemoteEvent")
	jsEv.Name = RemoteNames.EVENTS.JUMPSCARE
	jsEv.Parent = remotes
	jumpscareEvent = jsEv

	local csEv = Instance.new("RemoteEvent")
	csEv.Name = RemoteNames.EVENTS.CUTSCENE
	csEv.Parent = remotes
	cutsceneEvent = csEv

	local actEv = Instance.new("RemoteEvent")
	actEv.Name = RemoteNames.EVENTS.CLIENT_ACTION
	actEv.Parent = remotes
	actionEvent = actEv
end

local function firePanelToPlayer(player: Player, panelName: string, payload: any?)
	if openPanelEvent then
		openPanelEvent:FireClient(player, panelName, payload)
	end
end

function ShiftService.Init()
	setupRemotes()
	VisitorService.Init()
	InvestigationService.Init()
	SanityService.SetOnSanityDepleted(triggerSanityDepletedGameOver)
	Shift5InvestigationService.Init(
		cutsceneEvent,
		ShiftService.BroadcastState,
		function(_buildingSummary: string, _count: number)
			-- Pemain berhasil lolos dari pengejaran Anomali OwO di Shift 5 -> Hadiah selesai & kembali ke Lobby!
			highestShiftRecord = math.max(highestShiftRecord, 5)
			InventoryShopService.AddCoins(GameConfig.SCORING.BASE_SALARY + GameConfig.SCORING.RANK_S_BONUS)
			ShiftService.EnterLobby()
		end,
		function(caughtBuilding: string)
			-- Pemain tertangkap oleh Anomali OwO -> Game Over!
			if phase == "GameOver" then
				return
			end
			phase = "GameOver"
			shiftSessionId += 1
			isTransitioning = false
			wiringSession = nil
			AnomalyService.ResetForShift(stats.totalVisitors)
			VisitorService.CleanupAllVisitors()
			InventoryShopService.SetEquippedSlot(nil)
			EnvironmentService.SetPlayersMovementLocked(true)
			EnvironmentService.TeleportAllPlayersToPosSatpam()
			gameOverData = {
				shiftNumber = 5,
				killerName = "Anomali OwO",
				anomalyType = "Tertangkap di " .. caughtBuilding,
				explanation = "Kamu tertangkap oleh Anomali OwO saat mencari barang bukti di " .. caughtBuilding .. "!",
				isOwOCaught = true,
			}
			if jumpscareEvent then
				jumpscareEvent:FireAllClients(gameOverData)
			end
			ShiftService.BroadcastState()
		end
	)
	
	EnvironmentService.Init({
		onOpenGateStartShift = function(_player: Player)
			handleGateOpenedByPlayer()
		end,
		onInteractLoket = function(player: Player)
			if phase ~= "Active" then
				return
			end
			local curVis = VisitorService.GetCurrentVisitor()
			if curVis and curVis.arrivedAtLoket then
				firePanelToPlayer(player, RemoteNames.PANELS.LOKET)
			end
		end,
		onInteractLaptopData = function(player: Player)
			if phase ~= "Active" and phase ~= "WaitingForGate" then
				return
			end
			if phase == "Active" and not AnomalyService.IsBlackout() then
				VisitorService.MarkFacilityChecked("Laptop")
				ShiftService.BroadcastState()
			end
			firePanelToPlayer(player, RemoteNames.PANELS.LAPTOP_DATA)
		end,
		onInteractPcCctv = function(player: Player)
			if phase ~= "Active" and phase ~= "WaitingForGate" then
				return
			end
			if phase == "Active" and not AnomalyService.IsBlackout() then
				VisitorService.MarkFacilityChecked("CCTV")
				ShiftService.BroadcastState()
			end
			firePanelToPlayer(player, RemoteNames.PANELS.PC_CCTV)
		end,
		onInteractPowerPanel = function(player: Player)
			if phase == "Active" and AnomalyService.IsBlackout() then
				local session = createWiringSessionForPlayer(player)
				firePanelToPlayer(player, RemoteNames.PANELS.WIRING_MINIGAME, {
					sessionId = session.sessionId,
					rightPerm = session.rightPerm,
				})
			end
		end,
		onInteractPhoneAsrama = function(player: Player)
			if phase ~= "Active" and phase ~= "WaitingForGate" then
				return
			end
			firePanelToPlayer(player, RemoteNames.PANELS.PHONE_ASRAMA)
		end,
		onInteractWaterDispenser = function(_player: Player)
			if phase == "Active" or phase == "WaitingForGate" then
				InventoryShopService.DrinkWaterFromDispenser()
				ShiftService.BroadcastState()
			end
		end,
		onInteractCoffeeMachineRobux = function(player: Player)
			if phase == "GameOver" then
				return
			end
			firePanelToPlayer(player, RemoteNames.PANELS.ROBUX_CONFIRM, {
				itemType = "CoffeeMachine",
				itemName = "Kopi Ekspres Pos Satpam (+35% Sanity)",
				icon = "☕",
				robuxPrice = GameConfig.FACILITY.COFFEE_ROBUX_PRICE,
				description = "Menyeduh 1 gelas Kopi Ekspres hangat dari Mesin Kopi Pos untuk memulihkan +35% Sanity secara langsung.",
			})
		end,
		onInteractPentunganRobux = function(player: Player)
			if phase == "GameOver" then
				return
			end
			firePanelToPlayer(player, RemoteNames.PANELS.ROBUX_CONFIRM, {
				itemType = "Pentungan3x",
				itemName = "Pentungan Taktis Satpam (3x Pakai)",
				icon = "🏏",
				robuxPrice = GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE,
				description = "Pentungan taktis khusus Pos Satpam yang dapat digunakan 3 kali untuk memukul mundur serangan Anomali Agresif.",
			})
		end,
		onRegisterBuildingTrigger = function(triggerData)
			InvestigationService.RegisterMarker({
				id = triggerData.evidenceId,
				building = triggerData.building,
				title = triggerData.title,
				triggerType = triggerData.triggerType,
				part = triggerData.part,
				prompt = triggerData.prompt,
				maxDistance = triggerData.maxDistance,
			})
			if phase == "Active" or phase == "WaitingForGate" then
				ShiftService.BroadcastState()
			end
		end,
		onInteractBuildingTrigger = function(player: Player, triggerData)
			if phase ~= "Active" and phase ~= "WaitingForGate" then
				return
			end
			if InvestigationService.HandleTriggerInteraction(player, triggerData.evidenceId) then
				ShiftService.BroadcastState()
			end
		end,
	})

	MarketplaceService.ProcessReceipt = function(receiptInfo)
		if InventoryShopService.GrantVerifiedRobuxPurchase(receiptInfo.PlayerId, receiptInfo.ProductId, receiptInfo.PurchaseId) then
			ShiftService.BroadcastState()
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if actionEvent then
		actionEvent.OnServerEvent:Connect(onClientAction)
	end

	local function onPlayerJoined(player: Player)
		player.CharacterAdded:Connect(function()
			task.delay(0.4, function()
				InventoryShopService.SyncHeldVisualForPlayer(player)
				if phase == "Lobby" or phase == "GameOver" then
					EnvironmentService.SetPlayersMovementLocked(true)
				end
			end)
		end)
		task.delay(0.6, function()
			ShiftService.BroadcastState()
			Shift5InvestigationService.SyncHudToPlayer(player)
		end)
		task.delay(1.8, function()
			ShiftService.BroadcastState()
			Shift5InvestigationService.SyncHudToPlayer(player)
		end)
	end

	Players.PlayerAdded:Connect(onPlayerJoined)
	for _, existingPlayer in ipairs(Players:GetPlayers()) do
		onPlayerJoined(existingPlayer)
	end

	Players.PlayerRemoving:Connect(function(player)
		playerLastActionAt[player] = nil
		if wiringSession and wiringSession.player == player then
			wiringSession = nil
		end
	end)

	ShiftService.EnterLobby()
end

return ShiftService
