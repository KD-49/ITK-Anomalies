--!strict
-- ShiftService.luau
-- Service Server utama yang mengoordinasikan siklus hidup shift (Multiplayer hingga 4 pemain):
-- 1. Mengatur fase shift: Lobby -> WaitingForGate -> Active -> Result / GameOver.
-- 2. StateSync per-pemain (Sanity masing-masing, Coins tersimpan permanen via DataStore, Inventori masing-masing).
-- 3. Sistem Sekarat (Downed) & Revive dengan Kopi (atau beli Kopi pakai Robux) saat terserang Anomali Agresif di mode Shift.
-- 4. Anomali Agresif hanya menyerang SATU pemain lalu menghilang; jika semua pemain sekarat -> Game Over!
-- 5. Koordinasi Shift 5 Investigasi (Anomali OwO pintar + cooldown respawn 30 detik jika masih ada teman hidup).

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

-- Status Sekarat (Downed) per-pemain pada mode Shift
local downedPlayers: { [Player]: boolean } = {}
local downedAttachments: { [Player]: { Instance } } = {}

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

local function firePanelToPlayer(player: Player, panelName: string, payload: any?)
	if openPanelEvent then
		openPanelEvent:FireClient(player, panelName, payload)
	end
end

local function isPlayerDowned(player: Player): boolean
	return downedPlayers[player] == true
end

local function isPlayerAliveInShift(player: Player): boolean
	if not player or not player.Parent then
		return false
	end
	return not isPlayerDowned(player)
end

local function countAlivePlayersInShift(): number
	local alive = 0
	for _, p in ipairs(Players:GetPlayers()) do
		if isPlayerAliveInShift(p) then
			alive += 1
		end
	end
	return alive
end

local function clearDownedVisualsForPlayer(player: Player)
	local list = downedAttachments[player]
	downedAttachments[player] = nil
	if list then
		for _, inst in ipairs(list) do
			if inst and inst.Parent then
				inst:Destroy()
			end
		end
	end
end

local function applyDownedCharacterPose(player: Player, downed: boolean)
	local char = player.Character
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hum then
		if downed then
			hum.WalkSpeed = 0
			hum.JumpPower = 0
			hum.PlatformStand = true
			hum.Sit = false
		else
			local locked = (phase == "Lobby" or phase == "GameOver")
			hum.PlatformStand = false
			hum.Sit = false
			hum.WalkSpeed = if locked then 0 else GameConfig.SHIFT5_OWO.PLAYER_WALK_SPEED
			hum.JumpPower = if locked then 0 else 50
		end
	end
	if hrp and hrp:IsA("BasePart") then
		if downed then
			-- Rebahkan sedikit agar terlihat jelas sedang sekarat & tetap diam di tempat
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(math.rad(-75), 0, 0)
			hrp.Anchored = true
		else
			hrp.Anchored = false
			local uprightPos = hrp.Position + Vector3.new(0, 2.2, 0)
			hrp.CFrame = CFrame.new(uprightPos)
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

local function clearAllDownedPlayers()
	for _, p in ipairs(Players:GetPlayers()) do
		local wasDowned = downedPlayers[p] == true
		downedPlayers[p] = nil
		clearDownedVisualsForPlayer(p)
		if wasDowned then
			applyDownedCharacterPose(p, false)
		end
	end
	table.clear(downedPlayers)
	table.clear(downedAttachments)
end

local function getClockString(): string
	local progress = math.clamp(stats.processed / math.max(1, stats.totalVisitors), 0, 1)
	local totalHours = 8 * progress
	local hour = (GameConfig.SHIFT.START_HOUR + math.floor(totalHours)) % 24
	local min = math.floor((totalHours % 1) * 60)
	return string.format("%02d:%02d", hour, min)
end

local function buildPartyMembersSummary(): { { [string]: any } }
	local list: { { [string]: any } } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local shift5RespawnRem = Shift5InvestigationService.GetPlayerRespawnRemaining(p)
		table.insert(list, {
			userId = p.UserId,
			name = p.DisplayName,
			sanity = math.floor(SanityService.GetSanity(p)),
			isDowned = isPlayerDowned(p),
			isDeadShift5 = shift5RespawnRem > 0,
			shift5RespawnRemaining = shift5RespawnRem,
		})
	end
	return list
