--!strict
-- AudioController.luau
-- Controller Client yang mengelola seluruh efek suara lokal & musik Shift 5:
-- 1. Suara ketikan/percakapan saat pengunjung menjawab dialog di loket
-- 2. Suara tombol keypad & dering telepon asrama
-- 3. Suara konsumsi item & suara Jumpscare
-- 4. Musik pengejaran Shift 5 ("Memory of Me" berulang otomatis) + Soundboard acak berjeda agak lama
-- 5. Audio khusus "Sorry ye" yang HANYA diputar saat pemain tertangkap Anomali OwO!

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local AudioController = {}

local activeHorrorSounds: { Sound } = {}
local lastTypeSoundAt = 0

local shift5ChaseToken = 0
local shift5MusicSound: Sound? = nil
local shift5ActiveSoundboard: Sound? = nil
local shift5SoundboardThread: thread? = nil
local lastSoundboardKey = ""

local function normalizeAssetId(raw: string?): string
	if type(raw) ~= "string" then
		return ""
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return ""
	end
	if string.match(trimmed, "^%d+$") then
		return "rbxassetid://" .. trimmed
	end
	return trimmed
end

local function findStudioSoundByKeywords(keywords: { string }, excludeKeywords: { string }?): Sound?
	local roots: { Instance } = { SoundService, ReplicatedStorage }
	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("Sound") and normalizeAssetId(desc.SoundId) ~= "" and string.sub(desc.Name, 1, 7) ~= "Shift5_" then
				local low = string.lower(desc.Name)
				local excluded = false
				if excludeKeywords then
					for _, ex in ipairs(excludeKeywords) do
						if string.find(low, ex, 1, true) then
							excluded = true
							break
						end
					end
				end
				if not excluded then
					for _, kw in ipairs(keywords) do
						if string.find(low, kw, 1, true) then
							return desc
						end
					end
				end
			end
		end
	end
	return nil
end

local function resolveMemoryOfMeSoundId(): string
	local cfgId = normalizeAssetId(GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.MEMORY_OF_ME_ID)
	if cfgId ~= "" then
		return cfgId
	end
	local found = findStudioSoundByKeywords({ "memory", "memoryofme", "memory of me", "memory_of_me" }, { "sorry" })
	if found then
		return normalizeAssetId(found.SoundId)
	end
	return ""
end

local function resolveSorryYeSoundId(): string
	local cfgId = normalizeAssetId(GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.SORRY_YE_ID)
	if cfgId ~= "" then
		return cfgId
	end
	local found = findStudioSoundByKeywords({ "sorry", "sorryye", "sorry ye", "sorry_ye" }, nil)
	if found then
		return normalizeAssetId(found.SoundId)
	end
	return ""
end

local function resolveAntekAsingSoundId(): string
	local cfgId = normalizeAssetId(GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.ANTEK_ASING_ID)
	if cfgId ~= "" then
		return cfgId
	end
	local sbId = normalizeAssetId(
		GameConfig.SHIFT5_AUDIO
			and GameConfig.SHIFT5_AUDIO.SOUNDBOARD_IDS
			and GameConfig.SHIFT5_AUDIO.SOUNDBOARD_IDS.AntekAsing
	)
	if sbId ~= "" then
		return sbId
	end
	local found = findStudioSoundByKeywords({ "antek", "asing", "heyantek" }, { "sorry", "memory" })
	if found then
		return normalizeAssetId(found.SoundId)
	end
	return ""
end

type SoundboardEntry = {
	key: string,
	soundId: string,
}

