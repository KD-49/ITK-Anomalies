--!strict
-- UIController.luau
-- Controller Client yang menghubungkan seluruh antarmuka StarterGui (ITKAnomaliesGui)
-- ke logika gameplay ITK Anomalies (HUD, Loket, Kartu Identitas, Ceklis, Laptop,
-- Interkom, Warung Malam, Gardu Listrik, Laporan Shift, Robux Confirm, Game Over, CCTV).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CampusDatabase = require(Shared:WaitForChild("Config"):WaitForChild("CampusDatabase"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local VisitorGenerator = require(Shared:WaitForChild("Utilities"):WaitForChild("VisitorGenerator"))

local UIController = {}

type ClientInventorySlot = {
	slot: number,
	id: string,
	name: string,
	icon: string,
	price: number,
	sanityRestore: number,
	maxCarry: number,
	description: string,
	count: number,
	shopStock: number,
	cooldownRemaining: number,
}

type ClientInventoryShop = {
	coins: number,
	equippedItemId: string?,
	feedbackMessage: string,
	feedbackSeq: number?,
	waterCooldownRemaining: number,
	slots: { ClientInventorySlot },
}

type ClientChecklistItem = {
	id: number,
	label: string,
	status: string,
}

type ClientCurrentVisitor = {
	profile: VisitorGenerator.ClientVisitorProfile,
	arrivedAtLoket: boolean,
	cardRequested: boolean,
	cardRequestCount: number,
	checklist: { ClientChecklistItem },
	findingsNotes: { string },
	lastPhoneTranscript: string,
}

type ClientShiftReport = {
	shiftNumber: number,
	highestShiftRecord: number,
	totalVisitors: number,
	totalAnomaliesInShift: number,
	correct: number,
	normalAccepted: number,
	anomalyRejected: number,
	anomalyPassed: number,
	normalRejected: number,
	accuracy: number,
	rank: string,
	rankBonus: number,
	salary: number,
	totalCoinsNow: number,
	investigationSummary: {
		building: string?,
		collectedCount: number?,
		totalEvidence: number?,
	}?,
}

type ClientGameOverData = {
	shiftNumber: number?,
	killerName: string?,
	anomalyType: string?,
	explanation: string?,
}

type ClientEvidenceRecord = {
	id: string,
	building: string,
	title: string,
	collected: boolean,
}

type ClientFindingEntry = {
	id: string,
	building: string,
	title: string,
	note: string,
	triggerType: string,
}

type ClientInvestigationState = {
	collectedCount: number,
	totalRegisteredCount: number,
	collectedEvidence: { ClientEvidenceRecord },
	findings: { ClientFindingEntry },
	lastNotification: string?,
	notificationSeq: number?,
}

type ClientState = {
	phase: string,
	shiftNumber: number,
	highestShiftRecord: number,
	clockText: string?,
	visitorIndex: number,
	totalVisitors: number,
	currentVisitor: ClientCurrentVisitor?,
	shiftReport: ClientShiftReport?,
	gameOverData: ClientGameOverData?,
	sanity: number,
	isBlackout: boolean,
	blackoutRemainingSeconds: number,
	isCctvGlitched: boolean,
	lastPhoneResponse: string?,
	inventoryShop: ClientInventoryShop?,
	investigation: ClientInvestigationState?,
}

local COLOR_TAB_ACTIVE = Color3.fromRGB(57, 98, 125)
local COLOR_TAB_INACTIVE = Color3.fromRGB(0, 43, 63)
local COLOR_ICE_WHITE = Color3.fromRGB(242, 252, 255)
local COLOR_DARK_TEAL = Color3.fromRGB(12, 62, 82)
local COLOR_BTN_DISABLED = Color3.fromRGB(52, 74, 86)
local COLOR_TEXT_MUTED = Color3.fromRGB(185, 206, 214)

local COLOR_CARD_NAVY = Color3.fromRGB(15, 26, 64)
local COLOR_CARD_KTP = Color3.fromRGB(40, 129, 220)

local COLOR_ALERT_BLUE = Color3.fromRGB(40, 155, 245)
local COLOR_ALERT_AMBER = Color3.fromRGB(251, 176, 59)

local WIRE_COLORS_6 = {
	{ name = "Merah", color = Color3.fromRGB(225, 45, 45) },
	{ name = "Biru", color = Color3.fromRGB(48, 138, 228) },
	{ name = "Kuning", color = Color3.fromRGB(245, 192, 42) },
	{ name = "Hijau", color = Color3.fromRGB(88, 202, 68) },
	{ name = "Ungu", color = Color3.fromRGB(152, 48, 222) },
	{ name = "Oranye", color = Color3.fromRGB(245, 142, 22) },
}

local function getLocalPlayer(): Player
	local plr = Players.LocalPlayer
	while not plr do
		Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
		plr = Players.LocalPlayer
	end
	return plr
end

local localPlayer: Player = getLocalPlayer()
local playerGui = localPlayer:WaitForChild("PlayerGui")

local sendAction: ((actionType: string, payload: any) -> ())? = nil
local latestState: ClientState? = nil
local lastStateSyncTime = os.clock()

local loketOpen = false
local cardOpen = false
local cardZoomed = false
local laptopOpen = false
local phoneOpen = false
local shopOpen = false
local notesOpen = false
local quirkSubMenuOpen = false
local isAnomalyChasing = false
local biteCutsceneActive = false
local decisionPending = false

local activeComputerTab = 1
local laptopSearchQuery = ""
local isCallingPhone = false
local dialedDigits = ""

local currentSatpamLine = ""
local currentVisitorLine = ""
local displayedVisitorLine = ""
local typingThread: thread? = nil

local screenGui: ScreenGui = nil :: any
local screenUiScale: UIScale? = nil
local hudFrame: Frame = nil :: any
local shiftTitleLabel: TextLabel = nil :: any
local visitorCountLabel: TextLabel = nil :: any
local shopIconBtn: TextButton = nil :: any
local checklistIconBtn: TextButton = nil :: any

local brainFillOverlay: Frame = nil :: any
local sanityPercentLabel: TextLabel = nil :: any
local coinsValueLabel: TextLabel = nil :: any
local lowSanityVignette: Frame = nil :: any
local attackVignetteFrame: Frame = nil :: any

local blackoutBanner: Frame = nil :: any
local blackoutAlertSubLabel: TextLabel = nil :: any
local evidenceToastBanner: Frame = nil :: any
local toastInnerFrame: Frame = nil :: any
local toastTitleLabel: TextLabel = nil :: any
local toastSubLabel: TextLabel = nil :: any

local lastFeedbackShown = ""
local lastFeedbackSeq = 0
local lastInvestigationNotifSeq = 0
local toastSeq = 0

type HotbarSlotUi = {
	button: TextButton,
	stroke: UIStroke?,
	keyLabel: TextLabel?,
	countLabel: TextLabel,
	cooldownOverlay: Frame,
	cooldownLabel: TextLabel,
}
local hotbarContainer: Frame = nil :: any
local hotbarSlots: { [number]: HotbarSlotUi } = {}
local emptyHotbarSlots: { Frame } = {}

local heldItemView: Frame = nil :: any
local heldSpriteHolder: Frame = nil :: any
local heldSprites: { [string]: Frame } = {}
local heldTapUseBtn: TextButton = nil :: any
local useHeldItemBtn: TextButton = nil :: any
local isUsingHeldItemAnim = false

local loketFrame: Frame = nil :: any
local npcNameLabel: TextLabel = nil :: any
local satpamQuestionLabel: TextLabel = nil :: any
local npcSpeechLabel: TextLabel = nil :: any
local quirkSubFrame: Frame = nil :: any
type ChoiceBtnUi = {
	button: TextButton,
	topLine: Frame,
	bottomLine: Frame,
	pointer: TextLabel,
	optionLabel: TextLabel,
}
local loketChoiceButtons: { ChoiceBtnUi } = {}
local selectedChoiceIdx = 1

local cardFrame: Frame = nil :: any
local watermarkContainer: Frame = nil :: any
local itkWatermark: Frame = nil :: any
local garudaWatermark: Frame = nil :: any
local cardTitleLabel: TextLabel = nil :: any
local cardInstitutionLabel: TextLabel = nil :: any
local cardNameLabel: TextLabel = nil :: any
local cardIdLabel: TextLabel = nil :: any
local cardUnitLabel: TextLabel = nil :: any
local cardExtraLabel: TextLabel = nil :: any
local cardExpiryLabel: TextLabel = nil :: any
local closeCardBtn: TextButton = nil :: any

type ChecklistRowUi = {
	row: Frame,
	itemLabel: TextLabel,
	checkBtn: TextButton,
	crossBtn: TextButton,
}
local checklistFrame: Frame = nil :: any
local checklistRows: { ChecklistRowUi } = {}
local findingsNotesLabel: TextLabel = nil :: any

local laptopFrame: Frame = nil :: any
local laptopSearchBox: TextBox = nil :: any
local folderTitleLabel: TextLabel = nil :: any
local folderMetaLabel: TextLabel = nil :: any
local folderPageLabel: TextLabel = nil :: any
local recordsScroll: ScrollingFrame = nil :: any
local rowTemplate: Frame = nil :: any
local tabButtons: { TextButton } = {}

local phoneFrame: Frame = nil :: any
local phoneDialDisplayLabel: TextLabel = nil :: any
local phoneTranscriptLabel: TextLabel = nil :: any

type ShopItemCardUi = {
	itemId: string,
	nameLabel: TextLabel,
	stockLabel: TextLabel,
	descLabel: TextLabel,
	carryLabel: TextLabel,
	buyBtn: TextButton,
}
local shopFrame: Frame = nil :: any
local shopScroll: ScrollingFrame = nil :: any
local shopCoinsLabel: TextLabel = nil :: any
local shopItemCards: { [string]: ShopItemCardUi } = {}

local cctvOverlay: Frame = nil :: any
local cctvControlBar: Frame = nil :: any
local cctvTitleLabel: TextLabel = nil :: any
local cctvHintBanner: Frame = nil :: any
local cctvHintLabel: TextLabel = nil :: any
local cctvBlackoutScreen: Frame = nil :: any
local cctvGlitchScreen: Frame = nil :: any

local wiringFrame: Frame = nil :: any
local wiringStatusLabel: TextLabel = nil :: any
local wireBoard: Frame = nil :: any
local wiringConnectedCount = 0
local activeWiringSessionId: string? = nil
local resetWiringBoardFunc: ((serverRightPerm: { number }?) -> ())? = nil

local gameOverFrame: Frame = nil :: any
local gameOverMetaLabel: TextLabel = nil :: any
local gameOverCauseLabel: TextLabel = nil :: any
local gameOverDescLabel: TextLabel = nil :: any

local resultFrame: Frame = nil :: any
local reportHeaderLabel: TextLabel = nil :: any
local totalVisitorsVal: TextLabel = nil :: any
local totalAnomaliesVal: TextLabel = nil :: any
local anomalyRejectedVal: TextLabel = nil :: any
local anomalyPassedVal: TextLabel = nil :: any
local shift5SummaryBox: Frame = nil :: any
local shift5SummaryTitle: TextLabel = nil :: any
local shift5SummaryDesc: TextLabel = nil :: any
local accuracyVal: TextLabel = nil :: any
local salaryVal: TextLabel = nil :: any
local totalCoinsVal: TextLabel = nil :: any
local rankBonusLabel: TextLabel = nil :: any
local rankLetterLabel: TextLabel = nil :: any

local robuxConfirmFrame: Frame = nil :: any
local robuxCoffeeIcon: Frame = nil :: any
local robuxPentunganIcon: Frame = nil :: any
local robuxItemTitleLabel: TextLabel = nil :: any
local robuxItemTagLabel: TextLabel = nil :: any
local robuxItemDescLabel: TextLabel = nil :: any
local robuxConfirmQuestionLabel: TextLabel = nil :: any
local robuxConfirmBuyBtn: TextButton = nil :: any
local pendingRobuxItemType = ""

local function addCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1.5
	s.Transparency = 0.25
	s.Parent = parent
end

local function setSelectedChoice(activeIdx: number)
	selectedChoiceIdx = activeIdx
	for i, c in ipairs(loketChoiceButtons) do
		local isSel = (i == activeIdx)
		c.topLine.Visible = isSel
		c.bottomLine.Visible = isSel
		c.pointer.Visible = isSel
	end
end

local function updateWiringStatusHeader()
	if not wiringStatusLabel then
		return
	end
	local remSec = if latestState and latestState.blackoutRemainingSeconds
		then latestState.blackoutRemainingSeconds
		else GameConfig.SHIFT.BLACKOUT_TIME_LIMIT
	wiringStatusLabel.Text = string.format("⏳ %d dtk  |  %d / 6", remSec, wiringConnectedCount)
	wiringStatusLabel.TextColor3 = if remSec <= 12 then Color3.fromRGB(255, 95, 95) else COLOR_ALERT_AMBER
end

local function showFeedbackToast(msg: string, isEvidence: boolean?)
	if not evidenceToastBanner or msg == "" then
		return
	end
	toastSeq += 1
	local mySeq = toastSeq
	if isEvidence then
		toastTitleLabel.Text = "Bukti disimpan!"
		toastTitleLabel.TextColor3 = COLOR_ALERT_BLUE
		local stroke = toastInnerFrame:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = COLOR_ALERT_BLUE
		end
	else
		toastTitleLabel.Text = "Informasi Pos"
		toastTitleLabel.TextColor3 = COLOR_ALERT_AMBER
		local stroke = toastInnerFrame:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = COLOR_ALERT_AMBER
		end
	end
	toastSubLabel.Text = msg
	evidenceToastBanner.Visible = true
	task.delay(4.0, function()
		if evidenceToastBanner and toastSeq == mySeq then
			evidenceToastBanner.Visible = false
		end
	end)
end

local function updateDialDisplay()
	if not phoneDialDisplayLabel then
		return
	end
	local chars = { "—", "—", "—" }
	local len = string.len(dialedDigits)
	for i = 1, math.min(3, len) do
		chars[i] = string.sub(dialedDigits, i, i)
	end
	if len > 3 then
		phoneDialDisplayLabel.Text = table.concat({ string.sub(dialedDigits, 1, 1), string.sub(dialedDigits, 2, 2), string.sub(dialedDigits, 3, 3), string.sub(dialedDigits, 4, 4) }, "   ")
	else
		phoneDialDisplayLabel.Text = table.concat(chars, "   ")
	end
end

function UIController.CanUseHotbarSlot(slotIdx: number): boolean
	if not latestState or not latestState.inventoryShop then
		return false
	end
	if latestState.phase ~= "Active" and latestState.phase ~= "WaitingForGate" then
		return false
	end
	if biteCutsceneActive or CameraController.IsCctvOpen() then
		return false
	end
	local slots = latestState.inventoryShop.slots
	local slotData = if slots then slots[slotIdx] else nil
	if not slotData or (slotData.count or 0) <= 0 then
		return false
	end
	local elapsedSinceSync = math.max(0, math.floor(os.clock() - lastStateSyncTime))
	local liveCd = math.max(0, (slotData.cooldownRemaining or 0) - elapsedSinceSync)
	return liveCd <= 0
end

function UIController.GetEquippedItemId(): string?
	local st = latestState
	local invShop = if st then st.inventoryShop else nil
	if not invShop then
		return nil
	end
	local eqId = invShop.equippedItemId
	if not eqId or eqId == "" then
		return nil
	end
	for _, s in ipairs(invShop.slots or {}) do
		if s.id == eqId and (s.count or 0) > 0 then
			return eqId
		end
	end
	return nil
end

local function playHeldEquipPopAnim()
	if not heldSpriteHolder then
		return
	end
	isUsingHeldItemAnim = true
	heldSpriteHolder.Position = UDim2.new(0.5, 16, 0.5, 42)
	heldSpriteHolder.Rotation = 12
	local tw = TweenService:Create(
		heldSpriteHolder,
		TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Position = UDim2.new(0.5, 0, 0.5, 6),
			Rotation = -6,
		}
	)
	tw:Play()
	task.delay(0.15, function()
		isUsingHeldItemAnim = false
	end)
end

function UIController.ToggleEquipSlot(slotIdx: number): boolean
	if not latestState or not latestState.inventoryShop then
		return false
	end
	if latestState.phase == "GameOver" or biteCutsceneActive or CameraController.IsCctvOpen() then
		return false
	end
	local invShop = latestState.inventoryShop
	local slots = invShop.slots
	local slotData = if slots then slots[slotIdx] else nil
	if not slotData or (slotData.count or 0) <= 0 then
		return false
	end

	local targetId = slotData.id
	local curEq = UIController.GetEquippedItemId()
	local nextEq: string? = if curEq == targetId then nil else targetId
	invShop.equippedItemId = nextEq
	AudioController.PlayKeypadBeepSound()
	UIController.Refresh()
	if nextEq ~= nil then
		playHeldEquipPopAnim()
	end
	if sendAction then
		sendAction(RemoteNames.ACTIONS.EQUIP_ITEM, {
			itemId = nextEq or "",
		})
	end
	return true
end

function UIController.CanTriggerHeldItemFromWorldClick(): boolean
	if UIController.GetEquippedItemId() == nil then
		return false
	end
	if not latestState or (latestState.phase ~= "Active" and latestState.phase ~= "WaitingForGate") then
		return false
	end
	if biteCutsceneActive or CameraController.IsCctvOpen() then
		return false
	end
	local anyModalOpen = (loketFrame ~= nil and loketFrame.Visible)
		or (cardFrame ~= nil and cardFrame.Visible)
		or (checklistFrame ~= nil and checklistFrame.Visible)
		or (laptopFrame ~= nil and laptopFrame.Visible)
		or (phoneFrame ~= nil and phoneFrame.Visible)
		or (shopFrame ~= nil and shopFrame.Visible)
		or (wiringFrame ~= nil and wiringFrame.Visible)
		or (resultFrame ~= nil and resultFrame.Visible)
		or (robuxConfirmFrame ~= nil and robuxConfirmFrame.Visible)
		or (gameOverFrame ~= nil and gameOverFrame.Visible)
	return not anyModalOpen
end

function UIController.UseEquippedItem(): boolean
	if isUsingHeldItemAnim then
		return false
	end
	local eqId = UIController.GetEquippedItemId()
	if not eqId or not latestState or not latestState.inventoryShop then
		return false
	end
	if biteCutsceneActive or CameraController.IsCctvOpen() then
		return false
	end
	if latestState.phase ~= "Active" and latestState.phase ~= "WaitingForGate" then
		showFeedbackToast("Item hanya dapat digunakan saat sedang bertugas di shift!", false)
		return false
	end

	local slotIdx: number? = nil
	local slotData: ClientInventorySlot? = nil
	for idx, s in ipairs(latestState.inventoryShop.slots or {}) do
		if s.id == eqId then
			slotIdx = idx
			slotData = s
			break
		end
	end
	if not slotIdx or not slotData or (slotData.count or 0) <= 0 then
		return false
	end

	local elapsedSinceSync = math.max(0, math.floor(os.clock() - lastStateSyncTime))
	local liveCd = math.max(0, (slotData.cooldownRemaining or 0) - elapsedSinceSync)
	if liveCd > 0 then
		showFeedbackToast(string.format("%s masih cooldown (%d detik lagi)!", slotData.name, liveCd), false)
		return false
	end

	isUsingHeldItemAnim = true
	if eqId == "Pentungan" then
		AudioController.PlayKeypadBeepSound()
		if heldSpriteHolder then
			local windUp = TweenService:Create(
				heldSpriteHolder,
				TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Position = UDim2.new(0.5, 12, 0.5, -10),
					Rotation = 12,
				}
			)
			windUp:Play()
			task.delay(0.06, function()
				if heldSpriteHolder then
					local swing = TweenService:Create(
						heldSpriteHolder,
						TweenInfo.new(0.09, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
						{
							Position = UDim2.new(0.5, -38, 0.5, 16),
							Rotation = -46,
						}
					)
					swing:Play()
				end
			end)
			task.delay(0.17, function()
				if heldSpriteHolder then
					local recover = TweenService:Create(
						heldSpriteHolder,
						TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{
							Position = UDim2.new(0.5, 0, 0.5, 6),
							Rotation = -6,
						}
					)
					recover:Play()
				end
				task.delay(0.13, function()
					isUsingHeldItemAnim = false
				end)
			end)
		else
			task.delay(0.25, function()
				isUsingHeldItemAnim = false
			end)
		end
	else
		AudioController.PlayItemConsumeSound()
		if heldSpriteHolder then
			local sipUp = TweenService:Create(
				heldSpriteHolder,
				TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Position = UDim2.new(0.5, -26, 0.5, -24),
					Rotation = -26,
				}
			)
			sipUp:Play()
			task.delay(0.22, function()
				if heldSpriteHolder then
					local lowerDown = TweenService:Create(
						heldSpriteHolder,
						TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{
							Position = UDim2.new(0.5, 0, 0.5, 6),
							Rotation = -6,
						}
					)
					lowerDown:Play()
				end
				task.delay(0.14, function()
					isUsingHeldItemAnim = false
				end)
			end)
		else
			task.delay(0.28, function()
				isUsingHeldItemAnim = false
			end)
		end
	end

	if sendAction then
		sendAction(RemoteNames.ACTIONS.USE_ITEM, { itemId = eqId })
	end
	return true