end

function ShiftService.BroadcastState()
	local ev = stateSyncEvent
	if not ev then
		return
	end

	local clockStr = getClockString()
	local visIdx = VisitorService.GetCurrentVisitorIndex()
	local curVis = VisitorService.GetClientVisitorData()
	local isBlackoutNow = AnomalyService.IsBlackout()
	local blackoutRem = AnomalyService.GetBlackoutRemainingSeconds()
	local isCctvGlitch = AnomalyService.IsCctvGlitched()
	local campusData = VisitorService.GetShiftCampusData()
	local invgSummary = InvestigationService.GetProgressSummary()
	local partySummary = buildPartyMembersSummary()
	local allPlayers = Players:GetPlayers()
	local playerCount = #allPlayers

	for _, player in ipairs(allPlayers) do
		local personalizedReport: { [string]: any }? = nil
		if shiftReport then
			personalizedReport = table.clone(shiftReport)
			personalizedReport.totalCoinsNow = InventoryShopService.GetCoins(player)
		end

		local payload = {
			phase = phase,
			shiftNumber = shiftNumber,
			highestShiftRecord = highestShiftRecord,
			clockText = clockStr,
			visitorIndex = visIdx,
			visitorsProcessed = stats.processed,
			totalVisitors = stats.totalVisitors,
			currentVisitor = curVis,
			shiftReport = personalizedReport,
			gameOverData = gameOverData,
			sanity = SanityService.GetSanity(player),
			isDowned = isPlayerDowned(player),
			isBlackout = isBlackoutNow,
			blackoutRemainingSeconds = blackoutRem,
			isCctvGlitched = isCctvGlitch,
			lastPhoneResponse = lastPhoneResponse,
			campusData = campusData,
			inventoryShop = InventoryShopService.GetClientState(player),
			investigation = invgSummary,
			partyMembers = partySummary,
			playerCount = playerCount,
			maxPlayers = GameConfig.MULTIPLAYER.MAX_PLAYERS,
		}
		ev:FireClient(player, payload)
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

local function triggerFullGameOver(payload: { [string]: any })
	if phase == "GameOver" then
		return
	end
	phase = "GameOver"
	shiftSessionId += 1
	isTransitioning = false
	wiringSession = nil
	clearAllDownedPlayers()
	AnomalyService.ResetForShift(stats.totalVisitors)
	Shift5InvestigationService.Reset()
	VisitorService.CleanupAllVisitors()
	InventoryShopService.RemoveItemFromAllPlayers("Kunci")
	InventoryShopService.ClearAllEquippedSlots()
	InventoryShopService.SaveAllPlayersData(false)
	EnvironmentService.SetPlayersMovementLocked(true)
	EnvironmentService.TeleportAllPlayersToPosSatpam()

	gameOverData = payload
	if jumpscareEvent then
		jumpscareEvent:FireAllClients(gameOverData)
	end
	ShiftService.BroadcastState()
end

local function reviveDownedPlayer(victim: Player, rescuer: Player?, viaRobux: boolean?): boolean
	if not victim or not victim.Parent or not isPlayerDowned(victim) then
		return false
	end
	downedPlayers[victim] = nil
	clearDownedVisualsForPlayer(victim)
	applyDownedCharacterPose(victim, false)

	local restoreVal = GameConfig.MULTIPLAYER.REVIVE_SANITY_RESTORE or 35
	if SanityService.GetSanity(victim) < restoreVal then
		SanityService.SetSanity(victim, restoreVal)
	end

	local rescuerName = if rescuer then rescuer.DisplayName else "Teman"
	if cutsceneEvent then
		cutsceneEvent:FireClient(victim, RemoteNames.CUTSCENE.PLAYER_REVIVED, {
			rescuerName = rescuerName,
		})
	end

	if rescuer then
		InventoryShopService.SetFeedback(
			string.format(
				"☕ Kamu berhasil menghidupkan kembali %s%s!",
				victim.DisplayName,
				if viaRobux then " menggunakan Kopi (Robux)" else " dengan Kopi Hitam"
			),
			rescuer
		)
	end
	InventoryShopService.SetFeedback(
		string.format("☕ %s memberimu Kopi Hitam! Kamu hidup kembali dengan Sanity %d%%.", rescuerName, math.floor(SanityService.GetSanity(victim))),
		victim
	)
	ShiftService.BroadcastState()
	return true
