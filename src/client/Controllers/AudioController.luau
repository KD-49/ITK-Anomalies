--!strict
-- AudioController.luau
-- Controller Client yang mengelola seluruh efek suara lokal & musik Shift 1-5:
-- 1. Suara ketikan/percakapan, keypad interkom, dering telepon, konsumsi item, dan pentungan (memakai asset lokal terverifikasi).
-- 2. Suara horor anomali (alert mengejar, terkaman/gigitan, jumpscare) berlapis Reverb/Distortion.
-- 3. SFX investigasi Shift 5 (ambil kunci, pintu terkunci, buka pintu, ambil bukti).
-- 4. BGM "Memory of Me" jika asset tersedia/valid, atau otomatis beralih ke Dark Ambient Horror Drone berlapis
--    yang selalu berbunyi dan mengikuti pengatur volume di menu Pengaturan.
-- 5. Audio khusus "Sorry ye" (fallback bite horror) saat tertangkap Anomali OwO & "Hey antek-antek asing" (fallback alert).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local AudioController = {}

local activeHorrorSounds: { Sound } = {}
local lastTypeSoundAt = 0

local shift5ChaseToken = 0
local bgmGeneration = 0
local shift5MusicSound: Sound? = nil
local fallbackBgmLayers: { { sound: Sound, baseVolNormal: number, baseVolChase: number } } = {}
local shift5ActiveSoundboard: Sound? = nil
local shift5SoundboardThread: thread? = nil
local lastSoundboardKey = ""
local musicVolumeScale: number = 1.0 -- Pengali volume lagu (0.0 - 1.0) dari menu Pengaturan
local currentBgmIsChase: boolean = false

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
	local roots: { Instance } = { SoundService, ReplicatedStorage, Workspace }
	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("Sound") and normalizeAssetId(desc.SoundId) ~= "" and string.sub(desc.Name, 1, 7) ~= "Shift5_" and string.sub(desc.Name, 1, 4) ~= "OwO_" then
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

	-- 2. Auto-detect dari SoundService / ReplicatedStorage / Workspace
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
	local roots: { Instance } = { SoundService, ReplicatedStorage, Workspace }
	for _, root in ipairs(roots) do
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("Sound") and normalizeAssetId(desc.SoundId) ~= "" and string.sub(desc.Name, 1, 7) ~= "Shift5_" and string.sub(desc.Name, 1, 4) ~= "OwO_" then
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

local function stopFallbackBgmLayers()
	for i = #fallbackBgmLayers, 1, -1 do
		local entry = fallbackBgmLayers[i]
		fallbackBgmLayers[i] = nil
		if entry.sound and entry.sound.Parent then
			entry.sound:Stop()
			entry.sound:Destroy()
		end
	end
end

local function getFallbackLayerTargetVol(entry: { sound: Sound, baseVolNormal: number, baseVolChase: number }, isChase: boolean): number
	local base = if isChase then entry.baseVolChase else entry.baseVolNormal
	return math.clamp(base * musicVolumeScale, 0, 1.5)
end

local function applyFallbackBgmVolumes(isChase: boolean, tweenDur: number?)
	for _, entry in ipairs(fallbackBgmLayers) do
		if entry.sound and entry.sound.Parent then
			local targetVol = getFallbackLayerTargetVol(entry, isChase)
			if tweenDur and tweenDur > 0 then
				TweenService:Create(
					entry.sound,
					TweenInfo.new(tweenDur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Volume = targetVol }
				):Play()
			else
				entry.sound.Volume = targetVol
			end
			if isChase then
				if entry.sound.Name == "Shift5_FallbackDrone" then
					entry.sound.PlaybackSpeed = 0.32
				elseif entry.sound.Name == "Shift5_FallbackPulse" then
					entry.sound.PlaybackSpeed = 0.42
				end
			else
				if entry.sound.Name == "Shift5_FallbackDrone" then
					entry.sound.PlaybackSpeed = 0.22
				elseif entry.sound.Name == "Shift5_FallbackPulse" then
					entry.sound.PlaybackSpeed = 0.28
				end
			end
		end
	end
end