end

local function playVisitorDialogueWithTyping(satpamQuestion: string, visitorAnswer: string, withDelay: boolean)
	if typingThread then
		task.cancel(typingThread)
		typingThread = nil
	end

	currentSatpamLine = satpamQuestion
	currentVisitorLine = visitorAnswer

	if not withDelay then
		displayedVisitorLine = visitorAnswer
		UIController.Refresh()
		return
	end

	displayedVisitorLine = "..."
	UIController.Refresh()

	typingThread = task.spawn(function()
		task.wait(0.45)
		local totalLen = string.len(visitorAnswer)
		for i = 1, totalLen do
			displayedVisitorLine = string.sub(visitorAnswer, 1, i)
			local st = latestState
			local curVis = if st then st.currentVisitor else nil
			if npcSpeechLabel and curVis and curVis.profile then
				npcSpeechLabel.Text = displayedVisitorLine
			end
			if i % 3 == 1 then
				AudioController.PlayDialogueTypeSound()
			end
			task.wait(0.024)
		end
		displayedVisitorLine = visitorAnswer
		typingThread = nil
		UIController.Refresh()
	end)
end

local FOLDER_META = {
	{ title = "Asrama", code = "ASR / 01" },
	{ title = "Pinjam ruang", code = "RNG / 02" },
	{ title = "Kegiatan", code = "KGT / 03" },
	{ title = "Dosen & staf", code = "STF / 04" },
	{ title = "Paket & teknisi", code = "PKT / 05" },
}

