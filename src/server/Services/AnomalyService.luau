--!strict
-- AnomalyService.luau
-- Service Server yang mengendalikan logika anomali:
-- 1. Gangguan Mati Listrik (Blackout) yang pasti terjadi tiap shift + Hitung Mundur (45 detik)
--    Jika tidak diselesaikan sebelum waktu habis -> Jumpscare Anomali & Game Over!
-- 2. Gangguan Statik Kamera CCTV & tombol Reset CCTV
-- 3. Konsekuensi pengunjung anomali yang lolos (WeirdEvent, KurirDrain -15 Sanity, atau JumpscareKill)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local VisitorGenerator = require(Shared:WaitForChild("Utilities"):WaitForChild("VisitorGenerator"))

local EnvironmentService = require(script.Parent:WaitForChild("EnvironmentService"))
local InventoryShopService = require(script.Parent:WaitForChild("InventoryShopService"))
local SanityService = require(script.Parent:WaitForChild("SanityService"))
local VisitorService = require(script.Parent:WaitForChild("VisitorService"))

local AnomalyService = {}

local isBlackout = false
local isCctvGlitched = false
local blackoutOccurredInShift = false
local blackoutVisitorTarget = 2
local blackoutRemainingSeconds = 0
local blackoutTimerThread: thread? = nil

function AnomalyService.IsBlackout(): boolean
	return isBlackout
end

function AnomalyService.GetBlackoutRemainingSeconds(): number
	return blackoutRemainingSeconds
end

function AnomalyService.IsCctvGlitched(): boolean
	return isCctvGlitched
end

local function stopBlackoutTimer()
	local t = blackoutTimerThread
	blackoutTimerThread = nil
	if t and t ~= coroutine.running() then
		pcall(task.cancel, t)
	end
	blackoutRemainingSeconds = 0
end

function AnomalyService.ResetForShift(visitorsInShift: number?)
	isBlackout = false
	isCctvGlitched = false
	blackoutOccurredInShift = false
	-- Pastikan mati lampu selalu terjadi setiap shift secara proporsional dengan jumlah pengunjung shift tersebut
	local count = visitorsInShift or 2
	if count <= 2 then
		blackoutVisitorTarget = 1 -- Shift 1 (2 pengunjung): mati lampu setelah pengunjung ke-1
	elseif count <= 4 then
		blackoutVisitorTarget = math.random(1, 2) -- Shift 2 (4 pengunjung)
	else
		blackoutVisitorTarget = math.random(2, 4) -- Shift 3+ (6 pengunjung)
	end
	stopBlackoutTimer()
	SanityService.StopBlackoutDrain()
	EnvironmentService.SetBlackout(false)
end

function AnomalyService.TriggerCctvGlitch(onStateChangedCallback: () -> ())
	if isCctvGlitched then
		return
	end
	isCctvGlitched = true
	SanityService.ReduceSanity(GameConfig.SANITY.CCTV_GLITCH_COST)
	if SanityService.GetSanity() > 0 then
		onStateChangedCallback()
	end
end

function AnomalyService.ResetCctvGlitch(onStateChangedCallback: () -> ())
	if not isCctvGlitched then
		return
	end
	isCctvGlitched = false
	InventoryShopService.SetFeedback("🔧 Sinyal kamera CCTV berhasil di-reset dan kembali jernih!")
	onStateChangedCallback()
end

function AnomalyService.ShouldTriggerBlackout(processedVisitorsCount: number): boolean
	return (not blackoutOccurredInShift) and (processedVisitorsCount >= blackoutVisitorTarget) and (not isBlackout)
end

