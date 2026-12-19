--!strict
-- AnomalyService.luau
-- Service Server yang mengendalikan logika anomali (Multiplayer hingga 4 pemain):
-- 1. Gangguan Mati Listrik (Blackout) + Hitung Mundur (45 detik)
--    Jika tidak diselesaikan sebelum waktu habis -> Jumpscare Anomali & Game Over!
-- 2. Gangguan Statik Kamera CCTV & tombol Reset CCTV
-- 3. Konsekuensi pengunjung anomali yang lolos:
--    - WeirdEvent: Lampu pos berkedip
--    - KurirDrain: Mengurangi sanity seluruh pemain aktif (-15%)
--    - JumpscareKill (Anomali Agresif): Hanya menyerang SATU orang pemain lalu menghilang!
--      Korban yang terserang menjadi Sekarat (butuh Kopi dari teman untuk hidup kembali),
--      dan jika semua pemain sekarat/mati -> Game Over!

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
	local count = visitorsInShift or 2
	if count <= 2 then
		blackoutVisitorTarget = 1
	elseif count <= 4 then
		blackoutVisitorTarget = math.random(1, 2)
	else
		blackoutVisitorTarget = math.random(2, 4)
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
	SanityService.ReduceAllActiveSanity(GameConfig.SANITY.CCTV_GLITCH_COST)
	onStateChangedCallback()
end

function AnomalyService.ResetCctvGlitch(onStateChangedCallback: () -> ())
	if not isCctvGlitched then
		return
	end
	isCctvGlitched = false
	InventoryShopService.SetFeedback("🔧 Sinyal kamera CCTV berhasil di-reset dan kembali jernih!", nil)
	onStateChangedCallback()
end

function AnomalyService.ShouldTriggerBlackout(_processedVisitorsCount: number): boolean
	return false
end

function AnomalyService.TriggerBlackout(
	isShiftActiveCallback: () -> boolean,
	onStateChangedCallback: () -> (),
	onPlayerSanityDepletedCallback: (player: Player) -> (),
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
		onPlayerSanityDepletedCallback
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

function AnomalyService.RestorePower(repairer: Player?, onStateChangedCallback: () -> ())
	if not isBlackout then
		return
	end

	isBlackout = false
	stopBlackoutTimer()
	SanityService.StopBlackoutDrain()
	EnvironmentService.SetBlackout(false)
	SanityService.ApplyRepairBonus(repairer)
	InventoryShopService.SetFeedback(
		"⚡ 6 Kabel Gardu Listrik tersambung! Listrik pos & CCTV kembali menyala (+5% Sanity).",
		nil
	)
	onStateChangedCallback()
end

function AnomalyService.HandleAcceptedAnomaly(
	profile: VisitorGenerator.VisitorProfile,
	npcModel: Model?,
	shiftNumber: number,
	actorPlayer: Player?,
	isPlayerTargetable: (player: Player) -> boolean,
	onCutsceneNotifyCallback: (cutsceneEventType: string, payload: any, onlyTargetPlayer: Player?) -> (),
	onVictimBittenCallback: (victim: Player?, attackPayload: any) -> (),
	onDefendedContinueCallback: () -> (),
	onStateChangedCallback: () -> ()
): boolean
	if not profile.isAnomaly then
		return false
	end

	if profile.consequenceIfAccepted == "JumpscareKill" then
		-- Anomali agresif hanya menyerang SATU pemain lalu menghilang!
		VisitorService.ChaseAndAttackPlayer(
			npcModel,
			profile,
			actorPlayer,
			isPlayerTargetable,
			function(activeNpc: Model, targetPlayer: Player?)
				onCutsceneNotifyCallback("ChaseStart", {
					npcModel = activeNpc,
					killerName = profile.displayName,
					anomalyType = profile.anomalyType or "Anomali Agresif",
					targetName = if targetPlayer then targetPlayer.DisplayName else nil,
				}, nil)
			end,
			function(activeNpc: Model, victim: Player?)
				local attackPayload = {
					shiftNumber = shiftNumber,
					killerName = profile.displayName,
					anomalyType = profile.anomalyType or "Anomali",
					explanation = profile.explanation,
				}
				-- Putar cutscene kamera 3D gigitan KHUSUS di layar korban yang terserang
				onCutsceneNotifyCallback("ChaseCaught", {
					npcModel = activeNpc,
					shiftNumber = shiftNumber,
					killerName = profile.displayName,
					anomalyType = profile.anomalyType or "Anomali",
					explanation = profile.explanation,
				}, victim)

				-- Setelah menerkam SATU orang korban, anomali langsung menghilang!
				task.delay(GameConfig.CHASE.CAUGHT_TO_GAMEOVER_DELAY, function()
					if activeNpc and activeNpc.Parent then
						activeNpc:Destroy()
					end
					onVictimBittenCallback(victim, attackPayload)
				end)
			end,
			function(defender: Player): boolean
				return InventoryShopService.TryDefendWithPentungan(defender, profile.displayName)
			end,
			function()
				EnvironmentService.TriggerWeirdFlicker()
				onCutsceneNotifyCallback("ChaseDefended", {
					killerName = profile.displayName,
				}, nil)
				onStateChangedCallback()
				onDefendedContinueCallback()
			end
		)
		return true
	elseif profile.consequenceIfAccepted == "KurirDrain" then
		SanityService.ReduceAllActiveSanity(GameConfig.SANITY.KURIR_GAIB_COST)
		task.delay(1.8, function()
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