local function collectSoundboardPool(): { SoundboardEntry }
	local pool: { SoundboardEntry } = {}
	local seenIds: { [string]: boolean } = {}

	local function addEntry(key: string, rawId: string)
		local id = normalizeAssetId(rawId)
		if id == "" or seenIds[id] then
			return
		end
		-- Pastikan "Sorry ye" tidak pernah masuk ke pool soundboard acak!
		local lowKey = string.lower(key)
		if string.find(lowKey, "sorry", 1, true) or string.find(lowKey, "memory", 1, true) then
			return
		end
		seenIds[id] = true
		table.insert(pool, { key = key, soundId = id })
	end

	-- 1. Dari GameConfig.SHIFT5_AUDIO.SOUNDBOARD_IDS
	if GameConfig.SHIFT5_AUDIO and type(GameConfig.SHIFT5_AUDIO.SOUNDBOARD_IDS) == "table" then
		for k, v in pairs(GameConfig.SHIFT5_AUDIO.SOUNDBOARD_IDS) do
			addEntry(tostring(k), tostring(v))
		end
	end

	-- 2. Auto-detect dari SoundService / ReplicatedStorage (jika user memasukkan Sound langsung di Studio)
	local sbKeywords = {
		"jokowi",
		"antek",
		"suram",
		"dolar",
		"dollar",
		"rakyat",
		"desa",
		"pikirin",
		"soundboard",
		"meme",
		"owo_sb",
	}
	local roots: { Instance } = { SoundService, ReplicatedStorage }
	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("Sound") and normalizeAssetId(desc.SoundId) ~= "" and string.sub(desc.Name, 1, 7) ~= "Shift5_" then
				local low = string.lower(desc.Name)
				local parentLow = if desc.Parent then string.lower(desc.Parent.Name) else ""
				local isExcluded = string.find(low, "sorry", 1, true) ~= nil
					or string.find(low, "memory", 1, true) ~= nil
				if not isExcluded then
					local matched = string.find(parentLow, "soundboard", 1, true) ~= nil
					if not matched then
						for _, kw in ipairs(sbKeywords) do
							if string.find(low, kw, 1, true) then
								matched = true
								break
							end
						end
					end
					if matched then
						addEntry(desc.Name, desc.SoundId)
					end
				end
			end
		end
	end

	return pool
end

function AudioController.Init()
	-- Pastikan template Sound di SoundService tidak berbunyi sendiri saat game baru mulai
	local templateKeywords = { "memory", "sorry", "antek", "jokowi", "dolar", "rakyat" }
	for _, desc in ipairs(SoundService:GetDescendants()) do
		if desc:IsA("Sound") and string.sub(desc.Name, 1, 7) ~= "Shift5_" then
			local low = string.lower(desc.Name)
			for _, kw in ipairs(templateKeywords) do
				if string.find(low, kw, 1, true) then
					if desc.Playing then
						desc:Stop()
					end
					break
				end
			end
		end
	end
end

function AudioController.StopHorrorSounds()
	for i = #activeHorrorSounds, 1, -1 do
		local snd = activeHorrorSounds[i]
		activeHorrorSounds[i] = nil
		if snd and snd.Parent then
			snd:Stop()
			snd:Destroy()
		end
	end
end

function AudioController.StopShift5ChaseAudio()
	shift5ChaseToken += 1
	if shift5SoundboardThread then
		local t = shift5SoundboardThread
		shift5SoundboardThread = nil
		if t ~= coroutine.running() then
			pcall(task.cancel, t)
		end
	end
	if shift5MusicSound then
		if shift5MusicSound.Parent then
			shift5MusicSound:Stop()
			shift5MusicSound:Destroy()
		end
		shift5MusicSound = nil
	end
	if shift5ActiveSoundboard then
		if shift5ActiveSoundboard.Parent then
			shift5ActiveSoundboard:Stop()
			shift5ActiveSoundboard:Destroy()
		end
		shift5ActiveSoundboard = nil
	end
end

-- Atur backsound "Memory of Me": pelan saat shift biasa (0.16), sedikit lebih jelas saat investigasi/kejaran OwO (0.30)
function AudioController.SetShiftBgmActive(active: boolean, isChaseOrShift5: boolean?)
	if not active then
		if shift5MusicSound then
			if shift5MusicSound.Parent then
				shift5MusicSound:Stop()
				shift5MusicSound:Destroy()
			end
			shift5MusicSound = nil
		end
		return
	end

	local targetVol = if isChaseOrShift5
		then ((GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.MEMORY_OF_ME_VOLUME) or 0.30)
		else ((GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.SHIFT_BGM_VOLUME) or 0.16)

	if shift5MusicSound and shift5MusicSound.Parent and shift5MusicSound.IsPlaying then
		if math.abs(shift5MusicSound.Volume - targetVol) > 0.01 then
			TweenService:Create(
				shift5MusicSound,
				TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Volume = targetVol }
			):Play()
		end
		return
	end

	local musicId = resolveMemoryOfMeSoundId()
	if musicId == "" then
		return
	end
	if shift5MusicSound and shift5MusicSound.Parent then
		shift5MusicSound:Stop()
		shift5MusicSound:Destroy()
	end
	local myToken = shift5ChaseToken
	local music = Instance.new("Sound")
	music.Name = "Shift5_MemoryOfMe"
	music.SoundId = musicId
	music.Volume = targetVol
	music.Looped = true
	music.Parent = SoundService
	shift5MusicSound = music
	music:Play()

	music.Ended:Connect(function()
		if myToken == shift5ChaseToken and shift5MusicSound == music and music.Parent then
			music.TimePosition = 0
			music:Play()
		end
	end)