end

local function attachDownedRevivePrompt(victim: Player)
	clearDownedVisualsForPlayer(victim)
	local char = victim.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not (hrp and hrp:IsA("BasePart")) then
		return
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "DownedReviveBillboard"
	bb.Size = UDim2.new(0, 220, 0, 56)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 85
	bb.Parent = hrp

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = victim.DisplayName .. "\n[SEKARAT — BUTUH KOPI]\n▼"
	lbl.TextColor3 = Color3.fromRGB(255, 110, 110)
	lbl.TextStrokeTransparency = 0.2
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.Parent = bb

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ReviveDownedPrompt"
	prompt.ObjectText = victim.DisplayName .. " (Sekarat)"
	prompt.ActionText = "Hidupkan Kembali (Kopi)"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.55
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = hrp

	downedAttachments[victim] = { bb, prompt }

	prompt.Triggered:Connect(function(rescuer: Player)
		if rescuer == victim or isPlayerDowned(rescuer) then
			return
		end
		if not isPlayerDowned(victim) then
			return
		end
		if phase ~= "Active" and phase ~= "WaitingForGate" then
			return
		end

		if InventoryShopService.HasItem(rescuer, "Kopi") then
			if InventoryShopService.ConsumeItemById(rescuer, "Kopi") then
				reviveDownedPlayer(victim, rescuer, false)
			end
		else
			-- Jika tidak punya kopi, munculkan layar untuk membeli kopi pakai Robux!
			firePanelToPlayer(rescuer, RemoteNames.PANELS.ROBUX_CONFIRM, {
				itemType = "ReviveCoffee",
				targetUserId = victim.UserId,
				itemName = "Kopi Hitam (Hidupkan " .. victim.DisplayName .. ")",
				icon = "☕",
				robuxPrice = GameConfig.FACILITY.COFFEE_ROBUX_PRICE,
				description = string.format(
					"Kamu tidak memiliki Kopi Hitam. Beli Kopi seharga %d Robux untuk langsung menghidupkan kembali %s yang sekarat!",
					GameConfig.FACILITY.COFFEE_ROBUX_PRICE,
					victim.DisplayName
				),
			})
		end
	end)
end

local function downPlayerInShift(victim: Player, killerName: string, anomalyType: string, explanation: string): boolean
	if phase ~= "Active" and phase ~= "WaitingForGate" then
		return false
	end
	if isPlayerDowned(victim) then
		return false
	end

	downedPlayers[victim] = true
	InventoryShopService.SetEquippedSlot(victim, nil)
	if openPanelEvent then
		openPanelEvent:FireClient(victim, RemoteNames.PANELS.CLOSE_LOKET)
	end
	if wiringSession and wiringSession.player == victim then
		wiringSession = nil
	end

	-- Cek apakah seluruh pemain sekarang sudah sekarat/mati
	if countAlivePlayersInShift() <= 0 then
		triggerFullGameOver({
			shiftNumber = shiftNumber,
			killerName = killerName,
			anomalyType = anomalyType,
			explanation = explanation,
		})
		return true -- true = memicu Game Over penuh
	end

	-- Masih ada teman yang hidup! Korban sekarat di tempat & bisa dihidupkan kembali dengan Kopi!
	applyDownedCharacterPose(victim, true)
	attachDownedRevivePrompt(victim)

	if cutsceneEvent then
		cutsceneEvent:FireClient(victim, RemoteNames.CUTSCENE.PLAYER_DOWNED, {
			killerName = killerName,
			anomalyType = anomalyType,
		})
	end

	InventoryShopService.SetFeedback(
		string.format(
			"⚠️ %s sekarat diserang %s! Datangi badannya & tekan [E] dengan Kopi Hitam untuk menghidupkannya kembali!",
			victim.DisplayName,
			killerName
		),
		nil
	)
	ShiftService.BroadcastState()
	return false