local function startFallbackAmbientBgm(isChase: boolean)
	if #fallbackBgmLayers > 0 then
		applyFallbackBgmVolumes(isChase, 0.45)
		return
	end

	-- Layer 1: Dark Ambient Drone (selalu berhasil diputar dari asset lokal Roblox)
	local drone = Instance.new("Sound")
	drone.Name = "Shift5_FallbackDrone"
	drone.SoundId = "rbxasset://sounds/action_falling.ogg"
	drone.Looped = true
	drone.PlaybackSpeed = if isChase then 0.32 else 0.22

	local droneEq = Instance.new("EqualizerSoundEffect")
	droneEq.HighGain = -18
	droneEq.MidGain = -6
	droneEq.LowGain = 6
	droneEq.Parent = drone

	local droneRev = Instance.new("ReverbSoundEffect")
	droneRev.DecayTime = 3.5
	droneRev.WetLevel = 0.3
	droneRev.Parent = drone

	local droneEntry = { sound = drone, baseVolNormal = 0.16, baseVolChase = 0.30 }
	drone.Volume = getFallbackLayerTargetVol(droneEntry, isChase)
	drone.Parent = SoundService
	drone:Play()
	table.insert(fallbackBgmLayers, droneEntry)

	-- Layer 2: Soft Night Wind / Tense Chase Pulse
	local pulse = Instance.new("Sound")
	pulse.Name = "Shift5_FallbackPulse"
	pulse.SoundId = "rbxasset://sounds/action_swim.mp3"
	pulse.Looped = true
	pulse.PlaybackSpeed = if isChase then 0.42 else 0.28

	local pulseEq = Instance.new("EqualizerSoundEffect")
	pulseEq.HighGain = -14
	pulseEq.MidGain = -4
	pulseEq.LowGain = 4
	pulseEq.Parent = pulse

	local pulseEntry = { sound = pulse, baseVolNormal = 0.08, baseVolChase = 0.22 }
	pulse.Volume = getFallbackLayerTargetVol(pulseEntry, isChase)
	pulse.Parent = SoundService
	pulse:Play()
	table.insert(fallbackBgmLayers, pulseEntry)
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
	bgmGeneration += 1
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
	stopFallbackBgmLayers()
	if shift5ActiveSoundboard then
		if shift5ActiveSoundboard.Parent then
			shift5ActiveSoundboard:Stop()
			shift5ActiveSoundboard:Destroy()
		end
		shift5ActiveSoundboard = nil
	end
end

local function getEffectiveBgmVolume(isChaseOrShift5: boolean): number
	local baseVol = if isChaseOrShift5
		then ((GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.MEMORY_OF_ME_VOLUME) or 0.40)
		else ((GameConfig.SHIFT5_AUDIO and GameConfig.SHIFT5_AUDIO.SHIFT_BGM_VOLUME) or 0.24)
	return math.clamp(baseVol * musicVolumeScale, 0, 1.5)
end

function AudioController.GetMusicVolume(): number
	return musicVolumeScale
end

function AudioController.SetMusicVolume(newScale: number): number
	musicVolumeScale = math.clamp(math.floor(newScale * 100 + 0.5) / 100, 0, 1)
	if shift5MusicSound and shift5MusicSound.Parent then
		shift5MusicSound.Volume = getEffectiveBgmVolume(currentBgmIsChase)
	end
	if #fallbackBgmLayers > 0 then
		applyFallbackBgmVolumes(currentBgmIsChase, nil)
	end
	return musicVolumeScale
end

function AudioController.AdjustMusicVolume(delta: number): number
	return AudioController.SetMusicVolume(musicVolumeScale + delta)
end

