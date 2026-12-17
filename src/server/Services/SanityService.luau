--!strict
-- SanityService.luau
-- Service Server yang mengelola kondisi mental (Sanity 0-100%) pemain:
-- 1. Sanity bersifat persisten antar shift (tidak reset penuh saat lanjut ke shift berikutnya).
-- 2. Sanity berkurang sesuai tabel GDD Bab 2.2 (Keputusan -1, Blackout -5 lalu -1/tick, CCTV gangguan -3, Kurir Gaib -15, Serangan -8).
-- 3. Sanity dipulihkan melalui item konsumsi (Kopi +5, Teh +8, Mie +20) atau perbaikan Gardu Listrik (+5).
-- 4. Mendeteksi saat Sanity mencapai 0% untuk memicu Game Over.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local SanityService = {}

local sanityValue: number = GameConfig.SANITY.INITIAL
local drainThread: thread? = nil
local onDepletedGlobalCallback: (() -> ())? = nil

function SanityService.SetOnSanityDepleted(callback: (() -> ())?)
	onDepletedGlobalCallback = callback
end

function SanityService.GetSanity(): number
	return sanityValue
end

function SanityService.ResetForShift(shouldResetToFull: boolean)
	SanityService.StopBlackoutDrain()
	-- Sanity dipertahankan antar shift; hanya reset ke 100% di awal game baru atau saat retry setelah mati
	if shouldResetToFull or sanityValue <= 0 then
		sanityValue = GameConfig.SANITY.INITIAL
	end
end

function SanityService.AddSanity(amount: number): number
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return sanityValue
	end
	sanityValue = math.clamp(sanityValue + amount, 0, GameConfig.SANITY.MAX)
	return sanityValue
end

function SanityService.ReduceSanity(amount: number): number
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return sanityValue
	end
	sanityValue = math.clamp(sanityValue - amount, 0, GameConfig.SANITY.MAX)
	if sanityValue <= 0 and onDepletedGlobalCallback then
		onDepletedGlobalCallback()
	end
	return sanityValue
end

function SanityService.ApplyDecisionCost(): number
	return SanityService.ReduceSanity(GameConfig.SANITY.DECISION_COST)
end

function SanityService.ApplyRepairBonus(): number
	return SanityService.AddSanity(GameConfig.SANITY.REPAIR_BONUS)
end

function SanityService.StopBlackoutDrain()
	local t = drainThread
	drainThread = nil
	if t and t ~= coroutine.running() then
		pcall(task.cancel, t)
	end
end

function SanityService.StartBlackoutDrain(
	isDrainActiveCallback: () -> boolean,
	onSanityTickCallback: () -> (),
	onSanityDepletedCallback: () -> ()
)
	SanityService.StopBlackoutDrain()
	-- Penalti awal saat listrik pertama kali padam (-5 Sanity sesuai GDD Bab 2.2)
	SanityService.ReduceSanity(GameConfig.SANITY.BLACKOUT_INITIAL_COST)
	if sanityValue <= 0 then
		onSanityDepletedCallback()
		return
	end

	drainThread = task.spawn(function()
		while isDrainActiveCallback() do
			task.wait(GameConfig.SANITY.BLACKOUT_TICK_INTERVAL)
			if not isDrainActiveCallback() then
				break
			end

			SanityService.ReduceSanity(GameConfig.SANITY.BLACKOUT_TICK_COST)
			onSanityTickCallback()

			if sanityValue <= 0 then
				onSanityDepletedCallback()
				break
			end
		end
	end)
end

return SanityService