function AnomalyService.TriggerBlackout(
	isShiftActiveCallback: () -> boolean,
	onStateChangedCallback: () -> (),
	onSanityDepletedCallback: () -> (),
	onBlackoutTimeoutJumpscareCallback: () -> ()
)
	if isBlackout or not isShiftActiveCallback() then
		return
	end

	isBlackout = true
	blackoutOccurredInShift = true
	blackoutRemainingSeconds = GameConfig.SHIFT.BLACKOUT_TIME_LIMIT
	EnvironmentService.SetBlackout(true)
	onStateChangedCallback()

	SanityService.StartBlackoutDrain(
		function()
			return isBlackout and isShiftActiveCallback()
		end,
		onStateChangedCallback,
		onSanityDepletedCallback
	)

	stopBlackoutTimer()
	blackoutRemainingSeconds = GameConfig.SHIFT.BLACKOUT_TIME_LIMIT

	blackoutTimerThread = task.spawn(function()
		while isBlackout and isShiftActiveCallback() and blackoutRemainingSeconds > 0 do
			task.wait(1.0)
			if not isBlackout or not isShiftActiveCallback() then
				return
			end
			blackoutRemainingSeconds = math.max(0, blackoutRemainingSeconds - 1)
			onStateChangedCallback()

			if blackoutRemainingSeconds <= 0 then
				isBlackout = false
				SanityService.StopBlackoutDrain()
				onBlackoutTimeoutJumpscareCallback()
				return
			end
		end
	end)
end

function AnomalyService.RestorePower(onStateChangedCallback: () -> ())
	if not isBlackout then
		return
	end

	isBlackout = false
	stopBlackoutTimer()
	SanityService.StopBlackoutDrain()
	EnvironmentService.SetBlackout(false)
	SanityService.ApplyRepairBonus()
	InventoryShopService.SetFeedback("⚡ 6 Kabel Gardu Listrik tersambung! Listrik pos & CCTV kembali menyala (+5% Sanity).")
	onStateChangedCallback()
end

function AnomalyService.HandleAcceptedAnomaly(
	profile: VisitorGenerator.VisitorProfile,
	npcModel: Model?,
	shiftNumber: number,
	onCutsceneNotifyCallback: (cutsceneEventType: string, payload: any) -> (),
	onLethalJumpscareCallback: (gameOverPayload: any) -> (),
	onDefendedContinueCallback: () -> (),
	onStateChangedCallback: () -> ()
): boolean
	if not profile.isAnomaly then
		return false
	end

	if profile.consequenceIfAccepted == "JumpscareKill" then
		-- Jalankan sekuens kejaran & terkaman/gigitan 3D terlebih dahulu!
		VisitorService.ChaseAndAttackPlayer(
			npcModel,
			profile,
			function(activeNpc: Model)
				onCutsceneNotifyCallback("ChaseStart", {
					npcModel = activeNpc,
					killerName = profile.displayName,
					anomalyType = profile.anomalyType or "Anomali Agresif",
				})
			end,
			function(activeNpc: Model)
				-- Anomali berhasil menerkam/menggigit pemain -> Putar Cutscene Kamera 3D ke Wajah Anomali!
				local gameOverPayload = {
					shiftNumber = shiftNumber,
					killerName = profile.displayName,
					anomalyType = profile.anomalyType or "Anomali",
					explanation = profile.explanation,
				}
				onCutsceneNotifyCallback("ChaseCaught", {
					npcModel = activeNpc,
					shiftNumber = shiftNumber,
					killerName = profile.displayName,
					anomalyType = profile.anomalyType or "Anomali",
					explanation = profile.explanation,
				})
				task.delay(GameConfig.CHASE.CAUGHT_TO_GAMEOVER_DELAY, function()
					if activeNpc and activeNpc.Parent then
						activeNpc:Destroy()
					end
					onLethalJumpscareCallback(gameOverPayload)
				end)
			end,
			function(): boolean
				return InventoryShopService.TryDefendWithPentungan(profile.displayName)
			end,
			function()
				-- Berhasil dipukul mundur menggunakan Pentungan!
				EnvironmentService.TriggerWeirdFlicker()
				onCutsceneNotifyCallback("ChaseDefended", {
					killerName = profile.displayName,
				})
				onStateChangedCallback()
				onDefendedContinueCallback()
			end
		)
		return true
	elseif profile.consequenceIfAccepted == "KurirDrain" then
		SanityService.ReduceSanity(GameConfig.SANITY.KURIR_GAIB_COST)
		if SanityService.GetSanity() <= 0 then
			return false
		end
		task.delay(1.8, function()
			if SanityService.GetSanity() <= 0 then
				return
			end
			EnvironmentService.TriggerWeirdFlicker()
			onStateChangedCallback()
		end)
		return false
	elseif profile.consequenceIfAccepted == "WeirdEvent" then
		task.delay(2.0, function()
			EnvironmentService.TriggerWeirdFlicker()
		end)
		return false
	end

	return false
end

return AnomalyService
