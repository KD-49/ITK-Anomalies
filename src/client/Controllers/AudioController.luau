--!strict
-- AudioController.luau
-- Controller Client yang mengelola efek suara lokal:
-- 1. Suara ketikan/percakapan saat pengunjung menjawab dialog di loket
-- 2. Suara tombol keypad & dering telepon asrama
-- 3. Suara konsumsi item & suara Jumpscare

local SoundService = game:GetService("SoundService")

local AudioController = {}

local activeHorrorSounds: { Sound } = {}
local lastTypeSoundAt = 0

function AudioController.Init()
	-- Siap digunakan oleh seluruh controller client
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

function AudioController.PlayItemConsumeSound()
	playOneShot("rbxasset://sounds/electronicpingshort.wav", 0.45, 1.1, 0.5)
end

return AudioController
