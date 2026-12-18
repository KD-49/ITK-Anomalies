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

local COLOR_GOLD = Color3.fromRGB(229, 185, 82)
local COLOR_WHITE = Color3.fromRGB(242, 246, 250)
local COLOR_MUTED = Color3.fromRGB(156, 170, 186)
local COLOR_MUTED_ICON = Color3.fromRGB(112, 128, 148)
local COLOR_ALERT_RED = Color3.fromRGB(178, 42, 42)
local COLOR_INK_DARK = Color3.fromRGB(42, 52, 46)

local screenGui: ScreenGui? = nil
local hudUiScale: UIScale? = nil
local hudFrame: Frame? = nil

type ObjRow = {
	icon: TextLabel,
	text: TextLabel,
}
local objRows: { ObjRow } = {}
local tujuanProgressLabel: TextLabel? = nil

local keyTitleLabel: TextLabel? = nil
local keyStateLabel: TextLabel? = nil
local evidenceCountLabel: TextLabel? = nil

local jurnalCard: Frame? = nil
local jurnalMetaLabel: TextLabel? = nil
local jurnalNoteLabel: TextLabel? = nil
local jurnalListLabel: TextLabel? = nil
local openJurnalMiniBtn: TextButton? = nil
local jurnalCollapsed = false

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

local function syncJurnalVisibility()
	if jurnalCard then
		jurnalCard.Visible = not jurnalCollapsed
	end
	if openJurnalMiniBtn then
		openJurnalMiniBtn.Visible = jurnalCollapsed
	end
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

	local tujuanCard = hud:FindFirstChild("TujuanCard") :: Frame?
	objRows = {}
	if tujuanCard then
		for i = 1, 4 do
			local row = tujuanCard:FindFirstChild("Obj" .. tostring(i)) :: Frame?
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
		tujuanProgressLabel = tujuanCard:FindFirstChild("ProgressLabel") :: TextLabel?
	end

	local kunciCard = hud:FindFirstChild("KunciBuktiCard") :: Frame?
	if kunciCard then
		keyTitleLabel = kunciCard:FindFirstChild("KeyTitleLabel") :: TextLabel?
		keyStateLabel = kunciCard:FindFirstChild("KeyStateLabel") :: TextLabel?
		evidenceCountLabel = kunciCard:FindFirstChild("EvidenceCountLabel") :: TextLabel?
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

		local toggleBtn = jCard:FindFirstChild("ToggleJurnalBtn") :: TextButton?
		if toggleBtn then
			toggleBtn.MouseButton1Click:Connect(function()
				jurnalCollapsed = true
				syncJurnalVisibility()
			end)
		end
	end

	local miniBtn = hud:FindFirstChild("OpenJurnalMiniBtn") :: TextButton?
	openJurnalMiniBtn = miniBtn
	if miniBtn then
		miniBtn.MouseButton1Click:Connect(function()
			jurnalCollapsed = false
			syncJurnalVisibility()
		end)
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.J and hudFrame and hudFrame.Visible then
			jurnalCollapsed = not jurnalCollapsed
			syncJurnalVisibility()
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

local function updateTujuanCard(hasKey: boolean, collected: number, total: number, canReturn: boolean, building: string)
	local roomName = if building == "Gedung B" then "B-102" else "A-209"
	local labels = {
		"Temukan kunci",
		"Buka ruang " .. roomName,
		"Kumpulkan bukti (" .. tostring(collected) .. "/" .. tostring(total) .. ")",
		"Kabur ke motor patroli",
	}
	local doneFlags = {
		hasKey,
		hasKey and collected >= 1,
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
				row.icon.Text = "✓"
				row.icon.TextColor3 = COLOR_GOLD
				row.text.TextColor3 = COLOR_WHITE
			elseif i == activeIndex then
				row.icon.Text = "›"
				row.icon.TextColor3 = COLOR_GOLD
				row.text.TextColor3 = COLOR_WHITE
			else
				row.icon.Text = "○"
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
			hud.Visible = isActive
			if isActive then
				syncJurnalVisibility()
				local building = tostring(payload.building or "Gedung A")
				local hasKey = payload.hasKey == true
				local canReturn = payload.canReturnToMotor == true
				local collected = tonumber(payload.collectedCount) or 0
				local total = tonumber(payload.totalEvidence) or 3
				local keyTitle = tostring(payload.keyTitle or "Kunci Ruangan")

				updateTujuanCard(hasKey, collected, total, canReturn, building)

				if keyTitleLabel then
					keyTitleLabel.Text = string.upper(keyTitle)
				end
				if keyStateLabel then
					keyStateLabel.Text = if hasKey then "Ditemukan" else "Belum ditemukan"
					keyStateLabel.TextColor3 = if hasKey then COLOR_GOLD else COLOR_MUTED
				end
				if evidenceCountLabel then
					evidenceCountLabel.Text = string.format("%d / %d", collected, total)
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
					jurnalListLabel.Text = string.format(
						"01  %s (%s)\n02  Bukti terkumpul: %d / %d",
						keyTitle,
						if hasKey then "Ada" else "Belum",
						collected,
						total
					)
				end
			end
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_FADE_TELEPORT and type(payload) == "table" then
			task.spawn(
				playFadeTeleport,
				tostring(payload.message or "Menuju lokasi..."),
				tonumber(payload.duration) or 1.6
			)
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_CHASE_START then
			-- Mulai lagu "Memory of Me" (auto-loop) + soundboard acak berjeda agak lama
			AudioController.StartShift5ChaseAudio()
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_CHASE_STOP then
			AudioController.StopShift5ChaseAudio()
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_OWO_CAUGHT and type(payload) == "table" then
			-- Pemain tertangkap Anomali OwO -> Hentikan musik & putar KHUSUS "Sorry ye" + Cutscene!
			if hudFrame then
				hudFrame.Visible = false
			end
			AudioController.PlayShift5OwOCaughtAudio()
			local rawNpc: unknown = payload.npcModel
			local npcModel: Model? = if typeof(rawNpc) == "Instance" and rawNpc:IsA("Model") then rawNpc else nil
			local dur = tonumber(payload.duration) or 2.4
			CameraController.PlayAttackCutscene(npcModel, dur)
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