end

local function handlePlayerSanityDepleted(player: Player)
	if phase ~= "Active" and phase ~= "WaitingForGate" then
		return
	end
	-- Saat Shift 5 investigasi di dalam gedung, sanity 0% juga menjatuhkan pemain / Game Over jika semua habis
	if Shift5InvestigationService.IsActive() then
		-- Jika hanya 1 pemain hidup di Shift 5, langsung Game Over
		if #Players:GetPlayers() <= 1 then
			triggerFullGameOver({
				shiftNumber = shiftNumber,
				killerName = "Kegelapan & Halusinasi",
				anomalyType = "Sanity Depleted (0%)",
				explanation = "Kondisi mental (Sanity) habis hingga 0% karena tekanan anomali dan kegelapan gedung.",
			})
		else
			InventoryShopService.SetFeedback("Sanity kamu mencapai 0%! Segera minum air/teh/kopi atau cari bantuan teman!", player)
			ShiftService.BroadcastState()
		end
		return
	end

	downPlayerInShift(
		player,
		"Kegelapan & Halusinasi",
		"Sanity Depleted (0%)",
		"Kondisi mental (Sanity) pemain habis hingga 0% karena tekanan anomali dan kegelapan pos satpam."
	)
end

local function triggerBlackoutTimeoutGameOver()
	triggerFullGameOver({
		shiftNumber = shiftNumber,
		killerName = "Anomali Kegelapan Gardu",
		anomalyType = "Waktu Perbaikan Habis",
		explanation = "Gagal menyambungkan 6 kabel di Gardu Listrik sebelum hitung mundur habis, sehingga Anomali menyerang di tengah kegelapan!",
	})
end

