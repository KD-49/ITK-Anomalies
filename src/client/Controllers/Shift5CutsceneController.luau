--!strict
-- Shift5CutsceneController.luau
-- Menghubungkan HUD Investigasi Shift 5 (Tujuan, Kunci & Bukti, Jurnal Penyelidikan),
-- audio pengejaran Anomali OwO (Memory of Me + Soundboard + khusus "Sorry ye" saat tertangkap),
-- serta Cutscene Layar Gelap & Kembali ke Lobby saat berhasil lolos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))

local Shift5CutsceneController = {}

local function getLocalPlayer(): Player
	local plr = Players.LocalPlayer
	while not plr do
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		plr = Players.LocalPlayer
	end
	return plr
end

local localPlayer: Player = getLocalPlayer()

local COLOR_GOLD = Color3.fromRGB(251, 176, 59)
local COLOR_WHITE = Color3.fromRGB(242, 252, 255)
local COLOR_MUTED = Color3.fromRGB(168, 194, 204)
local COLOR_MUTED_ICON = Color3.fromRGB(130, 162, 176)
local COLOR_ALERT_RED = Color3.fromRGB(178, 42, 42)
local COLOR_INK_DARK = Color3.fromRGB(24, 20, 18)

local screenGui: ScreenGui? = nil
local hudUiScale: UIScale? = nil
local hudFrame: Frame? = nil

type ObjRow = {
	icon: TextLabel,
	text: TextLabel,
}
local tujuanCard: Frame? = nil
local kunciCard: Frame? = nil
local objRows: { ObjRow } = {}
local tujuanProgressLabel: TextLabel? = nil

local keyTitleLabel: TextLabel? = nil
local keyStateLabel: TextLabel? = nil
local evidenceCountLabel: TextLabel? = nil
local evidenceItemLabels: { TextLabel } = {}

local jurnalCard: Frame? = nil
local jurnalMetaLabel: TextLabel? = nil
local jurnalNoteLabel: TextLabel? = nil
local jurnalListLabel: TextLabel? = nil
local openJurnalMiniBtn: TextButton? = nil
local jurnalOpen = false
local tujuanVisible = true
local investigationActive = false

local fadeFrame: Frame? = nil
local centerText: TextLabel? = nil
local closeBtn: TextButton? = nil

local cutsceneSeq = 0

local function updateResponsiveHudScale()
	local scaleObj = hudUiScale
	if not scaleObj then
		return
	end
	local cam = Workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	if vp.X > 0 and vp.Y > 0 then
		scaleObj.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.38, 1.25)
	else
		scaleObj.Scale = 1
	end
end

local function syncShift5CardsVisibility()
	if not investigationActive then
		if jurnalCard then
			jurnalCard.Visible = false
		end
		if tujuanCard then
			tujuanCard.Visible = false
		end
		if kunciCard then
			kunciCard.Visible = false
		end
		if openJurnalMiniBtn then
			openJurnalMiniBtn.Visible = false
		end
		return
	end

	-- Saat Jurnal Penyelidikan terbuka di tengah layar, sembunyikan Tujuan (kanan) & Kunci (kiri)
	-- Begitu Jurnal ditutup, munculkan Tujuan di kanan (lokasi checklist) & Kunci/Bukti di kiri!
	if jurnalCard then
		jurnalCard.Visible = jurnalOpen
	end
	if tujuanCard then
		tujuanCard.Visible = (not jurnalOpen) and tujuanVisible
	end
	if kunciCard then
		kunciCard.Visible = not jurnalOpen
	end
	if openJurnalMiniBtn then
		openJurnalMiniBtn.Visible = not jurnalOpen
	end
	CameraController.SetCursorPanelForcedFree(jurnalOpen)
end