end

-- Mulai backsound "Memory of Me" (dipanggil saat layar gelap naik motor menuju gedung & tetap mengalun saat investigasi/dikejar OwO)
function AudioController.StartShift5MusicOnly()
	AudioController.SetShiftBgmActive(true, true)
end

-- Diputar saat OwO pertama kali melihat pemain: "Hey antek-antek asing!"
function AudioController.PlayShift5SpottedAudio()
	local antekId = resolveAntekAsingSoundId()
	if antekId == "" then
		return
	end
	if shift5ActiveSoundboard and shift5ActiveSoundboard.Parent then
		shift5ActiveSoundboard:Stop()
		shift5ActiveSoundboard:Destroy()
	end
	local snd = Instance.new("Sound")
	snd.Name = "Shift5_OwOSpotted_AntekAsing"
	snd.SoundId = antekId
	snd.Volume = (GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.ANTEK_ASING_VOLUME) or 1.0
	snd.Looped = false
	snd.Parent = SoundService
	shift5ActiveSoundboard = snd
	snd:Play()
	task.delay(6.0, function()
		if snd and snd.Parent then
			snd:Destroy()
		end
		if shift5ActiveSoundboard == snd then
			shift5ActiveSoundboard = nil
		end
	end)
end

function AudioController.StartShift5ChaseAudio()
	-- Jangan memutus lagu "Memory of Me" jika sudah mulai sejak layar gelap naik motor!
	if shift5SoundboardThread then
		local t = shift5SoundboardThread
		shift5SoundboardThread = nil
		if t ~= coroutine.running() then
			pcall(task.cancel, t)
		end
	end
	shift5ChaseToken += 1
	local myToken = shift5ChaseToken

	-- Pastikan "Memory of Me" berputar terus sebagai backsound investigasi & pengejaran OwO
	AudioController.StartShift5MusicOnly()

	-- Soundboard kata-kata OwO di sela-sela backsound saat mengejar (TIDAK termasuk "Sorry ye")
	local owoCfg = GameConfig.SHIFT5_OWO
	local initMin = if owoCfg then owoCfg.SOUNDBOARD_INITIAL_DELAY_MIN else 8
	local initMax = if owoCfg then owoCfg.SOUNDBOARD_INITIAL_DELAY_MAX else 14
	local gapMin = if owoCfg then owoCfg.SOUNDBOARD_INTERVAL_MIN else 14
	local gapMax = if owoCfg then owoCfg.SOUNDBOARD_INTERVAL_MAX else 24

	shift5SoundboardThread = task.spawn(function()
		task.wait(math.random(initMin, initMax))
		while myToken == shift5ChaseToken do
			local pool = collectSoundboardPool()
			if #pool > 0 then
				local candidates: { SoundboardEntry } = {}
				for _, entry in ipairs(pool) do
					if #pool == 1 or entry.key ~= lastSoundboardKey then
						table.insert(candidates, entry)
					end
				end
				local chosen = candidates[math.random(1, math.max(1, #candidates))]
				if chosen then
					lastSoundboardKey = chosen.key
					if shift5ActiveSoundboard and shift5ActiveSoundboard.Parent then
						shift5ActiveSoundboard:Stop()
						shift5ActiveSoundboard:Destroy()
					end
					local sb = Instance.new("Sound")
					sb.Name = "Shift5_Soundboard_" .. chosen.key
					sb.SoundId = chosen.soundId
					sb.Volume = (GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.SOUNDBOARD_VOLUME) or 0.92
					sb.Looped = false
					sb.Parent = SoundService
					shift5ActiveSoundboard = sb
					sb:Play()

					task.delay(8.0, function()
						if sb and sb.Parent then
							sb:Destroy()
						end
						if shift5ActiveSoundboard == sb then
							shift5ActiveSoundboard = nil
						end
					end)
				end
			end

			local waitSec = math.random(gapMin, gapMax)
			task.wait(waitSec)
		end
	end)
end

-- Diputar KHUSUS saat pemain tertangkap oleh Anomali OwO di Shift 5 ("Sorry ye")
function AudioController.PlayShift5OwOCaughtAudio()
	AudioController.StopShift5ChaseAudio()
	AudioController.StopHorrorSounds()

	local sorryId = resolveSorryYeSoundId()
	if sorryId ~= "" then
		local snd = Instance.new("Sound")
		snd.Name = "Shift5_SorryYe"
		snd.SoundId = sorryId
		snd.Volume = (GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.SORRY_YE_VOLUME) or 1.0
		snd.Looped = false
		snd.Parent = SoundService
		table.insert(activeHorrorSounds, snd)
		snd:Play()
		task.delay(6.0, function()
			if snd and snd.Parent then
				snd:Destroy()
			end
		end)
	else
		-- Fallback aman jika ID audio "Sorry ye" belum diisi
		AudioController.PlayBiteAttackSound()
	end
end

local function playOneShot(soundId: string, volume: number, speed: number, durationSec: number, isHorror: boolean?)
	local snd = Instance.new("Sound")
	snd.SoundId = soundId
	snd.Volume = volume
	snd.PlaybackSpeed = speed
	snd.Parent = SoundService
	if isHorror then
		table.insert(activeHorrorSounds, snd)
	end
	snd:Play()

	task.delay(durationSec, function()
		if snd and snd.Parent then
			snd:Destroy()
		end
	end)
end

function AudioController.PlayJumpscareSound(durationSec: number)
	AudioController.StopHorrorSounds()
	playOneShot("rbxassetid://9114221580", 1.0, 0.65, durationSec, true)
end

function AudioController.PlayChaseAlertSound()
	-- Suara ketegangan saat anomali agresif berbalik mengejar pemain
	AudioController.StopHorrorSounds()
	playOneShot("rbxassetid://9114221580", 0.75, 0.85, 2.2, true)
end

function AudioController.PlayBiteAttackSound()
	-- Suara terkaman/gigitan saat anomali berhasil menangkap pemain
	AudioController.StopHorrorSounds()
	playOneShot("rbxassetid://9114221580", 1.0, 0.52, 1.9, true)
end

function AudioController.PlayPhoneRingSound()
	playOneShot("rbxasset://sounds/electronicpingshort.wav", 0.45, 0.85, 1.1)
end

function AudioController.PlayKeypadBeepSound()
	playOneShot("rbxasset://sounds/electronicpingshort.wav", 0.35, 1.35, 0.18)
end

function AudioController.PlayDialogueTypeSound()
	-- Suara gumam/ketikan halus saat teks jawaban pengunjung muncul huruf demi huruf
	local now = os.clock()
	if (now - lastTypeSoundAt) < 0.05 then
		return
	end
	lastTypeSoundAt = now
	playOneShot("rbxasset://sounds/clickfast.wav", 0.22, 0.85 + math.random() * 0.25, 0.12)
end

-- Suara sruput/minum untuk Air Putih, Teh, Kopi, dan makan Mie
function AudioController.PlayDrinkSlurpSound(itemId: string?)
	if itemId == "Mie" then
		-- Suara seruput mie hangat
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.55, 1.45, 0.75)
	elseif itemId == "Kopi" then
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.5, 1.25, 0.65)
	elseif itemId == "Teh" then
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.5, 1.35, 0.65)
	else
		-- Air Putih
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.48, 1.55, 0.58)
	end
end

-- Suara ayunan & hantaman "bug" Pentungan Satpam
function AudioController.PlayBatonSwingSound()
	playOneShot("rbxasset://sounds/swoosh.wav", 0.65, 0.92, 0.35)
end

function AudioController.PlayBatonHitSound()
	playOneShot("rbxasset://sounds/impact_generic.mp3", 0.95, 0.72, 0.48)
end

function AudioController.PlayItemConsumeSound()
	AudioController.PlayDrinkSlurpSound("AirPutih")
end

return AudioController