-- Atur backsound: coba "Memory of Me" dulu, jika tidak tersedia / gagal load otomatis beralih ke Dark Ambient Drone!
function AudioController.SetShiftBgmActive(active: boolean, isChaseOrShift5: boolean?)
	if not active then
		bgmGeneration += 1
		if shift5MusicSound then
			if shift5MusicSound.Parent then
				shift5MusicSound:Stop()
				shift5MusicSound:Destroy()
			end
			shift5MusicSound = nil
		end
		stopFallbackBgmLayers()
		return
	end

	currentBgmIsChase = (isChaseOrShift5 == true)
	local targetVol = getEffectiveBgmVolume(currentBgmIsChase)

	if shift5MusicSound and shift5MusicSound.Parent and shift5MusicSound.IsPlaying then
		if math.abs(shift5MusicSound.Volume - targetVol) > 0.01 then
			TweenService:Create(
				shift5MusicSound,
				TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Volume = targetVol }
			):Play()
		end
		return
	end

	if #fallbackBgmLayers > 0 then
		applyFallbackBgmVolumes(currentBgmIsChase, 0.45)
		return
	end

	local musicId = resolveMemoryOfMeSoundId()
	if musicId == "" then
		startFallbackAmbientBgm(currentBgmIsChase)
		return
	end

	if shift5MusicSound and shift5MusicSound.Parent then
		shift5MusicSound:Stop()
		shift5MusicSound:Destroy()
	end
	bgmGeneration += 1
	local myGen = bgmGeneration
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

	-- Watchdog: jika asset ID kustom gagal dimuat dalam 2.5 detik, otomatis ganti ke fallback horror drone
	task.delay(2.5, function()
		if myGen ~= bgmGeneration or shift5MusicSound ~= music then
			return
		end
		if not music.Parent or music.TimeLength <= 0 then
			if music.Parent then
				music:Stop()
				music:Destroy()
			end
			shift5MusicSound = nil
			startFallbackAmbientBgm(currentBgmIsChase)
		end
	end)
end

-- Mulai backsound investigasi/pengejaran Shift 5
function AudioController.StartShift5MusicOnly()
	AudioController.SetShiftBgmActive(true, true)
end

-- Diputar saat OwO pertama kali melihat pemain: "Hey antek-antek asing!" (fallback horror sting)
function AudioController.PlayShift5SpottedAudio()
	local antekId = resolveAntekAsingSoundId()
	if antekId == "" then
		AudioController.PlayChaseAlertSound()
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
	task.delay(0.6, function()
		if snd.Parent and snd.TimeLength <= 0 then
			snd:Stop()
			snd:Destroy()
			if shift5ActiveSoundboard == snd then
				shift5ActiveSoundboard = nil
			end
			AudioController.PlayChaseAlertSound()
		end
	end)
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
	if shift5SoundboardThread then
		local t = shift5SoundboardThread
		shift5SoundboardThread = nil
		if t ~= coroutine.running() then
			pcall(task.cancel, t)
		end
	end
	shift5ChaseToken += 1
	local myToken = shift5ChaseToken

	AudioController.StartShift5MusicOnly()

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

-- Diputar KHUSUS saat pemain tertangkap oleh Anomali OwO di Shift 5 ("Sorry ye", fallback horror attack)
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
		task.delay(0.6, function()
			if snd.Parent and snd.TimeLength <= 0 then
				snd:Stop()
				snd:Destroy()
				AudioController.PlayBiteAttackSound()
			end
		end)
		task.delay(6.0, function()
			if snd and snd.Parent then
				snd:Destroy()
			end
		end)
	else
		AudioController.PlayBiteAttackSound()
	end
end

local function playOneShot(soundId: string, volume: number, speed: number, durationSec: number, isHorror: boolean?): Sound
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
	return snd
end

local function playLayeredHorrorHit(durationSec: number, boomSpeed: number, screechSpeed: number, boomVol: number, screechVol: number)
	AudioController.StopHorrorSounds()

	local boom = playOneShot("rbxasset://sounds/impact_explosion_03.mp3", boomVol, boomSpeed, durationSec, true)
	local bDist = Instance.new("DistortionSoundEffect")
	bDist.Level = 0.72
	bDist.Parent = boom
	local bRev = Instance.new("ReverbSoundEffect")
	bRev.DecayTime = 2.6
	bRev.WetLevel = 0.25
	bRev.Parent = boom

	local screech = playOneShot("rbxasset://sounds/action_falling.ogg", screechVol, screechSpeed, durationSec, true)
	local sDist = Instance.new("DistortionSoundEffect")
	sDist.Level = 0.85
	sDist.Parent = screech
	local sRev = Instance.new("ReverbSoundEffect")
	sRev.DecayTime = 2.4
	sRev.WetLevel = 0.3
	sRev.Parent = screech
end