local function finishEndingOverlay()
	cutsceneSeq += 1
	local fade = fadeFrame
	local btn = closeBtn
	local center = centerText
	if btn then
		btn.Visible = false
	end
	if center then
		center.TextTransparency = 1
	end
	localPlayer:SetAttribute("Shift5EndingActive", false)
	if fade then
		local tw = TweenService:Create(
			fade,
			TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		tw:Play()
		task.delay(0.7, function()
			if fade then
				fade.Visible = false
			end
		end)
	end
end

local function bindStarterGui()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("Shift5CutsceneAndHudGui", 15) :: ScreenGui?
	if not gui then
		warn("[Shift5CutsceneController] Shift5CutsceneAndHudGui tidak ditemukan di PlayerGui!")
		return
	end
	screenGui = gui

	hudUiScale = gui:FindFirstChild("HudUiScale") :: UIScale?

	local hud = gui:WaitForChild("Shift5InvestigationHud", 10) :: Frame?
	if not hud then
		return
	end
	hud.Visible = false
	hudFrame = hud

	local tCard = hud:FindFirstChild("TujuanCard") :: Frame?
	tujuanCard = tCard
	objRows = {}
	if tCard then
		for i = 1, 4 do
			local row = tCard:FindFirstChild("Obj" .. tostring(i)) :: Frame?
			if row then
				local ic = row:FindFirstChild("IconLabel") :: TextLabel?
				local tx = row:FindFirstChild("TextLabel") :: TextLabel?
				if ic and tx then
					table.insert(objRows, {
						icon = ic,
						text = tx,
					})
				end
			end
		end
		tujuanProgressLabel = tCard:FindFirstChild("ProgressLabel") :: TextLabel?
		local closeTujuanBtn = tCard:FindFirstChild("CloseTujuanBtn") :: TextButton?
		if closeTujuanBtn then
			closeTujuanBtn.MouseButton1Click:Connect(function()
				tujuanVisible = false
				syncShift5CardsVisibility()
			end)
		end
	end

	local kCard = hud:FindFirstChild("KunciBuktiCard") :: Frame?
	kunciCard = kCard
	evidenceItemLabels = {}
	if kCard then
		keyTitleLabel = kCard:FindFirstChild("KeyTitleLabel") :: TextLabel?
		keyStateLabel = kCard:FindFirstChild("KeyStateLabel") :: TextLabel?
		evidenceCountLabel = kCard:FindFirstChild("EvidenceCountLabel") :: TextLabel?
		for i = 1, 3 do
			local evLbl = kCard:FindFirstChild("EvItem" .. tostring(i)) :: TextLabel?
			if evLbl then
				table.insert(evidenceItemLabels, evLbl)
			end
		end
	end

	local jCard = hud:FindFirstChild("JurnalCard") :: Frame?
	if jCard then
		jurnalCard = jCard
		jurnalMetaLabel = jCard:FindFirstChild("JurnalMetaLabel") :: TextLabel?
		jurnalNoteLabel = jCard:FindFirstChild("JurnalNoteLabel") :: TextLabel?
		local jListBox = jCard:FindFirstChild("JurnalListBox") :: Frame?
		if jListBox then
			jurnalListLabel = jListBox:FindFirstChild("JurnalListLabel") :: TextLabel?
		end

		local function closeJurnalAndShowObjectives()
			jurnalOpen = false
			tujuanVisible = true
			syncShift5CardsVisibility()
		end

		local toggleBtn = jCard:FindFirstChild("ToggleJurnalBtn") :: TextButton?
		if toggleBtn then
			toggleBtn.MouseButton1Click:Connect(closeJurnalAndShowObjectives)
		end
		local closeJurnalBtn = jCard:FindFirstChild("CloseJurnalBtn") :: TextButton?
		if closeJurnalBtn then
			closeJurnalBtn.MouseButton1Click:Connect(closeJurnalAndShowObjectives)
		end
	end

	local miniBtn = hud:FindFirstChild("OpenJurnalMiniBtn") :: TextButton?
	openJurnalMiniBtn = miniBtn
	if miniBtn then
		miniBtn.MouseButton1Click:Connect(function()
			jurnalOpen = true
			syncShift5CardsVisibility()
		end)
	end

	-- Tombol catatan (ChecklistIconBtn) di kanan atas HUD akan membuka/menutup TujuanCard saat Shift 5 aktif!
	localPlayer:GetAttributeChangedSignal("Shift5TujuanToggleSeq"):Connect(function()
		if investigationActive and not jurnalOpen then
			tujuanVisible = not tujuanVisible
			syncShift5CardsVisibility()
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.J and investigationActive then
			jurnalOpen = not jurnalOpen
			if not jurnalOpen then
				tujuanVisible = true
			end
			syncShift5CardsVisibility()
		end
	end)

	local fade = gui:FindFirstChild("Shift5CutsceneOverlay") :: Frame?
	if fade then
		fade.Visible = false
		fadeFrame = fade
		centerText = fade:FindFirstChild("CenterText") :: TextLabel?
		local btn = fade:FindFirstChild("CloseBtn") :: TextButton?
		if btn then
			btn.Visible = false
			btn.Text = "Kembali ke Lobby"
			closeBtn = btn
			btn.MouseButton1Click:Connect(function()
				finishEndingOverlay()
			end)
		end
	end

	updateResponsiveHudScale()
	local camConn: RBXScriptConnection? = nil
	local function bindCameraViewport()
		if camConn and camConn.Connected then
			camConn:Disconnect()
		end
		local camNow = Workspace.CurrentCamera
		if camNow then
			camConn = camNow:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveHudScale)
		end
	end
	bindCameraViewport()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		bindCameraViewport()
		updateResponsiveHudScale()
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateResponsiveHudScale)
end

