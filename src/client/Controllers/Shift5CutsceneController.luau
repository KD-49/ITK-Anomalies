--!strict
-- Shift5CutsceneController.luau
-- Menghubungkan HUD Investigasi Shift 5 (Tujuan, Kunci & Bukti, Jurnal Penyelidikan)
-- serta Cutscene Ending & Post-Credit dari StarterGui (ITK-Anomalies).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapWaypoints = require(Shared:WaitForChild("Constants"):WaitForChild("MapWaypoints"))
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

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

local function restoreCustomCamera()
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
		local char = localPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if hum then
			cam.CameraSubject = hum
		end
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

local function bindStarterGui()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:WaitForChild("Shift5CutsceneAndHudGui") :: ScreenGui
	screenGui = gui

	hudUiScale = gui:WaitForChild("HudUiScale") :: UIScale

	local hud = gui:WaitForChild("Shift5InvestigationHud") :: Frame
	hud.Visible = false
	hudFrame = hud

	local tujuanCard = hud:WaitForChild("TujuanCard") :: Frame
	objRows = {}
	for i = 1, 4 do
		local row = tujuanCard:WaitForChild("Obj" .. tostring(i)) :: Frame
		table.insert(objRows, {
			icon = row:WaitForChild("IconLabel") :: TextLabel,
			text = row:WaitForChild("TextLabel") :: TextLabel,
		})
	end
	tujuanProgressLabel = tujuanCard:WaitForChild("ProgressLabel") :: TextLabel

	local kunciCard = hud:WaitForChild("KunciBuktiCard") :: Frame
	keyTitleLabel = kunciCard:WaitForChild("KeyTitleLabel") :: TextLabel
	keyStateLabel = kunciCard:WaitForChild("KeyStateLabel") :: TextLabel
	evidenceCountLabel = kunciCard:WaitForChild("EvidenceCountLabel") :: TextLabel

	local jCard = hud:WaitForChild("JurnalCard") :: Frame
	jurnalCard = jCard
	jurnalMetaLabel = jCard:WaitForChild("JurnalMetaLabel") :: TextLabel
	jurnalNoteLabel = jCard:WaitForChild("JurnalNoteLabel") :: TextLabel
	local jListBox = jCard:WaitForChild("JurnalListBox") :: Frame
	jurnalListLabel = jListBox:WaitForChild("JurnalListLabel") :: TextLabel

	local toggleBtn = jCard:WaitForChild("ToggleJurnalBtn") :: TextButton
	local miniBtn = hud:WaitForChild("OpenJurnalMiniBtn") :: TextButton
	openJurnalMiniBtn = miniBtn

	toggleBtn.MouseButton1Click:Connect(function()
		jurnalCollapsed = true
		syncJurnalVisibility()
	end)
	miniBtn.MouseButton1Click:Connect(function()
		jurnalCollapsed = false
		syncJurnalVisibility()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.J and hudFrame and hudFrame.Visible then
			jurnalCollapsed = not jurnalCollapsed
			syncJurnalVisibility()
		end
	end)

	local fade = gui:WaitForChild("Shift5CutsceneOverlay") :: Frame
	fade.Visible = false
	fadeFrame = fade
	centerText = fade:WaitForChild("CenterText") :: TextLabel
	local btn = fade:WaitForChild("CloseBtn") :: TextButton
	btn.Visible = false
	closeBtn = btn

	btn.MouseButton1Click:Connect(function()
		cutsceneSeq += 1
		restoreCustomCamera()
		btn.Visible = false
		fade.Visible = false
		fade.BackgroundTransparency = 1
		if centerText then
			centerText.TextTransparency = 1
		end
		localPlayer:SetAttribute("Shift5EndingActive", false)
	end)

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

local function playEndingAndPostCredit(payload: { [string]: any })
	local fade = fadeFrame
	local center = centerText
	local btn = closeBtn
	local hud = hudFrame
	if not (fade and center and btn) then
		return
	end

	cutsceneSeq += 1
	local mySeq = cutsceneSeq

	localPlayer:SetAttribute("Shift5EndingActive", true)
	if hud then
		hud.Visible = false
	end

	fade.Visible = true
	fade.BackgroundTransparency = 1
	btn.Visible = false
	center.TextTransparency = 1
	tweenProperty(fade, "BackgroundTransparency", 0, 0.8, true)
	if mySeq ~= cutsceneSeq then
		return
	end

	-- Adegan 1: Layar Hitam + Narasi Pukul 06:00 WITA
	local buildingName = tostring(payload.building or "gedung")
	center.Text = "06:00 WITA\n\nBerkas catatan, rekaman, dan foto dari "
		.. buildingName
		.. " ditemukan rapi di atas meja Pos Satpam.\n\nNamun petugas jaga Shift 5 tidak pernah tercatat keluar dari gerbang kampus."
	tweenProperty(center, "TextTransparency", 0, 0.8, true)
	task.wait(5.0)
	if mySeq ~= cutsceneSeq then
		return
	end
	tweenProperty(center, "TextTransparency", 1, 0.6, true)
	if mySeq ~= cutsceneSeq then
		return
	end

	-- Adegan 2: Layar Kredit Singkat
	center.Text = "ITK ANOMALIES — Terima kasih telah bermain."
	tweenProperty(center, "TextTransparency", 0, 0.7, true)
	task.wait(3.5)
	if mySeq ~= cutsceneSeq then
		return
	end
	tweenProperty(center, "TextTransparency", 1, 0.6, true)
	if mySeq ~= cutsceneSeq then
		return
	end

	-- Adegan 3: Post-Credit Scene (Kamera Scriptable menghadap meja Pos Satpam)
	local cam = Workspace.CurrentCamera
	local posCamPos: Vector3 = if typeof(payload.posCamPos) == "Vector3"
		then payload.posCamPos
		else (MapWaypoints.LOKET_STAND + Vector3.new(10, 4, -10))
	local posCamLookAt: Vector3 = if typeof(payload.posCamLookAt) == "Vector3"
		then payload.posCamLookAt
		else MapWaypoints.LOKET_LOOK_AT

	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = 68
		cam.CFrame = CFrame.lookAt(posCamPos, posCamLookAt)
	end

	tweenProperty(fade, "BackgroundTransparency", 0.38, 1.0, true)
	if mySeq ~= cutsceneSeq then
		return
	end
	center.Text = "21:55 WITA — POS SATPAM UTAMA ITK\n\nSHIFT 1 — PETUGAS BARU TIBA."
	tweenProperty(center, "TextTransparency", 0, 0.8, true)
	task.wait(2.4)
	if mySeq == cutsceneSeq then
		btn.Visible = true
	end
end

local function updateTujuanCard(hasKey: boolean, collected: number, total: number, canReturn: boolean, building: string)
	local roomName = if building == "Gedung B" then "B-102" else "209"
	local labels = {
		"Temukan kunci",
		"Buka ruang " .. roomName,
		"Kumpulkan bukti",
		"Kembali ke motor patroli",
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
			tujuanProgressLabel.Text = string.format("%d / 3 tujuan utama selesai", math.min(3, doneCount))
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
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_FINAL_ALERT then
			if jurnalNoteLabel then
				jurnalNoteLabel.TextColor3 = COLOR_ALERT_RED
				jurnalNoteLabel.Text = "PERINGATAN: Bukti 3/3 lengkap! Segera kembali ke Motor Patroli di pintu masuk!"
			end
		elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_ENDING and type(payload) == "table" then
			task.spawn(playEndingAndPostCredit, payload)
		end
	end)
end

return Shift5CutsceneController