local function finishShiftAndCalculateReport(investigationSummary: { [string]: any }?)
	phase = "Result"
	isTransitioning = false
	wiringSession = nil
	clearAllDownedPlayers()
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

	-- Setiap pemain menerima gaji coin masing-masing & langsung tersimpan permanen!
	InventoryShopService.AddCoinsToAllPlayers(salary)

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
		totalCoinsNow = 0,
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
			-- Hidupkan kembali semua pemain yang sekarat sebelum fase investigasi gedung Shift 5
			clearAllDownedPlayers()
			Shift5InvestigationService.StartInvestigationPhase()
		else
			finishShiftAndCalculateReport()
		end
		return
	end

	VisitorService.SpawnNextVisitor(
		function(player: Player)
			if isPlayerDowned(player) then
				return
			end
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

	clearAllDownedPlayers()
	AnomalyService.ResetForShift(stats.totalVisitors)
	Shift5InvestigationService.Reset()
	VisitorService.CleanupAllVisitors()
	InventoryShopService.RemoveItemFromAllPlayers("Kunci")
	InventoryShopService.ClearAllEquippedSlots()
	InventoryShopService.SaveAllPlayersData(false)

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

	clearAllDownedPlayers()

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

local function handleGateOpenedByPlayer(player: Player)
	if phase ~= "WaitingForGate" or isPlayerDowned(player) then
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

local function handleDecision(player: Player, accept: boolean)
	if isPlayerDowned(player) then
		return
	end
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
	SanityService.ApplyDecisionCost(player)

	if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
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
				handlePlayerSanityDepleted,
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

			local isAggressiveChase = AnomalyService.HandleAcceptedAnomaly(
				prof,
				activeVis.model,
				shiftNumber,
				player,
				isPlayerAliveInShift,
				function(cutsceneType: string, cutscenePayload: any, onlyTargetPlayer: Player?)
					if mySessionId ~= shiftSessionId then
						return
					end
					if cutsceneEvent then
						if onlyTargetPlayer and onlyTargetPlayer.Parent then
							cutsceneEvent:FireClient(onlyTargetPlayer, cutsceneType, cutscenePayload)
						else
							cutsceneEvent:FireAllClients(cutsceneType, cutscenePayload)
						end
					end
				end,
				function(victim: Player?, attackPayload: any)
					-- Anomali agresif selesai menyerang SATU orang korban dan sudah menghilang!
					if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
						return
					end
					local triggeredGameOver = false
					if victim and victim.Parent then
						triggeredGameOver = downPlayerInShift(
							victim,
							tostring(attackPayload.killerName or prof.displayName),
							tostring(attackPayload.anomalyType or "Anomali Agresif"),
							tostring(attackPayload.explanation or prof.explanation)
						)
					else
						triggerFullGameOver(attackPayload)
						triggeredGameOver = true
					end

					-- Jika masih ada teman yang hidup, lanjutkan shift ke pengunjung berikutnya!
					if not triggeredGameOver and mySessionId == shiftSessionId and getPhase() == "Active" then
						task.delay(GameConfig.SHIFT.NEXT_VISITOR_DELAY, function()
							if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
								return
							end
							isTransitioning = false
							spawnNextVisitorInShift()
						end)
					end
				end,
				function()
					-- Jika pemain berhasil memukul mundur anomali agresif dengan Pentungan, lanjut ke pengunjung berikutnya!
					if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
						isTransitioning = false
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
					ShiftService.BroadcastState()
				end
			)
			if isAggressiveChase then
				return
			end
			if mySessionId ~= shiftSessionId or getPhase() ~= "Active" then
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
	if phase ~= "Active" or not AnomalyService.IsBlackout() or isPlayerDowned(player) then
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
	if phase ~= "Active" or not AnomalyService.IsBlackout() or isPlayerDowned(player) then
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
	AnomalyService.RestorePower(player, function()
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

	-- Aksi menu/lobby yang selalu diizinkan (termasuk tombol Kembali ke Lobby saat in-game!)
	if actionType == RemoteNames.ACTIONS.RETURN_TO_LOBBY then
		ShiftService.EnterLobby()
		return
	elseif actionType == RemoteNames.ACTIONS.START_GAME then
		if phase == "Lobby" or phase == "GameOver" or phase == "Result" then
			ShiftService.StartShift(1, { isNewGame = true, isRetry = false })
		end
		return
	elseif actionType == RemoteNames.ACTIONS.CONTINUE_SHIFT then
		if phase == "Lobby" then
			ShiftService.StartShift(math.clamp(highestShiftRecord, 1, 5), { isNewGame = false, isRetry = true })
		end
		return
	elseif actionType == RemoteNames.ACTIONS.NEXT_SHIFT then
		if phase == "Result" then
			if shiftNumber >= 5 then
				ShiftService.EnterLobby()
			else
				ShiftService.StartShift(shiftNumber + 1, { isNewGame = false, isRetry = false })
			end
		end
		return
	elseif actionType == RemoteNames.ACTIONS.RETRY_SHIFT then
		if phase == "GameOver" then
			ShiftService.StartShift(shiftNumber, { isNewGame = false, isRetry = true })
		end
		return
	elseif actionType == RemoteNames.ACTIONS.RESTART_GAME then
		if phase == "GameOver" or phase == "Result" then
			ShiftService.EnterLobby()
		end
		return
	end

	-- Pemain yang sedang Sekarat tidak bisa melakukan aksi gameplay hingga dihidupkan kembali dengan Kopi
	if isPlayerDowned(player) then
		return
	end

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
	elseif actionType == RemoteNames.ACTIONS.CONNECT_WIRE then
		handleConnectWire(player, payload)
	elseif actionType == RemoteNames.ACTIONS.POWER_REPAIRED then
		handlePowerRepaired(player, payload)
	elseif actionType == RemoteNames.ACTIONS.CALL_DORM then
		if (phase == "Active" or phase == "WaitingForGate") and type(payload.roomCode) == "string" and #payload.roomCode <= 16 then
			local cleanCode = string.gsub(payload.roomCode, "%s+", "")
			if cleanCode == "505" then
				shiftSessionId += 1
				shiftNumber = 5
				phase = "Active"
				isTransitioning = false
				wiringSession = nil
				shiftReport = nil
				gameOverData = nil
				clearAllDownedPlayers()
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
		if phase ~= "GameOver" and phase ~= "Lobby" and type(payload.itemId) == "string" and #payload.itemId <= 24 then
			InventoryShopService.BuyItem(player, payload.itemId)
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.EQUIP_ITEM then
		if phase ~= "GameOver" and phase ~= "Lobby" then
			local rawSlot = payload.slotIndex
			if type(rawSlot) == "number" then
				local targetSlot = if rawSlot >= 1 and rawSlot <= GameConfig.INVENTORY_MAX_SLOTS
					then math.floor(rawSlot)
					else nil
				InventoryShopService.SetEquippedSlot(player, targetSlot)
			elseif type(payload.itemId) == "string" then
				InventoryShopService.SetEquippedByItemId(player, payload.itemId)
			else
				InventoryShopService.SetEquippedSlot(player, nil)
			end
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.USE_ITEM then
		if phase == "Active" or phase == "WaitingForGate" then
			local _, eqId = InventoryShopService.GetEquippedSlot(player)
			if eqId == "Pentungan" and phase == "Active" and VisitorService.TryActivePentunganStrike(player) then
				ShiftService.BroadcastState()
			else
				InventoryShopService.UseEquippedItem(player)
				ShiftService.BroadcastState()
			end
		end
	elseif actionType == RemoteNames.ACTIONS.DRINK_WATER then
		if phase == "Active" or phase == "WaitingForGate" then
			InventoryShopService.DrinkWaterFromDispenser(player)
			ShiftService.BroadcastState()
		end
	elseif actionType == RemoteNames.ACTIONS.BUY_ROBUX_ITEM then
		if phase ~= "GameOver" and type(payload.itemType) == "string" then
			if payload.itemType == "CoffeeMachine" then
				InventoryShopService.InteractCoffeeMachineRobux(player)
				ShiftService.BroadcastState()
			elseif payload.itemType == "ReviveCoffee" then
				local targetUid = tonumber(payload.targetUserId) or 0
				InventoryShopService.InteractReviveCoffeeRobux(player, targetUid)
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

function ShiftService.Init()
	setupRemotes()
	VisitorService.Init()
	InvestigationService.Init()

	SanityService.SetEligibilityFilter(isPlayerAliveInShift)
	SanityService.SetOnSanityDepleted(handlePlayerSanityDepleted)

	InventoryShopService.SetOnRobuxReviveGranted(function(rescuer: Player, victimUserId: number): boolean
		local victim = Players:GetPlayerByUserId(victimUserId)
		if victim and isPlayerDowned(victim) then
			return reviveDownedPlayer(victim, rescuer, true)
		end
		return false
	end)

	Shift5InvestigationService.Init(
		cutsceneEvent,
		ShiftService.BroadcastState,
		function(_buildingSummary: string, _count: number)
			-- Semua pemain berhasil lolos dari pengejaran Anomali OwO di Shift 5 -> Hadiah selesai (coin per pemain tersimpan!) & kembali ke Lobby!
			highestShiftRecord = math.max(highestShiftRecord, 5)
			local bonus = GameConfig.SCORING.SHIFT5_ESCAPE_BONUS
				or (GameConfig.SCORING.BASE_SALARY + GameConfig.SCORING.RANK_S_BONUS)
			InventoryShopService.AddCoinsToAllPlayers(bonus)
			ShiftService.EnterLobby()
		end,
		function(caughtBuilding: string)
			-- Semua pemain tertangkap oleh Anomali OwO -> Game Over (dengan 2 pilihan: Ulangi / Lobby)!
			triggerFullGameOver({
				shiftNumber = 5,
				killerName = "Anomali OwO",
				anomalyType = "Tertangkap di " .. caughtBuilding,
				explanation = "Seluruh tim tertangkap oleh Anomali OwO saat mencari barang bukti di " .. caughtBuilding .. "!",
				isOwOCaught = true,
			})
		end
	)

	EnvironmentService.Init({
		onOpenGateStartShift = function(player: Player)
			handleGateOpenedByPlayer(player)
		end,
		onInteractLoket = function(player: Player)
			if phase ~= "Active" or isPlayerDowned(player) then
				return
			end
			local curVis = VisitorService.GetCurrentVisitor()
			if curVis and curVis.arrivedAtLoket then
				firePanelToPlayer(player, RemoteNames.PANELS.LOKET)
			end
		end,
		onInteractLaptopData = function(player: Player)
			if (phase ~= "Active" and phase ~= "WaitingForGate") or isPlayerDowned(player) then
				return
			end
			if phase == "Active" and not AnomalyService.IsBlackout() then
				VisitorService.MarkFacilityChecked("Laptop")
				ShiftService.BroadcastState()
			end
			firePanelToPlayer(player, RemoteNames.PANELS.LAPTOP_DATA)
		end,
		onInteractPcCctv = function(player: Player)
			if (phase ~= "Active" and phase ~= "WaitingForGate") or isPlayerDowned(player) then
				return
			end
			if phase == "Active" and not AnomalyService.IsBlackout() then
				VisitorService.MarkFacilityChecked("CCTV")
				ShiftService.BroadcastState()
			end
			firePanelToPlayer(player, RemoteNames.PANELS.PC_CCTV)
		end,
		onInteractPowerPanel = function(player: Player)
			if phase == "Active" and AnomalyService.IsBlackout() and not isPlayerDowned(player) then
				local session = createWiringSessionForPlayer(player)
				firePanelToPlayer(player, RemoteNames.PANELS.WIRING_MINIGAME, {
					sessionId = session.sessionId,
					rightPerm = session.rightPerm,
				})
			end
		end,
		onInteractPhoneAsrama = function(player: Player)
			if (phase ~= "Active" and phase ~= "WaitingForGate") or isPlayerDowned(player) then
				return
			end
			firePanelToPlayer(player, RemoteNames.PANELS.PHONE_ASRAMA)
		end,
		onInteractWaterDispenser = function(player: Player)
			if (phase == "Active" or phase == "WaitingForGate") and not isPlayerDowned(player) then
				InventoryShopService.DrinkWaterFromDispenser(player)
				ShiftService.BroadcastState()
			end
		end,
		onInteractCoffeeMachineRobux = function(player: Player)
			if phase == "GameOver" or isPlayerDowned(player) then
				return
			end
			firePanelToPlayer(player, RemoteNames.PANELS.ROBUX_CONFIRM, {
				itemType = "CoffeeMachine",
				itemName = "Kopi Ekspres Pos Satpam (+35% Sanity)",
				icon = "☕",
				robuxPrice = GameConfig.FACILITY.COFFEE_ROBUX_PRICE,
				description = "Menyeduh 1 gelas Kopi Ekspres hangat dari Mesin Kopi Pos untuk memulihkan +35% Sanity atau menghidupkan teman yang sekarat.",
			})
		end,
		onInteractPentunganRobux = function(player: Player)
			if phase == "GameOver" or isPlayerDowned(player) then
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
			if (phase ~= "Active" and phase ~= "WaitingForGate") or isPlayerDowned(player) then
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
		SanityService.InitPlayer(player)
		InventoryShopService.LoadPlayerData(player, function()
			ShiftService.BroadcastState()
		end)

		player.CharacterAdded:Connect(function()
			task.delay(0.4, function()
				InventoryShopService.SyncHeldVisualForPlayer(player)
				if phase == "Lobby" or phase == "GameOver" then
					EnvironmentService.SetPlayersMovementLocked(true)
				elseif isPlayerDowned(player) then
					applyDownedCharacterPose(player, true)
					attachDownedRevivePrompt(player)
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
		downedPlayers[player] = nil
		clearDownedVisualsForPlayer(player)
		SanityService.RemovePlayer(player)
		InventoryShopService.RemovePlayer(player)
		Shift5InvestigationService.OnPlayerRemoving(player)
		if wiringSession and wiringSession.player == player then
			wiringSession = nil
		end
		task.defer(function()
			if (phase == "Active" or phase == "WaitingForGate") and #Players:GetPlayers() > 0 then
				if not Shift5InvestigationService.IsActive() and countAlivePlayersInShift() <= 0 then
					triggerFullGameOver({
						shiftNumber = shiftNumber,
						killerName = "Anomali Pos Satpam",
						anomalyType = "Seluruh Tim Sekarat",
						explanation = "Tidak ada lagi rekan satpam yang tersisa untuk menghidupkan kembali pemain yang sekarat.",
					})
					return
				end
			end
			ShiftService.BroadcastState()
		end)
	end)

	ShiftService.EnterLobby()
end

return ShiftService
