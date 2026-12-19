--!strict
-- SanityService.luau
-- Service Server yang mengelola kondisi mental (Sanity 0-100%) per pemain (mendukung Multiplayer hingga 4 pemain):
-- 1. Setiap pemain mengelola Sanity masing-masing secara independen.
-- 2. Sanity bersifat persisten antar shift selama satu sesi permainan, dan reset ke 100% saat mulai baru / retry.
-- 3. Sanity berkurang karena keputusan loket, blackout, gangguan CCTV, Kurir Gaib, serangan anomali, & flicker Shift 5.
-- 4. Sanity dipulihkan melalui item konsumsi masing-masing pemain (Air Putih, Teh, Kopi, Mie) atau perbaikan Gardu Listrik.
-- 5. Mendeteksi saat Sanity pemain mencapai 0% untuk memicu status Sekarat / Game Over.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local SanityService = {}

local sanityByPlayer: { [Player]: number } = {}
local drainThread: thread? = nil
local onPlayerDepletedCallback: ((player: Player) -> ())? = nil
local isPlayerEligibleFilter: ((player: Player) -> boolean)? = nil

local function ensurePlayerEntry(player: Player): number
	local cur = sanityByPlayer[player]
	if cur == nil then
		cur = GameConfig.SANITY.INITIAL
		sanityByPlayer[player] = cur
	end
	return cur
end

local function isEligible(player: Player): boolean
	if not player or not player.Parent then
		return false
	end
	if isPlayerEligibleFilter then
		return isPlayerEligibleFilter(player)
	end
	return true
end

function SanityService.SetOnSanityDepleted(callback: ((player: Player) -> ())?)
	onPlayerDepletedCallback = callback
end

function SanityService.SetEligibilityFilter(filterFn: ((player: Player) -> boolean)?)
	isPlayerEligibleFilter = filterFn
end

function SanityService.InitPlayer(player: Player)
	ensurePlayerEntry(player)
end

function SanityService.RemovePlayer(player: Player)
	sanityByPlayer[player] = nil
end

function SanityService.GetSanity(player: Player?): number
	if player then
		return ensurePlayerEntry(player)
	end
	-- Fallback kompatibilitas jika dipanggil tanpa argumen: kembalikan sanity rata-rata / pemain pertama
	local first = Players:GetPlayers()[1]
	if first then
		return ensurePlayerEntry(first)
	end
	return GameConfig.SANITY.INITIAL
end

function SanityService.SetSanity(player: Player, value: number): number
	if not player or not player.Parent then
		return 0
	end
	local clamped = math.clamp(value, 0, GameConfig.SANITY.MAX)
	sanityByPlayer[player] = clamped
	return clamped
end

function SanityService.ResetForShift(shouldResetToFull: boolean)
	SanityService.StopBlackoutDrain()
	for _, player in ipairs(Players:GetPlayers()) do
		local cur = ensurePlayerEntry(player)
		if shouldResetToFull or cur <= 0 then
			sanityByPlayer[player] = GameConfig.SANITY.INITIAL
		end
	end
end

function SanityService.AddSanity(player: Player, amount: number): number
	if not player or not player.Parent then
		return 0
	end
	local cur = ensurePlayerEntry(player)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return cur
	end
	local nextVal = math.clamp(cur + amount, 0, GameConfig.SANITY.MAX)
	sanityByPlayer[player] = nextVal
	return nextVal
end

function SanityService.ReduceSanity(player: Player, amount: number): number
	if not player or not player.Parent then
		return 0
	end
	local cur = ensurePlayerEntry(player)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return cur
	end
	if not isEligible(player) then
		return cur
	end
	local prev = cur
	local nextVal = math.clamp(cur - amount, 0, GameConfig.SANITY.MAX)
	sanityByPlayer[player] = nextVal
	if prev > 0 and nextVal <= 0 and onPlayerDepletedCallback then
		onPlayerDepletedCallback(player)
	end
	return nextVal
end

-- Mengurangi sanity seluruh pemain yang masih aktif/hidup (misal saat Blackout, CCTV glitch, Kurir Gaib, Flicker)
function SanityService.ReduceAllActiveSanity(amount: number)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return
	end
	local depletedList: { Player } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if isEligible(player) then
			local prev = ensurePlayerEntry(player)
			if prev > 0 then
				local nextVal = math.clamp(prev - amount, 0, GameConfig.SANITY.MAX)
				sanityByPlayer[player] = nextVal
				if nextVal <= 0 then
					table.insert(depletedList, player)
				end
			end
		end
	end
	if onPlayerDepletedCallback then
		for _, p in ipairs(depletedList) do
			onPlayerDepletedCallback(p)
		end
	end
end

function SanityService.ApplyDecisionCost(actor: Player?): number
	if actor then
		return SanityService.ReduceSanity(actor, GameConfig.SANITY.DECISION_COST)
	end
	SanityService.ReduceAllActiveSanity(GameConfig.SANITY.DECISION_COST)
	return SanityService.GetSanity(nil)
end

function SanityService.ApplyRepairBonus(actor: Player?): number
	if actor then
		return SanityService.AddSanity(actor, GameConfig.SANITY.REPAIR_BONUS)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if isEligible(player) then
			SanityService.AddSanity(player, GameConfig.SANITY.REPAIR_BONUS)
		end
	end
	return SanityService.GetSanity(nil)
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
	onSanityDepletedCallback: (player: Player) -> ()
)
	SanityService.StopBlackoutDrain()

	local function drainAllOnce(cost: number)
		local newlyDepleted: { Player } = {}
		for _, player in ipairs(Players:GetPlayers()) do
			if isEligible(player) then
				local prev = ensurePlayerEntry(player)
				if prev > 0 then
					local nextVal = math.clamp(prev - cost, 0, GameConfig.SANITY.MAX)
					sanityByPlayer[player] = nextVal
					if nextVal <= 0 then
						table.insert(newlyDepleted, player)
					end
				end
			end
		end
		for _, p in ipairs(newlyDepleted) do
			onSanityDepletedCallback(p)
		end
	end

	-- Penalti awal saat listrik pertama kali padam (-5 Sanity)
	drainAllOnce(GameConfig.SANITY.BLACKOUT_INITIAL_COST)
	onSanityTickCallback()

	drainThread = task.spawn(function()
		while isDrainActiveCallback() do
			task.wait(GameConfig.SANITY.BLACKOUT_TICK_INTERVAL)
			if not isDrainActiveCallback() then
				break
			end
			drainAllOnce(GameConfig.SANITY.BLACKOUT_TICK_COST)
			onSanityTickCallback()
		end
	end)
end

return SanityService