local function tweenProperty(obj: Instance, prop: string, target: number, dur: number, waitDone: boolean)
	local goal: { [string]: any } = { [prop] = target }
	local tween = TweenService:Create(obj, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	tween:Play()
	if waitDone then
		tween.Completed:Wait()
	end
end

local function playFadeTeleport(message: string, duration: number)
	local fade = fadeFrame
	local center = centerText
	local btn = closeBtn
	if not (fade and center and btn) then
		return
	end

	cutsceneSeq += 1
	local mySeq = cutsceneSeq

	fade.Visible = true
	fade.BackgroundTransparency = 1
	btn.Visible = false
	center.Text = message
	center.TextTransparency = 1

	local fadeInDur = 0.45
	local fadeOutDur = 0.45
	local holdDur = math.max(0.7, duration - fadeInDur - fadeOutDur)

	tweenProperty(fade, "BackgroundTransparency", 0, fadeInDur, true)
	if mySeq ~= cutsceneSeq then
		return
	end
	tweenProperty(center, "TextTransparency", 0, 0.25, false)
	task.wait(holdDur)
	if mySeq ~= cutsceneSeq then
		return
	end
	tweenProperty(center, "TextTransparency", 1, 0.25, false)
	tweenProperty(fade, "BackgroundTransparency", 1, fadeOutDur, true)
	if mySeq == cutsceneSeq then
		fade.Visible = false
	end
end

-- Lolos dari Anomali OwO di akhir Shift 5 -> Layar gelap penuh -> Narasi singkat -> Otomatis kembali ke Lobby!
local function playEscapeFadeToLobby(payload: { [string]: any })
	local fade = fadeFrame
	local center = centerText
	local btn = closeBtn
	local hud = hudFrame
	if not (fade and center and btn) then
		localPlayer:SetAttribute("Shift5EndingActive", false)
		return
	end

	cutsceneSeq += 1
	local mySeq = cutsceneSeq

	AudioController.StopShift5ChaseAudio()
	localPlayer:SetAttribute("Shift5EndingActive", true)
	if hud then
		hud.Visible = false
	end

	fade.Visible = true
	fade.BackgroundTransparency = 1
	btn.Visible = false
	btn.Text = "Kembali ke Lobby"
	center.TextTransparency = 1

	-- Layar perlahan menjadi gelap total
	tweenProperty(fade, "BackgroundTransparency", 0, 0.9, true)
	if mySeq ~= cutsceneSeq then
		return
	end

	local buildingName = tostring(payload.building or "gedung")
	center.Text = "06:00 WITA — BERHASIL LOLOS!\n\nSeluruh bukti dari "
		.. buildingName
		.. " berhasil diamankan sebelum Anomali OwO menangkapmu.\n\nMotor patroli melaju meninggalkan kampus..."
	tweenProperty(center, "TextTransparency", 0, 0.7, true)

	task.delay(2.0, function()
		if mySeq == cutsceneSeq and btn then
			btn.Visible = true
		end
	end)

	task.wait(4.2)
	if mySeq ~= cutsceneSeq then
		return
	end
	tweenProperty(center, "TextTransparency", 1, 0.55, true)
	if mySeq ~= cutsceneSeq then
		return
	end

	center.Text = "ITK ANOMALIES — SHIFT 5 SELESAI\n\nTerima kasih telah bermain.\nKembali ke Lobby..."
	tweenProperty(center, "TextTransparency", 0, 0.6, true)
	task.wait(2.8)
	if mySeq ~= cutsceneSeq then
		return
	end

	-- Buka Lobby di balik layar gelap lalu fade-out mulus ke Lobby!
	finishEndingOverlay()
end

local function updateTujuanCard(
	hasKey: boolean,
	unlockedRoomOpened: boolean,
	collected: number,
	total: number,
	canReturn: boolean,
	building: string
)
	local roomName = if building == "Gedung B" then "B-102" else "A-209"
	local labels = {
		"Temukan kunci",
		"Buka ruang " .. roomName,
		"Kumpulkan bukti (" .. tostring(collected) .. "/" .. tostring(total) .. ")",
		"Kabur ke motor patroli",
	}
	local doneFlags = {
		hasKey or unlockedRoomOpened,
		unlockedRoomOpened,
		canReturn,
		false,
	}

	local activeIndex = 1
	for i = 1, 4 do
		if not doneFlags[i] then
			activeIndex = i
			break
		end
	end

	local doneCount = 0
	for i = 1, 4 do
		if doneFlags[i] then
			doneCount += 1
		end
		local row = objRows[i]
		if row then
			row.text.Text = labels[i]
			if doneFlags[i] then
				row.icon.Text = "[v]"
				row.icon.TextColor3 = COLOR_GOLD
				row.text.TextColor3 = COLOR_WHITE
			elseif i == activeIndex then
				row.icon.Text = ">"
				row.icon.TextColor3 = COLOR_GOLD
				row.text.TextColor3 = COLOR_WHITE
			else
				row.icon.Text = "-"
				row.icon.TextColor3 = COLOR_MUTED_ICON
				row.text.TextColor3 = COLOR_MUTED
			end
		end
	end

	if tujuanProgressLabel then
		if canReturn then
			tujuanProgressLabel.Text = "Bukti lengkap — Lari ke Motor Patroli!"
		else
			tujuanProgressLabel.Text = string.format("%d / 4 tujuan selesai", doneCount)
		end
	end
end

function Shift5CutsceneController.Init(remotesFolder: Folder)
	localPlayer:SetAttribute("Shift5EndingActive", false)
	bindStarterGui()

	local cutsceneRemote = remotesFolder:WaitForChild(RemoteNames.EVENTS.CUTSCENE, 10)
	if not (cutsceneRemote and cutsceneRemote:IsA("RemoteEvent")) then
		return
	end

	cutsceneRemote.OnClientEvent:Connect(function(cutsceneType: string, payload: any)
		if cutsceneType == RemoteNames.CUTSCENE.SHIFT5_HUD_UPDATE and type(payload) == "table" then
			local hud = hudFrame
			if not hud then
				return
			end

			local isEnding = localPlayer:GetAttribute("Shift5EndingActive") == true
			local isActive = (payload.active == true) and not isEnding
			investigationActive = isActive
			localPlayer:SetAttribute("Shift5InvestigationActive", isActive)
			hud.Visible = isActive
			if isActive then
				if payload.openReportModal == true then
					jurnalOpen = true
					tujuanVisible = true
				end
				syncShift5CardsVisibility()
				local building = tostring(payload.building or "Gedung A")
				local hasKey = payload.hasKey == true
				local unlockedRoomOpened = payload.unlockedRoomOpened == true
				local canReturn = payload.canReturnToMotor == true
				local collected = tonumber(payload.collectedCount) or 0
				local total = tonumber(payload.totalEvidence) or 3
				local keyTitle = tostring(payload.keyTitle or "Kunci Ruangan")

				updateTujuanCard(hasKey, unlockedRoomOpened, collected, total, canReturn, building)

				if keyTitleLabel then
					keyTitleLabel.Text = string.upper(keyTitle)
				end
				if keyStateLabel then
					keyStateLabel.Text = if unlockedRoomOpened
						then "Terpakai (Terbuka)"
						elseif hasKey then "Di Inventori"
						else "Belum ditemukan"
					keyStateLabel.TextColor3 = if hasKey or unlockedRoomOpened then COLOR_GOLD else COLOR_MUTED
				end
				if evidenceCountLabel then
					evidenceCountLabel.Text = string.format("%d / %d", collected, total)
				end
				if type(payload.evidenceItems) == "table" then
					for idx, lbl in ipairs(evidenceItemLabels) do
						local item = payload.evidenceItems[idx]
						if type(item) == "table" then
							lbl.Visible = true
							local isCol = item.collected == true
							local prefix = if isCol then "[v] " else "[ ] "
							lbl.Text = prefix .. tostring(item.title or ("Bukti " .. tostring(idx)))
							lbl.TextColor3 = if isCol then COLOR_GOLD else COLOR_MUTED
						else
							lbl.Visible = false
						end
					end
				end
				if jurnalMetaLabel then
					local entryIdx = collected + (if hasKey then 1 else 0) + 1
					jurnalMetaLabel.Text = string.format("%s  /  CATATAN %02d", string.upper(building), entryIdx)
				end
				if jurnalNoteLabel then
					jurnalNoteLabel.Text = tostring(payload.latestNote or "")
					jurnalNoteLabel.TextColor3 = if canReturn then COLOR_ALERT_RED else COLOR_INK_DARK
				end
				if jurnalListLabel then
					if type(payload.journalEntries) == "table" and #payload.journalEntries > 0 then
						local lines: { string } = {}
						for idx, entry in ipairs(payload.journalEntries) do
							table.insert(lines, string.format("%02d  %s", idx, tostring(entry)))
						end
						jurnalListLabel.Text = table.concat(lines, "\n")
					else
						jurnalListLabel.Text = string.format(
							"01  %s (%s)\n02  Bukti terkumpul: %d / %d",
							keyTitle,
							if hasKey then "Ada" else "Belum",
							collected,
							total
						)
					end
				end
			else
				jurnalOpen = false
				syncShift5CardsVisibility()
			end
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_FADE_TELEPORT and type(payload) == "table" then
			-- Mulai lagu "Memory of Me" tepat saat layar gelap naik motor menuju gedung!
			AudioController.StartShift5MusicOnly()
			jurnalOpen = false
			syncShift5CardsVisibility()
			task.spawn(
				playFadeTeleport,
				tostring(payload.message or "Menuju lokasi..."),
				tonumber(payload.duration) or 1.6
			)
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_CHASE_START then
			-- Lanjutkan "Memory of Me" + jalankan soundboard kata-kata OwO di sela-sela pengejaran
			AudioController.StartShift5ChaseAudio()
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_OWO_SPOTTED then
			-- Pertama kali OwO melihat pemain -> keluar suara "Hey antek-antek asing!"
			AudioController.PlayShift5SpottedAudio()
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_SFX and type(payload) == "table" then
			local kind = tostring(payload.kind or "")
			if kind == "KeyPickup" then
				AudioController.PlayKeyPickupSound()
			elseif kind == "DoorLocked" then
				AudioController.PlayDoorLockedSound()
			elseif kind == "DoorUnlock" then
				AudioController.PlayDoorUnlockSound()
			elseif kind == "EvidencePickup" then
				AudioController.PlayEvidencePickupSound()
			end
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_CHASE_STOP then
			AudioController.StopShift5ChaseAudio()
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_OWO_CAUGHT and type(payload) == "table" then
			-- Pemain tertangkap Anomali OwO -> Putar KHUSUS "Sorry ye" + Cutscene!
			-- Jika semua pemain mati (isAllDead ~= false), sembunyikan HUD investigasi.
			-- Jika masih ada teman hidup (isAllDead == false), biarkan musik/HUD siap saat respawn 30 detik!
			local isAllDead = (payload.isAllDead ~= false)
			if isAllDead then
				investigationActive = false
				jurnalOpen = false
				localPlayer:SetAttribute("Shift5InvestigationActive", false)
				if hudFrame then
					hudFrame.Visible = false
				end
			end
			AudioController.PlayShift5OwOCaughtAudio()
			local rawNpc: unknown = payload.npcModel
			local npcModel: Model? = if typeof(rawNpc) == "Instance" and rawNpc:IsA("Model") then rawNpc else nil
			local dur = tonumber(payload.duration) or 2.4
			CameraController.PlayAttackCutscene(npcModel, dur)
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_RESPAWNED then
			-- Kembali menyalakan backsound Shift 5 setelah hidup kembali!
			AudioController.StartShift5ChaseAudio()
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_FINAL_ALERT then
			if jurnalNoteLabel then
				jurnalNoteLabel.TextColor3 = COLOR_ALERT_RED
				jurnalNoteLabel.Text = "PERINGATAN: Bukti 3/3 lengkap! Segera lari ke Motor Patroli di pintu masuk!"
			end
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_ENDING and type(payload) == "table" then
			task.spawn(playEscapeFadeToLobby, payload)
		end
	end)
end

return Shift5CutsceneController