local function refreshLaptopContent()
	if not laptopFrame or not laptopFrame.Visible then
		return
	end

	for i, btn in ipairs(tabButtons) do
		btn.BackgroundColor3 = if i == activeComputerTab then COLOR_TAB_ACTIVE else COLOR_TAB_INACTIVE
	end

	for _, child in ipairs(recordsScroll:GetChildren()) do
		if child:IsA("Frame") and child ~= rowTemplate then
			child:Destroy()
		end
	end

	type LaptopRecord = {
		title: string,
		sub1: string,
		sub2: string,
		note: string,
		badge: string?,
	}
	local rawLines: { LaptopRecord } = {}

	if activeComputerTab == 1 then
		for _, r in ipairs(CampusDatabase.PenghuniAsrama) do
			table.insert(rawLines, {
				title = r.nama,
				sub1 = "NIM: " .. r.nim .. "  ·  " .. r.prodi,
				sub2 = "Kamar: " .. r.kamar .. "  |  Masa Berlaku: " .. r.masaBerlaku,
				note = r.keterangan,
				badge = "No. Telp: " .. r.nomorTelepon,
			})
		end
	elseif activeComputerTab == 2 then
		for _, r in ipairs(CampusDatabase.PeminjamanRuangan) do
			table.insert(rawLines, {
				title = r.peminjam,
				sub1 = "NIM: " .. r.nim .. "  ·  " .. r.prodi,
				sub2 = "Ruang: " .. r.ruang .. "  |  Jam: " .. r.jam,
				note = r.keperluan,
				badge = nil,
			})
		end
	elseif activeComputerTab == 3 then
		for _, r in ipairs(CampusDatabase.JadwalKegiatan) do
			table.insert(rawLines, {
				title = r.organisasi,
				sub1 = "PJ: " .. r.penanggungJawab .. " (NIM: " .. r.nim .. ")",
				sub2 = "Ruang: " .. r.ruang .. "  |  Jam: " .. r.jam,
				note = "Tamu: " .. (r.tamuUndangan or "-"),
				badge = nil,
			})
		end
	elseif activeComputerTab == 4 then
		for _, r in ipairs(CampusDatabase.DosenDanStaf) do
			table.insert(rawLines, {
				title = r.nama,
				sub1 = "ID: " .. r.idStaf .. "  ·  " .. r.unit,
				sub2 = "Lokasi: " .. r.ruang,
				note = "Jadwal: " .. r.jadwal,
				badge = nil,
			})
		end
	else
		for _, r in ipairs(CampusDatabase.PaketDanPerbaikan) do
			local petName = r.petugas
			table.insert(rawLines, {
				title = petName,
				sub1 = "[" .. r.kategori .. "]  |  ID: " .. r.idPetugas,
				sub2 = "Tujuan/Penerima: " .. r.penerima,
				note = r.detail,
				badge = nil,
			})
		end
	end

	local query = string.lower(laptopSearchQuery)
	local filtered: { LaptopRecord } = {}
	for _, item in ipairs(rawLines) do
		local haystack = string.lower(item.title .. " " .. item.sub1 .. " " .. item.sub2 .. " " .. item.note .. " " .. (item.badge or ""))
		if query == "" or string.find(haystack, query, 1, true) then
			table.insert(filtered, item)
		end
	end

	local meta = FOLDER_META[activeComputerTab] or FOLDER_META[1]
	folderTitleLabel.Text = meta.title
	folderMetaLabel.Text = string.format("%s  ·  %d catatan", meta.code, #filtered)
	folderPageLabel.Text = string.format("Folder %02d / 05", activeComputerTab)

	for idx, item in ipairs(filtered) do
		local row = rowTemplate:Clone()
		row.Name = "RecordRow_" .. tostring(idx)
		row.LayoutOrder = idx
		row.Visible = true
		row.Parent = recordsScroll

		local idxLbl = row:FindFirstChild("IndexLabel") :: TextLabel?
		local tLbl = row:FindFirstChild("RecordTitleLabel") :: TextLabel?
		local s1Lbl = row:FindFirstChild("RecordSub1Label") :: TextLabel?
		local s2Lbl = row:FindFirstChild("RecordSub2Label") :: TextLabel?
		local nLbl = row:FindFirstChild("RecordNoteLabel") :: TextLabel?
		local pBadge = row:FindFirstChild("PhoneBadge") :: Frame?
		local pBadgeLbl = if pBadge then pBadge:FindFirstChild("PhoneBadgeLabel") :: TextLabel? else nil

		if idxLbl then
			idxLbl.Text = string.format("%02d", idx)
		end
		if tLbl then
			tLbl.Text = item.title
		end
		if s1Lbl then
			s1Lbl.Text = item.sub1
		end
		if s2Lbl then
			s2Lbl.Text = item.sub2
		end
		if nLbl then
			-- Highlight jam atau keterangan penting dengan warna emas halus ala desain
			local highlighted = string.gsub(item.note, "(%d%d:%d%d)", "<font color='#FBB03B'>%1</font>")
			highlighted = string.gsub(highlighted, "(Tidak ada tamu luar)", "<font color='#FBB03B'>%1</font>")
			nLbl.Text = highlighted
		end
		if pBadge and pBadgeLbl then
			if item.badge and item.badge ~= "" then
				pBadge.Visible = true
				pBadgeLbl.Text = item.badge
			else
				pBadge.Visible = false
			end
		end
	end
end

local function refreshShopContent()
	local st = latestState
	local invState = if st then st.inventoryShop else nil
	if not shopFrame or not invState then
		return
	end

	shopCoinsLabel.Text = tostring(invState.coins or 0)
	local isPostShiftLobby = (st :: ClientState).phase == "Result"

	for _, slotData in ipairs(invState.slots or {}) do
		local card = shopItemCards[slotData.id]
		if card then
			local maxInWarung = if slotData.id == "Pentungan" then 1 else slotData.maxCarry
			card.nameLabel.Text = slotData.name
			card.stockLabel.Text = string.format("Stok: %d", slotData.shopStock or 0)
			card.carryLabel.Text = string.format("Tas: %d/%d", slotData.count or 0, maxInWarung)

			if slotData.id == "Pentungan" then
				card.descLabel.Text = "Mengusir Anomali <font color='#FBB03B'>1x</font>"
			else
				card.descLabel.Text = string.format("Memulihkan <font color='#FBB03B'>+%d%%</font> Sanity", slotData.sanityRestore or 0)
			end

			local canBuy = isPostShiftLobby
				and ((slotData.shopStock or 0) > 0)
				and ((slotData.count or 0) < maxInWarung)
				and ((invState.coins or 0) >= (slotData.price or 0))

			if (slotData.shopStock or 0) <= 0 then
				card.buyBtn.Text = "Habis"
				card.buyBtn.BackgroundColor3 = COLOR_BTN_DISABLED
				card.buyBtn.TextColor3 = COLOR_TEXT_MUTED
			elseif (slotData.count or 0) >= maxInWarung then
				card.buyBtn.Text = "Penuh"
				card.buyBtn.BackgroundColor3 = COLOR_BTN_DISABLED
				card.buyBtn.TextColor3 = COLOR_TEXT_MUTED
			elseif not isPostShiftLobby then
				card.buyBtn.Text = string.format("%d Coins", slotData.price or 0)
				card.buyBtn.BackgroundColor3 = COLOR_BTN_DISABLED
				card.buyBtn.TextColor3 = COLOR_TEXT_MUTED
			else
				card.buyBtn.Text = string.format("%d Coins", slotData.price or 0)
				card.buyBtn.BackgroundColor3 = if canBuy then COLOR_ICE_WHITE else COLOR_BTN_DISABLED
				card.buyBtn.TextColor3 = if canBuy then COLOR_DARK_TEAL else COLOR_TEXT_MUTED
			end
		end
	end
end

local function updateCardAppearance(cardType: string, institusi: string, hasWatermark: boolean?)
	local isKtp = (string.find(string.upper(cardType), "KTP", 1, true) ~= nil)
		and (string.find(string.upper(cardType), "KTM", 1, true) == nil)
	local showWm = (hasWatermark ~= false)
	if watermarkContainer then
		watermarkContainer.Visible = showWm
	end
	if isKtp then
		cardFrame.BackgroundColor3 = COLOR_CARD_KTP
		if itkWatermark then
			itkWatermark.Visible = false
		end
		if garudaWatermark then
			garudaWatermark.Visible = showWm
		end
	else
		cardFrame.BackgroundColor3 = COLOR_CARD_NAVY
		if itkWatermark then
			itkWatermark.Visible = showWm
		end
		if garudaWatermark then
			garudaWatermark.Visible = false
		end
	end
end

local function applyCardZoomState(zoomed: boolean)
	if not cardFrame then
		return
	end
	if zoomed then
		cardFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		cardFrame.Position = UDim2.new(0.5, 0, 0.46, 0)
		cardFrame.Size = UDim2.new(0, 520, 0, 335)
		if closeCardBtn then
			closeCardBtn.Visible = true
		end
	else
		cardFrame.AnchorPoint = Vector2.new(0, 0)
		cardFrame.Position = UDim2.new(0, 20, 0.14, 0)
		cardFrame.Size = UDim2.new(0, 296, 0, 191)
		if closeCardBtn then
			closeCardBtn.Visible = false
		end
	end
end

function UIController.Refresh()
	if not latestState then
		return
	end

	local invState = latestState.inventoryShop
	local coinsNow = if invState then invState.coins or 0 else 0
	local cctvOpen = CameraController.IsCctvOpen()
	local isPostShiftLobby = (latestState.phase == "Result")
	local isGameOver = (latestState.phase == "GameOver")
	local hideModalsForChase = isAnomalyChasing or biteCutsceneActive

	-- 1. HUD Visibilitas & Header Tengah Atas (tanpa Rekor/Bukti saat shift; tetap terlihat saat dikejar agar bisa pegang Pentungan)
	if hudFrame then
		hudFrame.Visible = (not cctvOpen) and (not biteCutsceneActive) and (not isGameOver)
	end

	shiftTitleLabel.Text = string.format("Shift %d", latestState.shiftNumber or 1)
	if latestState.phase == "WaitingForGate" then
		visitorCountLabel.Text = "Buka Gerbang [Tahan E]"
	else
		visitorCountLabel.Text = string.format(
			"Pengunjung %d/%d",
			latestState.visitorIndex or 0,
			latestState.totalVisitors or 2
		)
	end

	local invg = latestState.investigation

	-- 2. Kiri Bawah: Coins & Sanity
	coinsValueLabel.Text = tostring(coinsNow)

	if invState and invState.feedbackMessage and invState.feedbackMessage ~= "" then
		local fbSeq = invState.feedbackSeq or 0
		if
			(fbSeq > 0 and fbSeq ~= lastFeedbackSeq) or (fbSeq == 0 and invState.feedbackMessage ~= lastFeedbackShown)
		then
			lastFeedbackSeq = fbSeq
			lastFeedbackShown = invState.feedbackMessage
			showFeedbackToast(invState.feedbackMessage, false)
		end
	end

	if invg and invg.lastNotification and invg.lastNotification ~= "" then
		local invSeq = invg.notificationSeq or 0
		if invSeq > 0 and invSeq ~= lastInvestigationNotifSeq then
			lastInvestigationNotifSeq = invSeq
			showFeedbackToast(invg.lastNotification, true)
			AudioController.PlayKeypadBeepSound()
		end
	end

	local curVis = latestState.currentVisitor
	local canOpenLoket = (curVis ~= nil and curVis.arrivedAtLoket == true)
	if not curVis or not curVis.arrivedAtLoket then
		loketOpen = false
		cardOpen = false
		quirkSubMenuOpen = false
	end

	loketFrame.Visible = loketOpen and canOpenLoket and not cctvOpen and not hideModalsForChase
	if quirkSubFrame then
		quirkSubFrame.Visible = quirkSubMenuOpen and loketFrame.Visible
	end
	cardFrame.Visible = cardOpen and canOpenLoket and not cctvOpen and not hideModalsForChase
	laptopFrame.Visible = laptopOpen and not cctvOpen and not hideModalsForChase
	phoneFrame.Visible = phoneOpen and not cctvOpen and not hideModalsForChase
	shopFrame.Visible = shopOpen and not cctvOpen and not hideModalsForChase and not isGameOver
	cctvOverlay.Visible = cctvOpen

	-- 3. Ikon Kanan Atas & Panel Ceklis Kertas
	if checklistIconBtn then
		checklistIconBtn.Visible = not cctvOpen and not hideModalsForChase and not isGameOver
	end
	if shopIconBtn then
		shopIconBtn.Visible = not cctvOpen and not hideModalsForChase and not isGameOver
	end
	checklistFrame.Visible = notesOpen and not cctvOpen and not hideModalsForChase and not isGameOver

	if checklistFrame.Visible then
		local noteSections: { string } = {}
		if curVis then
			local cl = curVis.checklist or {}
			for i, rowUi in ipairs(checklistRows) do
				local item = cl[i]
				if item then
					rowUi.row.Visible = true
					rowUi.itemLabel.Text = "* " .. item.label
					if item.status == "Cocok" then
						rowUi.checkBtn.Text = "✓"
						rowUi.checkBtn.TextColor3 = Color3.fromRGB(28, 132, 54)
						rowUi.crossBtn.Text = ""
					elseif item.status == "Janggal" then
						rowUi.checkBtn.Text = ""
						rowUi.crossBtn.Text = "✕"
						rowUi.crossBtn.TextColor3 = Color3.fromRGB(185, 34, 34)
					elseif item.status == "Dilakukan" then
						rowUi.checkBtn.Text = "•"
						rowUi.checkBtn.TextColor3 = Color3.fromRGB(115, 88, 36)
						rowUi.crossBtn.Text = ""
					else
						rowUi.checkBtn.Text = ""
						rowUi.crossBtn.Text = ""
					end
				else
					rowUi.row.Visible = false
				end
			end

			local notesList = curVis.findingsNotes or {}
			if #notesList > 0 then
				table.insert(noteSections, "Catatan Temuan:\n• " .. table.concat(notesList, "\n• "))
			else
				table.insert(noteSections, "Catatan Temuan:\n(Periksa pengunjung di loket)")
			end
		else
			local defaultLabels = {
				"1. Kartu Identitas (KTM / KTP)",
				"2. Penampilan & Sikap",
				"3. Keperluan Masuk",
				"4. Data Laptop Kampus",
				"5. Asrama & CCTV",
			}
			for i, rowUi in ipairs(checklistRows) do
				rowUi.row.Visible = true
				rowUi.itemLabel.Text = "* " .. (defaultLabels[i] or "")
				rowUi.checkBtn.Text = ""
				rowUi.crossBtn.Text = ""
			end
			table.insert(noteSections, "Menunggu pengunjung berikutnya tiba di loket...")
		end

		if invg then
			local invgLines: { string } = {}
			for _, ev in ipairs(invg.collectedEvidence or {}) do
				table.insert(invgLines, string.format("✓ [%s] %s", ev.building, ev.title))
			end
			for _, f in ipairs(invg.findings or {}) do
				if f.triggerType ~= "Evidence" then
					local detail = if f.note ~= "" then (" — " .. f.note) else ""
					table.insert(invgLines, string.format("• [%s] %s%s", f.building, f.title, detail))
				end
			end
			if #invgLines > 0 or (invg.totalRegisteredCount or 0) > 0 then
				local header = string.format(
					"Investigasi Kampus (%d/%d Bukti):",
					invg.collectedCount or 0,
					invg.totalRegisteredCount or 0
				)
				local body = if #invgLines > 0
					then table.concat(invgLines, "\n")
					else "(Belum ada bukti/temuan Gedung A & B)"
				table.insert(noteSections, header .. "\n" .. body)
			end
		end

		findingsNotesLabel.Text = table.concat(noteSections, "\n\n")
	end

	-- 4. Update Brain Sanity & Vignette < 30%
	local sanity = latestState.sanity or 100
	if sanityPercentLabel then
		sanityPercentLabel.Text = string.format("%d%%", math.floor(sanity))
		sanityPercentLabel.TextColor3 = if sanity <= 30
			then Color3.fromRGB(255, 195, 195)
			else Color3.fromRGB(255, 255, 255)
	end
	if brainFillOverlay then
		brainFillOverlay.BackgroundTransparency = if sanity <= 30
			then 0.45
			elseif sanity <= 60 then 0.76
			else 1.0
	end
	if lowSanityVignette then
		lowSanityVignette.Visible = (sanity < 30) and (latestState.phase == "Active")
	end

	-- 5. Tengah Bawah: Hotbar Inventory & Tampilan Pixel Item yang Dipegang di Tangan
	local equippedId = UIController.GetEquippedItemId()
	local equippedLiveCd = 0
	if invState and invState.slots then
		local anyOwned = false
		local elapsedSinceSync = math.max(0, math.floor(os.clock() - lastStateSyncTime))

		for idx, slotData in ipairs(invState.slots) do
			local slotUi = hotbarSlots[idx]
			if slotUi then
				local owned = (slotData.count or 0) > 0
				local isEquipped = owned and (equippedId == slotData.id)
				slotUi.button.Visible = owned
				if owned then
					anyOwned = true
					slotUi.countLabel.Text = "x" .. tostring(slotData.count)
					slotUi.button.BackgroundColor3 = if isEquipped
						then Color3.fromRGB(22, 80, 99)
						else Color3.fromRGB(38, 42, 48)
					slotUi.button.BackgroundTransparency = if isEquipped then 0.05 else 0.28
					if slotUi.stroke then
						slotUi.stroke.Color = if isEquipped then COLOR_ALERT_AMBER else Color3.fromRGB(95, 110, 120)
						slotUi.stroke.Thickness = if isEquipped then 2.4 else 1.4
						slotUi.stroke.Transparency = if isEquipped then 0.0 else 0.35
					end
					if slotUi.keyLabel then
						slotUi.keyLabel.TextColor3 = if isEquipped
							then COLOR_ALERT_AMBER
							else Color3.fromRGB(168, 194, 204)
					end

					local liveCd = math.max(0, (slotData.cooldownRemaining or 0) - elapsedSinceSync)
					if isEquipped then
						equippedLiveCd = liveCd
					end
					if liveCd > 0 then
						slotUi.cooldownOverlay.Visible = true
						slotUi.cooldownLabel.Text = tostring(liveCd) .. "s"
					else
						slotUi.cooldownOverlay.Visible = false
					end
				end
			end
		end

		for _, emptySlot in ipairs(emptyHotbarSlots) do
			emptySlot.Visible = anyOwned
		end
		hotbarContainer.Visible = anyOwned and not cctvOpen and not biteCutsceneActive and not isGameOver
	else
		hotbarContainer.Visible = false
	end

	-- 6. Banner Mati Listrik + Hitung Mundur & Layar CCTV
	local isBlackoutNow = (latestState.isBlackout == true)
		and (latestState.phase == "Active")
		and not biteCutsceneActive
	local remSec = latestState.blackoutRemainingSeconds or 0
	local isGlitchedNow = (latestState.isCctvGlitched == true)

	if blackoutBanner then
		blackoutBanner.Visible = isBlackoutNow
		blackoutAlertSubLabel.Text =
			string.format("Sambungkan kabel sesuai warna di gardu listrik. (%d detik)", remSec)
	end
	if wiringFrame and wiringFrame.Visible then
		if not isBlackoutNow then
			wiringFrame.Visible = false
		else
			updateWiringStatusHeader()
		end
	end

	if cctvBlackoutScreen then
		cctvBlackoutScreen.Visible = cctvOpen and isBlackoutNow
	end
	if cctvGlitchScreen then
		cctvGlitchScreen.Visible = cctvOpen and not isBlackoutNow and isGlitchedNow
	end

	if cctvOpen then
		cctvTitleLabel.Text = CameraController.GetCurrentCctvName()
		local hintText = if curVis and curVis.profile then curVis.profile.cctvHintText else nil
		if hintText and not isBlackoutNow and (CameraController.GetCurrentCctvIndex() == 1 or isGlitchedNow) then
			cctvHintBanner.Visible = true
			cctvHintLabel.Text = hintText
		else
			cctvHintBanner.Visible = false
		end
	else
		cctvHintBanner.Visible = false
	end

	-- 7. Transkrip Telepon Asrama
	if phoneTranscriptLabel and not isCallingPhone then
		local resp = latestState.lastPhoneResponse
			or "Ketik 3 digit nomor telepon kamar asrama.\nLihat nomor di folder Asrama, lalu tekan Panggil."
		phoneTranscriptLabel.Text = resp
		if string.find(resp, "SALAH NOMOR", 1, true) then
			phoneTranscriptLabel.TextColor3 = Color3.fromRGB(255, 130, 130)
		elseif string.find(resp, "GAGAL TERHUBUNG", 1, true) then
			phoneTranscriptLabel.TextColor3 = Color3.fromRGB(251, 198, 102)
		elseif string.find(resp, "TERHUBUNG", 1, true) then
			phoneTranscriptLabel.TextColor3 = Color3.fromRGB(145, 236, 165)
		else
			phoneTranscriptLabel.TextColor3 = Color3.fromRGB(235, 243, 246)
		end
	end

	-- 8. Dialog Loket & Kartu Identitas
	if curVis and curVis.profile then
		local p = curVis.profile
		npcNameLabel.Text = p.displayName

		if currentVisitorLine == "" then
			currentSatpamLine = ""
			currentVisitorLine = p.greeting
			displayedVisitorLine = p.greeting
		end

		if currentSatpamLine ~= "" then
			satpamQuestionLabel.Visible = true
			satpamQuestionLabel.Text = 'Satpam: "' .. currentSatpamLine .. '"'
			npcSpeechLabel.Position = UDim2.new(0, 24, 0, 66)
			npcSpeechLabel.Size = UDim2.new(1, -56, 0, 114)
		else
			satpamQuestionLabel.Visible = false
			npcSpeechLabel.Position = UDim2.new(0, 24, 0, 32)
			npcSpeechLabel.Size = UDim2.new(1, -56, 0, 148)
		end

		npcSpeechLabel.Text = displayedVisitorLine

		local c = p.card
		if c then
			updateCardAppearance(c.cardType, c.institusi, c.hasWatermark)
			cardTitleLabel.Text = c.cardType
			cardInstitutionLabel.Text = c.institusi
			cardNameLabel.Text = c.nama
			cardIdLabel.Text = c.labelNomorId .. ": " .. c.nomorId
			cardUnitLabel.Text = c.prodiAtauUnit
			local extraText = c.angkatanAtauRuang or ""
			if c.cardCount and c.cardCount > 1 then
				extraText = extraText .. string.format(" (%d Kartu)", c.cardCount)
			end
			cardExtraLabel.Text = extraText
			cardExpiryLabel.Text = c.masaBerlaku
		else
			updateCardAppearance("KTM", "INSTITUT TEKNOLOGI KALIMANTAN", true)
			cardTitleLabel.Text = "KARTU IDENTITAS"
			cardInstitutionLabel.Text = ""
			cardNameLabel.Text = "Mengambil kartu identitas..."
			cardIdLabel.Text = ""
			cardUnitLabel.Text = ""
			cardExtraLabel.Text = ""
			cardExpiryLabel.Text = "00/00"
		end
	end

	refreshLaptopContent()
	refreshShopContent()

	-- 9. Laporan Selesai Shift (Termasuk Kotak Ringkasan Investigasi Shift 5)
	local showResult = (isPostShiftLobby and latestState.shiftReport ~= nil)
	resultFrame.Visible = showResult and not shopOpen
	local r = latestState.shiftReport
	if showResult and r then
		reportHeaderLabel.Text = string.format("Pos Satpam ITK  /  Shift %02d", r.shiftNumber or 1)
		totalVisitorsVal.Text = string.format("%d orang", r.totalVisitors or 0)
		totalAnomaliesVal.Text = tostring(r.totalAnomaliesInShift or 0)
		anomalyRejectedVal.Text = tostring(r.anomalyRejected or 0)
		anomalyPassedVal.Text = tostring(r.anomalyPassed or 0)
		accuracyVal.Text = string.format("%d%%", r.accuracy or 0)
		salaryVal.Text = string.format("+%d Coins", r.salary or 0)
		totalCoinsVal.Text = string.format("%d Coins", r.totalCoinsNow or coinsNow)
		rankBonusLabel.Text = string.format("Bonus peringkat %s: +%d Coins", tostring(r.rank or "D"), r.rankBonus or 0)
		rankLetterLabel.Text = tostring(r.rank or "D")

		if r.investigationSummary then
			local bName = tostring(r.investigationSummary.building or "Gedung")
			local cnt = tonumber(r.investigationSummary.collectedCount) or 3
			local tot = tonumber(r.investigationSummary.totalEvidence) or 3
			shift5SummaryBox.Visible = true
			shift5SummaryTitle.Text = string.format("INVESTIGASI SELESAI · BUKTI %d / %d", cnt, tot)
			shift5SummaryDesc.Text = string.format(
				"%s telah diperiksa. Catatan, rekaman, dan foto berhasil dibawa kembali ke pos satpam.",
				bName
			)
		else
			shift5SummaryBox.Visible = false
		end
	end

	local showGameOver = (isGameOver and latestState.gameOverData ~= nil)
	if not showGameOver then
		gameOverFrame.Visible = false
	end

	local anyModalPanelOpen = loketFrame.Visible
		or cardFrame.Visible
		or checklistFrame.Visible
		or laptopFrame.Visible
		or phoneFrame.Visible
		or shopFrame.Visible
		or (wiringFrame ~= nil and wiringFrame.Visible)
		or resultFrame.Visible
		or (robuxConfirmFrame ~= nil and robuxConfirmFrame.Visible)
		or gameOverFrame.Visible
		or cctvOpen
	CameraController.SetCursorPanelForcedFree(anyModalPanelOpen)

	-- Update tampilan pixel-art barang yang sedang dipegang di tangan kanan bawah
	if heldItemView then
		local showHeld = (equippedId ~= nil)
			and (not cctvOpen)
			and (not biteCutsceneActive)
			and (not isGameOver)
			and (not anyModalPanelOpen)
		heldItemView.Visible = showHeld
		if showHeld and equippedId then
			for idKey, sprFrame in pairs(heldSprites) do
				sprFrame.Visible = (idKey == equippedId)
			end
			if useHeldItemBtn then
				local isTouchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
				if equippedLiveCd > 0 then
					useHeldItemBtn.Text = string.format("Cooldown %ds", equippedLiveCd)
					useHeldItemBtn.BackgroundColor3 = COLOR_BTN_DISABLED
					useHeldItemBtn.TextColor3 = COLOR_TEXT_MUTED
				elseif isPostShiftLobby then
					useHeldItemBtn.Text = "Dipegang"
					useHeldItemBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
					useHeldItemBtn.TextColor3 = COLOR_TEXT_MUTED
				elseif equippedId == "Pentungan" then
					useHeldItemBtn.Text = if isTouchOnly then "Ayunkan [Ketuk]" else "Ayunkan [Klik / F]"
					useHeldItemBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
					useHeldItemBtn.TextColor3 = COLOR_ICE_WHITE
				else
					useHeldItemBtn.Text = if isTouchOnly then "Gunakan [Ketuk]" else "Gunakan [Klik / F]"
					useHeldItemBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
					useHeldItemBtn.TextColor3 = COLOR_ICE_WHITE
				end
			end
		end
	end
end

function UIController.CloseAllPanels()
	local focusedBox = UserInputService:GetFocusedTextBox()
	if focusedBox then
		focusedBox:ReleaseFocus()
	end
	CameraController.StopCctv()
	loketOpen = false
	cardOpen = false
	laptopOpen = false
	phoneOpen = false
	shopOpen = false
	notesOpen = false
	quirkSubMenuOpen = false
	if wiringFrame then
		wiringFrame.Visible = false
	end
	activeWiringSessionId = nil
	if robuxConfirmFrame then
		robuxConfirmFrame.Visible = false
	end
	UIController.Refresh()
end

function UIController.OnCutsceneEvent(cutsceneType: string, payload: any)
	payload = if type(payload) == "table" then payload else {}

	if cutsceneType == RemoteNames.CUTSCENE.CHASE_START then
		isAnomalyChasing = true
		biteCutsceneActive = false
		UIController.CloseAllPanels()
		AudioController.PlayChaseAlertSound()
		showFeedbackToast(
			string.format(
				"⚠️ BAHAYA! %s (%s) berbalik mengejarmu! Pegang [4] & ayunkan Pentungan!",
				tostring(payload.killerName or "Anomali"),
				tostring(payload.anomalyType or "Anomali Agresif")
			),
			false
		)
	elseif cutsceneType == RemoteNames.CUTSCENE.CHASE_CAUGHT then
		isAnomalyChasing = false
		biteCutsceneActive = true
		UIController.CloseAllPanels()
		AudioController.PlayBiteAttackSound()

		if attackVignetteFrame then
			attackVignetteFrame.Visible = true
		end
		local rawNpc: unknown = payload.npcModel
		local npcModel: Model? = if typeof(rawNpc) == "Instance" and rawNpc:IsA("Model") then rawNpc else nil
		CameraController.PlayAttackCutscene(npcModel, GameConfig.CHASE.CAUGHT_TO_GAMEOVER_DELAY)

		task.delay(GameConfig.CHASE.CAUGHT_TO_GAMEOVER_DELAY, function()
			if attackVignetteFrame then
				attackVignetteFrame.Visible = false
			end
		end)
	elseif cutsceneType == RemoteNames.CUTSCENE.CHASE_DEFENDED then
		isAnomalyChasing = false
		biteCutsceneActive = false
		AudioController.StopHorrorSounds()
		CameraController.StopAttackCutscene()
		if attackVignetteFrame then
			attackVignetteFrame.Visible = false
		end
		AudioController.PlayItemConsumeSound()
		UIController.Refresh()
	elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_ENDING then
		UIController.CloseAllPanels()
		if screenGui then
			screenGui.Enabled = false
		end
	end
end

function UIController.TriggerJumpscare(data: any)
	isAnomalyChasing = false
	biteCutsceneActive = false
	decisionPending = false
	activeWiringSessionId = nil
	UIController.CloseAllPanels()
	CameraController.StopAttackCutscene()
	if attackVignetteFrame then
		attackVignetteFrame.Visible = false
	end

	if data and (data.anomalyType == "Sanity Depleted (0%)" or data.anomalyType == "Waktu Perbaikan Habis") then
		AudioController.PlayBiteAttackSound()
	end

	if data then
		gameOverMetaLabel.Text = string.format("LAPORAN INSIDEN  /  SHIFT %02d", tonumber(data.shiftNumber) or 1)
		gameOverCauseLabel.Text = string.format(
			"Tewas akibat %s (%s)",
			tostring(data.killerName or "Anomali"),
			tostring(data.anomalyType or "Anomali")
		)
		gameOverDescLabel.Text = tostring(data.explanation or "Kamu gagal bertahan hidup hingga akhir shift malam.")
	end

	gameOverFrame.Visible = true
	CameraController.SetCursorPanelForcedFree(true)
end

function UIController.OpenPanel(panelName: string, payload: any?)
	if panelName == RemoteNames.PANELS.LOKET then
		if latestState and latestState.currentVisitor and latestState.currentVisitor.arrivedAtLoket then
			CameraController.StopCctv()
			loketOpen = true
			laptopOpen = false
			phoneOpen = false
			shopOpen = false
			if robuxConfirmFrame then
				robuxConfirmFrame.Visible = false
			end
			UIController.Refresh()
		end
	elseif panelName == RemoteNames.PANELS.CLOSE_LOKET then
		loketOpen = false
		cardOpen = false
		quirkSubMenuOpen = false
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.LAPTOP_DATA then
		if latestState and latestState.isBlackout then
			showFeedbackToast("⚡ Listrik pos sedang padam! Laptop tidak dapat dinyalakan.", false)
			return
		end
		CameraController.StopCctv()
		laptopOpen = true
		loketOpen = false
		phoneOpen = false
		shopOpen = false
		if robuxConfirmFrame then
			robuxConfirmFrame.Visible = false
		end
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.PC_CCTV then
		loketOpen = false
		cardOpen = false
		laptopOpen = false
		phoneOpen = false
		shopOpen = false
		if robuxConfirmFrame then
			robuxConfirmFrame.Visible = false
		end
		CameraController.StartCctv(CameraController.GetCurrentCctvIndex())
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.WIRING_MINIGAME then
		UIController.CloseAllPanels()
		local data = if type(payload) == "table" then payload else {}
		activeWiringSessionId = if type(data.sessionId) == "string" then data.sessionId else nil
		local serverPerm: { number }? = nil
		if type(data.rightPerm) == "table" then
			local extracted: { number } = {}
			for _, v in ipairs(data.rightPerm) do
				if type(v) == "number" then
					table.insert(extracted, v)
				end
			end
			if #extracted == 6 then
				serverPerm = extracted
			end
		end
		if resetWiringBoardFunc then
			resetWiringBoardFunc(serverPerm)
		end
		if wiringFrame then
			wiringFrame.Visible = true
		end
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.PHONE_ASRAMA then
		CameraController.StopCctv()
		phoneOpen = true
		laptopOpen = false
		loketOpen = false
		shopOpen = false
		if robuxConfirmFrame then
			robuxConfirmFrame.Visible = false
		end
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.ROBUX_CONFIRM then
		local data = if type(payload) == "table" then payload else {}
		pendingRobuxItemType = tostring(data.itemType or "")
		local itemName = tostring(data.itemName or "Item Robux")
		local price = tonumber(data.robuxPrice) or 25
		local desc = tostring(data.description or "")

		local isCoffee = (pendingRobuxItemType == "CoffeeMachine")
		if robuxCoffeeIcon and robuxPentunganIcon then
			robuxCoffeeIcon.Visible = isCoffee
			robuxPentunganIcon.Visible = not isCoffee
		end
		if robuxItemTitleLabel then
			robuxItemTitleLabel.Text = if isCoffee then "Kopi Ekspres Pos Satpam" else "Pentungan Satpam"
		end
		if robuxItemTagLabel then
			robuxItemTagLabel.Text = if isCoffee then "+35% Sanity" else "3× Pakai"
		end
		if robuxItemDescLabel then
			local richDesc = string.gsub(desc, "(%+%d+%% Sanity)", "<font color='#FBB03B'>%1</font>")
			richDesc = string.gsub(richDesc, "(3 kali)", "<font color='#FBB03B'>%1</font>")
			robuxItemDescLabel.Text = richDesc
		end
		if robuxConfirmQuestionLabel then
			robuxConfirmQuestionLabel.Text =
				string.format("Apakah kamu ingin membeli %s seharga <font color='#FBB03B'>%d Robux</font>?", itemName, price)
		end
		if robuxConfirmBuyBtn then
			robuxConfirmBuyBtn.Text = string.format("%d Robux", price)
		end
		if robuxConfirmFrame then
			robuxConfirmFrame.Visible = true
		end
	end
end

function UIController.OnStateSync(newState: any)
	local oldUid = latestState
		and latestState.currentVisitor
		and latestState.currentVisitor.profile
		and latestState.currentVisitor.profile.uid
	local newUid = newState
		and newState.currentVisitor
		and newState.currentVisitor.profile
		and newState.currentVisitor.profile.uid
	if oldUid ~= newUid then
		if typingThread then
			task.cancel(typingThread)
			typingThread = nil
		end
		currentSatpamLine = ""
		currentVisitorLine = ""
		displayedVisitorLine = ""
		cardOpen = false
		cardZoomed = false
		applyCardZoomState(false)
		quirkSubMenuOpen = false
		decisionPending = false
		setSelectedChoice(1)
	end

	if newState and (newState.phase == "WaitingForGate" or newState.phase == "Result") then
		isAnomalyChasing = false
		biteCutsceneActive = false
		decisionPending = false
		isCallingPhone = false
		activeWiringSessionId = nil
		AudioController.StopHorrorSounds()
		CameraController.StopAttackCutscene()
		if attackVignetteFrame then
			attackVignetteFrame.Visible = false
		end
	end

	if newState and newState.investigation and (newState.investigation.notificationSeq or 0) == 0 then
		lastInvestigationNotifSeq = 0
	end

	latestState = newState
	lastStateSyncTime = os.clock()
	UIController.Refresh()
end

function UIController.Init(onAction: (actionType: string, payload: any) -> ())
	sendAction = onAction

	screenGui = playerGui:WaitForChild("ITKAnomaliesGui") :: ScreenGui
	screenGui.Enabled = localPlayer:GetAttribute("Shift5EndingActive") ~= true

	localPlayer:GetAttributeChangedSignal("Shift5EndingActive"):Connect(function()
		if screenGui then
			local endingActive = localPlayer:GetAttribute("Shift5EndingActive") == true
			screenGui.Enabled = not endingActive
			if not endingActive then
				UIController.Refresh()
			end
		end
	end)

	local uiScale = screenGui:WaitForChild("UiScale") :: UIScale
	screenUiScale = uiScale

	local freeCursorModal = screenGui:WaitForChild("FreeCursorModal") :: TextButton
	CameraController.BindFreeCursorModal(freeCursorModal)

	local function updateResponsiveScale()
		local cam = Workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		if vp.X > 0 and vp.Y > 0 then
			uiScale.Scale = math.clamp(math.min(vp.X / 1280, vp.Y / 720), 0.34, 1.30)
		else
			uiScale.Scale = 1
		end
		if heldItemView then
			local isTouchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
			heldItemView.Position = if isTouchOnly
				then UDim2.new(1, -134, 1, -22)
				else UDim2.new(1, -34, 1, -18)
		end
	end
	updateResponsiveScale()
	local camConn: RBXScriptConnection? = nil
	local function bindCameraViewport()
		if camConn and camConn.Connected then
			camConn:Disconnect()
		end
		local camNow = Workspace.CurrentCamera
		if camNow then
			camConn = camNow:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
		end
	end
	bindCameraViewport()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		bindCameraViewport()
		updateResponsiveScale()
	end)
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateResponsiveScale)

	-- 0. Vignettes
	local vignetteOverlay = screenGui:WaitForChild("VignetteOverlay") :: Frame
	lowSanityVignette = vignetteOverlay:WaitForChild("LowSanityVignette") :: Frame
	attackVignetteFrame = vignetteOverlay:WaitForChild("AttackVignette") :: Frame

	-- 1. HUD
	hudFrame = screenGui:WaitForChild("HUD") :: Frame
	local shiftHeader = hudFrame:WaitForChild("ShiftHeader") :: Frame
	shiftTitleLabel = shiftHeader:WaitForChild("ShiftTitleLabel") :: TextLabel
	visitorCountLabel = shiftHeader:WaitForChild("VisitorCountLabel") :: TextLabel

	local topRightButtons = hudFrame:WaitForChild("TopRightButtons") :: Frame
	shopIconBtn = topRightButtons:WaitForChild("ShopIconBtn") :: TextButton
	checklistIconBtn = topRightButtons:WaitForChild("ChecklistIconBtn") :: TextButton

	shopIconBtn.MouseButton1Click:Connect(function()
		shopOpen = not shopOpen
		if shopOpen then
			notesOpen = false
			laptopOpen = false
			phoneOpen = false
		end
		UIController.Refresh()
	end)

	checklistIconBtn.MouseButton1Click:Connect(function()
		notesOpen = not notesOpen
		if notesOpen then
			shopOpen = false
		end
		UIController.Refresh()
	end)

	local devSkipShift5Btn = hudFrame:WaitForChild("DevSkipShift5Btn") :: TextButton
	devSkipShift5Btn.MouseButton1Click:Connect(function()
		UIController.CloseAllPanels()
		if sendAction then
			sendAction(RemoteNames.ACTIONS.DEV_SKIP_SHIFT5, {})
		end
	end)

	local sanityAndCoins = hudFrame:WaitForChild("SanityAndCoins") :: Frame
	local brainWidget = sanityAndCoins:WaitForChild("BrainSanityWidget") :: Frame
	brainFillOverlay = brainWidget:WaitForChild("FillOverlay") :: Frame
	sanityPercentLabel = brainWidget:WaitForChild("SanityPercentLabel") :: TextLabel

	local coinsRow = sanityAndCoins:WaitForChild("CoinsRow") :: Frame
	coinsValueLabel = coinsRow:WaitForChild("CoinsValueLabel") :: TextLabel
	local addCoinsBtn = coinsRow:WaitForChild("AddCoinsBtn") :: TextButton
	addCoinsBtn.MouseButton1Click:Connect(function()
		shopOpen = true
		notesOpen = false
		if shopScroll then
			shopScroll.CanvasPosition = Vector2.new(0, 0)
		end
		UIController.Refresh()
	end)

	-- Hotbar Inventory (Slot1..Slot4: klik untuk memegang/melepas item di tangan + EmptySlot5..7)
	hotbarContainer = hudFrame:WaitForChild("HotbarContainer") :: Frame
	for idx, _itemId in ipairs(GameConfig.ITEM_SLOT_ORDER) do
		local slotBtn = hotbarContainer:WaitForChild("Slot" .. tostring(idx)) :: TextButton
		local slotStroke = slotBtn:FindFirstChildOfClass("UIStroke")
		local keyLbl = slotBtn:FindFirstChild("KeyLabel") :: TextLabel?
		local countLbl = slotBtn:WaitForChild("CountLabel") :: TextLabel
		local cdOverlay = slotBtn:WaitForChild("CooldownOverlay") :: Frame
		local cdLbl = cdOverlay:WaitForChild("CooldownLabel") :: TextLabel
		slotBtn.Visible = false
		slotBtn.MouseButton1Click:Connect(function()
			UIController.ToggleEquipSlot(idx)
		end)
		hotbarSlots[idx] = {
			button = slotBtn,
			stroke = slotStroke,
			keyLabel = keyLbl,
			countLabel = countLbl,
			cooldownOverlay = cdOverlay,
			cooldownLabel = cdLbl,
		}
	end
	for eIdx = 5, 7 do
		local emp = hotbarContainer:WaitForChild("EmptySlot" .. tostring(eIdx)) :: Frame
		emp.Visible = false
		table.insert(emptyHotbarSlots, emp)
	end
	hotbarContainer.Visible = false

	-- Tampilan Pixel-Art Item yang Dipegang di Tangan (First-Person Viewmodel 2D di StarterGui)
	heldItemView = hudFrame:WaitForChild("HeldItemView") :: Frame
	heldItemView.Visible = false
	heldSpriteHolder = heldItemView:WaitForChild("SpriteHolder") :: Frame
	heldSprites = {
		Kopi = heldSpriteHolder:WaitForChild("HeldSprite_Kopi") :: Frame,
		Teh = heldSpriteHolder:WaitForChild("HeldSprite_Teh") :: Frame,
		Mie = heldSpriteHolder:WaitForChild("HeldSprite_Mie") :: Frame,
		Pentungan = heldSpriteHolder:WaitForChild("HeldSprite_Pentungan") :: Frame,
	}
	heldTapUseBtn = heldItemView:WaitForChild("TapUseBtn") :: TextButton
	useHeldItemBtn = heldItemView:WaitForChild("UseHeldItemBtn") :: TextButton
	heldTapUseBtn.MouseButton1Click:Connect(function()
		UIController.UseEquippedItem()
	end)
	useHeldItemBtn.MouseButton1Click:Connect(function()
		UIController.UseEquippedItem()
	end)
	updateResponsiveScale()

	-- Animasi ayunan napas & langkah jalan (view-bobbing) saat pemain memegang item pixel-art
	RunService.RenderStepped:Connect(function()
		if not heldItemView or not heldItemView.Visible or not heldSpriteHolder or isUsingHeldItemAnim then
			return
		end
		local char = localPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local moveMag = if hum then math.clamp(hum.MoveDirection.Magnitude, 0, 1) else 0
		local t = os.clock()
		local bobX = math.cos(t * 7.5) * 6 * moveMag + math.sin(t * 1.8) * 1.5
		local bobY = 6 + math.abs(math.sin(t * 7.5)) * 7 * moveMag + math.cos(t * 2.2) * 2.5
		local bobRot = -6 + math.sin(t * 7.5) * 3.5 * moveMag + math.sin(t * 1.8) * 1.2
		heldSpriteHolder.Position = UDim2.new(0.5, bobX, 0.5, bobY)
		heldSpriteHolder.Rotation = bobRot
	end)

	-- 2. Alert Banners
	blackoutBanner = screenGui:WaitForChild("BlackoutAlertBanner") :: Frame
	local innerAlert = blackoutBanner:WaitForChild("InnerAlert") :: Frame
	blackoutAlertSubLabel = innerAlert:WaitForChild("AlertSubLabel") :: TextLabel
	blackoutBanner.Visible = false

	evidenceToastBanner = screenGui:WaitForChild("EvidenceToastBanner") :: Frame
	toastInnerFrame = evidenceToastBanner:WaitForChild("InnerToast") :: Frame
	toastTitleLabel = toastInnerFrame:WaitForChild("ToastTitleLabel") :: TextLabel
	toastSubLabel = toastInnerFrame:WaitForChild("ToastSubLabel") :: TextLabel
	evidenceToastBanner.Visible = false

	-- 3. Loket Dialog & Quirk SubMenu
	loketFrame = screenGui:WaitForChild("LoketDialog") :: Frame
	loketFrame.Visible = false
	local dialogueCard = loketFrame:WaitForChild("DialogueCard") :: Frame
	local nameBadge = dialogueCard:WaitForChild("NameBadge") :: Frame
	local badgeBody = nameBadge:WaitForChild("Body") :: Frame
	npcNameLabel = badgeBody:WaitForChild("NpcNameLabel") :: TextLabel
	satpamQuestionLabel = dialogueCard:WaitForChild("SatpamQuestionLabel") :: TextLabel
	npcSpeechLabel = dialogueCard:WaitForChild("NpcSpeechLabel") :: TextLabel

	local closeLoketBtn = dialogueCard:WaitForChild("CloseLoketBtn") :: TextButton
	closeLoketBtn.MouseButton1Click:Connect(function()
		loketOpen = false
		cardOpen = false
		quirkSubMenuOpen = false
		UIController.Refresh()
	end)

	local choicesCard = loketFrame:WaitForChild("ChoicesCard") :: Frame
	local askCardBtn = choicesCard:WaitForChild("AskCardBtn") :: TextButton
	local askReasonBtn = choicesCard:WaitForChild("AskReasonBtn") :: TextButton
	local askQuirkBtn = choicesCard:WaitForChild("AskQuirkBtn") :: TextButton
	local rejectBtn = choicesCard:WaitForChild("RejectBtn") :: TextButton
	local acceptBtn = choicesCard:WaitForChild("AcceptBtn") :: TextButton

	loketChoiceButtons = {}
	for idx, btn in ipairs({ askCardBtn, askReasonBtn, askQuirkBtn }) do
		local cUi: ChoiceBtnUi = {
			button = btn,
			topLine = btn:WaitForChild("TopLine") :: Frame,
			bottomLine = btn:WaitForChild("BottomLine") :: Frame,
			pointer = btn:WaitForChild("Pointer") :: TextLabel,
			optionLabel = btn:WaitForChild("OptionLabel") :: TextLabel,
		}
		table.insert(loketChoiceButtons, cUi)
		btn.MouseEnter:Connect(function()
			setSelectedChoice(idx)
		end)
	end
	setSelectedChoice(1)

	askCardBtn.MouseButton1Click:Connect(function()
		setSelectedChoice(1)
		if latestState and latestState.currentVisitor then
			local p = latestState.currentVisitor.profile
			cardOpen = true
			cardZoomed = false
			applyCardZoomState(false)
			quirkSubMenuOpen = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.REQUEST_CARD, {})
			end
			playVisitorDialogueWithTyping(p.cardQuestion, p.cardResponse, true)
		end
	end)

	askReasonBtn.MouseButton1Click:Connect(function()
		setSelectedChoice(2)
		if latestState and latestState.currentVisitor then
			local p = latestState.currentVisitor.profile
			quirkSubMenuOpen = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.ASK_REASON, {})
			end
			playVisitorDialogueWithTyping(p.reasonQuestion, p.reasonResponse, true)
		end
	end)

	askQuirkBtn.MouseButton1Click:Connect(function()
		setSelectedChoice(3)
		quirkSubMenuOpen = not quirkSubMenuOpen
		UIController.Refresh()
	end)

	acceptBtn.MouseButton1Click:Connect(function()
		if decisionPending then
			return
		end
		decisionPending = true
		if sendAction then
			sendAction(RemoteNames.ACTIONS.DECISION, { accept = true })
		end
	end)

	rejectBtn.MouseButton1Click:Connect(function()
		if decisionPending then
			return
		end
		decisionPending = true
		if sendAction then
			sendAction(RemoteNames.ACTIONS.DECISION, { accept = false })
		end
	end)

	quirkSubFrame = screenGui:WaitForChild("QuirkSubMenu") :: Frame
	quirkSubFrame.Visible = false
	local quirkSpecs = {
		{ name = "PenampilanBtn", key = "Penampilan" },
		{ name = "GerakGerikBtn", key = "GerakGerik" },
		{ name = "SuaraBtn", key = "Suara" },
	}
	for _, spec in ipairs(quirkSpecs) do
		local qBtn = quirkSubFrame:WaitForChild(spec.name) :: TextButton
		qBtn.MouseButton1Click:Connect(function()
			if latestState and latestState.currentVisitor and latestState.currentVisitor.profile then
				local p = latestState.currentVisitor.profile
				local subOpt: VisitorGenerator.QuirkSubOption? = nil
				if p.quirkSubOptions then
					if spec.key == "Penampilan" then
						subOpt = p.quirkSubOptions.Penampilan
					elseif spec.key == "GerakGerik" then
						subOpt = p.quirkSubOptions.GerakGerik
					elseif spec.key == "Suara" then
						subOpt = p.quirkSubOptions.Suara
					end
				end
				local qText = if subOpt then subOpt.question else p.quirkQuestion
				local aText = if subOpt then subOpt.response else p.quirkResponse
				quirkSubMenuOpen = false
				if sendAction then
					sendAction(RemoteNames.ACTIONS.ASK_QUIRK, { subCategory = spec.key })
				end
				playVisitorDialogueWithTyping(qText, aText, true)
			end
		end)
	end

	-- 4. ID Card Panel (Klik kartu untuk perbesar/kecilkan tanpa ikon kaca pembesar)
	cardFrame = screenGui:WaitForChild("IdCardPanel") :: Frame
	cardFrame.Visible = false
	watermarkContainer = cardFrame:WaitForChild("WatermarkContainer") :: Frame
	itkWatermark = watermarkContainer:WaitForChild("ItkWatermark") :: Frame
	garudaWatermark = watermarkContainer:WaitForChild("GarudaWatermark") :: Frame
	cardTitleLabel = cardFrame:WaitForChild("CardTitleLabel") :: TextLabel
	cardInstitutionLabel = cardFrame:WaitForChild("CardInstitutionLabel") :: TextLabel
	cardNameLabel = cardFrame:WaitForChild("CardNameLabel") :: TextLabel
	cardIdLabel = cardFrame:WaitForChild("CardIdLabel") :: TextLabel
	cardUnitLabel = cardFrame:WaitForChild("CardUnitLabel") :: TextLabel
	cardExtraLabel = cardFrame:WaitForChild("CardExtraLabel") :: TextLabel
	cardExpiryLabel = cardFrame:WaitForChild("CardExpiryLabel") :: TextLabel

	local cardClickBtn = cardFrame:WaitForChild("CardClickBtn") :: TextButton
	closeCardBtn = cardFrame:WaitForChild("CloseCardBtn") :: TextButton
	applyCardZoomState(false)

	cardClickBtn.MouseButton1Click:Connect(function()
		cardZoomed = not cardZoomed
		applyCardZoomState(cardZoomed)
	end)

	closeCardBtn.MouseButton1Click:Connect(function()
		cardOpen = false
		cardZoomed = false
		applyCardZoomState(false)
		UIController.Refresh()
	end)

	-- 5. Checklist Panel
	checklistFrame = screenGui:WaitForChild("ChecklistPanel") :: Frame
	checklistFrame.Visible = false
	local minChecklistBtn = checklistFrame:WaitForChild("MinimizeChecklistBtn") :: TextButton
	local closeChecklistBtn = checklistFrame:WaitForChild("CloseChecklistBtn") :: TextButton
	minChecklistBtn.MouseButton1Click:Connect(function()
		notesOpen = false
		UIController.Refresh()
	end)
	closeChecklistBtn.MouseButton1Click:Connect(function()
		notesOpen = false
		UIController.Refresh()
	end)

	checklistRows = {}
	for i = 1, 5 do
		local rFrame = checklistFrame:WaitForChild("ChecklistRow" .. tostring(i)) :: Frame
		local itemLbl = rFrame:WaitForChild("ItemLabel") :: TextLabel
		local cBtn = rFrame:WaitForChild("CheckBtn") :: TextButton
		local xBtn = rFrame:WaitForChild("CrossBtn") :: TextButton
		cBtn.MouseButton1Click:Connect(function()
			if sendAction then
				sendAction(RemoteNames.ACTIONS.TOGGLE_CHECKLIST, { itemId = i, desiredStatus = "Cocok" })
			end
		end)
		xBtn.MouseButton1Click:Connect(function()
			if sendAction then
				sendAction(RemoteNames.ACTIONS.TOGGLE_CHECKLIST, { itemId = i, desiredStatus = "Janggal" })
			end
		end)
		checklistRows[i] = {
			row = rFrame,
			itemLabel = itemLbl,
			checkBtn = cBtn,
			crossBtn = xBtn,
		}
	end
	local notesScroll = checklistFrame:WaitForChild("NotesScroll") :: ScrollingFrame
	findingsNotesLabel = notesScroll:WaitForChild("FindingsNotesLabel") :: TextLabel

	-- 6. Laptop Data Kampus
	laptopFrame = screenGui:WaitForChild("LaptopDataPanel") :: Frame
	laptopFrame.Visible = false
	local searchBar = laptopFrame:WaitForChild("SearchBar") :: Frame
	laptopSearchBox = searchBar:WaitForChild("SearchBox") :: TextBox
	laptopSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		laptopSearchQuery = laptopSearchBox.Text
		refreshLaptopContent()
	end)
	local closeLaptopBtn = laptopFrame:WaitForChild("CloseLaptopBtn") :: TextButton
	closeLaptopBtn.MouseButton1Click:Connect(function()
		laptopOpen = false
		UIController.Refresh()
	end)

	local tabBar = laptopFrame:WaitForChild("TabBar") :: Frame
	tabButtons = {}
	for i = 1, 5 do
		local tBtn = tabBar:WaitForChild("Tab" .. tostring(i)) :: TextButton
		tBtn.MouseButton1Click:Connect(function()
			activeComputerTab = i
			refreshLaptopContent()
		end)
		table.insert(tabButtons, tBtn)
	end

	local folderBody = laptopFrame:WaitForChild("FolderBody") :: Frame
	folderTitleLabel = folderBody:WaitForChild("FolderTitleLabel") :: TextLabel
	folderMetaLabel = folderBody:WaitForChild("FolderMetaLabel") :: TextLabel
	folderPageLabel = laptopFrame:WaitForChild("FolderPageLabel") :: TextLabel
	recordsScroll = folderBody:WaitForChild("RecordsScroll") :: ScrollingFrame
	rowTemplate = recordsScroll:WaitForChild("RowTemplate") :: Frame
	rowTemplate.Visible = false

	-- 7. Interkom Asrama
	phoneFrame = screenGui:WaitForChild("InterkomPanel") :: Frame
	phoneFrame.Visible = false
	local closePhoneBtn = phoneFrame:WaitForChild("ClosePhoneBtn") :: TextButton
	closePhoneBtn.MouseButton1Click:Connect(function()
		phoneOpen = false
		UIController.Refresh()
	end)

	local dialBox = phoneFrame:WaitForChild("DialDisplayBox") :: Frame
	phoneDialDisplayLabel = dialBox:WaitForChild("DialDisplayLabel") :: TextLabel
	local transcriptBox = phoneFrame:WaitForChild("TranscriptBox") :: Frame
	phoneTranscriptLabel = transcriptBox:WaitForChild("PhoneTranscriptLabel") :: TextLabel

	local keypadGrid = phoneFrame:WaitForChild("KeypadGrid") :: Frame
	for d = 0, 9 do
		local dBtn = keypadGrid:WaitForChild("Key" .. tostring(d)) :: TextButton
		dBtn.MouseButton1Click:Connect(function()
			if isCallingPhone then
				return
			end
			AudioController.PlayKeypadBeepSound()
			if string.len(dialedDigits) < 4 then
				dialedDigits = dialedDigits .. tostring(d)
				updateDialDisplay()
			end
		end)
	end

	local deleteBtn = keypadGrid:WaitForChild("DeleteBtn") :: TextButton
	deleteBtn.MouseButton1Click:Connect(function()
		if isCallingPhone then
			return
		end
		AudioController.PlayKeypadBeepSound()
		if string.len(dialedDigits) > 0 then
			dialedDigits = string.sub(dialedDigits, 1, -2)
			updateDialDisplay()
		end
	end)

	local callBtn = keypadGrid:WaitForChild("CallBtn") :: TextButton
	callBtn.MouseButton1Click:Connect(function()
		if isCallingPhone then
			return
		end
		AudioController.PlayKeypadBeepSound()
		if dialedDigits == "" then
			phoneTranscriptLabel.Text =
				"Masukkan nomor telepon kamar asrama terlebih dahulu (Contoh: 101, 201, 104, 105)."
			return
		end
		isCallingPhone = true
		local numToCall = dialedDigits
		AudioController.PlayPhoneRingSound()
		phoneTranscriptLabel.Text = "🔔 Tuuut... Tuuut... Menghubungi nomor kamar [" .. numToCall .. "]..."
		task.delay(1.1, function()
			isCallingPhone = false
			dialedDigits = ""
			updateDialDisplay()
			if
				sendAction
				and latestState
				and (latestState.phase == "Active" or latestState.phase == "WaitingForGate")
			then
				sendAction(RemoteNames.ACTIONS.CALL_DORM, { roomCode = numToCall })
			end
		end)
	end)
	updateDialDisplay()

	-- 8. Warung Malam / Toko
	shopFrame = screenGui:WaitForChild("WarungShopPanel") :: Frame
	shopFrame.Visible = false
	local shopCoinsPill = shopFrame:WaitForChild("ShopCoinsPill") :: Frame
	shopCoinsLabel = shopCoinsPill:WaitForChild("ShopCoinsLabel") :: TextLabel
	local closeShopBtn = shopFrame:WaitForChild("CloseShopBtn") :: TextButton
	closeShopBtn.MouseButton1Click:Connect(function()
		shopOpen = false
		UIController.Refresh()
	end)

	shopScroll = shopFrame:WaitForChild("ShopScroll") :: ScrollingFrame
	local coinsSec = shopScroll:WaitForChild("CoinsSection") :: Frame
	local coinsGrid = coinsSec:WaitForChild("CoinsGrid") :: Frame
	for _, packName in ipairs({ "CoinPackSmall", "CoinPackMedium", "CoinPackLarge" }) do
		local card = coinsGrid:WaitForChild(packName) :: Frame
		local bBtn = card:WaitForChild("BuyBtn") :: TextButton
		bBtn.MouseButton1Click:Connect(function()
			showFeedbackToast("Pembelian Coins via Robux belum aktif (Developer Product belum diatur).", false)
		end)
	end

	local itemsSec = shopScroll:WaitForChild("ItemsSection") :: Frame
	local itemsGrid = itemsSec:WaitForChild("ItemsGrid") :: Frame
	shopItemCards = {}
	for _, itemId in ipairs({ "Kopi", "Teh", "Mie", "Pentungan" }) do
		local card = itemsGrid:WaitForChild("ItemCard_" .. itemId) :: Frame
		local bBtn = card:WaitForChild("BuyBtn") :: TextButton
		bBtn.MouseButton1Click:Connect(function()
			if not latestState or latestState.phase ~= "Result" then
				showFeedbackToast("Warung Malam hanya dapat dibeli setelah shift selesai!", false)
				return
			end
			if sendAction then
				sendAction(RemoteNames.ACTIONS.BUY_ITEM, { itemId = itemId })
			end
		end)
		shopItemCards[itemId] = {
			itemId = itemId,
			nameLabel = card:WaitForChild("ItemNameLabel") :: TextLabel,
			stockLabel = card:WaitForChild("StockLabel") :: TextLabel,
			descLabel = card:WaitForChild("DescLabel") :: TextLabel,
			carryLabel = card:WaitForChild("CarryLabel") :: TextLabel,
			buyBtn = bBtn,
		}
	end

	local upgSec = shopScroll:WaitForChild("UpgradesSection") :: Frame
	local upgGrid = upgSec:WaitForChild("UpgradesGrid") :: Frame
	for _, upgName in ipairs({ "Upg_ExtraInv", "Upg_SanityBoost", "Upg_SpeedPill", "Upg_Flashlight", "Upg_ExtraCoins", "Upg_SuperShoes" }) do
		local card = upgGrid:WaitForChild(upgName) :: Frame
		local bBtn = card:WaitForChild("BuyBtn") :: TextButton
		bBtn.MouseButton1Click:Connect(function()
			showFeedbackToast("Upgrade Robux belum aktif (Developer Product belum diatur).", false)
		end)
	end

	-- 9. CCTV Overlay
	cctvOverlay = screenGui:WaitForChild("CctvOverlay") :: Frame
	cctvOverlay.Visible = false
	cctvBlackoutScreen = cctvOverlay:WaitForChild("CctvBlackoutScreen") :: Frame
	cctvGlitchScreen = cctvOverlay:WaitForChild("CctvGlitchScreen") :: Frame
	local resetCctvBtn = cctvGlitchScreen:WaitForChild("ResetCctvBtn") :: TextButton
	resetCctvBtn.MouseButton1Click:Connect(function()
		if sendAction then
			sendAction(RemoteNames.ACTIONS.RESET_CCTV, {})
		end
	end)

	cctvHintBanner = cctvOverlay:WaitForChild("CctvHintBanner") :: Frame
	cctvHintLabel = cctvHintBanner:WaitForChild("CctvHintLabel") :: TextLabel

	cctvControlBar = cctvOverlay:WaitForChild("CctvControlBar") :: Frame
	cctvTitleLabel = cctvControlBar:WaitForChild("CctvTitleLabel") :: TextLabel
	local prevCctvBtn = cctvControlBar:WaitForChild("PrevCctvBtn") :: TextButton
	local nextCctvBtn = cctvControlBar:WaitForChild("NextCctvBtn") :: TextButton
	local closeCctvBtn = cctvControlBar:WaitForChild("CloseCctvBtn") :: TextButton

	prevCctvBtn.MouseButton1Click:Connect(function()
		CameraController.StepCctv(-1)
		UIController.Refresh()
	end)
	nextCctvBtn.MouseButton1Click:Connect(function()
		CameraController.StepCctv(1)
		UIController.Refresh()
	end)
	closeCctvBtn.MouseButton1Click:Connect(function()
		CameraController.StopCctv()
		UIController.Refresh()
	end)

	-- 10. Panel Gardu Listrik (Wiring Mini-Game)
	wiringFrame = screenGui:WaitForChild("WiringPanel") :: Frame
	wiringFrame.Visible = false
	wiringStatusLabel = wiringFrame:WaitForChild("WiringStatusLabel") :: TextLabel
	local closeWiringBtn = wiringFrame:WaitForChild("CloseWiringBtn") :: TextButton
	closeWiringBtn.MouseButton1Click:Connect(function()
		wiringFrame.Visible = false
		activeWiringSessionId = nil
	end)

	wireBoard = wiringFrame:WaitForChild("WireBoard") :: Frame
	local wireCanvas = wireBoard:WaitForChild("WireCanvas") :: Frame

	type SeveredCableNode = {
		hitBtn: TextButton,
		wireCore: Frame,
		copperTip: Frame,
	}

	local leftCables: { [number]: SeveredCableNode } = {}
	local rightCables: { [number]: SeveredCableNode } = {}
	local connectedWireLines: { [string]: Frame } = {}
	local activeWireConnections: { [string]: boolean } = {}

	local draggingLeftIndex: number? = nil
	local draggingColorName: string? = nil
	local draggingLineFrame: Frame? = nil
	local selectedLeftIndex: number? = nil
	local isTouchDrag = false
	local lastDragScreenPos = Vector2.zero

	local function updateCableLine(lineFrame: Frame, p1: Vector2, p2: Vector2)
		local diff = p2 - p1
		local dist = diff.Magnitude
		local mid = (p1 + p2) * 0.5
		local angleDeg = math.deg(math.atan2(diff.Y, diff.X))

		lineFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		lineFrame.Position = UDim2.new(0, mid.X, 0, mid.Y)
		lineFrame.Size = UDim2.new(0, math.max(6, dist), 0, 12)
		lineFrame.Rotation = angleDeg
	end

	local function getUiScaleFactor(): number
		return if screenUiScale and screenUiScale.Scale > 0.1 then screenUiScale.Scale else 1
	end

	local function screenToBoardLocal(screenPos: Vector2): Vector2
		return (screenPos - wireBoard.AbsolutePosition) / getUiScaleFactor()
	end

	local function getCopperTipCenterInBoard(tipFrame: GuiObject): Vector2
		local tipPos = tipFrame.AbsolutePosition
		local tipSize = tipFrame.AbsoluteSize
		local centerScreen = Vector2.new(tipPos.X + tipSize.X * 0.5, tipPos.Y + tipSize.Y * 0.5)
		return screenToBoardLocal(centerScreen)
	end

	local resetWiringBoard: (serverRightPerm: { number }?) -> ()

	local function connectMatchingCablePair(
		lNode: SeveredCableNode,
		rNode: SeveredCableNode,
		cName: string,
		existingLine: Frame?
	)
		if activeWireConnections[cName] then
			if existingLine then
				existingLine:Destroy()
			end
			return
		end

		local lineFrame: Frame
		if existingLine then
			lineFrame = existingLine
		else
			local newLine = Instance.new("Frame")
			newLine.Name = "Cable_" .. cName
			newLine.BackgroundColor3 = lNode.wireCore.BackgroundColor3
			newLine.BorderSizePixel = 0
			newLine.Active = false
			newLine.ZIndex = 6
			newLine.Parent = wireCanvas
			addCorner(newLine, 6)
			addStroke(newLine, Color3.fromRGB(15, 14, 12), 1.5)
			lineFrame = newLine
		end

		local startPt = getCopperTipCenterInBoard(lNode.copperTip)
		local endPt = getCopperTipCenterInBoard(rNode.copperTip)
		updateCableLine(lineFrame, startPt, endPt)

		connectedWireLines[cName] = lineFrame
		activeWireConnections[cName] = true
		wiringConnectedCount += 1
		selectedLeftIndex = nil

		lNode.copperTip.BackgroundColor3 = Color3.fromRGB(85, 235, 120)
		rNode.copperTip.BackgroundColor3 = Color3.fromRGB(85, 235, 120)
		AudioController.PlayKeypadBeepSound()
		updateWiringStatusHeader()

		local leftIdx = tonumber(lNode.hitBtn:GetAttribute("WireIndex")) or 0
		local rightIdx = tonumber(rNode.hitBtn:GetAttribute("WireIndex")) or 0
		local sessionIdForThisBoard = activeWiringSessionId
		if sendAction and sessionIdForThisBoard and leftIdx >= 1 and rightIdx >= 1 then
			sendAction(RemoteNames.ACTIONS.CONNECT_WIRE, {
				sessionId = sessionIdForThisBoard,
				leftIndex = leftIdx,
				rightIndex = rightIdx,
			})
		end

		if wiringConnectedCount >= 6 then
			task.delay(0.45, function()
				if activeWiringSessionId ~= sessionIdForThisBoard then
					return
				end
				if not latestState or latestState.phase ~= "Active" or not latestState.isBlackout then
					return
				end
				wiringFrame.Visible = false
				activeWiringSessionId = nil
				resetWiringBoard(nil)
				if sendAction then
					sendAction(RemoteNames.ACTIONS.POWER_REPAIRED, {
						sessionId = sessionIdForThisBoard,
					})
				end
			end)
		end
	end

	local function finishCurrentCableDrag(releasePos: Vector2)
		local activeLine = draggingLineFrame
		local activeLeftIdx = draggingLeftIndex
		local activeColorName = draggingColorName
		if not activeLine or not activeLeftIdx or not activeColorName then
			return
		end

		local matchedRightNode: SeveredCableNode? = nil
		for _, rNode in pairs(rightCables) do
			local rPos = rNode.hitBtn.AbsolutePosition
			local rSize = rNode.hitBtn.AbsoluteSize
			local pad = 22
			if
				releasePos.X >= (rPos.X - pad)
				and releasePos.X <= (rPos.X + rSize.X + pad)
				and releasePos.Y >= (rPos.Y - pad)
				and releasePos.Y <= (rPos.Y + rSize.Y + pad)
			then
				matchedRightNode = rNode
				break
			end
		end

		local lNode = leftCables[activeLeftIdx]
		local cName = activeColorName
		local lineFrame = activeLine

		draggingLeftIndex = nil
		draggingColorName = nil
		draggingLineFrame = nil
		isTouchDrag = false

		if
			matchedRightNode
			and tostring(matchedRightNode.hitBtn:GetAttribute("ColorName") or "") == cName
			and lNode
		then
			connectMatchingCablePair(lNode, matchedRightNode, cName, lineFrame)
		else
			lineFrame:Destroy()
			updateWiringStatusHeader()
		end
	end

	for i = 1, 6 do
		local w = WIRE_COLORS_6[i]
		local lContainer = wireBoard:WaitForChild("LeftCable" .. tostring(i)) :: Frame
		local leftWireCore = lContainer:WaitForChild("WireCore") :: Frame
		local leftCopperTip = lContainer:WaitForChild("CopperTip") :: Frame
		local leftHitBtn = lContainer:WaitForChild("HitBtn") :: TextButton
		leftHitBtn:SetAttribute("ColorName", w.name)
		leftHitBtn:SetAttribute("WireIndex", i)
		leftCables[i] = {
			hitBtn = leftHitBtn,
			wireCore = leftWireCore,
			copperTip = leftCopperTip,
		}

		local rContainer = wireBoard:WaitForChild("RightCable" .. tostring(i)) :: Frame
		local rightWireCore = rContainer:WaitForChild("WireCore") :: Frame
		local rightCopperTip = rContainer:WaitForChild("CopperTip") :: Frame
		local rightHitBtn = rContainer:WaitForChild("HitBtn") :: TextButton
		rightHitBtn:SetAttribute("ColorName", w.name)
		rightHitBtn:SetAttribute("WireIndex", i)
		rightCables[i] = {
			hitBtn = rightHitBtn,
			wireCore = rightWireCore,
			copperTip = rightCopperTip,
		}

		leftHitBtn.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				local cName = tostring(leftHitBtn:GetAttribute("ColorName") or "")
				if activeWireConnections[cName] then
					return
				end

				if draggingLineFrame then
					draggingLineFrame:Destroy()
					draggingLineFrame = nil
				end

				for idx, node in pairs(leftCables) do
					local nodeColor = tostring(node.hitBtn:GetAttribute("ColorName") or "")
					if not activeWireConnections[nodeColor] then
						node.copperTip.BackgroundColor3 = if idx == i
							then Color3.fromRGB(255, 235, 120)
							else Color3.fromRGB(220, 150, 44)
					end
				end

				selectedLeftIndex = i
				draggingLeftIndex = i
				draggingColorName = cName
				isTouchDrag = (input.UserInputType == Enum.UserInputType.Touch)
				lastDragScreenPos = Vector2.new(input.Position.X, input.Position.Y)

				local cable = Instance.new("Frame")
				cable.Name = "Cable_" .. cName
				cable.BackgroundColor3 = leftWireCore.BackgroundColor3
				cable.BorderSizePixel = 0
				cable.Active = false
				cable.ZIndex = 6
				cable.Parent = wireCanvas
				addCorner(cable, 6)
				addStroke(cable, Color3.fromRGB(15, 14, 12), 1.5)
				draggingLineFrame = cable

				local startPt = getCopperTipCenterInBoard(leftCopperTip)
				local curPt = screenToBoardLocal(lastDragScreenPos)
				updateCableLine(cable, startPt, curPt)
			end
		end)

		rightHitBtn.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				local rColor = tostring(rightHitBtn:GetAttribute("ColorName") or "")
				if activeWireConnections[rColor] then
					return
				end
				if selectedLeftIndex then
					local lNode = leftCables[selectedLeftIndex]
					local lColor = if lNode then tostring(lNode.hitBtn:GetAttribute("ColorName") or "") else ""
					if lNode and lColor == rColor then
						local lineToUse = draggingLineFrame
						draggingLeftIndex = nil
						draggingColorName = nil
						draggingLineFrame = nil
						isTouchDrag = false
						connectMatchingCablePair(lNode, rightCables[i], rColor, lineToUse)
					end
				end
			end
		end)
	end

	resetWiringBoard = function(serverRightPerm: { number }?)
		wiringConnectedCount = 0
		activeWireConnections = {}
		draggingLeftIndex = nil
		draggingColorName = nil
		selectedLeftIndex = nil
		isTouchDrag = false
		if draggingLineFrame then
			draggingLineFrame:Destroy()
			draggingLineFrame = nil
		end
		for _, line in pairs(connectedWireLines) do
			if line then
				line:Destroy()
			end
		end
		connectedWireLines = {}

		local rightPerm = { 1, 2, 3, 4, 5, 6 }
		if serverRightPerm and #serverRightPerm == 6 then
			for i = 1, 6 do
				rightPerm[i] = serverRightPerm[i]
			end
		else
			for i = 6, 2, -1 do
				local j = math.random(1, i)
				rightPerm[i], rightPerm[j] = rightPerm[j], rightPerm[i]
			end
		end

		for i = 1, 6 do
			local lw = WIRE_COLORS_6[i]
			local lNode = leftCables[i]
			lNode.wireCore.BackgroundColor3 = lw.color
			lNode.copperTip.BackgroundColor3 = Color3.fromRGB(220, 150, 44)
			lNode.hitBtn:SetAttribute("ColorName", lw.name)

			local rw = WIRE_COLORS_6[rightPerm[i]] or WIRE_COLORS_6[i]
			local rNode = rightCables[i]
			rNode.wireCore.BackgroundColor3 = rw.color
			rNode.copperTip.BackgroundColor3 = Color3.fromRGB(220, 150, 44)
			rNode.hitBtn:SetAttribute("ColorName", rw.name)
		end

		updateWiringStatusHeader()
	end
	resetWiringBoardFunc = resetWiringBoard
	resetWiringBoard(nil)

	RunService.RenderStepped:Connect(function()
		local activeLine = draggingLineFrame
		local activeLeftIdx = draggingLeftIndex
		if not activeLine or not activeLeftIdx then
			return
		end
		if not wiringFrame or not wiringFrame.Visible then
			activeLine:Destroy()
			draggingLineFrame = nil
			draggingLeftIndex = nil
			draggingColorName = nil
			isTouchDrag = false
			return
		end

		local lNode = leftCables[activeLeftIdx]
		if not isTouchDrag then
			local mLoc = UserInputService:GetMouseLocation()
			local inset = GuiService:GetGuiInset()
			lastDragScreenPos = Vector2.new(mLoc.X, mLoc.Y - inset.Y)
		end

		if lNode then
			local startPt = getCopperTipCenterInBoard(lNode.copperTip)
			local curPt = screenToBoardLocal(lastDragScreenPos)
			updateCableLine(activeLine, startPt, curPt)
		end

		if not isTouchDrag and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
			finishCurrentCableDrag(lastDragScreenPos)
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject)
		if not draggingLineFrame or not draggingLeftIndex or not wiringFrame.Visible then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseMovement
		then
			lastDragScreenPos = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if not draggingLineFrame or not draggingLeftIndex or not draggingColorName then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			finishCurrentCableDrag(Vector2.new(input.Position.X, input.Position.Y))
		end
	end)

	-- 11. Game Over Panel
	gameOverFrame = screenGui:WaitForChild("GameOverPanel") :: Frame
	gameOverFrame.Visible = false
	local gameOverCard = gameOverFrame:WaitForChild("GameOverCard") :: Frame
	gameOverMetaLabel = gameOverCard:WaitForChild("GameOverMetaLabel") :: TextLabel
	gameOverCauseLabel = gameOverCard:WaitForChild("GameOverCauseLabel") :: TextLabel
	gameOverDescLabel = gameOverCard:WaitForChild("GameOverDescLabel") :: TextLabel

	local retryBtn = gameOverCard:WaitForChild("RetryShiftBtn") :: TextButton
	retryBtn.MouseButton1Click:Connect(function()
		AudioController.StopHorrorSounds()
		gameOverFrame.Visible = false
		if sendAction then
			sendAction(RemoteNames.ACTIONS.RETRY_SHIFT, {})
		end
	end)

	local backLobbyBtn = gameOverCard:WaitForChild("BackLobbyBtn") :: TextButton
	backLobbyBtn.MouseButton1Click:Connect(function()
		AudioController.StopHorrorSounds()
		gameOverFrame.Visible = false
		if sendAction then
			sendAction(RemoteNames.ACTIONS.RESTART_GAME, {})
		end
	end)

	-- 12. Laporan Selesai Shift
	resultFrame = screenGui:WaitForChild("ShiftReportPanel") :: Frame
	resultFrame.Visible = false
	reportHeaderLabel = resultFrame:WaitForChild("ReportHeaderLabel") :: TextLabel
	local tvRow = resultFrame:WaitForChild("TotalVisitorsValRow") :: Frame
	totalVisitorsVal = tvRow:WaitForChild("TotalVisitorsVal") :: TextLabel
	local taRow = resultFrame:WaitForChild("TotalAnomaliesValRow") :: Frame
	totalAnomaliesVal = taRow:WaitForChild("TotalAnomaliesVal") :: TextLabel
	local arRow = resultFrame:WaitForChild("AnomalyRejectedValRow") :: Frame
	anomalyRejectedVal = arRow:WaitForChild("AnomalyRejectedVal") :: TextLabel
	local apRow = resultFrame:WaitForChild("AnomalyPassedValRow") :: Frame
	anomalyPassedVal = apRow:WaitForChild("AnomalyPassedVal") :: TextLabel

	shift5SummaryBox = resultFrame:WaitForChild("Shift5SummaryBox") :: Frame
	shift5SummaryTitle = shift5SummaryBox:WaitForChild("Shift5SummaryTitle") :: TextLabel
	shift5SummaryDesc = shift5SummaryBox:WaitForChild("Shift5SummaryDesc") :: TextLabel

	local accPill = resultFrame:WaitForChild("AccuracyValPill") :: Frame
	accuracyVal = accPill:WaitForChild("AccuracyVal") :: TextLabel
	local salPill = resultFrame:WaitForChild("SalaryValPill") :: Frame
	salaryVal = salPill:WaitForChild("SalaryVal") :: TextLabel
	local tcPill = resultFrame:WaitForChild("TotalCoinsValPill") :: Frame
	totalCoinsVal = tcPill:WaitForChild("TotalCoinsVal") :: TextLabel

	rankBonusLabel = resultFrame:WaitForChild("RankBonusLabel") :: TextLabel
	local rankCircle = resultFrame:WaitForChild("RankCircle") :: Frame
	rankLetterLabel = rankCircle:WaitForChild("RankLetterLabel") :: TextLabel

	local nextBtn = resultFrame:WaitForChild("NextShiftBtn") :: TextButton
	local closeReportBtn = resultFrame:WaitForChild("CloseReportBtn") :: TextButton
	local function proceedNextShift()
		shopOpen = false
		if sendAction then
			sendAction(RemoteNames.ACTIONS.NEXT_SHIFT, {})
		end
	end
	nextBtn.MouseButton1Click:Connect(proceedNextShift)
	closeReportBtn.MouseButton1Click:Connect(proceedNextShift)

	-- 13. Robux Confirm Panel
	robuxConfirmFrame = screenGui:WaitForChild("RobuxConfirmPanel") :: Frame
	robuxConfirmFrame.Visible = false
	local rIconBox = robuxConfirmFrame:WaitForChild("RobuxIconBox") :: Frame
	robuxCoffeeIcon = rIconBox:WaitForChild("CoffeeIcon") :: Frame
	robuxPentunganIcon = rIconBox:WaitForChild("PentunganIcon") :: Frame
	robuxItemTitleLabel = robuxConfirmFrame:WaitForChild("RobuxItemTitleLabel") :: TextLabel
	local tagPill = robuxConfirmFrame:WaitForChild("TagPill") :: Frame
	robuxItemTagLabel = tagPill:WaitForChild("RobuxItemTagLabel") :: TextLabel
	robuxItemDescLabel = robuxConfirmFrame:WaitForChild("RobuxItemDescLabel") :: TextLabel
	robuxConfirmQuestionLabel = robuxConfirmFrame:WaitForChild("RobuxConfirmQuestionLabel") :: TextLabel
	robuxConfirmBuyBtn = robuxConfirmFrame:WaitForChild("RobuxBuyBtn") :: TextButton
	local robuxCancelBtn = robuxConfirmFrame:WaitForChild("RobuxCancelBtn") :: TextButton
	local closeRobuxBtn = robuxConfirmFrame:WaitForChild("CloseRobuxBtn") :: TextButton

	robuxConfirmBuyBtn.MouseButton1Click:Connect(function()
		robuxConfirmFrame.Visible = false
		if sendAction and pendingRobuxItemType ~= "" then
			sendAction(RemoteNames.ACTIONS.BUY_ROBUX_ITEM, {
				itemType = pendingRobuxItemType,
			})
		end
	end)
	robuxCancelBtn.MouseButton1Click:Connect(function()
		robuxConfirmFrame.Visible = false
	end)
	closeRobuxBtn.MouseButton1Click:Connect(function()
		robuxConfirmFrame.Visible = false
	end)

	-- Ticker 1 detik untuk hitung mundur cooldown item di Hotbar
	task.spawn(function()
		while screenGui and screenGui.Parent do
			task.wait(1.0)
			local st = latestState
			local invShop = if st then st.inventoryShop else nil
			if hotbarContainer and hotbarContainer.Visible and invShop then
				local hasActiveCd = false
				for _, s in ipairs(invShop.slots or {}) do
					if (s.cooldownRemaining or 0) > 0 then
						hasActiveCd = true
						break
					end
				end
				if hasActiveCd then
					UIController.Refresh()
				end
			end
		end
	end)
end

return UIController
