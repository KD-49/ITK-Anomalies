--!strict
-- UIController.luau
-- Controller Client yang menghubungkan seluruh antarmuka StarterGui (ITKAnomaliesGui)
-- ke logika gameplay ITK Anomalies (HUD, Loket, Kartu Identitas, Ceklis, Laptop,
-- Interkom, Warung Malam, Gardu Listrik, Laporan Shift, Robux Confirm, Game Over, CCTV).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local MarketplaceService = game:GetService("MarketplaceService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CampusDatabase = require(Shared:WaitForChild("Config"):WaitForChild("CampusDatabase"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))
local VisitorGenerator = require(Shared:WaitForChild("Utilities"):WaitForChild("VisitorGenerator"))

local UIController = {}

type ClientHotbarSlot = {
	slot: number,
	itemId: string?,
	name: string?,
	cooldownRemaining: number,
}

type ClientShopItem = {
	slot: number,
	id: string,
	name: string,
	icon: string,
	price: number,
	sanityRestore: number,
	description: string,
	ownedCount: number,
	shopStock: number,
	cooldownRemaining: number,
}

type ClientInventoryShop = {
	coins: number,
	maxSlots: number?,
	filledSlots: number?,
	equippedSlot: number?,
	equippedItemId: string?,
	feedbackMessage: string,
	feedbackSeq: number?,
	waterCooldownRemaining: number,
	hotbarSlots: { ClientHotbarSlot }?,
	shopItems: { ClientShopItem }?,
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
	isOwOCaught: boolean?,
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

type ClientPartyMember = {
	userId: number,
	name: string,
	sanity: number,
	isDowned: boolean,
	isDeadShift5: boolean,
	shift5RespawnRemaining: number,
}

type ClientState = {
	phase: string,
	shiftNumber: number,
	highestShiftRecord: number,
	clockText: string?,
	visitorIndex: number,
	visitorsProcessed: number?,
	totalVisitors: number,
	currentVisitor: ClientCurrentVisitor?,
	shiftReport: ClientShiftReport?,
	gameOverData: ClientGameOverData?,
	sanity: number,
	isDowned: boolean?,
	isBlackout: boolean,
	blackoutRemainingSeconds: number,
	isCctvGlitched: boolean,
	lastPhoneResponse: string?,
	campusData: VisitorGenerator.ShiftCampusData?,
	inventoryShop: ClientInventoryShop?,
	investigation: ClientInvestigationState?,
	partyMembers: { ClientPartyMember }?,
	playerCount: number?,
	maxPlayers: number?,
}

local COLOR_TAB_ACTIVE = Color3.fromRGB(57, 98, 125)
local COLOR_TAB_INACTIVE = Color3.fromRGB(0, 43, 63)
local COLOR_PANEL_TEAL = Color3.fromRGB(22, 80, 99)
local COLOR_PANEL_DARK = Color3.fromRGB(11, 54, 71)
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
local extraState = {
	optionsOpen = false,
	shift5RespawnEndsAt = 0,
	shift5RespawnBuilding = "",
	lobbyInfoMode = "",
}

local extraUi: {
	optionsIconBtn: TextButton?,
	optionsFrame: Frame?,
	optionsVolumeFill: Frame?,
	optionsVolumePercentLabel: TextLabel?,
	optionsMuteBtn: TextButton?,
	optionsBackLobbyBtn: TextButton?,
	partyPanel: Frame?,
	partyListLabel: TextLabel?,
	downedOverlayFrame: Frame?,
	downedOverlaySubLabel: TextLabel?,
	shift5RespawnFrame: Frame?,
	shift5RespawnTimerLabel: TextLabel?,
	lobbyFrame: Frame?,
	lobbyStatsLabel: TextLabel?,
	lobbyContinueBtn: TextButton?,
	lobbyInfoCard: Frame?,
	lobbyInfoTitle: TextLabel?,
	lobbyInfoBody: TextLabel?,
	gameOverCardFrame: Frame?,
	gameOverQuoteBar: Frame?,
} = {}

local reportUi: {
	frame: Frame,
	headerLabel: TextLabel,
	totalVisitorsVal: TextLabel,
	totalAnomaliesVal: TextLabel,
	anomalyRejectedVal: TextLabel,
	anomalyPassedVal: TextLabel,
	shift5SummaryBox: Frame,
	shift5SummaryTitle: TextLabel,
	shift5SummaryDesc: TextLabel,
	accuracyVal: TextLabel,
	salaryVal: TextLabel,
	totalCoinsVal: TextLabel,
	rankBonusLabel: TextLabel,
	rankLetterLabel: TextLabel,
} = {} :: any

local robuxUi: {
	frame: Frame,
	coffeeIcon: Frame,
	pentunganIcon: Frame,
	titleLabel: TextLabel,
	tagLabel: TextLabel,
	descLabel: TextLabel,
	questionLabel: TextLabel,
	buyBtn: TextButton,
	pendingItemType: string,
	pendingTargetUserId: number,
} = {
	pendingItemType = "",
	pendingTargetUserId = 0,
} :: any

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
	itemIcons: { [string]: Frame },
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
local gameOverRetryBtn: TextButton = nil :: any
local gameOverBackLobbyBtn: TextButton = nil :: any

local savedVisitorPartVisuals: { [BasePart]: { color: Color3, material: Enum.Material } } = {}
local savedVisitorClothingColors: { [Instance]: Color3 } = {}
local cctvBlackBodyApplied = false

local function syncVisitorCctvBlackBody(applyBlack: boolean)
	if applyBlack then
		local folder = Workspace:FindFirstChild("ActiveVisitors")
		if not folder then
			return
		end
		for _, desc in ipairs(folder:GetDescendants()) do
			if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
				if not savedVisitorPartVisuals[desc] then
					savedVisitorPartVisuals[desc] = {
						color = desc.Color,
						material = desc.Material,
					}
				end
				desc.Color = Color3.new(0, 0, 0)
				desc.Material = Enum.Material.SmoothPlastic
			elseif desc:IsA("Shirt") or desc:IsA("Pants") then
				if savedVisitorClothingColors[desc] == nil then
					savedVisitorClothingColors[desc] = desc.Color3
				end
				desc.Color3 = Color3.new(0, 0, 0)
			elseif desc:IsA("Decal") or desc:IsA("Texture") then
				if savedVisitorClothingColors[desc] == nil then
					savedVisitorClothingColors[desc] = desc.Color3
				end
				desc.Color3 = Color3.new(0, 0, 0)
			end
		end
		cctvBlackBodyApplied = true
	elseif cctvBlackBodyApplied then
		for part, orig in pairs(savedVisitorPartVisuals) do
			if part.Parent ~= nil then
				part.Color = orig.color
				part.Material = orig.material
			end
		end
		for inst, origColor in pairs(savedVisitorClothingColors) do
			if inst.Parent ~= nil then
				if inst:IsA("Shirt") or inst:IsA("Pants") or inst:IsA("Decal") or inst:IsA("Texture") then
					inst.Color3 = origColor
				end
			end
		end
		table.clear(savedVisitorPartVisuals)
		table.clear(savedVisitorClothingColors)
		cctvBlackBodyApplied = false
	end
end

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

-- Bingkai putih ornamental khas ITK Anomalies (konsisten dengan GameOverCard, LoketDialog, ShiftReportPanel)
local function addOrnamentalBorder(parent: Frame, zIndex: number)
	local function mkBar(name: string, pos: UDim2, size: UDim2, trans: number)
		local f = Instance.new("Frame")
		f.Name = name
		f.Position = pos
		f.Size = size
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BackgroundTransparency = trans
		f.BorderSizePixel = 0
		f.ZIndex = zIndex
		f.Parent = parent
	end
	mkBar("TopEdge", UDim2.new(0, 18, 0, 6), UDim2.new(1, -36, 0, 2), 0.12)
	mkBar("BottomEdge", UDim2.new(0, 18, 1, -8), UDim2.new(1, -36, 0, 2), 0.12)
	mkBar("LeftEdge", UDim2.new(0, 6, 0, 18), UDim2.new(0, 2, 1, -36), 0.12)
	mkBar("RightEdge", UDim2.new(1, -8, 0, 18), UDim2.new(0, 2, 1, -36), 0.12)
	mkBar("CornerTL", UDim2.new(0, 6, 0, 6), UDim2.new(0, 6, 0, 6), 0.04)
	mkBar("CornerTR", UDim2.new(1, -12, 0, 6), UDim2.new(0, 6, 0, 6), 0.04)
	mkBar("CornerBL", UDim2.new(0, 6, 1, -12), UDim2.new(0, 6, 0, 6), 0.04)
	mkBar("CornerBR", UDim2.new(1, -12, 1, -12), UDim2.new(0, 6, 0, 6), 0.04)
end

local function refreshOptionsVolumeUi()
	local vol = AudioController.GetMusicVolume()
	local pct = math.floor(vol * 100 + 0.5)
	if extraUi.optionsVolumeFill then
		extraUi.optionsVolumeFill.Size = UDim2.new(math.clamp(vol, 0, 1), 0, 1, 0)
	end
	if extraUi.optionsVolumePercentLabel then
		extraUi.optionsVolumePercentLabel.Text = string.format("%d%%", pct)
	end
	if extraUi.optionsMuteBtn then
		extraUi.optionsMuteBtn.Text = if pct <= 0 then "Nyalakan Lagu" else "Bisukan Lagu"
	end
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
	-- Dibatasi maksimal 3 angka
	if string.len(dialedDigits) > 3 then
		dialedDigits = string.sub(dialedDigits, 1, 3)
	end
	local chars = { "—", "—", "—" }
	local len = string.len(dialedDigits)
	for i = 1, math.min(3, len) do
		chars[i] = string.sub(dialedDigits, i, i)
	end
	phoneDialDisplayLabel.Text = table.concat(chars, "   ")
end

local function executeInterkomCall()
	if isCallingPhone then
		return
	end
	AudioController.PlayKeypadBeepSound()
	if dialedDigits == "" then
		if phoneTranscriptLabel then
			phoneTranscriptLabel.Text =
				"Masukkan 3 digit nomor telepon kamar asrama terlebih dahulu (Contoh: 101, 201, 104, 105)."
		end
		return
	end
	isCallingPhone = true
	local numToCall = dialedDigits
	AudioController.PlayPhoneRingSound()
	if phoneTranscriptLabel then
		phoneTranscriptLabel.Text = "🔔 Tuuut... Tuuut... Menghubungi nomor kamar [" .. numToCall .. "]..."
	end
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
			if numToCall == "505" then
				phoneOpen = false
				UIController.Refresh()
			end
		end
	end)
end

function UIController.IsPhoneOpen(): boolean
	return phoneOpen and phoneFrame ~= nil and phoneFrame.Visible
end

function UIController.InputInterkomDigit(digit: string)
	if not UIController.IsPhoneOpen() or isCallingPhone then
		return
	end
	if not string.match(digit, "^%d$") then
		return
	end
	AudioController.PlayKeypadBeepSound()
	if string.len(dialedDigits) < 3 then
		dialedDigits = dialedDigits .. digit
		updateDialDisplay()
	end
end

function UIController.DeleteInterkomDigit()
	if not UIController.IsPhoneOpen() or isCallingPhone then
		return
	end
	AudioController.PlayKeypadBeepSound()
	if string.len(dialedDigits) > 0 then
		dialedDigits = string.sub(dialedDigits, 1, -2)
		updateDialDisplay()
	end
end

function UIController.TriggerInterkomCall()
	if not UIController.IsPhoneOpen() then
		return
	end
	executeInterkomCall()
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
	local slots = latestState.inventoryShop.hotbarSlots
	local slotData = if slots then slots[slotIdx] else nil
	if not slotData or not slotData.itemId or slotData.itemId == "" then
		return false
	end
	local elapsedSinceSync = math.max(0, math.floor(os.clock() - lastStateSyncTime))
	local liveCd = math.max(0, (slotData.cooldownRemaining or 0) - elapsedSinceSync)
	return liveCd <= 0
end

function UIController.GetEquippedSlotIndex(): number?
	local st = latestState
	local invShop = if st then st.inventoryShop else nil
	if not invShop then
		return nil
	end
	local eqSlot = invShop.equippedSlot
	local slots = invShop.hotbarSlots
	if eqSlot and slots and slots[eqSlot] and slots[eqSlot].itemId then
		return eqSlot
	end
	return nil
end

function UIController.GetEquippedItemId(): string?
	local st = latestState
	local invShop = if st then st.inventoryShop else nil
	if not invShop then
		return nil
	end
	local eqSlot = UIController.GetEquippedSlotIndex()
	if eqSlot and invShop.hotbarSlots and invShop.hotbarSlots[eqSlot] then
		return invShop.hotbarSlots[eqSlot].itemId
	end
	local eqId = invShop.equippedItemId
	if not eqId or eqId == "" then
		return nil
	end
	return eqId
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
	if latestState.phase == "GameOver" or latestState.phase == "Lobby" or biteCutsceneActive or CameraController.IsCctvOpen() then
		return false
	end
	local invShop = latestState.inventoryShop
	local slots = invShop.hotbarSlots
	local slotData = if slots then slots[slotIdx] else nil
	if not slotData or not slotData.itemId or slotData.itemId == "" then
		return false
	end

	local curEqSlot = UIController.GetEquippedSlotIndex()
	local nextSlot: number? = if curEqSlot == slotIdx then nil else slotIdx
	invShop.equippedSlot = nextSlot
	invShop.equippedItemId = if nextSlot then slotData.itemId else nil
	AudioController.PlayKeypadBeepSound()
	UIController.Refresh()
	if nextSlot ~= nil then
		playHeldEquipPopAnim()
	end
	if sendAction then
		sendAction(RemoteNames.ACTIONS.EQUIP_ITEM, {
			slotIndex = nextSlot or 0,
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
		or (reportUi.frame ~= nil and reportUi.frame.Visible)
		or (robuxUi.frame ~= nil and robuxUi.frame.Visible)
		or (extraUi.optionsFrame ~= nil and extraUi.optionsFrame.Visible)
		or (extraUi.downedOverlayFrame ~= nil and extraUi.downedOverlayFrame.Visible)
		or (extraUi.shift5RespawnFrame ~= nil and extraUi.shift5RespawnFrame.Visible)
		or (gameOverFrame ~= nil and gameOverFrame.Visible)
		or (extraUi.lobbyFrame ~= nil and extraUi.lobbyFrame.Visible)
	return not anyModalOpen
end

function UIController.UseEquippedItem(): boolean
	if isUsingHeldItemAnim then
		return false
	end
	local eqSlot = UIController.GetEquippedSlotIndex()
	local eqId = UIController.GetEquippedItemId()
	if not eqSlot or not eqId or not latestState or not latestState.inventoryShop then
		return false
	end
	if biteCutsceneActive or CameraController.IsCctvOpen() then
		return false
	end
	if latestState.phase ~= "Active" and latestState.phase ~= "WaitingForGate" then
		showFeedbackToast("Item hanya dapat digunakan saat sedang bertugas di shift!", false)
		return false
	end

	local slots = latestState.inventoryShop.hotbarSlots
	local slotData = if slots then slots[eqSlot] else nil
	if not slotData or slotData.itemId ~= eqId then
		return false
	end

	local elapsedSinceSync = math.max(0, math.floor(os.clock() - lastStateSyncTime))
	local liveCd = math.max(0, (slotData.cooldownRemaining or 0) - elapsedSinceSync)
	if liveCd > 0 then
		showFeedbackToast(string.format("%s masih cooldown (%d detik lagi)!", tostring(slotData.name or eqId), liveCd), false)
		return false
	end

	isUsingHeldItemAnim = true
	if eqId == "Kunci" then
		AudioController.PlayKeypadBeepSound()
		if heldSpriteHolder then
			local tilt = TweenService:Create(
				heldSpriteHolder,
				TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Position = UDim2.new(0.5, -14, 0.5, -12),
					Rotation = 18,
				}
			)
			tilt:Play()
			task.delay(0.12, function()
				if heldSpriteHolder then
					TweenService:Create(
						heldSpriteHolder,
						TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{
							Position = UDim2.new(0.5, 0, 0.5, 6),
							Rotation = -6,
						}
					):Play()
				end
				task.delay(0.14, function()
					isUsingHeldItemAnim = false
				end)
			end)
		else
			task.delay(0.22, function()
				isUsingHeldItemAnim = false
			end)
		end
		showFeedbackToast("Dekati pintu ruangan terkunci sambil memegang Kunci, lalu tekan [E]!", false)
		return true
	elseif eqId == "Pentungan" then
		AudioController.PlayBatonSwingSound()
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
		AudioController.PlayDrinkSlurpSound(eqId)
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

	local db: any = if latestState and latestState.campusData then latestState.campusData else CampusDatabase

	if activeComputerTab == 1 then
		for _, r in ipairs(db.PenghuniAsrama or CampusDatabase.PenghuniAsrama) do
			table.insert(rawLines, {
				title = r.nama,
				sub1 = "NIM: " .. r.nim .. "  ·  " .. r.prodi,
				sub2 = "Kamar: " .. r.kamar .. "  |  Masa Berlaku: " .. r.masaBerlaku,
				note = r.keterangan,
				badge = "No. Telp: " .. r.nomorTelepon,
			})
		end
	elseif activeComputerTab == 2 then
		for _, r in ipairs(db.PeminjamanRuangan or CampusDatabase.PeminjamanRuangan) do
			table.insert(rawLines, {
				title = r.peminjam,
				sub1 = "NIM: " .. r.nim .. "  ·  " .. r.prodi,
				sub2 = "Ruang: " .. r.ruang .. "  |  Jam: " .. r.jam,
				note = r.keperluan,
				badge = nil,
			})
		end
	elseif activeComputerTab == 3 then
		for _, r in ipairs(db.JadwalKegiatan or CampusDatabase.JadwalKegiatan) do
			table.insert(rawLines, {
				title = r.organisasi,
				sub1 = "PJ: " .. r.penanggungJawab .. " (NIM: " .. r.nim .. ")",
				sub2 = "Ruang: " .. r.ruang .. "  |  Jam: " .. r.jam,
				note = "Tamu: " .. (r.tamuUndangan or "-"),
				badge = nil,
			})
		end
	elseif activeComputerTab == 4 then
		for _, r in ipairs(db.DosenDanStaf or CampusDatabase.DosenDanStaf) do
			table.insert(rawLines, {
				title = r.nama,
				sub1 = "ID: " .. r.idStaf .. "  ·  " .. r.unit,
				sub2 = "Lokasi: " .. r.ruang,
				note = "Jadwal: " .. r.jadwal,
				badge = nil,
			})
		end
	else
		for _, r in ipairs(db.PaketDanPerbaikan or CampusDatabase.PaketDanPerbaikan) do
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
	local phase = (st :: ClientState).phase
	local shopOpenAllowed = (phase ~= "GameOver" and phase ~= "Lobby")
	local maxSlots = invState.maxSlots or GameConfig.INVENTORY_MAX_SLOTS
	local filledSlots = invState.filledSlots or 0
	local invFull = filledSlots >= maxSlots

	for _, itemData in ipairs(invState.shopItems or {}) do
		local card = shopItemCards[itemData.id]
		if card then
			card.nameLabel.Text = itemData.name
			card.stockLabel.Text = string.format("Stok: %d", itemData.shopStock or 0)
			card.carryLabel.Text = string.format("Tas: %d/%d", filledSlots, maxSlots)

			if itemData.id == "Pentungan" then
				card.descLabel.Text = "Mengusir Anomali <font color='#FBB03B'>1x</font>"
			else
				card.descLabel.Text = string.format("Memulihkan <font color='#FBB03B'>+%d%%</font> Sanity", itemData.sanityRestore or 0)
			end

			local canBuy = shopOpenAllowed
				and ((itemData.shopStock or 0) > 0)
				and (not invFull)
				and ((invState.coins or 0) >= (itemData.price or 0))

			if (itemData.shopStock or 0) <= 0 then
				card.buyBtn.Text = "Habis"
				card.buyBtn.BackgroundColor3 = COLOR_BTN_DISABLED
				card.buyBtn.TextColor3 = COLOR_TEXT_MUTED
			elseif invFull then
				card.buyBtn.Text = "Tas Penuh"
				card.buyBtn.BackgroundColor3 = COLOR_BTN_DISABLED
				card.buyBtn.TextColor3 = COLOR_TEXT_MUTED
			elseif not shopOpenAllowed then
				card.buyBtn.Text = string.format("%d Coins", itemData.price or 0)
				card.buyBtn.BackgroundColor3 = COLOR_BTN_DISABLED
				card.buyBtn.TextColor3 = COLOR_TEXT_MUTED
			else
				card.buyBtn.Text = string.format("%d Coins", itemData.price or 0)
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
	local isLobby = (latestState.phase == "Lobby")
	local isPostShiftLobby = (latestState.phase == "Result")
	local isGameOver = (latestState.phase == "GameOver")
	local hideModalsForChase = isAnomalyChasing or biteCutsceneActive

	-- 0. Lobby Utama Game
	if isLobby then
		CameraController.StartLobbyCamera()
	else
		CameraController.StopLobbyCamera()
	end
	if extraUi.lobbyFrame then
		extraUi.lobbyFrame.Visible = isLobby
		if isLobby then
			local rec = latestState.highestShiftRecord or 1
			local pCount = latestState.playerCount or #Players:GetPlayers()
			local maxP = latestState.maxPlayers or GameConfig.MULTIPLAYER.MAX_PLAYERS
			if extraUi.lobbyStatsLabel then
				extraUi.lobbyStatsLabel.Text = string.format("Rekor: Shift %d   |   Coins: %d   |   Tim: %d/%d", rec, coinsNow, pCount, maxP)
			end
			if extraUi.lobbyContinueBtn then
				extraUi.lobbyContinueBtn.Visible = rec > 1
				extraUi.lobbyContinueBtn.Text = string.format("Lanjutkan Shift %d", math.clamp(rec, 1, 5))
			end
		end
	end

	-- 1. HUD Visibilitas & Header Tengah Atas (tanpa Rekor/Bukti saat shift; tetap terlihat saat dikejar agar bisa pegang Pentungan)
	if hudFrame then
		hudFrame.Visible = (not isLobby) and (not cctvOpen) and (not biteCutsceneActive) and (not isGameOver)
	end

	shiftTitleLabel.Text = string.format("Shift %d", latestState.shiftNumber or 1)
	if latestState.phase == "WaitingForGate" then
		visitorCountLabel.Text = "Buka Gerbang [Tahan E]"
	else
		visitorCountLabel.Text = string.format(
			"Pengunjung %d/%d",
			latestState.visitorsProcessed or 0,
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

	loketFrame.Visible = loketOpen and canOpenLoket and not isLobby and not cctvOpen and not hideModalsForChase
	if quirkSubFrame then
		quirkSubFrame.Visible = quirkSubMenuOpen and loketFrame.Visible
	end
	cardFrame.Visible = cardOpen and canOpenLoket and not isLobby and not cctvOpen and not hideModalsForChase
	laptopFrame.Visible = laptopOpen and not isLobby and not cctvOpen and not hideModalsForChase
	phoneFrame.Visible = phoneOpen and not isLobby and not cctvOpen and not hideModalsForChase
	shopFrame.Visible = shopOpen and not isLobby and not cctvOpen and not hideModalsForChase and not isGameOver
	cctvOverlay.Visible = cctvOpen and not isLobby

	-- 3. Ikon Kanan Atas & Panel Ceklis Kertas (Saat Shift 5 Investigasi, tombol ceklis membuka/tutup TujuanCard)
	local isShift5Inv = (localPlayer:GetAttribute("Shift5InvestigationActive") == true)
	if not isShift5Inv then
		if isLobby or isGameOver then
			AudioController.SetShiftBgmActive(false, false)
		else
			AudioController.SetShiftBgmActive(true, false)
		end
	end
	if checklistIconBtn then
		checklistIconBtn.Visible = not isLobby and not cctvOpen and not hideModalsForChase and not isGameOver
	end
	if shopIconBtn then
		shopIconBtn.Visible = not isLobby and not cctvOpen and not hideModalsForChase and not isGameOver
	end
	if extraUi.optionsIconBtn then
		extraUi.optionsIconBtn.Visible = not isLobby and not cctvOpen and not biteCutsceneActive and not isGameOver
	end
	if extraUi.optionsFrame then
		extraUi.optionsFrame.Visible = extraState.optionsOpen and not biteCutsceneActive
		if extraUi.optionsFrame.Visible then
			refreshOptionsVolumeUi()
			if extraUi.optionsBackLobbyBtn then
				extraUi.optionsBackLobbyBtn.Visible = not isLobby
			end
		end
	end

	-- Status Party Multiplayer (muncul di kiri atas bila ada > 1 pemain sedang bertugas)
	local pMembers = latestState.partyMembers
	local showParty = (not isLobby)
		and (not cctvOpen)
		and (not biteCutsceneActive)
		and (not isGameOver)
		and (type(pMembers) == "table" and #pMembers > 1)
	if extraUi.partyPanel and extraUi.partyListLabel then
		extraUi.partyPanel.Visible = showParty
		if showParty and pMembers then
			local lines: { string } = {}
			for _, m in ipairs(pMembers) do
				local tag = if m.isDowned
					then "SEKARAT (Butuh Kopi)"
					elseif m.isDeadShift5 then string.format("RESPAWN %ds", m.shift5RespawnRemaining or 0)
					else string.format("Sanity %d%%", m.sanity or 100)
				local youMark = if m.userId == localPlayer.UserId then " (Kamu)" else ""
				table.insert(lines, string.format("%s%s  —  %s", tostring(m.name or "Pemain"), youMark, tag))
			end
			extraUi.partyListLabel.Text = table.concat(lines, "\n")
			local h = 34 + (#lines * 20)
			extraUi.partyPanel.Size = UDim2.new(0, 290, 0, h)
		end
	end

	-- Overlay Sekarat (Downed) di Mode Shift
	local localDowned = (latestState.isDowned == true) and (not isLobby) and (not isGameOver) and (not biteCutsceneActive)
	if extraUi.downedOverlayFrame then
		extraUi.downedOverlayFrame.Visible = localDowned
	end

	-- Overlay Cooldown Respawn 30 Detik di Shift 5
	local respawnRem = math.max(0, math.ceil(extraState.shift5RespawnEndsAt - os.clock()))
	local showRespawnWait = (respawnRem > 0) and (not isLobby) and (not isGameOver) and (not biteCutsceneActive)
	if extraUi.shift5RespawnFrame and extraUi.shift5RespawnTimerLabel then
		extraUi.shift5RespawnFrame.Visible = showRespawnWait
		if showRespawnWait then
			extraUi.shift5RespawnTimerLabel.Text = string.format(
				"Hidup kembali dalam %d detik\n(Selama masih ada rekan tim yang bertahan di %s)",
				respawnRem,
				if extraState.shift5RespawnBuilding ~= "" then extraState.shift5RespawnBuilding else "gedung"
			)
		end
	end
	checklistFrame.Visible = notesOpen and not isShift5Inv and not isLobby and not cctvOpen and not hideModalsForChase and not isGameOver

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
						rowUi.checkBtn.Text = "V"
						rowUi.checkBtn.TextColor3 = Color3.fromRGB(28, 132, 54)
						rowUi.crossBtn.Text = ""
					elseif item.status == "Janggal" then
						rowUi.checkBtn.Text = ""
						rowUi.crossBtn.Text = "X"
						rowUi.crossBtn.TextColor3 = Color3.fromRGB(185, 34, 34)
					elseif item.status == "Dilakukan" then
						rowUi.checkBtn.Text = "*"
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
				table.insert(noteSections, "Catatan Temuan:\n- " .. table.concat(notesList, "\n- "))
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
				table.insert(invgLines, string.format("[v] [%s] %s", ev.building, ev.title))
			end
			for _, f in ipairs(invg.findings or {}) do
				if f.triggerType ~= "Evidence" then
					local detail = if f.note ~= "" then (" - " .. f.note) else ""
					table.insert(invgLines, string.format("- [%s] %s%s", f.building, f.title, detail))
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

	-- 5. Tengah Bawah: Hotbar Inventory (6 Slot Non-Stacking) & Tampilan Item yang Dipegang di Tangan
	local equippedSlotIdx = UIController.GetEquippedSlotIndex()
	local equippedId = UIController.GetEquippedItemId()
	local equippedLiveCd = 0
	if invState and invState.hotbarSlots and not isLobby then
		local anyOwned = false
		local elapsedSinceSync = math.max(0, math.floor(os.clock() - lastStateSyncTime))

		for idx = 1, GameConfig.INVENTORY_MAX_SLOTS do
			local slotData = invState.hotbarSlots[idx]
			local slotUi = hotbarSlots[idx]
			if slotUi then
				local itemId = if slotData and slotData.itemId ~= "" then slotData.itemId else nil
				local owned = (itemId ~= nil)
				local isEquipped = owned and (equippedSlotIdx == idx)
				if owned then
					anyOwned = true
				end
				slotUi.button.Visible = true
				slotUi.countLabel.Visible = false
				slotUi.countLabel.Text = ""
				slotUi.button.BackgroundColor3 = if isEquipped
					then Color3.fromRGB(22, 80, 99)
					elseif owned then Color3.fromRGB(38, 42, 48)
					else Color3.fromRGB(24, 30, 36)
				slotUi.button.BackgroundTransparency = if isEquipped then 0.05 elseif owned then 0.25 else 0.55

				if slotUi.stroke then
					slotUi.stroke.Color = if isEquipped
						then COLOR_ALERT_AMBER
						elseif owned then Color3.fromRGB(95, 110, 120)
						else Color3.fromRGB(58, 72, 82)
					slotUi.stroke.Thickness = if isEquipped then 2.4 else 1.4
					slotUi.stroke.Transparency = if isEquipped then 0.0 elseif owned then 0.35 else 0.6
				end
				if slotUi.keyLabel then
					slotUi.keyLabel.TextColor3 = if isEquipped
						then COLOR_ALERT_AMBER
						elseif owned then Color3.fromRGB(168, 194, 204)
						else Color3.fromRGB(108, 124, 134)
				end

				for idKey, icFrame in pairs(slotUi.itemIcons) do
					icFrame.Visible = (itemId ~= nil and idKey == itemId)
				end

				local liveCd = if owned and slotData then math.max(0, (slotData.cooldownRemaining or 0) - elapsedSinceSync) else 0
				if isEquipped then
					equippedLiveCd = liveCd
				end
				if owned and liveCd > 0 then
					slotUi.cooldownOverlay.Visible = true
					slotUi.cooldownLabel.Text = tostring(liveCd) .. "s"
				else
					slotUi.cooldownOverlay.Visible = false
				end
			end
		end

		for _, emptySlot in ipairs(emptyHotbarSlots) do
			emptySlot.Visible = false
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

	-- Efek visual CCTV anomali hampir sempurna: tubuh & pakaian tampak hitam pekat satu badan di kamera CCTV
	local shouldApplyBlackBody = cctvOpen
		and (not isBlackoutNow)
		and (curVis ~= nil)
		and (curVis.profile ~= nil)
		and (curVis.profile.cctvBlackBody == true)
	syncVisitorCctvBlackBody(shouldApplyBlackBody)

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
	reportUi.frame.Visible = showResult and not shopOpen
	local r = latestState.shiftReport
	if showResult and r then
		reportUi.headerLabel.Text = string.format("Pos Satpam ITK  /  Shift %02d", r.shiftNumber or 1)
		reportUi.totalVisitorsVal.Text = string.format("%d orang", r.totalVisitors or 0)
		reportUi.totalAnomaliesVal.Text = tostring(r.totalAnomaliesInShift or 0)
		reportUi.anomalyRejectedVal.Text = tostring(r.anomalyRejected or 0)
		reportUi.anomalyPassedVal.Text = tostring(r.anomalyPassed or 0)
		reportUi.accuracyVal.Text = string.format("%d%%", r.accuracy or 0)
		reportUi.salaryVal.Text = string.format("+%d Coins", r.salary or 0)
		reportUi.totalCoinsVal.Text = string.format("%d Coins", r.totalCoinsNow or coinsNow)
		reportUi.rankBonusLabel.Text = string.format("Bonus peringkat %s: +%d Coins", tostring(r.rank or "D"), r.rankBonus or 0)
		reportUi.rankLetterLabel.Text = tostring(r.rank or "D")

		if r.investigationSummary then
			local bName = tostring(r.investigationSummary.building or "Gedung")
			local cnt = tonumber(r.investigationSummary.collectedCount) or 3
			local tot = tonumber(r.investigationSummary.totalEvidence) or 3
			reportUi.shift5SummaryBox.Visible = true
			reportUi.shift5SummaryTitle.Text = string.format("INVESTIGASI SELESAI · BUKTI %d / %d", cnt, tot)
			reportUi.shift5SummaryDesc.Text = string.format(
				"%s telah diperiksa. Catatan, rekaman, dan foto berhasil dibawa kembali ke pos satpam.",
				bName
			)
		else
			reportUi.shift5SummaryBox.Visible = false
		end
	end

	local showGameOver = (isGameOver and latestState.gameOverData ~= nil)
	if not showGameOver then
		gameOverFrame.Visible = false
	end

	local anyModalPanelOpen = isLobby
		or loketFrame.Visible
		or cardFrame.Visible
		or checklistFrame.Visible
		or laptopFrame.Visible
		or phoneFrame.Visible
		or shopFrame.Visible
		or (wiringFrame ~= nil and wiringFrame.Visible)
		or reportUi.frame.Visible
		or (robuxUi.frame ~= nil and robuxUi.frame.Visible)
		or (extraUi.optionsFrame ~= nil and extraUi.optionsFrame.Visible)
		or gameOverFrame.Visible
		or cctvOpen
	CameraController.SetCursorPanelForcedFree(anyModalPanelOpen)

	-- Update tampilan pixel-art barang yang sedang dipegang di tangan kanan bawah (tanpa tombol/petunjuk klik)
	if heldItemView then
		local showHeld = (equippedId ~= nil)
			and (not isLobby)
			and (not cctvOpen)
			and (not biteCutsceneActive)
			and (not isGameOver)
			and (not anyModalPanelOpen)
		heldItemView.Visible = showHeld
		if useHeldItemBtn then
			useHeldItemBtn.Visible = false
		end
		if showHeld and equippedId then
			for idKey, sprFrame in pairs(heldSprites) do
				sprFrame.Visible = (idKey == equippedId)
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
	extraState.optionsOpen = false
	quirkSubMenuOpen = false
	if wiringFrame then
		wiringFrame.Visible = false
	end
	activeWiringSessionId = nil
	if robuxUi.frame then
		robuxUi.frame.Visible = false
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
				"⚠️ BAHAYA! %s (%s) berbalik mengejarmu! Pegang Pentungan [1-6] & klik/F untuk mengayunkan!",
				tostring(payload.killerName or "Anomali"),
				tostring(payload.anomalyType or "Anomali Agresif")
			),
			false
		)
	elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_OWO_CAUGHT then
		isAnomalyChasing = false
		biteCutsceneActive = true
		UIController.CloseAllPanels()
		if attackVignetteFrame then
			attackVignetteFrame.Visible = true
		end
		local dur = tonumber(payload.duration) or 2.4
		local isAllDead = (payload.isAllDead ~= false)
		task.delay(dur, function()
			if attackVignetteFrame then
				attackVignetteFrame.Visible = false
			end
			if not isAllDead then
				biteCutsceneActive = false
				UIController.Refresh()
			end
		end)
	elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_RESPAWN_WAIT then
		biteCutsceneActive = false
		local rem = tonumber(payload.remainingSeconds) or (GameConfig.SHIFT5_OWO and GameConfig.SHIFT5_OWO.RESPAWN_COOLDOWN) or 30
		extraState.shift5RespawnEndsAt = os.clock() + rem
		extraState.shift5RespawnBuilding = tostring(payload.building or "gedung")
		UIController.Refresh()
	elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_RESPAWNED then
		extraState.shift5RespawnEndsAt = 0
		extraState.shift5RespawnBuilding = ""
		showFeedbackToast("Kamu telah hidup kembali di pintu masuk gedung! Bantu rekanmu mengumpulkan bukti!", false)
		UIController.Refresh()
	elseif cutsceneType == RemoteNames.CUTSCENE.PLAYER_DOWNED then
		isAnomalyChasing = false
		biteCutsceneActive = false
		UIController.CloseAllPanels()
		if extraUi.downedOverlaySubLabel then
			local killer = tostring(payload.killerName or "Anomali Agresif")
			extraUi.downedOverlaySubLabel.Text = string.format(
				"Kamu diserang oleh %s dan sedang sekarat.\nTunggu rekan tim mendatangimu dan memberikan Kopi Hitam (atau membeli Kopi dengan Robux) untuk menghidupkanmu kembali.",
				killer
			)
		end
		UIController.Refresh()
	elseif cutsceneType == RemoteNames.CUTSCENE.PLAYER_REVIVED then
		showFeedbackToast(
			string.format("☕ %s berhasil menghidupkanmu kembali dengan Kopi Hitam!", tostring(payload.rescuerName or "Rekan tim")),
			false
		)
		UIController.Refresh()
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
			biteCutsceneActive = false
			if attackVignetteFrame then
				attackVignetteFrame.Visible = false
			end
			UIController.Refresh()
		end)
	elseif cutsceneType == RemoteNames.CUTSCENE.CHASE_DEFENDED then
		isAnomalyChasing = false
		biteCutsceneActive = false
		AudioController.StopHorrorSounds()
		CameraController.StopAttackCutscene()
		if attackVignetteFrame then
			attackVignetteFrame.Visible = false
		end
		AudioController.PlayBatonHitSound()
		UIController.Refresh()
	elseif cutsceneType == RemoteNames.CUTSCENE.SHIFT5_ENDING then
		UIController.CloseAllPanels()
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

	if data and not data.isOwOCaught and (data.anomalyType == "Sanity Depleted (0%)" or data.anomalyType == "Waktu Perbaikan Habis") then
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

	-- Sesuaikan ukuran lebar & tinggi kartu Game Over secara dinamis agar deskripsi pendek tidak menyisakan ruang kosong luas!
	if extraUi.gameOverCardFrame then
		local causeText = gameOverCauseLabel.Text
		local descText = gameOverDescLabel.Text
		local causeBounds = TextService:GetTextSize(causeText, 17, Enum.Font.Merriweather, Vector2.new(900, 40))
		local singleLineDescBounds = TextService:GetTextSize(descText, 14, Enum.Font.Merriweather, Vector2.new(1200, 40))

		-- Lebar ideal mengikuti panjang teks (min 440px agar 2 tombol muat rapi, maks 620px untuk deskripsi panjang)
		local neededForDesc = singleLineDescBounds.X + 92
		local neededForCause = causeBounds.X + 72
		local cardWidth = math.clamp(math.max(440, math.min(620, math.max(neededForCause, neededForDesc))), 440, 620)

		local descInnerWidth = math.max(240, cardWidth - 72)
		local wrappedDescBounds = TextService:GetTextSize(descText, 14, Enum.Font.Merriweather, Vector2.new(descInnerWidth, 300))
		local descHeight = math.clamp(math.ceil(wrappedDescBounds.Y) + 8, 28, 136)

		gameOverDescLabel.Position = UDim2.new(0, 42, 0, 250)
		gameOverDescLabel.Size = UDim2.new(1, -72, 0, descHeight)
		if extraUi.gameOverQuoteBar then
			extraUi.gameOverQuoteBar.Position = UDim2.new(0, 28, 0, 250)
			extraUi.gameOverQuoteBar.Size = UDim2.new(0, 3, 0, descHeight)
		end

		local cardHeight = math.clamp(250 + descHeight + 28 + 42 + 24, 356, 476)
		extraUi.gameOverCardFrame.Size = UDim2.new(0, cardWidth, 0, cardHeight)

		-- Selalu tampilkan 2 pilihan (Ulangi permainan & Kembali ke Lobby), termasuk saat semua pemain kalah di Shift 5!
		if gameOverRetryBtn and gameOverBackLobbyBtn then
			local btnWidth = math.floor((cardWidth - 56 - 16) / 2)
			gameOverRetryBtn.Visible = true
			gameOverRetryBtn.AnchorPoint = Vector2.new(0, 0)
			gameOverRetryBtn.Position = UDim2.new(0, 28, 1, -66)
			gameOverRetryBtn.Size = UDim2.new(0, btnWidth, 0, 42)

			gameOverBackLobbyBtn.Visible = true
			gameOverBackLobbyBtn.AnchorPoint = Vector2.new(1, 0)
			gameOverBackLobbyBtn.Position = UDim2.new(1, -28, 1, -66)
			gameOverBackLobbyBtn.Size = UDim2.new(0, btnWidth, 0, 42)
		end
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
			if robuxUi.frame then
				robuxUi.frame.Visible = false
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
		if robuxUi.frame then
			robuxUi.frame.Visible = false
		end
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.PC_CCTV then
		loketOpen = false
		cardOpen = false
		laptopOpen = false
		phoneOpen = false
		shopOpen = false
		if robuxUi.frame then
			robuxUi.frame.Visible = false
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
		if robuxUi.frame then
			robuxUi.frame.Visible = false
		end
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.ROBUX_CONFIRM then
		local data = if type(payload) == "table" then payload else {}
		robuxUi.pendingItemType = tostring(data.itemType or "")
		robuxUi.pendingTargetUserId = tonumber(data.targetUserId) or 0
		local itemName = tostring(data.itemName or "Item Robux")
		local price = tonumber(data.robuxPrice) or 25
		local desc = tostring(data.description or "")

		local isCoffee = (robuxUi.pendingItemType == "CoffeeMachine" or robuxUi.pendingItemType == "ReviveCoffee")
		if robuxUi.coffeeIcon and robuxUi.pentunganIcon then
			robuxUi.coffeeIcon.Visible = isCoffee
			robuxUi.pentunganIcon.Visible = not isCoffee
		end
		if robuxUi.titleLabel then
			if robuxUi.pendingItemType == "ReviveCoffee" then
				robuxUi.titleLabel.Text = itemName
			else
				robuxUi.titleLabel.Text = if isCoffee then "Kopi Ekspres Pos Satpam" else "Pentungan Satpam"
			end
		end
		if robuxUi.tagLabel then
			if robuxUi.pendingItemType == "ReviveCoffee" then
				robuxUi.tagLabel.Text = "Hidupkan Teman"
			else
				robuxUi.tagLabel.Text = if isCoffee then "+35% Sanity" else "3× Pakai"
			end
		end
		if robuxUi.descLabel then
			local richDesc = string.gsub(desc, "(%+%d+%% Sanity)", "<font color='#FBB03B'>%1</font>")
			richDesc = string.gsub(richDesc, "(3 kali)", "<font color='#FBB03B'>%1</font>")
			robuxUi.descLabel.Text = richDesc
		end
		if robuxUi.questionLabel then
			robuxUi.questionLabel.Text =
				string.format("Apakah kamu ingin membeli %s seharga <font color='#FBB03B'>%d Robux</font>?", itemName, price)
		end
		if robuxUi.buyBtn then
			robuxUi.buyBtn.Text = string.format("%d Robux", price)
		end
		if robuxUi.frame then
			robuxUi.frame.Visible = true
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

	if newState and (newState.phase == "Lobby" or newState.phase == "WaitingForGate" or newState.phase == "Result") then
		isAnomalyChasing = false
		biteCutsceneActive = false
		decisionPending = false
		isCallingPhone = false
		extraState.shift5RespawnEndsAt = 0
		extraState.shift5RespawnBuilding = ""
		activeWiringSessionId = nil
		AudioController.StopHorrorSounds()
		AudioController.StopShift5ChaseAudio()
		CameraController.StopAttackCutscene()
		if attackVignetteFrame then
			attackVignetteFrame.Visible = false
		end
	elseif newState and newState.phase == "GameOver" then
		extraState.shift5RespawnEndsAt = 0
		extraState.shift5RespawnBuilding = ""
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
	topRightButtons.Size = UDim2.new(0, 56, 0, 186)
	shopIconBtn = topRightButtons:WaitForChild("ShopIconBtn") :: TextButton
	checklistIconBtn = topRightButtons:WaitForChild("ChecklistIconBtn") :: TextButton

	-- Tombol Pengaturan (ikon pixel-art selaras dengan ShopIconBtn & ChecklistIconBtn)
	do
		local oldOptBtn = topRightButtons:FindFirstChild("OptionsIconBtn")
		if oldOptBtn then
			oldOptBtn:Destroy()
		end
		local optBtn = Instance.new("TextButton")
		optBtn.Name = "OptionsIconBtn"
		optBtn.Position = UDim2.new(0, 0, 0, 126)
		optBtn.Size = UDim2.new(0, 52, 0, 52)
		optBtn.BackgroundTransparency = 1
		optBtn.BorderSizePixel = 0
		optBtn.Text = ""
		optBtn.AutoButtonColor = true
		optBtn.ZIndex = 5
		optBtn.Parent = topRightButtons
		extraUi.optionsIconBtn = optBtn

		local optIcon = Instance.new("Frame")
		optIcon.Name = "IconContainer"
		optIcon.AnchorPoint = Vector2.new(0.5, 0.5)
		optIcon.Position = UDim2.new(0.5, 0, 0.5, 0)
		optIcon.Size = UDim2.new(0, 44, 0, 44)
		optIcon.BackgroundTransparency = 1
		optIcon.ZIndex = 6
		optIcon.Parent = optBtn

		local function addOptPx(pos: UDim2, size: UDim2)
			local p = Instance.new("Frame")
			p.Position = pos
			p.Size = size
			p.BackgroundColor3 = Color3.new(1, 1, 1)
			p.BorderSizePixel = 0
			p.ZIndex = 6
			p.Parent = optIcon
		end
		addOptPx(UDim2.new(0.14, 0, 0.24, 0), UDim2.new(0.72, 0, 0.08, 0))
		addOptPx(UDim2.new(0.28, 0, 0.17, 0), UDim2.new(0.16, 0, 0.22, 0))
		addOptPx(UDim2.new(0.14, 0, 0.48, 0), UDim2.new(0.72, 0, 0.08, 0))
		addOptPx(UDim2.new(0.58, 0, 0.41, 0), UDim2.new(0.16, 0, 0.22, 0))
		addOptPx(UDim2.new(0.14, 0, 0.72, 0), UDim2.new(0.72, 0, 0.08, 0))
		addOptPx(UDim2.new(0.38, 0, 0.65, 0), UDim2.new(0.16, 0, 0.22, 0))

		optBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			extraState.optionsOpen = not extraState.optionsOpen
			if extraState.optionsOpen then
				shopOpen = false
				notesOpen = false
				laptopOpen = false
				phoneOpen = false
				loketOpen = false
				cardOpen = false
			end
			UIController.Refresh()
		end)
	end

	shopIconBtn.MouseButton1Click:Connect(function()
		shopOpen = not shopOpen
		if shopOpen then
			notesOpen = false
			extraState.optionsOpen = false
			laptopOpen = false
			phoneOpen = false
		end
		UIController.Refresh()
	end)

	checklistIconBtn.MouseButton1Click:Connect(function()
		if localPlayer:GetAttribute("Shift5InvestigationActive") == true then
			local curSeq = tonumber(localPlayer:GetAttribute("Shift5TujuanToggleSeq")) or 0
			localPlayer:SetAttribute("Shift5TujuanToggleSeq", curSeq + 1)
			return
		end
		notesOpen = not notesOpen
		if notesOpen then
			shopOpen = false
			extraState.optionsOpen = false
		end
		UIController.Refresh()
	end)

	-- Hapus tombol dev skip Shift 5 pada versi rilis final
	local oldDevSkipBtn = hudFrame:FindFirstChild("DevSkipShift5Btn")
	if oldDevSkipBtn then
		oldDevSkipBtn:Destroy()
	end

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

	-- Hotbar Inventory (6 Slot Non-Stacking statis di StarterGui: Slot1..Slot6)
	hotbarContainer = hudFrame:WaitForChild("HotbarContainer") :: Frame
	local allItemKeys = { "AirPutih", "Teh", "Kopi", "Mie", "Pentungan" }
	for idx = 1, GameConfig.INVENTORY_MAX_SLOTS do
		local slotBtn = hotbarContainer:WaitForChild("Slot" .. tostring(idx)) :: TextButton
		slotBtn.LayoutOrder = idx
		local slotStroke = slotBtn:FindFirstChildOfClass("UIStroke")
		local keyLbl = slotBtn:FindFirstChild("KeyLabel") :: TextLabel?
		if keyLbl then
			keyLbl.Text = tostring(idx)
		end
		local countLbl = slotBtn:WaitForChild("CountLabel") :: TextLabel
		countLbl.Visible = false
		local cdOverlay = slotBtn:WaitForChild("CooldownOverlay") :: Frame
		local cdLbl = cdOverlay:WaitForChild("CooldownLabel") :: TextLabel

		local dynHolder = slotBtn:WaitForChild("DynamicIcons") :: Frame
		local slotItemIcons: { [string]: Frame } = {}
		for _, itemKey in ipairs(allItemKeys) do
			local icFrame = dynHolder:WaitForChild("Icon_" .. itemKey) :: Frame
			icFrame.Visible = false
			slotItemIcons[itemKey] = icFrame
		end

		-- Ikon Kunci khusus investigasi Shift 5 (emas dengan lubang cincin & 2 gigi)
		local existingKeyIcon = dynHolder:FindFirstChild("Icon_Kunci")
		local keyIconFrame: Frame
		if existingKeyIcon and existingKeyIcon:IsA("Frame") then
			keyIconFrame = existingKeyIcon
		else
			keyIconFrame = Instance.new("Frame")
			keyIconFrame.Name = "Icon_Kunci"
			keyIconFrame.Size = UDim2.new(1, 0, 1, 0)
			keyIconFrame.BackgroundTransparency = 1
			keyIconFrame.Rotation = -35
			keyIconFrame.Parent = dynHolder

			local kGold = Color3.fromRGB(245, 196, 66)
			local kEdge = Color3.fromRGB(255, 236, 150)

			local ring = Instance.new("Frame")
			ring.AnchorPoint = Vector2.new(0.5, 0.5)
			ring.Position = UDim2.new(0.28, 0, 0.5, 0)
			ring.Size = UDim2.new(0, 16, 0, 16)
			ring.BackgroundColor3 = kGold
			ring.BorderSizePixel = 0
			ring.Parent = keyIconFrame
			addCorner(ring, 8)
			addStroke(ring, kEdge, 1)

			local hole = Instance.new("Frame")
			hole.AnchorPoint = Vector2.new(0.5, 0.5)
			hole.Position = UDim2.new(0.5, 0, 0.5, 0)
			hole.Size = UDim2.new(0, 6, 0, 6)
			hole.BackgroundColor3 = Color3.fromRGB(28, 34, 42)
			hole.BorderSizePixel = 0
			hole.Parent = ring
			addCorner(hole, 3)

			local shaft = Instance.new("Frame")
			shaft.AnchorPoint = Vector2.new(0, 0.5)
			shaft.Position = UDim2.new(0.38, 0, 0.5, 0)
			shaft.Size = UDim2.new(0, 22, 0, 5)
			shaft.BackgroundColor3 = kGold
			shaft.BorderSizePixel = 0
			shaft.Parent = keyIconFrame
			addCorner(shaft, 2)

			local t1 = Instance.new("Frame")
			t1.Position = UDim2.new(0.68, 0, 0.5, 2)
			t1.Size = UDim2.new(0, 4, 0, 8)
			t1.BackgroundColor3 = kGold
			t1.BorderSizePixel = 0
			t1.Parent = keyIconFrame

			local t2 = Instance.new("Frame")
			t2.Position = UDim2.new(0.80, 0, 0.5, 2)
			t2.Size = UDim2.new(0, 4, 0, 6)
			t2.BackgroundColor3 = kGold
			t2.BorderSizePixel = 0
			t2.Parent = keyIconFrame
		end
		keyIconFrame.Visible = false
		slotItemIcons["Kunci"] = keyIconFrame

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
			itemIcons = slotItemIcons,
		}
	end
	hotbarContainer.Visible = false

	-- Tampilan Pixel-Art Item yang Dipegang di Tangan (First-Person Viewmodel 2D statis di StarterGui)
	heldItemView = hudFrame:WaitForChild("HeldItemView") :: Frame
	heldItemView.Visible = false
	heldSpriteHolder = heldItemView:WaitForChild("SpriteHolder") :: Frame
	local heldKeySprite: Frame
	do
		local existingHeldKey = heldSpriteHolder:FindFirstChild("HeldSprite_Kunci")
		if existingHeldKey and existingHeldKey:IsA("Frame") then
			heldKeySprite = existingHeldKey
		else
			local hk = Instance.new("Frame")
			hk.Name = "HeldSprite_Kunci"
			hk.AnchorPoint = Vector2.new(0.5, 0.5)
			hk.Position = UDim2.new(0.5, 0, 0.5, 0)
			hk.Size = UDim2.new(0, 170, 0, 96)
			hk.BackgroundTransparency = 1
			hk.Rotation = -28
			hk.Parent = heldSpriteHolder

			local kGold = Color3.fromRGB(245, 196, 66)
			local kDark = Color3.fromRGB(168, 122, 24)
			local kShine = Color3.fromRGB(255, 242, 175)

			local ring = Instance.new("Frame")
			ring.AnchorPoint = Vector2.new(0.5, 0.5)
			ring.Position = UDim2.new(0.24, 0, 0.48, 0)
			ring.Size = UDim2.new(0, 64, 0, 64)
			ring.BackgroundColor3 = kGold
			ring.BorderSizePixel = 0
			ring.Parent = hk
			addCorner(ring, 32)
			addStroke(ring, kDark, 3)

			local shine = Instance.new("Frame")
			shine.Position = UDim2.new(0, 10, 0, 8)
			shine.Size = UDim2.new(0, 18, 0, 8)
			shine.BackgroundColor3 = kShine
			shine.BackgroundTransparency = 0.25
			shine.BorderSizePixel = 0
			shine.Parent = ring
			addCorner(shine, 4)

			local hole = Instance.new("Frame")
			hole.AnchorPoint = Vector2.new(0.5, 0.5)
			hole.Position = UDim2.new(0.5, 0, 0.5, 0)
			hole.Size = UDim2.new(0, 22, 0, 22)
			hole.BackgroundColor3 = Color3.fromRGB(20, 26, 32)
			hole.BackgroundTransparency = 0.15
			hole.BorderSizePixel = 0
			hole.Parent = ring
			addCorner(hole, 11)
			addStroke(hole, kDark, 2)

			local shaft = Instance.new("Frame")
			shaft.AnchorPoint = Vector2.new(0, 0.5)
			shaft.Position = UDim2.new(0.38, 0, 0.48, 0)
			shaft.Size = UDim2.new(0, 96, 0, 18)
			shaft.BackgroundColor3 = kGold
			shaft.BorderSizePixel = 0
			shaft.Parent = hk
			addCorner(shaft, 4)
			addStroke(shaft, kDark, 2.5)

			local shaftHi = Instance.new("Frame")
			shaftHi.Position = UDim2.new(0, 4, 0, 3)
			shaftHi.Size = UDim2.new(1, -8, 0, 4)
			shaftHi.BackgroundColor3 = kShine
			shaftHi.BackgroundTransparency = 0.35
			shaftHi.BorderSizePixel = 0
			shaftHi.Parent = shaft

			local t1 = Instance.new("Frame")
			t1.Position = UDim2.new(0.68, 0, 0.56, 0)
			t1.Size = UDim2.new(0, 14, 0, 30)
			t1.BackgroundColor3 = kGold
			t1.BorderSizePixel = 0
			t1.Parent = hk
			addCorner(t1, 2)
			addStroke(t1, kDark, 2)

			local t2 = Instance.new("Frame")
			t2.Position = UDim2.new(0.81, 0, 0.56, 0)
			t2.Size = UDim2.new(0, 14, 0, 22)
			t2.BackgroundColor3 = kGold
			t2.BorderSizePixel = 0
			t2.Parent = hk
			addCorner(t2, 2)
			addStroke(t2, kDark, 2)

			heldKeySprite = hk
		end
		heldKeySprite.Visible = false
	end
	heldSprites = {
		AirPutih = heldSpriteHolder:WaitForChild("HeldSprite_AirPutih") :: Frame,
		Kopi = heldSpriteHolder:WaitForChild("HeldSprite_Kopi") :: Frame,
		Teh = heldSpriteHolder:WaitForChild("HeldSprite_Teh") :: Frame,
		Mie = heldSpriteHolder:WaitForChild("HeldSprite_Mie") :: Frame,
		Pentungan = heldSpriteHolder:WaitForChild("HeldSprite_Pentungan") :: Frame,
		Kunci = heldKeySprite,
	}
	heldTapUseBtn = heldItemView:WaitForChild("TapUseBtn") :: TextButton
	useHeldItemBtn = heldItemView:WaitForChild("UseHeldItemBtn") :: TextButton
	useHeldItemBtn.Visible = false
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
			if string.len(dialedDigits) < 3 then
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
		executeInterkomCall()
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
			local pack = GameConfig.COIN_PACKS and GameConfig.COIN_PACKS[packName]
			if pack and pack.productId > 0 then
				MarketplaceService:PromptProductPurchase(localPlayer, pack.productId)
			else
				showFeedbackToast("Produk koin belum diatur.", false)
			end
		end)
	end

	local itemsSec = shopScroll:WaitForChild("ItemsSection") :: Frame
	local itemsGrid = itemsSec:WaitForChild("ItemsGrid") :: Frame
	shopItemCards = {}

	for _, itemId in ipairs(GameConfig.SHOP_ITEM_ORDER) do
		local cardInst = itemsGrid:FindFirstChild("ItemCard_" .. itemId)
		if cardInst and cardInst:IsA("Frame") then
			local bBtn = cardInst:WaitForChild("BuyBtn") :: TextButton
			bBtn.MouseButton1Click:Connect(function()
				if not latestState or latestState.phase == "GameOver" or latestState.phase == "Lobby" then
					showFeedbackToast("Toko hanya dapat digunakan saat sedang bertugas!", false)
					return
				end
				if sendAction then
					sendAction(RemoteNames.ACTIONS.BUY_ITEM, { itemId = itemId })
				end
			end)
			shopItemCards[itemId] = {
				itemId = itemId,
				nameLabel = cardInst:WaitForChild("ItemNameLabel") :: TextLabel,
				stockLabel = cardInst:WaitForChild("StockLabel") :: TextLabel,
				descLabel = cardInst:WaitForChild("DescLabel") :: TextLabel,
				carryLabel = cardInst:WaitForChild("CarryLabel") :: TextLabel,
				buyBtn = bBtn,
			}
		end
	end

	-- Sembunyikan bagian Upgrades saja sesuai desain Toko
	local upgSec = shopScroll:WaitForChild("UpgradesSection") :: Frame
	upgSec.Visible = false
	local upgGrid = upgSec:WaitForChild("UpgradesGrid") :: Frame
	for _, upgName in ipairs({ "Upg_ExtraInv", "Upg_SanityBoost", "Upg_SpeedPill", "Upg_Flashlight", "Upg_ExtraCoins", "Upg_SuperShoes" }) do
		local card = upgGrid:WaitForChild(upgName) :: Frame
		local bBtn = card:WaitForChild("BuyBtn") :: TextButton
		bBtn.MouseButton1Click:Connect(function()
			showFeedbackToast("Upgrade belum tersedia.", false)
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
	do
		gameOverFrame = screenGui:WaitForChild("GameOverPanel") :: Frame
		gameOverFrame.Visible = false
		local gameOverCard = gameOverFrame:WaitForChild("GameOverCard") :: Frame
		extraUi.gameOverCardFrame = gameOverCard
		extraUi.gameOverQuoteBar = gameOverCard:WaitForChild("QuoteBar") :: Frame
		gameOverMetaLabel = gameOverCard:WaitForChild("GameOverMetaLabel") :: TextLabel
		gameOverCauseLabel = gameOverCard:WaitForChild("GameOverCauseLabel") :: TextLabel
		gameOverDescLabel = gameOverCard:WaitForChild("GameOverDescLabel") :: TextLabel

		local retryBtn = gameOverCard:WaitForChild("RetryShiftBtn") :: TextButton
		gameOverRetryBtn = retryBtn
		retryBtn.MouseButton1Click:Connect(function()
			AudioController.StopHorrorSounds()
			AudioController.StopShift5ChaseAudio()
			gameOverFrame.Visible = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.RETRY_SHIFT, {})
			end
		end)

		local backLobbyBtn = gameOverCard:WaitForChild("BackLobbyBtn") :: TextButton
		gameOverBackLobbyBtn = backLobbyBtn
		backLobbyBtn.MouseButton1Click:Connect(function()
			AudioController.StopHorrorSounds()
			AudioController.StopShift5ChaseAudio()
			gameOverFrame.Visible = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.RETURN_TO_LOBBY, {})
			end
		end)
	end

	-- 12. Laporan Selesai Shift
	do
		local rFrame = screenGui:WaitForChild("ShiftReportPanel") :: Frame
		rFrame.Visible = false
		reportUi.frame = rFrame
		reportUi.headerLabel = rFrame:WaitForChild("ReportHeaderLabel") :: TextLabel
		local tvRow = rFrame:WaitForChild("TotalVisitorsValRow") :: Frame
		reportUi.totalVisitorsVal = tvRow:WaitForChild("TotalVisitorsVal") :: TextLabel
		local taRow = rFrame:WaitForChild("TotalAnomaliesValRow") :: Frame
		reportUi.totalAnomaliesVal = taRow:WaitForChild("TotalAnomaliesVal") :: TextLabel
		local arRow = rFrame:WaitForChild("AnomalyRejectedValRow") :: Frame
		reportUi.anomalyRejectedVal = arRow:WaitForChild("AnomalyRejectedVal") :: TextLabel
		local apRow = rFrame:WaitForChild("AnomalyPassedValRow") :: Frame
		reportUi.anomalyPassedVal = apRow:WaitForChild("AnomalyPassedVal") :: TextLabel

		reportUi.shift5SummaryBox = rFrame:WaitForChild("Shift5SummaryBox") :: Frame
		reportUi.shift5SummaryTitle = reportUi.shift5SummaryBox:WaitForChild("Shift5SummaryTitle") :: TextLabel
		reportUi.shift5SummaryDesc = reportUi.shift5SummaryBox:WaitForChild("Shift5SummaryDesc") :: TextLabel

		local accPill = rFrame:WaitForChild("AccuracyValPill") :: Frame
		reportUi.accuracyVal = accPill:WaitForChild("AccuracyVal") :: TextLabel
		local salPill = rFrame:WaitForChild("SalaryValPill") :: Frame
		reportUi.salaryVal = salPill:WaitForChild("SalaryVal") :: TextLabel
		local tcPill = rFrame:WaitForChild("TotalCoinsValPill") :: Frame
		reportUi.totalCoinsVal = tcPill:WaitForChild("TotalCoinsVal") :: TextLabel

		reportUi.rankBonusLabel = rFrame:WaitForChild("RankBonusLabel") :: TextLabel
		local rankCircle = rFrame:WaitForChild("RankCircle") :: Frame
		reportUi.rankLetterLabel = rankCircle:WaitForChild("RankLetterLabel") :: TextLabel

		local nextBtn = rFrame:WaitForChild("NextShiftBtn") :: TextButton
		local closeReportBtn = rFrame:WaitForChild("CloseReportBtn") :: TextButton
		local function proceedNextShift()
			shopOpen = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.NEXT_SHIFT, {})
			end
		end
		nextBtn.MouseButton1Click:Connect(proceedNextShift)
		closeReportBtn.MouseButton1Click:Connect(proceedNextShift)
	end

	-- 13. Robux Confirm Panel
	do
		local rcFrame = screenGui:WaitForChild("RobuxConfirmPanel") :: Frame
		rcFrame.Visible = false
		robuxUi.frame = rcFrame
		local rIconBox = rcFrame:WaitForChild("RobuxIconBox") :: Frame
		robuxUi.coffeeIcon = rIconBox:WaitForChild("CoffeeIcon") :: Frame
		robuxUi.pentunganIcon = rIconBox:WaitForChild("PentunganIcon") :: Frame
		robuxUi.titleLabel = rcFrame:WaitForChild("RobuxItemTitleLabel") :: TextLabel
		local tagPill = rcFrame:WaitForChild("TagPill") :: Frame
		robuxUi.tagLabel = tagPill:WaitForChild("RobuxItemTagLabel") :: TextLabel
		robuxUi.descLabel = rcFrame:WaitForChild("RobuxItemDescLabel") :: TextLabel
		robuxUi.questionLabel = rcFrame:WaitForChild("RobuxConfirmQuestionLabel") :: TextLabel
		robuxUi.buyBtn = rcFrame:WaitForChild("RobuxBuyBtn") :: TextButton
		local robuxCancelBtn = rcFrame:WaitForChild("RobuxCancelBtn") :: TextButton
		local closeRobuxBtn = rcFrame:WaitForChild("CloseRobuxBtn") :: TextButton

		robuxUi.buyBtn.MouseButton1Click:Connect(function()
			robuxUi.frame.Visible = false
			if sendAction and robuxUi.pendingItemType ~= "" then
				sendAction(RemoteNames.ACTIONS.BUY_ROBUX_ITEM, {
					itemType = robuxUi.pendingItemType,
					targetUserId = robuxUi.pendingTargetUserId,
				})
			end
		end)
		robuxCancelBtn.MouseButton1Click:Connect(function()
			robuxUi.frame.Visible = false
		end)
		closeRobuxBtn.MouseButton1Click:Connect(function()
			robuxUi.frame.Visible = false
		end)
	end

	-- 14. Lobby Game Utama (Desain Teal & Bingkai Putih Ornamental Khas ITK Anomalies)
	do
		local existingLobby = screenGui:FindFirstChild("LobbyPanel")
		if existingLobby then
			existingLobby:Destroy()
		end

		local lobbyOverlay = Instance.new("Frame")
		lobbyOverlay.Name = "LobbyPanel"
		lobbyOverlay.Size = UDim2.new(1, 0, 1, 0)
		lobbyOverlay.BackgroundColor3 = Color3.fromRGB(5, 14, 20)
		lobbyOverlay.BackgroundTransparency = 0.42
		lobbyOverlay.BorderSizePixel = 0
		lobbyOverlay.ZIndex = 40
		lobbyOverlay.Visible = true
		lobbyOverlay.Parent = screenGui
		extraUi.lobbyFrame = lobbyOverlay

		local lobbyCard = Instance.new("Frame")
		lobbyCard.Name = "LobbyMenuCard"
		lobbyCard.AnchorPoint = Vector2.new(0, 0.5)
		lobbyCard.Position = UDim2.new(0, 64, 0.5, 0)
		lobbyCard.Size = UDim2.new(0, 464, 0, 506)
		lobbyCard.BackgroundColor3 = COLOR_PANEL_TEAL
		lobbyCard.BackgroundTransparency = 0
		lobbyCard.BorderSizePixel = 0
		lobbyCard.ZIndex = 42
		lobbyCard.Parent = lobbyOverlay
		addOrnamentalBorder(lobbyCard, 43)

		local badgeLbl = Instance.new("TextLabel")
		badgeLbl.Size = UDim2.new(1, -56, 0, 20)
		badgeLbl.Position = UDim2.new(0, 28, 0, 26)
		badgeLbl.BackgroundTransparency = 1
		badgeLbl.Text = "INSTITUT TEKNOLOGI KALIMANTAN  /  POS SATPAM MALAM"
		badgeLbl.TextColor3 = Color3.fromRGB(168, 194, 204)
		badgeLbl.Font = Enum.Font.Merriweather
		badgeLbl.TextSize = 11
		badgeLbl.TextXAlignment = Enum.TextXAlignment.Left
		badgeLbl.ZIndex = 43
		badgeLbl.Parent = lobbyCard

		local titleLbl = Instance.new("TextLabel")
		titleLbl.Size = UDim2.new(1, -56, 0, 48)
		titleLbl.Position = UDim2.new(0, 28, 0, 50)
		titleLbl.BackgroundTransparency = 1
		titleLbl.Text = "ITK ANOMALIES"
		titleLbl.TextColor3 = COLOR_ICE_WHITE
		titleLbl.Font = Enum.Font.Merriweather
		titleLbl.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		titleLbl.TextSize = 36
		titleLbl.TextXAlignment = Enum.TextXAlignment.Left
		titleLbl.ZIndex = 43
		titleLbl.Parent = lobbyCard

		local accentLine = Instance.new("Frame")
		accentLine.Size = UDim2.new(1, -56, 0, 2)
		accentLine.Position = UDim2.new(0, 28, 0, 106)
		accentLine.BackgroundColor3 = Color3.fromRGB(168, 194, 204)
		accentLine.BackgroundTransparency = 0.45
		accentLine.BorderSizePixel = 0
		accentLine.ZIndex = 43
		accentLine.Parent = lobbyCard

		local subLbl = Instance.new("TextLabel")
		subLbl.Size = UDim2.new(1, -56, 0, 50)
		subLbl.Position = UDim2.new(0, 28, 0, 118)
		subLbl.BackgroundTransparency = 1
		subLbl.Text = "Periksa kartu identitas, cek data laptop & interkom asrama, tolak anomali, dan bertahan bersama tim (hingga 4 pemain) sampai pukul 06:00 WITA."
		subLbl.TextColor3 = Color3.fromRGB(224, 238, 244)
		subLbl.Font = Enum.Font.Merriweather
		subLbl.TextSize = 13
		subLbl.TextWrapped = true
		subLbl.TextXAlignment = Enum.TextXAlignment.Left
		subLbl.TextYAlignment = Enum.TextYAlignment.Top
		subLbl.ZIndex = 43
		subLbl.Parent = lobbyCard

		local statsPill = Instance.new("Frame")
		statsPill.Size = UDim2.new(1, -56, 0, 34)
		statsPill.Position = UDim2.new(0, 28, 0, 178)
		statsPill.BackgroundColor3 = COLOR_PANEL_DARK
		statsPill.BorderSizePixel = 0
		statsPill.ZIndex = 43
		statsPill.Parent = lobbyCard

		local statsText = Instance.new("TextLabel")
		statsText.Size = UDim2.new(1, -20, 1, 0)
		statsText.Position = UDim2.new(0, 10, 0, 0)
		statsText.BackgroundTransparency = 1
		statsText.Text = "Rekor: Shift 1   |   Coins: 0   |   Tim: 1/4"
		statsText.TextColor3 = COLOR_ICE_WHITE
		statsText.Font = Enum.Font.RobotoMono
		statsText.FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		statsText.TextSize = 13
		statsText.TextXAlignment = Enum.TextXAlignment.Left
		statsText.ZIndex = 44
		statsText.Parent = statsPill
		extraUi.lobbyStatsLabel = statsText

		local btnStack = Instance.new("Frame")
		btnStack.Size = UDim2.new(1, -56, 0, 224)
		btnStack.Position = UDim2.new(0, 28, 0, 228)
		btnStack.BackgroundTransparency = 1
		btnStack.ZIndex = 43
		btnStack.Parent = lobbyCard

		local btnList = Instance.new("UIListLayout")
		btnList.Padding = UDim.new(0, 10)
		btnList.SortOrder = Enum.SortOrder.LayoutOrder
		btnList.Parent = btnStack

		local playBtn = Instance.new("TextButton")
		playBtn.Name = "PlayShiftBtn"
		playBtn.LayoutOrder = 1
		playBtn.Size = UDim2.new(1, 0, 0, 46)
		playBtn.BackgroundColor3 = COLOR_ICE_WHITE
		playBtn.Text = "Mulai Jaga (Shift 1)"
		playBtn.TextColor3 = COLOR_DARK_TEAL
		playBtn.Font = Enum.Font.Merriweather
		playBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		playBtn.TextSize = 17
		playBtn.AutoButtonColor = true
		playBtn.ZIndex = 44
		playBtn.Parent = btnStack
		addCorner(playBtn, 6)

		local continueBtn = Instance.new("TextButton")
		continueBtn.Name = "ContinueShiftBtn"
		continueBtn.LayoutOrder = 2
		continueBtn.Size = UDim2.new(1, 0, 0, 42)
		continueBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
		continueBtn.Text = "Lanjutkan Shift 2"
		continueBtn.TextColor3 = COLOR_ICE_WHITE
		continueBtn.Font = Enum.Font.Merriweather
		continueBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		continueBtn.TextSize = 15
		continueBtn.Visible = false
		continueBtn.ZIndex = 44
		continueBtn.Parent = btnStack
		addCorner(continueBtn, 6)
		addStroke(continueBtn, COLOR_ICE_WHITE, 1.2)
		extraUi.lobbyContinueBtn = continueBtn

		local infoRow = Instance.new("Frame")
		infoRow.LayoutOrder = 3
		infoRow.Size = UDim2.new(1, 0, 0, 40)
		infoRow.BackgroundTransparency = 1
		infoRow.ZIndex = 44
		infoRow.Parent = btnStack

		local guideBtn = Instance.new("TextButton")
		guideBtn.Size = UDim2.new(0.48, 0, 1, 0)
		guideBtn.Position = UDim2.new(0, 0, 0, 0)
		guideBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
		guideBtn.Text = "Cara Bermain"
		guideBtn.TextColor3 = COLOR_ICE_WHITE
		guideBtn.Font = Enum.Font.Merriweather
		guideBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		guideBtn.TextSize = 13
		guideBtn.ZIndex = 45
		guideBtn.Parent = infoRow
		addCorner(guideBtn, 6)

		local controlsBtn = Instance.new("TextButton")
		controlsBtn.Size = UDim2.new(0.48, 0, 1, 0)
		controlsBtn.Position = UDim2.new(0.52, 0, 0, 0)
		controlsBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
		controlsBtn.Text = "Kontrol"
		controlsBtn.TextColor3 = COLOR_ICE_WHITE
		controlsBtn.Font = Enum.Font.Merriweather
		controlsBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		controlsBtn.TextSize = 13
		controlsBtn.ZIndex = 45
		controlsBtn.Parent = infoRow
		addCorner(controlsBtn, 6)

		local lobbyOptBtn = Instance.new("TextButton")
		lobbyOptBtn.Name = "LobbyOptionsBtn"
		lobbyOptBtn.LayoutOrder = 4
		lobbyOptBtn.Size = UDim2.new(1, 0, 0, 38)
		lobbyOptBtn.BackgroundColor3 = COLOR_PANEL_DARK
		lobbyOptBtn.Text = "Pengaturan Volume Lagu"
		lobbyOptBtn.TextColor3 = COLOR_ICE_WHITE
		lobbyOptBtn.Font = Enum.Font.Merriweather
		lobbyOptBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		lobbyOptBtn.TextSize = 13
		lobbyOptBtn.ZIndex = 44
		lobbyOptBtn.Parent = btnStack
		addCorner(lobbyOptBtn, 6)

		local footerHint = Instance.new("TextLabel")
		footerHint.Size = UDim2.new(1, -56, 0, 22)
		footerHint.Position = UDim2.new(0, 28, 1, -34)
		footerHint.BackgroundTransparency = 1
		footerHint.Text = "Shift 1–5  |  Multiplayer 1–4 Pemain  |  Coins Tersimpan Otomatis"
		footerHint.TextColor3 = Color3.fromRGB(168, 194, 204)
		footerHint.Font = Enum.Font.Merriweather
		footerHint.TextSize = 11
		footerHint.TextXAlignment = Enum.TextXAlignment.Left
		footerHint.ZIndex = 43
		footerHint.Parent = lobbyCard

		-- Kartu Info Samping (Cara Bermain / Kontrol)
		local infoCard = Instance.new("Frame")
		infoCard.Name = "LobbyInfoCard"
		infoCard.AnchorPoint = Vector2.new(0, 0.5)
		infoCard.Position = UDim2.new(0, 548, 0.5, 0)
		infoCard.Size = UDim2.new(0, 440, 0, 430)
		infoCard.BackgroundColor3 = COLOR_PANEL_TEAL
		infoCard.BackgroundTransparency = 0
		infoCard.BorderSizePixel = 0
		infoCard.Visible = false
		infoCard.ZIndex = 42
		infoCard.Parent = lobbyOverlay
		addOrnamentalBorder(infoCard, 43)
		extraUi.lobbyInfoCard = infoCard

		local infoTitle = Instance.new("TextLabel")
		infoTitle.Size = UDim2.new(1, -68, 0, 30)
		infoTitle.Position = UDim2.new(0, 24, 0, 20)
		infoTitle.BackgroundTransparency = 1
		infoTitle.Text = "Cara Bermain"
		infoTitle.TextColor3 = COLOR_ICE_WHITE
		infoTitle.Font = Enum.Font.Merriweather
		infoTitle.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		infoTitle.TextSize = 18
		infoTitle.TextXAlignment = Enum.TextXAlignment.Left
		infoTitle.ZIndex = 43
		infoTitle.Parent = infoCard
		extraUi.lobbyInfoTitle = infoTitle

		local closeInfoBtn = Instance.new("TextButton")
		closeInfoBtn.Size = UDim2.new(0, 28, 0, 28)
		closeInfoBtn.Position = UDim2.new(1, -46, 0, 20)
		closeInfoBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
		closeInfoBtn.Text = "X"
		closeInfoBtn.TextColor3 = COLOR_ICE_WHITE
		closeInfoBtn.Font = Enum.Font.Merriweather
		closeInfoBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		closeInfoBtn.TextSize = 14
		closeInfoBtn.ZIndex = 44
		closeInfoBtn.Parent = infoCard
		addCorner(closeInfoBtn, 4)

		local infoBody = Instance.new("TextLabel")
		infoBody.Size = UDim2.new(1, -48, 1, -76)
		infoBody.Position = UDim2.new(0, 24, 0, 58)
		infoBody.BackgroundTransparency = 1
		infoBody.Text = ""
		infoBody.TextColor3 = Color3.fromRGB(228, 240, 244)
		infoBody.Font = Enum.Font.Merriweather
		infoBody.TextSize = 13
		infoBody.TextWrapped = true
		infoBody.TextXAlignment = Enum.TextXAlignment.Left
		infoBody.TextYAlignment = Enum.TextYAlignment.Top
		infoBody.ZIndex = 43
		infoBody.Parent = infoCard
		extraUi.lobbyInfoBody = infoBody

		local function toggleLobbyInfo(mode: string)
			if extraState.lobbyInfoMode == mode and infoCard.Visible then
				infoCard.Visible = false
				extraState.lobbyInfoMode = ""
				return
			end
			extraState.lobbyInfoMode = mode
			infoCard.Visible = true
			if mode == "Guide" then
				infoTitle.Text = "Cara Bermain"
				infoBody.Text = "1. Buka Gerbang Utama ITK [Tahan E] untuk memulai shift malam (bisa 1–4 pemain).\n\n"
					.. "2. Periksa pengunjung di Loket: cek KTM/KTP, Laptop Data, Interkom Asrama (bisa ketik 3 angka dari keyboard), & CCTV.\n\n"
					.. "3. Setiap pemain mengurus Sanity & Coins masing-masing (Coins tersimpan permanen!). Dispenser Air Putih berbagi cooldown 60 detik.\n\n"
					.. "4. Jika rekan diserang Anomali Agresif saat shift, ia sekarat — datangi badannya [E] dengan Kopi Hitam (atau beli Kopi Robux) untuk menghidupkannya.\n\n"
					.. "5. Di akhir Shift 5, cari 1 Kunci & 3 Bukti sambil menghindari Anomali OwO! Jika tertangkap dan masih ada rekan hidup, kamu akan hidup kembali setelah 30 detik."
			else
				infoTitle.Text = "Kontrol Permainan"
				infoBody.Text = "• [W A S D] & [Shift] — Bergerak & berlari\n\n"
					.. "• [E] — Interaksi objek & hidupkan teman yang sekarat\n\n"
					.. "• [0 – 9 / Backspace / Enter] — Ketik & panggil 3 digit nomor saat Interkom terbuka\n\n"
					.. "• [1 – 6] — Pegang / simpan item dari Hotbar Inventori\n\n"
					.. "• [Klik Kiri / F] — Gunakan item yang sedang dipegang\n\n"
					.. "• [Panah Kiri / Kanan] — Ganti kamera CCTV\n\n"
					.. "• [J] — Buka / tutup Catatan Investigasi Shift 5\n\n"
					.. "• [Esc / Q] — Tutup panel UI aktif"
			end
		end

		guideBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			toggleLobbyInfo("Guide")
		end)
		controlsBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			toggleLobbyInfo("Controls")
		end)
		lobbyOptBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			extraState.optionsOpen = not extraState.optionsOpen
			UIController.Refresh()
		end)
		closeInfoBtn.MouseButton1Click:Connect(function()
			infoCard.Visible = false
			extraState.lobbyInfoMode = ""
		end)

		playBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			infoCard.Visible = false
			extraState.lobbyInfoMode = ""
			extraState.optionsOpen = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.START_GAME, {})
			end
		end)

		continueBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			infoCard.Visible = false
			extraState.lobbyInfoMode = ""
			extraState.optionsOpen = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.CONTINUE_SHIFT, {})
			end
		end)
	end

	-- 15. Panel Pengaturan (Volume Lagu + Kembali ke Lobby saat in-game)
	do
		local existingOpt = screenGui:FindFirstChild("OptionsPanel")
		if existingOpt then
			existingOpt:Destroy()
		end

		local optModal = Instance.new("Frame")
		optModal.Name = "OptionsPanel"
		optModal.AnchorPoint = Vector2.new(0.5, 0.5)
		optModal.Position = UDim2.new(0.5, 0, 0.5, 0)
		optModal.Size = UDim2.new(0, 420, 0, 294)
		optModal.BackgroundColor3 = COLOR_PANEL_TEAL
		optModal.BorderSizePixel = 0
		optModal.Visible = false
		optModal.ZIndex = 55
		optModal.Parent = screenGui
		addOrnamentalBorder(optModal, 56)
		extraUi.optionsFrame = optModal

		local optTitle = Instance.new("TextLabel")
		optTitle.Size = UDim2.new(1, -68, 0, 30)
		optTitle.Position = UDim2.new(0, 24, 0, 20)
		optTitle.BackgroundTransparency = 1
		optTitle.Text = "Pengaturan"
		optTitle.TextColor3 = COLOR_ICE_WHITE
		optTitle.Font = Enum.Font.Merriweather
		optTitle.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		optTitle.TextSize = 20
		optTitle.TextXAlignment = Enum.TextXAlignment.Left
		optTitle.ZIndex = 57
		optTitle.Parent = optModal

		local closeOptBtn = Instance.new("TextButton")
		closeOptBtn.Size = UDim2.new(0, 28, 0, 28)
		closeOptBtn.Position = UDim2.new(1, -46, 0, 20)
		closeOptBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
		closeOptBtn.Text = "X"
		closeOptBtn.TextColor3 = COLOR_ICE_WHITE
		closeOptBtn.Font = Enum.Font.Merriweather
		closeOptBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		closeOptBtn.TextSize = 14
		closeOptBtn.ZIndex = 58
		closeOptBtn.Parent = optModal
		addCorner(closeOptBtn, 4)
		closeOptBtn.MouseButton1Click:Connect(function()
			extraState.optionsOpen = false
			UIController.Refresh()
		end)

		local optDivider = Instance.new("Frame")
		optDivider.Size = UDim2.new(1, -48, 0, 1)
		optDivider.Position = UDim2.new(0, 24, 0, 56)
		optDivider.BackgroundColor3 = Color3.fromRGB(168, 194, 204)
		optDivider.BackgroundTransparency = 0.45
		optDivider.BorderSizePixel = 0
		optDivider.ZIndex = 56
		optDivider.Parent = optModal

		local volLabel = Instance.new("TextLabel")
		volLabel.Size = UDim2.new(1, -48, 0, 22)
		volLabel.Position = UDim2.new(0, 24, 0, 72)
		volLabel.BackgroundTransparency = 1
		volLabel.Text = "Volume Lagu (BGM)"
		volLabel.TextColor3 = COLOR_ICE_WHITE
		volLabel.Font = Enum.Font.Merriweather
		volLabel.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		volLabel.TextSize = 14
		volLabel.TextXAlignment = Enum.TextXAlignment.Left
		volLabel.ZIndex = 57
		volLabel.Parent = optModal

		local volRow = Instance.new("Frame")
		volRow.Size = UDim2.new(1, -48, 0, 38)
		volRow.Position = UDim2.new(0, 24, 0, 102)
		volRow.BackgroundTransparency = 1
		volRow.ZIndex = 57
		volRow.Parent = optModal

		local volDownBtn = Instance.new("TextButton")
		volDownBtn.Size = UDim2.new(0, 44, 1, 0)
		volDownBtn.Position = UDim2.new(0, 0, 0, 0)
		volDownBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
		volDownBtn.Text = "-"
		volDownBtn.TextColor3 = COLOR_ICE_WHITE
		volDownBtn.Font = Enum.Font.RobotoMono
		volDownBtn.FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		volDownBtn.TextSize = 22
		volDownBtn.ZIndex = 58
		volDownBtn.Parent = volRow
		addCorner(volDownBtn, 6)

		local volBarBg = Instance.new("Frame")
		volBarBg.Size = UDim2.new(1, -104, 1, 0)
		volBarBg.Position = UDim2.new(0, 52, 0, 0)
		volBarBg.BackgroundColor3 = COLOR_PANEL_DARK
		volBarBg.BorderSizePixel = 0
		volBarBg.ClipsDescendants = true
		volBarBg.ZIndex = 57
		volBarBg.Parent = volRow
		addCorner(volBarBg, 6)

		local volFill = Instance.new("Frame")
		volFill.Size = UDim2.new(1, 0, 1, 0)
		volFill.BackgroundColor3 = COLOR_TAB_ACTIVE
		volFill.BorderSizePixel = 0
		volFill.ZIndex = 58
		volFill.Parent = volBarBg
		extraUi.optionsVolumeFill = volFill

		local volPctLbl = Instance.new("TextLabel")
		volPctLbl.Size = UDim2.new(1, 0, 1, 0)
		volPctLbl.BackgroundTransparency = 1
		volPctLbl.Text = "100%"
		volPctLbl.TextColor3 = COLOR_ICE_WHITE
		volPctLbl.Font = Enum.Font.RobotoMono
		volPctLbl.FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		volPctLbl.TextSize = 15
		volPctLbl.ZIndex = 59
		volPctLbl.Parent = volBarBg
		extraUi.optionsVolumePercentLabel = volPctLbl

		local volUpBtn = Instance.new("TextButton")
		volUpBtn.Size = UDim2.new(0, 44, 1, 0)
		volUpBtn.Position = UDim2.new(1, -44, 0, 0)
		volUpBtn.BackgroundColor3 = COLOR_TAB_INACTIVE
		volUpBtn.Text = "+"
		volUpBtn.TextColor3 = COLOR_ICE_WHITE
		volUpBtn.Font = Enum.Font.RobotoMono
		volUpBtn.FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		volUpBtn.TextSize = 22
		volUpBtn.ZIndex = 58
		volUpBtn.Parent = volRow
		addCorner(volUpBtn, 6)

		local lastNonZeroVol = 1.0
		volDownBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			local v = AudioController.AdjustMusicVolume(-0.1)
			if v > 0 then
				lastNonZeroVol = v
			end
			refreshOptionsVolumeUi()
		end)
		volUpBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			local v = AudioController.AdjustMusicVolume(0.1)
			if v > 0 then
				lastNonZeroVol = v
			end
			refreshOptionsVolumeUi()
		end)

		local muteBtn = Instance.new("TextButton")
		muteBtn.Size = UDim2.new(1, -48, 0, 38)
		muteBtn.Position = UDim2.new(0, 24, 0, 152)
		muteBtn.BackgroundColor3 = COLOR_PANEL_DARK
		muteBtn.Text = "Bisukan Lagu"
		muteBtn.TextColor3 = COLOR_ICE_WHITE
		muteBtn.Font = Enum.Font.Merriweather
		muteBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		muteBtn.TextSize = 14
		muteBtn.ZIndex = 58
		muteBtn.Parent = optModal
		addCorner(muteBtn, 6)
		extraUi.optionsMuteBtn = muteBtn

		muteBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			if AudioController.GetMusicVolume() > 0 then
				lastNonZeroVol = AudioController.GetMusicVolume()
				AudioController.SetMusicVolume(0)
			else
				AudioController.SetMusicVolume(if lastNonZeroVol > 0 then lastNonZeroVol else 0.7)
			end
			refreshOptionsVolumeUi()
		end)

		local backToLobbyOptBtn = Instance.new("TextButton")
		backToLobbyOptBtn.Name = "ReturnLobbyInGameBtn"
		backToLobbyOptBtn.Size = UDim2.new(1, -48, 0, 42)
		backToLobbyOptBtn.Position = UDim2.new(0, 24, 1, -66)
		backToLobbyOptBtn.BackgroundColor3 = COLOR_ICE_WHITE
		backToLobbyOptBtn.Text = "Kembali ke Lobby"
		backToLobbyOptBtn.TextColor3 = COLOR_DARK_TEAL
		backToLobbyOptBtn.Font = Enum.Font.Merriweather
		backToLobbyOptBtn.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		backToLobbyOptBtn.TextSize = 15
		backToLobbyOptBtn.ZIndex = 58
		backToLobbyOptBtn.Parent = optModal
		addCorner(backToLobbyOptBtn, 6)
		extraUi.optionsBackLobbyBtn = backToLobbyOptBtn

		backToLobbyOptBtn.MouseButton1Click:Connect(function()
			AudioController.PlayKeypadBeepSound()
			AudioController.StopHorrorSounds()
			AudioController.StopShift5ChaseAudio()
			extraState.optionsOpen = false
			UIController.CloseAllPanels()
			if sendAction then
				sendAction(RemoteNames.ACTIONS.RETURN_TO_LOBBY, {})
			end
		end)
		refreshOptionsVolumeUi()
	end

	-- 16–18. Overlay Multiplayer (Party, Sekarat, Respawn Shift 5)
	do
		local pPanel = Instance.new("Frame")
		pPanel.Name = "PartyStatusPanel"
		pPanel.Position = UDim2.new(0, 18, 0, 16)
		pPanel.Size = UDim2.new(0, 290, 0, 84)
		pPanel.BackgroundColor3 = COLOR_PANEL_TEAL
		pPanel.BorderSizePixel = 0
		pPanel.Visible = false
		pPanel.ZIndex = 6
		pPanel.Parent = hudFrame
		addOrnamentalBorder(pPanel, 7)
		extraUi.partyPanel = pPanel

		local pHeader = Instance.new("TextLabel")
		pHeader.Position = UDim2.new(0, 16, 0, 10)
		pHeader.Size = UDim2.new(1, -32, 0, 18)
		pHeader.BackgroundTransparency = 1
		pHeader.Text = "Tim Satpam"
		pHeader.TextColor3 = COLOR_ICE_WHITE
		pHeader.Font = Enum.Font.Merriweather
		pHeader.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		pHeader.TextSize = 13
		pHeader.TextXAlignment = Enum.TextXAlignment.Left
		pHeader.ZIndex = 8
		pHeader.Parent = pPanel

		local pList = Instance.new("TextLabel")
		pList.Position = UDim2.new(0, 16, 0, 30)
		pList.Size = UDim2.new(1, -32, 1, -38)
		pList.BackgroundTransparency = 1
		pList.Text = ""
		pList.TextColor3 = Color3.fromRGB(220, 236, 242)
		pList.Font = Enum.Font.RobotoMono
		pList.TextSize = 12
		pList.TextXAlignment = Enum.TextXAlignment.Left
		pList.TextYAlignment = Enum.TextYAlignment.Top
		pList.TextWrapped = false
		pList.ZIndex = 8
		pList.Parent = pPanel
		extraUi.partyListLabel = pList

		local dOverlay = Instance.new("Frame")
		dOverlay.Name = "DownedOverlay"
		dOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
		dOverlay.Position = UDim2.new(0.5, 0, 0.72, 0)
		dOverlay.Size = UDim2.new(0, 460, 0, 146)
		dOverlay.BackgroundColor3 = COLOR_PANEL_TEAL
		dOverlay.BorderSizePixel = 0
		dOverlay.Visible = false
		dOverlay.ZIndex = 18
		dOverlay.Parent = screenGui
		addOrnamentalBorder(dOverlay, 19)
		extraUi.downedOverlayFrame = dOverlay

		local dTitle = Instance.new("TextLabel")
		dTitle.Position = UDim2.new(0, 22, 0, 18)
		dTitle.Size = UDim2.new(1, -44, 0, 28)
		dTitle.BackgroundTransparency = 1
		dTitle.Text = "KAMU SEKARAT"
		dTitle.TextColor3 = Color3.fromRGB(255, 96, 96)
		dTitle.Font = Enum.Font.Merriweather
		dTitle.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		dTitle.TextSize = 22
		dTitle.TextXAlignment = Enum.TextXAlignment.Center
		dTitle.ZIndex = 20
		dTitle.Parent = dOverlay

		local dSub = Instance.new("TextLabel")
		dSub.Position = UDim2.new(0, 24, 0, 52)
		dSub.Size = UDim2.new(1, -48, 0, 76)
		dSub.BackgroundTransparency = 1
		dSub.Text = "Kamu diserang Anomali Agresif dan tidak bisa bangkit sendiri.\nTunggu rekan tim mendatangimu dan memberikan Kopi Hitam untuk menghidupkanmu kembali."
		dSub.TextColor3 = COLOR_ICE_WHITE
		dSub.Font = Enum.Font.Merriweather
		dSub.TextSize = 13
		dSub.TextWrapped = true
		dSub.TextXAlignment = Enum.TextXAlignment.Center
		dSub.TextYAlignment = Enum.TextYAlignment.Top
		dSub.ZIndex = 20
		dSub.Parent = dOverlay
		extraUi.downedOverlaySubLabel = dSub

		local rOverlay = Instance.new("Frame")
		rOverlay.Name = "Shift5RespawnOverlay"
		rOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
		rOverlay.Position = UDim2.new(0.5, 0, 0.5, 0)
		rOverlay.Size = UDim2.new(0, 440, 0, 148)
		rOverlay.BackgroundColor3 = COLOR_PANEL_TEAL
		rOverlay.BorderSizePixel = 0
		rOverlay.Visible = false
		rOverlay.ZIndex = 28
		rOverlay.Parent = screenGui
		addOrnamentalBorder(rOverlay, 29)
		extraUi.shift5RespawnFrame = rOverlay

		local rTitle = Instance.new("TextLabel")
		rTitle.Position = UDim2.new(0, 22, 0, 20)
		rTitle.Size = UDim2.new(1, -44, 0, 28)
		rTitle.BackgroundTransparency = 1
		rTitle.Text = "TERTANGKAP ANOMALI OwO"
		rTitle.TextColor3 = Color3.fromRGB(251, 176, 59)
		rTitle.Font = Enum.Font.Merriweather
		rTitle.FontFace = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold, Enum.FontStyle.Normal)
		rTitle.TextSize = 20
		rTitle.TextXAlignment = Enum.TextXAlignment.Center
		rTitle.ZIndex = 30
		rTitle.Parent = rOverlay

		local rTimer = Instance.new("TextLabel")
		rTimer.Position = UDim2.new(0, 24, 0, 58)
		rTimer.Size = UDim2.new(1, -48, 0, 68)
		rTimer.BackgroundTransparency = 1
		rTimer.Text = "Hidup kembali dalam 30 detik"
		rTimer.TextColor3 = COLOR_ICE_WHITE
		rTimer.Font = Enum.Font.Merriweather
		rTimer.TextSize = 15
		rTimer.TextWrapped = true
		rTimer.TextXAlignment = Enum.TextXAlignment.Center
		rTimer.TextYAlignment = Enum.TextYAlignment.Center
		rTimer.ZIndex = 30
		rTimer.Parent = rOverlay
		extraUi.shift5RespawnTimerLabel = rTimer
	end

	-- Sembunyikan HUD sampai StateSync tiba (mulai langsung dengan tampilan Lobby & Kamera Lobby!)
	hudFrame.Visible = false
	CameraController.StartLobbyCamera()

	-- Ticker 1 detik untuk hitung mundur cooldown item di Hotbar & Respawn Shift 5
	task.spawn(function()
		while screenGui and screenGui.Parent do
			task.wait(1.0)
			local needsRefresh = false
			if extraState.shift5RespawnEndsAt > os.clock() then
				needsRefresh = true
			elseif extraState.shift5RespawnEndsAt > 0 then
				extraState.shift5RespawnEndsAt = 0
				needsRefresh = true
			end
			local st = latestState
			local invShop = if st then st.inventoryShop else nil
			if not needsRefresh and hotbarContainer and hotbarContainer.Visible and invShop then
				for _, s in ipairs(invShop.hotbarSlots or {}) do
					if (s.cooldownRemaining or 0) > 0 then
						needsRefresh = true
						break
					end
				end
			end
			if needsRefresh then
				UIController.Refresh()
			end
		end
	end)
end

return UIController