function AudioController.PlayJumpscareSound(durationSec: number)
	playLayeredHorrorHit(math.max(1.8, durationSec), 0.55, 1.45, 0.95, 0.82)
end

function AudioController.PlayChaseAlertSound()
	-- Suara ketegangan berlapis saat anomali melihat/mengejar pemain
	AudioController.StopHorrorSounds()

	local boom = playOneShot("rbxasset://sounds/impact_explosion_03.mp3", 0.78, 0.45, 2.2, true)
	local bRev = Instance.new("ReverbSoundEffect")
	bRev.DecayTime = 2.8
	bRev.WetLevel = 0.35
	bRev.Parent = boom

	local sting = playOneShot("rbxasset://sounds/action_falling.ogg", 0.68, 0.72, 2.0, true)
	local sDist = Instance.new("DistortionSoundEffect")
	sDist.Level = 0.65
	sDist.Parent = sting
	local sRev = Instance.new("ReverbSoundEffect")
	sRev.DecayTime = 2.5
	sRev.WetLevel = 0.3
	sRev.Parent = sting
end

function AudioController.PlayBiteAttackSound()
	playLayeredHorrorHit(2.0, 0.52, 1.52, 1.0, 0.88)
end

-- SFX Interaksi Shift 5
function AudioController.PlayKeyPickupSound()
	playOneShot("rbxasset://sounds/volume_slider.ogg", 0.55, 1.8, 0.35)
	task.delay(0.09, function()
		playOneShot("rbxasset://sounds/volume_slider.ogg", 0.6, 2.2, 0.4)
	end)
end

function AudioController.PlayDoorLockedSound()
	playOneShot("rbxasset://sounds/action_jump_land.mp3", 0.65, 0.75, 0.35)
	task.delay(0.14, function()
		playOneShot("rbxasset://sounds/action_jump_land.mp3", 0.58, 0.68, 0.35)
	end)
end

function AudioController.PlayDoorUnlockSound()
	playOneShot("rbxasset://sounds/volume_slider.ogg", 0.6, 1.5, 0.35)
	task.delay(0.12, function()
		playOneShot("rbxasset://sounds/action_get_up.mp3", 0.72, 0.65, 0.85)
	end)
end

function AudioController.PlayEvidencePickupSound()
	playOneShot("rbxasset://sounds/volume_slider.ogg", 0.52, 1.35, 0.35)
	task.delay(0.1, function()
		playOneShot("rbxasset://sounds/volume_slider.ogg", 0.58, 1.75, 0.45)
	end)
end

function AudioController.PlayPhoneRingSound()
	playOneShot("rbxasset://sounds/volume_slider.ogg", 0.5, 1.15, 0.32)
	task.delay(0.22, function()
		playOneShot("rbxasset://sounds/volume_slider.ogg", 0.45, 1.15, 0.32)
	end)
end

function AudioController.PlayKeypadBeepSound()
	playOneShot("rbxasset://sounds/volume_slider.ogg", 0.35, 1.45, 0.18)
end

function AudioController.PlayDialogueTypeSound()
	local now = os.clock()
	if (now - lastTypeSoundAt) < 0.05 then
		return
	end
	lastTypeSoundAt = now
	playOneShot("rbxasset://sounds/volume_slider.ogg", 0.18, 1.7 + math.random() * 0.3, 0.12)
end

function AudioController.PlayDrinkSlurpSound(itemId: string?)
	if itemId == "Mie" then
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.55, 1.45, 0.75)
	elseif itemId == "Kopi" then
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.5, 1.25, 0.65)
	elseif itemId == "Teh" then
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.5, 1.35, 0.65)
	else
		playOneShot("rbxasset://sounds/action_swim.mp3", 0.48, 1.55, 0.58)
	end
end

function AudioController.PlayBatonSwingSound()
	playOneShot("rbxasset://sounds/action_jump.mp3", 0.6, 1.35, 0.35)
end

function AudioController.PlayBatonHitSound()
	playOneShot("rbxasset://sounds/impact_explosion_03.mp3", 0.75, 1.7, 0.48)
end

function AudioController.PlayItemConsumeSound()
	AudioController.PlayDrinkSlurpSound("AirPutih")
end

return AudioController
