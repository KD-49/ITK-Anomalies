--!strict
-- UIController.luau
-- Controller Client untuk seluruh antarmuka (UI & HUD) ITK Anomalies:
-- 1. Ukuran font besar, jelas, dan harmonis ala "That's Not My Neighbor" dengan tema dokumen/folder meja pos satpam.
-- 2. Tengah Atas: Jumlah Shift & Jam Kerja + Tulisan Rekor di bawahnya.
-- 3. Kiri Bawah: Coins tepat di atas Bar Sanity + Efek Vignette Merah saat Sanity < 30%.
-- 4. Tengah Bawah: Hotbar Inventory (HANYA muncul jika pemain memiliki barang, dan TIDAK menimpa Dialog Loket).
-- 5. Sisi Kanan: Ikon Catatan (📝) untuk membuka Ceklis Garis Besar kegiatan shift.
-- 6. Kanan Atas: Tombol Warung Malam (🛒) yang HANYA buka setelah shift selesai (Lobby Hasil Shift).
-- 7. Telepon Asrama: HANYA terbuka dari objek 3D landline phone, menggunakan Keypad Nomor Telepon (101, 201, 104, 105).
-- 8. Kartu Identitas Polosan + Ikon Kaca Pembesar (🔍) saja untuk memperbesar kartu ke tengah layar.
-- 9. Cutscene Serangan Anomali Agresif 3D (Mengejar & menggigit/menerkam ke kamera tanpa layar kedip bertuliskan "Jumpscare").
-- 10. Layar Game Over Full Gelap (Full-screen dark backdrop) dengan judul besar "GAME OVER" di tengah dan penjelasan penyebabnya.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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

-- Palet Tipografi & Warna Dark Slate yang nyaman di mata (tidak menyilaukan saat shift malam)
local FONT_HORROR_TITLE = Enum.Font.GothamBold
local FONT_MONO_TECH = Enum.Font.RobotoMono
local FONT_UI_BOLD = Enum.Font.GothamBold
local FONT_UI_MEDIUM = Enum.Font.GothamMedium

local COLOR_PANEL_BG = Color3.fromRGB(18, 21, 27)
local COLOR_PANEL_INSET = Color3.fromRGB(13, 15, 20)
local COLOR_PANEL_ROW = Color3.fromRGB(25, 30, 38)
local COLOR_BORDER_BRASS = Color3.fromRGB(52, 62, 76)
local COLOR_BORDER_CRIMSON = Color3.fromRGB(115, 42, 46)
local COLOR_TEXT_CREAM = Color3.fromRGB(224, 230, 238)
local COLOR_TEXT_MUTED = Color3.fromRGB(152, 164, 178)
local COLOR_TEXT_AMBER = Color3.fromRGB(178, 202, 228)
local COLOR_BTN_BROWN = Color3.fromRGB(34, 41, 52)
local COLOR_BTN_CLOSE = Color3.fromRGB(48, 55, 68)
local COLOR_BTN_GREEN = Color3.fromRGB(38, 96, 62)
local COLOR_BTN_RED = Color3.fromRGB(118, 42, 46)

local localPlayer = Players.LocalPlayer or Players:GetPropertyChangedSignal("LocalPlayer"):Wait() and Players.LocalPlayer
local playerGui = assert(localPlayer, "UIController must run on client"):WaitForChild("PlayerGui")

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
local chaseCutsceneActive = false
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
local topCenterShiftLabel: TextLabel = nil :: any
local topCenterRecordLabel: TextLabel = nil :: any
local topRightWarungBtn: TextButton = nil :: any

local coinsLabel: TextLabel = nil :: any
local sanityBarFill: Frame = nil :: any
local sanityLabel: TextLabel = nil :: any
local lowSanityVignette: Frame = nil :: any
local blackoutBanner: Frame = nil :: any
local blackoutBannerText: TextLabel = nil :: any
local feedbackToastLabel: TextLabel = nil :: any
local lastFeedbackShown = ""
local lastFeedbackSeq = 0
local lastInvestigationNotifSeq = 0
local toastSeq = 0

local rightNotesIconBtn: TextButton = nil :: any
local checklistFrame: Frame = nil :: any
local checklistItemBtns: { TextButton } = {}
local findingsNotesLabel: TextLabel = nil :: any

local hotbarFrame: Frame = nil :: any
local hotbarSlotButtons: { [number]: TextButton } = {}

local loketFrame: Frame = nil :: any
local npcNameLabel: TextLabel = nil :: any
local satpamQuestionLabel: TextLabel = nil :: any
local npcSpeechLabel: TextLabel = nil :: any
local quirkSubFrame: Frame = nil :: any

local cardFrame: Frame = nil :: any
local cardHeaderLabel: TextLabel = nil :: any
local cardBodyLabel: TextLabel = nil :: any
local cardZoomBtn: TextButton = nil :: any

local laptopFrame: Frame = nil :: any
local laptopScroll: ScrollingFrame = nil :: any
local laptopSearchBox: TextBox = nil :: any
local tabButtons: { TextButton } = {}

local phoneFrame: Frame = nil :: any
local phoneDialDisplayLabel: TextLabel = nil :: any
local phoneTranscriptLabel: TextLabel = nil :: any

local shopFrame: Frame = nil :: any
local shopCoinsLabel: TextLabel = nil :: any
local shopRowsContainer: Frame = nil :: any

local cctvBar: Frame = nil :: any
local cctvTitleLabel: TextLabel = nil :: any
local cctvHintBanner: Frame = nil :: any
local cctvHintLabel: TextLabel = nil :: any
local cctvBlackoutScreen: Frame = nil :: any
local cctvGlitchScreen: Frame = nil :: any

local wiringFrame: Frame = nil :: any
local wiringStatusHeaderLabel: TextLabel = nil :: any
local wiringConnectedCount = 0
local activeWiringSessionId: string? = nil
local resetWiringBoardFunc: ((serverRightPerm: { number }?) -> ())? = nil

local attackVignetteFrame: Frame = nil :: any
local gameOverFrame: Frame = nil :: any
local gameOverSubtitleLabel: TextLabel = nil :: any
local gameOverBodyLabel: TextLabel = nil :: any

local resultFrame: Frame = nil :: any
local resultBodyLabel: TextLabel = nil :: any

local robuxConfirmFrame: Frame = nil :: any
local robuxConfirmItemLabel: TextLabel = nil :: any
local robuxConfirmDescLabel: TextLabel = nil :: any
local robuxConfirmBuyBtn: TextButton = nil :: any
local pendingRobuxItemType: string = ""

local WIRE_COLORS_6 = {
	{ name = "Merah", color = Color3.fromRGB(225, 55, 55) },
	{ name = "Biru", color = Color3.fromRGB(50, 125, 235) },
	{ name = "Kuning", color = Color3.fromRGB(235, 195, 40) },
	{ name = "Hijau", color = Color3.fromRGB(45, 195, 85) },
	{ name = "Ungu", color = Color3.fromRGB(165, 80, 235) },
	{ name = "Oranye", color = Color3.fromRGB(235, 125, 40) },
}

local function addCorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: Instance, color: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = math.min(thickness or 1, 1.5)
	s.Transparency = 0.25
	s.Parent = parent
end

local function makeButton(
	parent: Instance,
	text: string,
	pos: UDim2,
	size: UDim2,
	bgColor: Color3,
	textSize: number?,
	customFont: Enum.Font?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Position = pos
	btn.Size = size
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.Text = text
	btn.TextColor3 = COLOR_TEXT_CREAM
	btn.Font = customFont or FONT_UI_BOLD
	btn.TextSize = textSize or 15
	btn.AutoButtonColor = true
	btn.Parent = parent
	addCorner(btn, 5)
	return btn
end

local function updateWiringStatusHeader()
	if not wiringStatusHeaderLabel then
		return
	end
	local remSec = if latestState and latestState.blackoutRemainingSeconds
		then latestState.blackoutRemainingSeconds
		else GameConfig.SHIFT.BLACKOUT_TIME_LIMIT
	wiringStatusHeaderLabel.Text =
		string.format("⏳ Waktu Tersisa: %d dtk   |   🔌 Kabel Tersambung: %d / 6", remSec, wiringConnectedCount)
	wiringStatusHeaderLabel.TextColor3 = if remSec <= 12 then Color3.fromRGB(255, 95, 95) else COLOR_TEXT_AMBER
end

local function showFeedbackToast(msg: string)
	if not feedbackToastLabel or msg == "" then
		return
	end
	toastSeq += 1
	local mySeq = toastSeq
	feedbackToastLabel.Text = msg
	feedbackToastLabel.Visible = true
	task.delay(4.0, function()
		if feedbackToastLabel and toastSeq == mySeq then
			feedbackToastLabel.Visible = false
		end
	end)
end

function UIController.CanUseHotbarSlot(slotIdx: number): boolean
	if not latestState or not latestState.inventoryShop then
		return false
	end
	if latestState.phase ~= "Active" and latestState.phase ~= "WaitingForGate" then
		return false
	end
	if chaseCutsceneActive or CameraController.IsCctvOpen() then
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

-- Animasi ketikan (Typewriter) dengan jeda berpikir & suara percakapan saat pengunjung menjawab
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
				local pName = curVis.profile.displayName
				npcSpeechLabel.Text = pName .. ': "' .. displayedVisitorLine .. '"'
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

local function refreshLaptopContent()
	if not laptopFrame or not laptopFrame.Visible then
		return
	end

	for i, btn in ipairs(tabButtons) do
		btn.BackgroundColor3 = if i == activeComputerTab then Color3.fromRGB(52, 76, 112) else COLOR_BTN_BROWN
	end

	for _, child in ipairs(laptopScroll:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local rawLines: { { title: string, sub: string } } = {}
	if activeComputerTab == 1 then
		for _, r in ipairs(CampusDatabase.PenghuniAsrama) do
			table.insert(rawLines, {
				title = string.format(
					"%s  |  NIM: %s  (%s)  |  📞 No. Telp: %s",
					r.nama,
					r.nim,
					r.prodi,
					r.nomorTelepon
				),
				sub = "Kamar: " .. r.kamar .. "  |  Masa Berlaku: " .. r.masaBerlaku .. "  |  " .. r.keterangan,
			})
		end
	elseif activeComputerTab == 2 then
		for _, r in ipairs(CampusDatabase.PeminjamanRuangan) do
			table.insert(rawLines, {
				title = r.peminjam .. "  |  NIM: " .. r.nim .. "  (" .. r.prodi .. ")",
				sub = "Ruang: " .. r.ruang .. "  |  Jam: " .. r.jam .. "  |  " .. r.keperluan,
			})
		end
	elseif activeComputerTab == 3 then
		for _, r in ipairs(CampusDatabase.JadwalKegiatan) do
			table.insert(rawLines, {
				title = r.organisasi .. "  —  PJ: " .. r.penanggungJawab .. " (NIM: " .. r.nim .. ")",
				sub = "Ruang: " .. r.ruang .. "  |  Jam: " .. r.jam .. "  |  Tamu: " .. (r.tamuUndangan or "-"),
			})
		end
	elseif activeComputerTab == 4 then
		for _, r in ipairs(CampusDatabase.DosenDanStaf) do
			table.insert(rawLines, {
				title = r.nama .. "  |  ID: " .. r.idStaf .. "  (" .. r.unit .. ")",
				sub = "Lokasi: " .. r.ruang .. "  |  Jadwal: " .. r.jadwal,
			})
		end
	else
		for _, r in ipairs(CampusDatabase.PaketDanPerbaikan) do
			table.insert(rawLines, {
				title = "[" .. r.kategori .. "]  " .. r.petugas .. "  |  ID: " .. r.idPetugas,
				sub = "Tujuan/Penerima: " .. r.penerima .. "  |  " .. r.detail,
			})
		end
	end

	local query = string.lower(laptopSearchQuery)
	local filtered: { { title: string, sub: string } } = {}
	for _, item in ipairs(rawLines) do
		if
			query == ""
			or string.find(string.lower(item.title), query, 1, true)
			or string.find(string.lower(item.sub), query, 1, true)
		then
			table.insert(filtered, item)
		end
	end

	for idx, item in ipairs(filtered) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -12, 0, 68)
		row.Position = UDim2.new(0, 0, 0, (idx - 1) * 76)
		row.BackgroundColor3 = COLOR_PANEL_ROW
		row.BorderSizePixel = 0
		row.Parent = laptopScroll
		addCorner(row, 5)
		addStroke(row, Color3.fromRGB(85, 68, 52), 1)

		local t = Instance.new("TextLabel")
		t.Position = UDim2.new(0, 12, 0, 6)
		t.Size = UDim2.new(1, -24, 0, 22)
		t.BackgroundTransparency = 1
		t.Text = item.title
		t.TextColor3 = COLOR_TEXT_CREAM
		t.Font = FONT_UI_BOLD
		t.TextSize = 16
		t.TextTruncate = Enum.TextTruncate.AtEnd
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Parent = row

		local s = Instance.new("TextLabel")
		s.Position = UDim2.new(0, 12, 0, 30)
		s.Size = UDim2.new(1, -24, 0, 34)
		s.BackgroundTransparency = 1
		s.Text = item.sub
		s.TextColor3 = COLOR_TEXT_MUTED
		s.Font = FONT_UI_MEDIUM
		s.TextSize = 14
		s.TextWrapped = true
		s.TextXAlignment = Enum.TextXAlignment.Left
		s.TextYAlignment = Enum.TextYAlignment.Top
		s.Parent = row
	end

	laptopScroll.CanvasSize = UDim2.new(0, 0, 0, #filtered * 76)
end

local function refreshShopContent()
	local st = latestState
	local invState = if st then st.inventoryShop else nil
	if not shopFrame or not invState then
		return
	end

	shopCoinsLabel.Text = string.format("💰 Coins: %d", invState.coins or 0)

	for _, child in ipairs(shopRowsContainer:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	for idx, slotData in ipairs(invState.slots or {}) do
		local row = Instance.new("Frame")
		row.Position = UDim2.new(0, 0, 0, (idx - 1) * 76)
		row.Size = UDim2.new(1, 0, 0, 68)
		row.BackgroundColor3 = COLOR_PANEL_ROW
		row.BorderSizePixel = 0
		row.Parent = shopRowsContainer
		addCorner(row, 6)
		addStroke(row, Color3.fromRGB(85, 68, 52), 1)

		local maxInWarung = if slotData.id == "Pentungan" then 1 else slotData.maxCarry

		local title = Instance.new("TextLabel")
		title.Position = UDim2.new(0, 12, 0, 6)
		title.Size = UDim2.new(1, -134, 0, 22)
		title.BackgroundTransparency = 1
		title.Text = string.format(
			"%s %s  —  %d Coins  (Stok: %d | Tas: %d/%d)",
			slotData.icon,
			slotData.name,
			slotData.price,
			slotData.shopStock,
			slotData.count,
			maxInWarung
		)
		title.TextColor3 = COLOR_TEXT_CREAM
		title.Font = FONT_UI_BOLD
		title.TextSize = 16
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Parent = row

		local desc = Instance.new("TextLabel")
		desc.Position = UDim2.new(0, 12, 0, 30)
		desc.Size = UDim2.new(1, -134, 0, 34)
		desc.BackgroundTransparency = 1
		desc.Text = slotData.description
		desc.TextColor3 = COLOR_TEXT_MUTED
		desc.Font = FONT_UI_MEDIUM
		desc.TextSize = 13
		desc.TextWrapped = true
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextYAlignment = Enum.TextYAlignment.Top
		desc.Parent = row

		local canBuy = (slotData.shopStock > 0)
			and (slotData.count < maxInWarung)
			and ((invState.coins or 0) >= slotData.price)
		local btnLabel = "BELI"
		if slotData.shopStock <= 0 then
			btnLabel = "HABIS"
		elseif slotData.count >= maxInWarung then
			btnLabel = "PENUH"
		end
		local btnColor = if canBuy then COLOR_BTN_GREEN else Color3.fromRGB(62, 56, 52)

		local buyBtn = makeButton(row, btnLabel, UDim2.new(1, -114, 0, 15), UDim2.new(0, 100, 0, 38), btnColor, 15)
		buyBtn.MouseButton1Click:Connect(function()
			if sendAction then
				sendAction(RemoteNames.ACTIONS.BUY_ITEM, { itemId = slotData.id })
			end
		end)
	end
end

function UIController.Refresh()
	if not latestState then
		return
	end

	local invState = latestState.inventoryShop
	local coinsNow = if invState then invState.coins or 0 else 0
	local recordNow = latestState.highestShiftRecord or 1

	-- 1. Tengah Atas: Jumlah Shift & Pengunjung (Tanpa Jam) + Rekor di bawahnya
	if latestState.phase == "WaitingForGate" then
		topCenterShiftLabel.Text = string.format("SHIFT %d   |   Buka Gerbang [Tahan E]", latestState.shiftNumber or 1)
	else
		topCenterShiftLabel.Text = string.format(
			"SHIFT %d   |   Pengunjung: %d/%d",
			latestState.shiftNumber or 1,
			latestState.visitorIndex or 0,
			latestState.totalVisitors or 2
		)
	end
	local invg = latestState.investigation
	if invg and (invg.totalRegisteredCount or 0) > 0 then
		topCenterRecordLabel.Text = string.format(
			"Rekor Bertahan: Shift %d  |  🔍 Bukti: %d/%d",
			recordNow,
			invg.collectedCount or 0,
			invg.totalRegisteredCount or 0
		)
	else
		topCenterRecordLabel.Text = string.format("Rekor Bertahan: Shift %d", recordNow)
	end

	-- 2. Kiri Bawah: Coins di atas Sanity Bar
	coinsLabel.Text = string.format("💰 Coins: %d", coinsNow)

	-- 3. Kanan Atas: Tombol Warung Malam HANYA muncul setelah shift selesai (phase == "Result")
	local isPostShiftLobby = (latestState.phase == "Result")
	topRightWarungBtn.Visible = isPostShiftLobby
	if not isPostShiftLobby then
		shopOpen = false
	end

	if invState and invState.feedbackMessage and invState.feedbackMessage ~= "" then
		local fbSeq = invState.feedbackSeq or 0
		if
			(fbSeq > 0 and fbSeq ~= lastFeedbackSeq) or (fbSeq == 0 and invState.feedbackMessage ~= lastFeedbackShown)
		then
			lastFeedbackSeq = fbSeq
			lastFeedbackShown = invState.feedbackMessage
			showFeedbackToast(invState.feedbackMessage)
		end
	end

	if invg and invg.lastNotification and invg.lastNotification ~= "" then
		local invSeq = invg.notificationSeq or 0
		if invSeq > 0 and invSeq ~= lastInvestigationNotifSeq then
			lastInvestigationNotifSeq = invSeq
			showFeedbackToast(invg.lastNotification)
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

	local cctvOpen = CameraController.IsCctvOpen()
	loketFrame.Visible = loketOpen and canOpenLoket and not cctvOpen and not chaseCutsceneActive
	if quirkSubFrame then
		quirkSubFrame.Visible = quirkSubMenuOpen and loketFrame.Visible
	end
	cardFrame.Visible = cardOpen and canOpenLoket and not cctvOpen and not chaseCutsceneActive
	laptopFrame.Visible = laptopOpen and not cctvOpen and not chaseCutsceneActive
	phoneFrame.Visible = phoneOpen and not cctvOpen and not chaseCutsceneActive
	shopFrame.Visible = shopOpen and isPostShiftLobby and not cctvOpen
	cctvBar.Visible = cctvOpen

	-- 4. Sisi Kanan: Ikon Catatan (📝) & Panel Ceklis Garis Besar
	local hasInvgData = invg ~= nil and (((invg.collectedCount or 0) > 0) or (#(invg.findings or {}) > 0))
	rightNotesIconBtn.Visible = (
		(latestState.phase == "Active") or (latestState.phase == "WaitingForGate" and hasInvgData)
	)
		and not cctvOpen
		and not chaseCutsceneActive
	checklistFrame.Visible = notesOpen and rightNotesIconBtn.Visible
	if checklistFrame.Visible then
		local noteSections: { string } = {}
		if curVis then
			local cl = curVis.checklist or {}
			for i, btn in ipairs(checklistItemBtns) do
				local item = cl[i]
				if item then
					btn.Visible = true
					if item.status == "Cocok" then
						btn.Text = " [✓ COCOK] " .. item.label
						btn.TextColor3 = Color3.fromRGB(115, 240, 145)
					elseif item.status == "Janggal" then
						btn.Text = " [! JANGGAL] " .. item.label
						btn.TextColor3 = Color3.fromRGB(255, 115, 115)
					elseif item.status == "Dilakukan" then
						btn.Text = " [✓] " .. item.label
						btn.TextColor3 = Color3.fromRGB(245, 215, 130)
					else
						btn.Text = " [  ] " .. item.label
						btn.TextColor3 = COLOR_TEXT_MUTED
					end
				else
					btn.Visible = false
				end
			end

			local notesList = curVis.findingsNotes or {}
			if #notesList > 0 then
				table.insert(noteSections, "Catatan Temuan:\n• " .. table.concat(notesList, "\n• "))
			else
				table.insert(noteSections, "Catatan Temuan:\n(Periksa pengunjung di loket)")
			end
		else
			for _, btn in ipairs(checklistItemBtns) do
				btn.Visible = false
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

	-- 5. Update Sanity Bar & Efek Vignette saat Sanity < 30%
	local sanity = latestState.sanity or 100
	if sanityBarFill and sanityLabel then
		local alpha = math.clamp(sanity / 100, 0, 1)
		sanityBarFill.Size = UDim2.new(alpha, 0, 1, 0)
		sanityBarFill.BackgroundColor3 = if sanity <= 30
			then Color3.fromRGB(215, 45, 45)
			elseif sanity <= 60 then Color3.fromRGB(215, 155, 38)
			else Color3.fromRGB(55, 175, 95)
		sanityLabel.Text = string.format("🧠 SANITY: %d%%", math.floor(sanity))
		sanityLabel.TextColor3 = if sanity <= 30 then Color3.fromRGB(255, 130, 130) else COLOR_TEXT_CREAM
	end
	if lowSanityVignette then
		lowSanityVignette.Visible = (sanity < 30) and (latestState.phase == "Active")
	end

	-- 6. Tengah Bawah: Hotbar Inventory — HANYA menampilkan barang yang jumlahnya > 0
	--    Ditempatkan di Y = 1, -54 sedangkan Dialog Loket di Y = 1, -296 sehingga TIDAK PERNAH saling menimpa!
	if invState and invState.slots then
		type OwnedSlotEntry = { slotIdx: number, data: ClientInventorySlot }
		local ownedSlots: { OwnedSlotEntry } = {}
		for idx, slotData in ipairs(invState.slots) do
			if (slotData.count or 0) > 0 then
				table.insert(ownedSlots, { slotIdx = idx, data = slotData })
			else
				local btn = hotbarSlotButtons[idx]
				if btn then
					btn.Visible = false
				end
			end
		end

		if #ownedSlots == 0 or cctvOpen or chaseCutsceneActive or latestState.phase == "GameOver" then
			hotbarFrame.Visible = false
		else
			hotbarFrame.Visible = true
			local slotWidth = 136
			local spacing = 10
			local totalWidth = (#ownedSlots * slotWidth) + ((#ownedSlots - 1) * spacing)
			hotbarFrame.Size = UDim2.new(0, totalWidth, 0, 44)
			hotbarFrame.Position = UDim2.new(0.5, -math.floor(totalWidth / 2), 1, -54)

			local elapsedSinceSync = math.max(0, math.floor(os.clock() - lastStateSyncTime))
			for posIdx, entry in ipairs(ownedSlots) do
				local btn = hotbarSlotButtons[entry.slotIdx]
				local slotData = entry.data
				if btn then
					btn.Visible = true
					btn.Position = UDim2.new(0, (posIdx - 1) * (slotWidth + spacing), 0, 0)
					local liveCd = math.max(0, (slotData.cooldownRemaining or 0) - elapsedSinceSync)
					if liveCd > 0 then
						btn.Text = string.format(
							"[%d] %s %s\n⏳ %ds (%dx)",
							entry.slotIdx,
							slotData.icon,
							slotData.name,
							liveCd,
							slotData.count
						)
						btn.BackgroundColor3 = Color3.fromRGB(58, 32, 32)
					elseif slotData.id == "Pentungan" then
						btn.Text = string.format(
							"[%d] %s %s\nSiap (%dx Pakai)",
							entry.slotIdx,
							slotData.icon,
							slotData.name,
							slotData.count
						)
						btn.BackgroundColor3 = Color3.fromRGB(42, 52, 66)
					else
						btn.Text = string.format(
							"[%d] %s %s\nPakai (+%d%% | x%d)",
							entry.slotIdx,
							slotData.icon,
							slotData.name,
							slotData.sanityRestore,
							slotData.count
						)
						btn.BackgroundColor3 = COLOR_BTN_BROWN
					end
				end
			end
		end
	else
		hotbarFrame.Visible = false
	end

	-- 7. Banner Mati Listrik + Hitung Mundur & Layar CCTV
	local isBlackoutNow = (latestState.isBlackout == true)
		and (latestState.phase == "Active")
		and not chaseCutsceneActive
	local remSec = latestState.blackoutRemainingSeconds or 0
	local isGlitchedNow = (latestState.isCctvGlitched == true)

	if blackoutBanner then
		blackoutBanner.Visible = isBlackoutNow
		blackoutBannerText.Text =
			string.format("⚡ LISTRIK PADAM! Sambungkan 6 Kabel di Gardu Listrik dalam %d DETIK!", remSec)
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

	-- 8. Transkrip Telepon Asrama (Diberi warna sesuai status: TERHUBUNG, GAGAL TERHUBUNG, atau SALAH NOMOR)
	if phoneTranscriptLabel and not isCallingPhone then
		local resp = latestState.lastPhoneResponse
			or "Ketik nomor telepon kamar asrama (101, 201, 104, 105) lalu tekan [📞 Panggil]."
		phoneTranscriptLabel.Text = resp
		if string.find(resp, "SALAH NOMOR", 1, true) then
			phoneTranscriptLabel.TextColor3 = Color3.fromRGB(240, 118, 118)
		elseif string.find(resp, "GAGAL TERHUBUNG", 1, true) then
			phoneTranscriptLabel.TextColor3 = Color3.fromRGB(238, 194, 108)
		else
			phoneTranscriptLabel.TextColor3 = Color3.fromRGB(156, 228, 176)
		end
	end

	-- 9. Dialog Loket (Area pertanyaan Satpam dan jawaban Pengunjung dipisah tegas dengan font besar & jelas)
	if curVis and curVis.profile then
		local p = curVis.profile
		npcNameLabel.Text = string.upper(p.displayName) .. "  —  [" .. p.visitorType .. "]"

		if currentVisitorLine == "" then
			currentSatpamLine = ""
			currentVisitorLine = p.greeting
			displayedVisitorLine = p.greeting
		end

		if currentSatpamLine ~= "" then
			satpamQuestionLabel.Visible = true
			satpamQuestionLabel.Text = 'Satpam: "' .. currentSatpamLine .. '"'
			npcSpeechLabel.Position = UDim2.new(0, 14, 0, 44)
			npcSpeechLabel.Size = UDim2.new(1, -28, 0, 56)
		else
			satpamQuestionLabel.Visible = false
			npcSpeechLabel.Position = UDim2.new(0, 14, 0, 8)
			npcSpeechLabel.Size = UDim2.new(1, -28, 0, 92)
		end

		npcSpeechLabel.Text = p.displayName .. ': "' .. displayedVisitorLine .. '"'

		-- Kartu Identitas Polosan dengan ukuran huruf besar dan jelas ala That's Not My Neighbor
		local c = p.card
		if c then
			cardHeaderLabel.Text = c.institusi .. "\n" .. c.cardType
			cardBodyLabel.Text = string.format(
				"Nama          : %s\n%s           : %s\nProdi / Unit  : %s\nKeterangan    : %s\nMasa Berlaku  : %s",
				c.nama,
				c.labelNomorId,
				c.nomorId,
				c.prodiAtauUnit,
				c.angkatanAtauRuang,
				c.masaBerlaku
			)
		else
			cardHeaderLabel.Text = "KARTU IDENTITAS"
			cardBodyLabel.Text = "Mengambil kartu identitas pengunjung..."
		end
	end

	refreshLaptopContent()
	refreshShopContent()

	local showResult = (latestState.phase == "Result" and latestState.shiftReport ~= nil)
	resultFrame.Visible = showResult and not shopOpen
	local r = latestState.shiftReport
	if showResult and r then
		resultBodyLabel.Text = string.format(
			"Total Pengunjung Datang  : %d Orang\n"
				.. "Jumlah Anomali di Shift  : %d\n"
				.. "----------------------------------------\n"
				.. "Pengunjung Normal Masuk  : %d\n"
				.. "Anomali Berhasil Ditolak : %d\n"
				.. "Anomali Lolos Masuk      : %d\n"
				.. "Normal Salah Ditolak     : %d\n"
				.. "----------------------------------------\n"
				.. "Akurasi Pemeriksaan      : %d%%\n"
				.. "Peringkat Shift          : %s  (Bonus: +%d Coins)\n"
				.. "Gaji Shift Diterima      : +%d Coins\n"
				.. "Total Coins Saat Ini     : %d Coins\n\n"
				.. "Gunakan [🛒 Warung Malam] di Kanan Atas\n"
				.. "untuk membeli Kopi (+35%%), Mie (+20%%),\n"
				.. "Teh (+15%%), atau Pentungan (1x Pakai).",
			r.totalVisitors,
			r.totalAnomaliesInShift or 0,
			r.normalAccepted,
			r.anomalyRejected,
			r.anomalyPassed,
			r.normalRejected,
			r.accuracy,
			r.rank,
			r.rankBonus or 0,
			r.salary,
			r.totalCoinsNow or coinsNow
		)
	end

	local showGameOver = (latestState.phase == "GameOver" and latestState.gameOverData ~= nil)
	if not showGameOver then
		gameOverFrame.Visible = false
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

-- Menangani event Cutscene 3D saat anomali agresif mengejar, menerkam/menggigit, atau dipukul mundur
function UIController.OnCutsceneEvent(cutsceneType: string, payload: any)
	payload = if type(payload) == "table" then payload else {}

	if cutsceneType == RemoteNames.CUTSCENE.CHASE_START then
		chaseCutsceneActive = true
		UIController.CloseAllPanels()
		AudioController.PlayChaseAlertSound()
		showFeedbackToast(
			string.format(
				"⚠️ BAHAYA! %s (%s) berbalik mengejarmu! Siapkan Pentungan!",
				tostring(payload.killerName or "Anomali"),
				tostring(payload.anomalyType or "Anomali Agresif")
			)
		)
	elseif cutsceneType == RemoteNames.CUTSCENE.CHASE_CAUGHT then
		chaseCutsceneActive = true
		UIController.CloseAllPanels()
		AudioController.PlayBiteAttackSound()

		-- Efek pinggiran merah gelap (vignette) saat diterkam/digigit, tanpa menutup wajah 3D anomali dan tanpa tulisan "Jumpscare"!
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
		chaseCutsceneActive = false
		AudioController.StopHorrorSounds()
		CameraController.StopAttackCutscene()
		if attackVignetteFrame then
			attackVignetteFrame.Visible = false
		end
		AudioController.PlayItemConsumeSound()
		UIController.Refresh()
	end
end

-- Menampilkan Layar Game Over Full Gelap dengan tulisan besar "GAME OVER" di tengah dan penjelasan penyebabnya
function UIController.TriggerJumpscare(data: any)
	chaseCutsceneActive = false
	decisionPending = false
	activeWiringSessionId = nil
	UIController.CloseAllPanels()
	CameraController.StopAttackCutscene()
	if attackVignetteFrame then
		attackVignetteFrame.Visible = false
	end

	-- Jika kematian berasal dari Sanity habis (0%) atau Waktu Gardu habis (bukan dari kejaran NPC yang sudah berbunyi), mainkan suara horor singkat
	if data and (data.anomalyType == "Sanity Depleted (0%)" or data.anomalyType == "Waktu Perbaikan Habis") then
		AudioController.PlayBiteAttackSound()
	end

	if data then
		gameOverSubtitleLabel.Text = string.format(
			"SHIFT %s GAGAL  —  TEWAS AKIBAT %s (%s)",
			tostring(data.shiftNumber or 1),
			string.upper(tostring(data.killerName or "ANOMALI")),
			string.upper(tostring(data.anomalyType or "ANOMALI"))
		)
		gameOverBodyLabel.Text = string.format(
			"Penyebab Kematian & Evaluasi Pos Satpam:\n\n%s",
			tostring(data.explanation or "Kamu gagal bertahan hidup hingga akhir shift malam.")
		)
	end

	gameOverFrame.Visible = true
end

function UIController.OpenPanel(panelName: string, payload: any?)
	if panelName == RemoteNames.PANELS.LOKET then
		if latestState and latestState.currentVisitor and latestState.currentVisitor.arrivedAtLoket then
			CameraController.StopCctv()
			loketOpen = true
			laptopOpen = false
			phoneOpen = false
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
			showFeedbackToast("⚡ Listrik pos sedang padam! Laptop tidak dapat dinyalakan.")
			return
		end
		CameraController.StopCctv()
		laptopOpen = true
		loketOpen = false
		phoneOpen = false
		if robuxConfirmFrame then
			robuxConfirmFrame.Visible = false
		end
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.PC_CCTV then
		loketOpen = false
		cardOpen = false
		laptopOpen = false
		phoneOpen = false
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
		if robuxConfirmFrame then
			robuxConfirmFrame.Visible = false
		end
		UIController.Refresh()
	elseif panelName == RemoteNames.PANELS.ROBUX_CONFIRM then
		local data = if type(payload) == "table" then payload else {}
		pendingRobuxItemType = tostring(data.itemType or "")
		local icon = tostring(data.icon or "💎")
		local itemName = tostring(data.itemName or "Item Robux")
		local price = tonumber(data.robuxPrice) or 25
		local desc = tostring(data.description or "")

		if robuxConfirmItemLabel then
			robuxConfirmItemLabel.Text = string.format("%s  %s", icon, itemName)
		end
		if robuxConfirmDescLabel then
			robuxConfirmDescLabel.Text =
				string.format("%s\n\nApakah kamu ingin membeli item ini seharga R$ %d Robux?", desc, price)
		end
		if robuxConfirmBuyBtn then
			robuxConfirmBuyBtn.Text = string.format("R$ Beli (%d Robux)", price)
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
		quirkSubMenuOpen = false
		decisionPending = false
	end

	if newState and (newState.phase == "WaitingForGate" or newState.phase == "Result") then
		chaseCutsceneActive = false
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

	for _, name in ipairs({ "ITKAnomaliesGui", "ITKAnomaliesHUD", "InputOverlay", "RuntimeInput" }) do
		local old = playerGui:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ITKAnomaliesGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 1
	uiScale.Parent = screenGui
	screenUiScale = uiScale

	local function updateResponsiveScale()
		local cam = Workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		if vp.X > 0 and vp.Y > 0 and (vp.X < 960 or vp.Y < 540) then
			uiScale.Scale = math.clamp(math.min(vp.X / 960, vp.Y / 540), 0.55, 1)
		else
			uiScale.Scale = 1
		end
	end
	updateResponsiveScale()
	local camNow = Workspace.CurrentCamera
	if camNow then
		camNow:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
	end
	screenGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateResponsiveScale)

	-- 0. Efek Vignette Merah saat Sanity < 30% & Vignette saat Diterkam Anomali
	lowSanityVignette = Instance.new("Frame")
	lowSanityVignette.Size = UDim2.new(1, 0, 1, 0)
	lowSanityVignette.BackgroundColor3 = Color3.fromRGB(115, 8, 12)
	lowSanityVignette.BackgroundTransparency = 0.78
	lowSanityVignette.BorderSizePixel = 0
	lowSanityVignette.Visible = false
	lowSanityVignette.Active = false
	lowSanityVignette.Parent = screenGui

	attackVignetteFrame = Instance.new("Frame")
	attackVignetteFrame.Size = UDim2.new(1, 0, 1, 0)
	attackVignetteFrame.BackgroundColor3 = Color3.fromRGB(95, 5, 8)
	attackVignetteFrame.BackgroundTransparency = 0.62
	attackVignetteFrame.BorderSizePixel = 0
	attackVignetteFrame.Visible = false
	attackVignetteFrame.Active = false
	attackVignetteFrame.ZIndex = 18
	attackVignetteFrame.Parent = screenGui

	-- 1. Tengah Atas: Jumlah Shift & Jam Kerja + Rekor di bawahnya
	local topCenterBox = Instance.new("Frame")
	topCenterBox.Position = UDim2.new(0.5, -220, 0, 10)
	topCenterBox.Size = UDim2.new(0, 440, 0, 58)
	topCenterBox.BackgroundColor3 = COLOR_PANEL_BG
	topCenterBox.BackgroundTransparency = 0.06
	topCenterBox.BorderSizePixel = 0
	topCenterBox.Parent = screenGui
	addCorner(topCenterBox, 6)
	addStroke(topCenterBox, COLOR_BORDER_BRASS, 2)

	topCenterShiftLabel = Instance.new("TextLabel")
	topCenterShiftLabel.Position = UDim2.new(0, 12, 0, 6)
	topCenterShiftLabel.Size = UDim2.new(1, -24, 0, 26)
	topCenterShiftLabel.BackgroundTransparency = 1
	topCenterShiftLabel.Text = "SHIFT 1   |   BUKA GERBANG [TAHAN E]"
	topCenterShiftLabel.TextColor3 = COLOR_TEXT_CREAM
	topCenterShiftLabel.Font = FONT_HORROR_TITLE
	topCenterShiftLabel.TextSize = 19
	topCenterShiftLabel.Parent = topCenterBox

	topCenterRecordLabel = Instance.new("TextLabel")
	topCenterRecordLabel.Position = UDim2.new(0, 12, 0, 33)
	topCenterRecordLabel.Size = UDim2.new(1, -24, 0, 18)
	topCenterRecordLabel.BackgroundTransparency = 1
	topCenterRecordLabel.Text = "REKOR BERTAHAN: SHIFT 1"
	topCenterRecordLabel.TextColor3 = COLOR_TEXT_AMBER
	topCenterRecordLabel.Font = FONT_MONO_TECH
	topCenterRecordLabel.TextSize = 13
	topCenterRecordLabel.Parent = topCenterBox

	-- 1B. Kanan Atas: Tombol Warung Malam (Hanya muncul setelah shift selesai)
	topRightWarungBtn = makeButton(
		screenGui,
		"🛒 Warung Malam",
		UDim2.new(1, -190, 0, 14),
		UDim2.new(0, 174, 0, 42),
		COLOR_BTN_GREEN,
		16,
		FONT_UI_BOLD
	)
	topRightWarungBtn.Visible = false
	addStroke(topRightWarungBtn, COLOR_BORDER_BRASS, 2)
	topRightWarungBtn.MouseButton1Click:Connect(function()
		shopOpen = not shopOpen
		UIController.Refresh()
	end)

	-- 1C. Kiri Bawah: Coins tepat di atas Bar Sanity
	local coinsBox = Instance.new("Frame")
	coinsBox.Position = UDim2.new(0, 16, 1, -98)
	coinsBox.Size = UDim2.new(0, 224, 0, 34)
	coinsBox.BackgroundColor3 = COLOR_PANEL_BG
	coinsBox.BackgroundTransparency = 0.06
	coinsBox.BorderSizePixel = 0
	coinsBox.Parent = screenGui
	addCorner(coinsBox, 6)
	addStroke(coinsBox, COLOR_BORDER_BRASS, 1.5)

	coinsLabel = Instance.new("TextLabel")
	coinsLabel.Position = UDim2.new(0, 12, 0, 0)
	coinsLabel.Size = UDim2.new(1, -24, 1, 0)
	coinsLabel.BackgroundTransparency = 1
	coinsLabel.Text = "💰 Coins: 0"
	coinsLabel.TextColor3 = COLOR_TEXT_AMBER
	coinsLabel.Font = FONT_MONO_TECH
	coinsLabel.TextSize = 16
	coinsLabel.TextXAlignment = Enum.TextXAlignment.Left
	coinsLabel.Parent = coinsBox

	local sanityBox = Instance.new("Frame")
	sanityBox.Position = UDim2.new(0, 16, 1, -56)
	sanityBox.Size = UDim2.new(0, 224, 0, 42)
	sanityBox.BackgroundColor3 = COLOR_PANEL_BG
	sanityBox.BackgroundTransparency = 0.06
	sanityBox.BorderSizePixel = 0
	sanityBox.Parent = screenGui
	addCorner(sanityBox, 6)
	addStroke(sanityBox, COLOR_BORDER_BRASS, 1.5)

	local sanityBg = Instance.new("Frame")
	sanityBg.Position = UDim2.new(0, 8, 0, 8)
	sanityBg.Size = UDim2.new(1, -16, 0, 26)
	sanityBg.BackgroundColor3 = COLOR_PANEL_INSET
	sanityBg.BorderSizePixel = 0
	sanityBg.Parent = sanityBox
	addCorner(sanityBg, 4)

	sanityBarFill = Instance.new("Frame")
	sanityBarFill.Size = UDim2.new(1, 0, 1, 0)
	sanityBarFill.BackgroundColor3 = Color3.fromRGB(55, 175, 95)
	sanityBarFill.BorderSizePixel = 0
	sanityBarFill.Parent = sanityBg
	addCorner(sanityBarFill, 4)

	sanityLabel = Instance.new("TextLabel")
	sanityLabel.Size = UDim2.new(1, 0, 1, 0)
	sanityLabel.BackgroundTransparency = 1
	sanityLabel.Text = "🧠 SANITY: 100%"
	sanityLabel.TextColor3 = COLOR_TEXT_CREAM
	sanityLabel.Font = FONT_MONO_TECH
	sanityLabel.TextSize = 15
	sanityLabel.Parent = sanityBg

	-- 1D. Notifikasi Toast & Hotbar Inventory Tengah Bawah (TIDAK menimpa Dialog Loket)
	feedbackToastLabel = Instance.new("TextLabel")
	feedbackToastLabel.Position = UDim2.new(0.5, -310, 0, 112)
	feedbackToastLabel.Size = UDim2.new(0, 620, 0, 42)
	feedbackToastLabel.BackgroundColor3 = COLOR_PANEL_BG
	feedbackToastLabel.BackgroundTransparency = 0.05
	feedbackToastLabel.TextColor3 = COLOR_TEXT_AMBER
	feedbackToastLabel.Font = FONT_UI_BOLD
	feedbackToastLabel.TextSize = 15
	feedbackToastLabel.TextWrapped = true
	feedbackToastLabel.Text = ""
	feedbackToastLabel.Visible = false
	feedbackToastLabel.ZIndex = 15
	feedbackToastLabel.Parent = screenGui
	addCorner(feedbackToastLabel, 6)
	addStroke(feedbackToastLabel, COLOR_BORDER_BRASS, 2)

	hotbarFrame = Instance.new("Frame")
	hotbarFrame.Position = UDim2.new(0.5, -270, 1, -54)
	hotbarFrame.Size = UDim2.new(0, 540, 0, 44)
	hotbarFrame.BackgroundTransparency = 1
	hotbarFrame.Visible = false
	hotbarFrame.ZIndex = 6
	hotbarFrame.Parent = screenGui

	for idx, itemId in ipairs(GameConfig.ITEM_SLOT_ORDER) do
		local def = GameConfig.GetItemDef(itemId)
		if def then
			local slotBtn = makeButton(
				hotbarFrame,
				string.format("[%d] %s %s", idx, def.icon, def.name),
				UDim2.new(0, 0, 0, 0),
				UDim2.new(0, 136, 0, 44),
				COLOR_BTN_BROWN,
				13,
				FONT_UI_BOLD
			)
			slotBtn.Visible = false
			slotBtn.ZIndex = 6
			addStroke(slotBtn, COLOR_BORDER_BRASS, 1.5)
			slotBtn.MouseButton1Click:Connect(function()
				if not UIController.CanUseHotbarSlot(idx) then
					return
				end
				AudioController.PlayItemConsumeSound()
				if sendAction then
					sendAction(RemoteNames.ACTIONS.USE_ITEM, { itemId = itemId })
				end
			end)
			hotbarSlotButtons[idx] = slotBtn
		end
	end

	-- 1E. Sisi Kanan: Ikon Catatan (📝) & Panel Ceklis Garis Besar
	rightNotesIconBtn =
		makeButton(screenGui, "📝", UDim2.new(1, -64, 0.5, -26), UDim2.new(0, 50, 0, 50), COLOR_PANEL_BG, 24)
	rightNotesIconBtn.Visible = false
	addStroke(rightNotesIconBtn, COLOR_BORDER_BRASS, 2)
	rightNotesIconBtn.MouseButton1Click:Connect(function()
		notesOpen = not notesOpen
		UIController.Refresh()
	end)

	checklistFrame = Instance.new("Frame")
	checklistFrame.Position = UDim2.new(1, -385, 0.5, -165)
	checklistFrame.Size = UDim2.new(0, 310, 0, 330)
	checklistFrame.BackgroundColor3 = COLOR_PANEL_BG
	checklistFrame.BackgroundTransparency = 0.04
	checklistFrame.BorderSizePixel = 0
	checklistFrame.Visible = false
	checklistFrame.Parent = screenGui
	addCorner(checklistFrame, 6)
	addStroke(checklistFrame, COLOR_BORDER_BRASS, 2)

	local clTitle = Instance.new("TextLabel")
	clTitle.Position = UDim2.new(0, 12, 0, 8)
	clTitle.Size = UDim2.new(1, -48, 0, 24)
	clTitle.BackgroundTransparency = 1
	clTitle.Text = "📝 CATATAN & CEKLIS SHIFT"
	clTitle.TextColor3 = COLOR_TEXT_CREAM
	clTitle.Font = FONT_HORROR_TITLE
	clTitle.TextSize = 16
	clTitle.TextXAlignment = Enum.TextXAlignment.Left
	clTitle.Parent = checklistFrame

	local closeNotesBtn =
		makeButton(checklistFrame, "X", UDim2.new(1, -34, 0, 7), UDim2.new(0, 26, 0, 24), COLOR_BTN_CLOSE, 14)
	closeNotesBtn.Modal = true
	closeNotesBtn.MouseButton1Click:Connect(function()
		notesOpen = false
		UIController.Refresh()
	end)

	for i = 1, 5 do
		local itemBtn = Instance.new("TextButton")
		itemBtn.Position = UDim2.new(0, 10, 0, 38 + (i - 1) * 32)
		itemBtn.Size = UDim2.new(1, -20, 0, 28)
		itemBtn.BackgroundColor3 = COLOR_PANEL_ROW
		itemBtn.BorderSizePixel = 0
		itemBtn.Text = " [  ] Langkah " .. tostring(i)
		itemBtn.TextColor3 = COLOR_TEXT_MUTED
		itemBtn.Font = FONT_UI_BOLD
		itemBtn.TextSize = 14
		itemBtn.TextTruncate = Enum.TextTruncate.AtEnd
		itemBtn.TextXAlignment = Enum.TextXAlignment.Left
		itemBtn.Parent = checklistFrame
		addCorner(itemBtn, 4)

		itemBtn.MouseButton1Click:Connect(function()
			if sendAction then
				sendAction(RemoteNames.ACTIONS.TOGGLE_CHECKLIST, { itemId = i })
			end
		end)
		checklistItemBtns[i] = itemBtn
	end

	local notesBg = Instance.new("ScrollingFrame")
	notesBg.Position = UDim2.new(0, 10, 0, 204)
	notesBg.Size = UDim2.new(1, -20, 0, 114)
	notesBg.BackgroundColor3 = COLOR_PANEL_INSET
	notesBg.BorderSizePixel = 0
	notesBg.CanvasSize = UDim2.new(0, 0, 0, 0)
	notesBg.AutomaticCanvasSize = Enum.AutomaticSize.Y
	notesBg.ScrollBarThickness = 5
	notesBg.ScrollBarImageColor3 = COLOR_BORDER_BRASS
	notesBg.ClipsDescendants = true
	notesBg.Parent = checklistFrame
	addCorner(notesBg, 5)
	addStroke(notesBg, Color3.fromRGB(72, 58, 45), 1)

	findingsNotesLabel = Instance.new("TextLabel")
	findingsNotesLabel.Position = UDim2.new(0, 10, 0, 8)
	findingsNotesLabel.Size = UDim2.new(1, -24, 0, 0)
	findingsNotesLabel.AutomaticSize = Enum.AutomaticSize.Y
	findingsNotesLabel.BackgroundTransparency = 1
	findingsNotesLabel.TextColor3 = COLOR_TEXT_AMBER
	findingsNotesLabel.Font = FONT_UI_MEDIUM
	findingsNotesLabel.TextSize = 14
	findingsNotesLabel.TextWrapped = true
	findingsNotesLabel.TextXAlignment = Enum.TextXAlignment.Left
	findingsNotesLabel.TextYAlignment = Enum.TextYAlignment.Top
	findingsNotesLabel.Text = "Catatan Temuan:"
	findingsNotesLabel.Parent = notesBg

	-- 1F. Banner Peringatan Mati Listrik + Hitung Mundur
	blackoutBanner = Instance.new("Frame")
	blackoutBanner.Position = UDim2.new(0.5, -290, 0, 72)
	blackoutBanner.Size = UDim2.new(0, 580, 0, 34)
	blackoutBanner.BackgroundColor3 = COLOR_BTN_RED
	blackoutBanner.BorderSizePixel = 0
	blackoutBanner.Visible = false
	blackoutBanner.Parent = screenGui
	addCorner(blackoutBanner, 5)
	addStroke(blackoutBanner, COLOR_TEXT_AMBER, 1.5)

	blackoutBannerText = Instance.new("TextLabel")
	blackoutBannerText.Size = UDim2.new(1, -16, 1, 0)
	blackoutBannerText.Position = UDim2.new(0, 8, 0, 0)
	blackoutBannerText.BackgroundTransparency = 1
	blackoutBannerText.Text = "⚡ LISTRIK PADAM! Perbaiki Gardu Listrik sebelum waktu habis!"
	blackoutBannerText.TextColor3 = COLOR_TEXT_CREAM
	blackoutBannerText.Font = FONT_UI_BOLD
	blackoutBannerText.TextSize = 15
	blackoutBannerText.TextTruncate = Enum.TextTruncate.AtEnd
	blackoutBannerText.Parent = blackoutBanner

	-- ============================================================================
	-- 2. KOTAK DIALOG LOKET ALA "THAT'S NOT MY NEIGHBOR" (FONT BESAR & JELAS, TIDAK MENIMPA HOTBAR)
	-- ============================================================================
	loketFrame = Instance.new("Frame")
	loketFrame.Position = UDim2.new(0.5, -320, 1, -296)
	loketFrame.Size = UDim2.new(0, 640, 0, 232)
	loketFrame.BackgroundColor3 = COLOR_PANEL_BG
	loketFrame.BackgroundTransparency = 0.03
	loketFrame.BorderSizePixel = 0
	loketFrame.Visible = false
	loketFrame.ZIndex = 5
	loketFrame.Parent = screenGui
	addCorner(loketFrame, 7)
	addStroke(loketFrame, COLOR_BORDER_BRASS, 2)

	npcNameLabel = Instance.new("TextLabel")
	npcNameLabel.Position = UDim2.new(0, 16, 0, 8)
	npcNameLabel.Size = UDim2.new(1, -104, 0, 26)
	npcNameLabel.BackgroundTransparency = 1
	npcNameLabel.Text = "PENGUNJUNG"
	npcNameLabel.TextColor3 = COLOR_TEXT_AMBER
	npcNameLabel.Font = FONT_HORROR_TITLE
	npcNameLabel.TextSize = 20
	npcNameLabel.TextXAlignment = Enum.TextXAlignment.Left
	npcNameLabel.Parent = loketFrame

	local closeLoketBtn =
		makeButton(loketFrame, "Tutup", UDim2.new(1, -78, 0, 8), UDim2.new(0, 62, 0, 26), COLOR_BTN_CLOSE, 14)
	closeLoketBtn.Modal = true
	closeLoketBtn.MouseButton1Click:Connect(function()
		loketOpen = false
		cardOpen = false
		quirkSubMenuOpen = false
		UIController.Refresh()
	end)

	-- Area teks dialog dengan container terpisah & font ukuran 16-17px yang mudah dibaca
	local dialogueBox = Instance.new("Frame")
	dialogueBox.Position = UDim2.new(0, 16, 0, 38)
	dialogueBox.Size = UDim2.new(1, -32, 0, 108)
	dialogueBox.BackgroundColor3 = COLOR_PANEL_INSET
	dialogueBox.BorderSizePixel = 0
	dialogueBox.ClipsDescendants = true
	dialogueBox.Parent = loketFrame
	addCorner(dialogueBox, 6)
	addStroke(dialogueBox, Color3.fromRGB(78, 62, 46), 1.5)

	satpamQuestionLabel = Instance.new("TextLabel")
	satpamQuestionLabel.Position = UDim2.new(0, 14, 0, 6)
	satpamQuestionLabel.Size = UDim2.new(1, -28, 0, 36)
	satpamQuestionLabel.BackgroundTransparency = 1
	satpamQuestionLabel.Text = ""
	satpamQuestionLabel.TextColor3 = Color3.fromRGB(165, 208, 248)
	satpamQuestionLabel.Font = FONT_UI_MEDIUM
	satpamQuestionLabel.TextSize = 15
	satpamQuestionLabel.TextWrapped = true
	satpamQuestionLabel.TextXAlignment = Enum.TextXAlignment.Left
	satpamQuestionLabel.TextYAlignment = Enum.TextYAlignment.Top
	satpamQuestionLabel.Visible = false
	satpamQuestionLabel.Parent = dialogueBox

	npcSpeechLabel = Instance.new("TextLabel")
	npcSpeechLabel.Position = UDim2.new(0, 14, 0, 44)
	npcSpeechLabel.Size = UDim2.new(1, -28, 0, 56)
	npcSpeechLabel.BackgroundTransparency = 1
	npcSpeechLabel.Text = ""
	npcSpeechLabel.TextColor3 = COLOR_TEXT_CREAM
	npcSpeechLabel.Font = FONT_UI_BOLD
	npcSpeechLabel.TextSize = 17
	npcSpeechLabel.TextWrapped = true
	npcSpeechLabel.TextXAlignment = Enum.TextXAlignment.Left
	npcSpeechLabel.TextYAlignment = Enum.TextYAlignment.Top
	npcSpeechLabel.Parent = dialogueBox

	-- Sub-menu 3 Pilihan "Ajukan Pertanyaan": Penampilan, Gerak-gerik, Suara
	quirkSubFrame = Instance.new("Frame")
	quirkSubFrame.Position = UDim2.new(0.5, -320, 1, -342)
	quirkSubFrame.Size = UDim2.new(0, 396, 0, 42)
	quirkSubFrame.BackgroundColor3 = COLOR_PANEL_BG
	quirkSubFrame.BorderSizePixel = 0
	quirkSubFrame.Visible = false
	quirkSubFrame.ZIndex = 7
	quirkSubFrame.Parent = screenGui
	addCorner(quirkSubFrame, 6)
	addStroke(quirkSubFrame, COLOR_BORDER_BRASS, 2)

	local quirkSubCategories = {
		{ key = "Penampilan", label = "👁️ Penampilan" },
		{ key = "GerakGerik", label = "🚶 Gerak-gerik" },
		{ key = "Suara", label = "🔊 Suara" },
	}
	for idx, subInfo in ipairs(quirkSubCategories) do
		local sBtn = makeButton(
			quirkSubFrame,
			subInfo.label,
			UDim2.new(0, 6 + (idx - 1) * 129, 0, 6),
			UDim2.new(0, 125, 0, 30),
			COLOR_BTN_BROWN,
			14
		)
		sBtn.ZIndex = 8
		addStroke(sBtn, Color3.fromRGB(95, 75, 55), 1)
		sBtn.MouseButton1Click:Connect(function()
			if latestState and latestState.currentVisitor and latestState.currentVisitor.profile then
				local p = latestState.currentVisitor.profile
				local subOpt: VisitorGenerator.QuirkSubOption? = nil
				if p.quirkSubOptions then
					if subInfo.key == "Penampilan" then
						subOpt = p.quirkSubOptions.Penampilan
					elseif subInfo.key == "GerakGerik" then
						subOpt = p.quirkSubOptions.GerakGerik
					elseif subInfo.key == "Suara" then
						subOpt = p.quirkSubOptions.Suara
					end
				end
				local qText = if subOpt then subOpt.question else p.quirkQuestion
				local aText = if subOpt then subOpt.response else p.quirkResponse
				quirkSubMenuOpen = false
				if sendAction then
					sendAction(RemoteNames.ACTIONS.ASK_QUIRK, { subCategory = subInfo.key })
				end
				playVisitorDialogueWithTyping(qText, aText, true)
			end
		end)
	end

	local askCardBtn = makeButton(
		loketFrame,
		"1. Minta Kartu",
		UDim2.new(0, 16, 0, 154),
		UDim2.new(0, 132, 0, 38),
		COLOR_BTN_BROWN,
		15
	)
	addStroke(askCardBtn, Color3.fromRGB(95, 76, 56), 1)
	askCardBtn.MouseButton1Click:Connect(function()
		if latestState and latestState.currentVisitor then
			local p = latestState.currentVisitor.profile
			cardOpen = true
			cardZoomed = false
			quirkSubMenuOpen = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.REQUEST_CARD, {})
			end
			playVisitorDialogueWithTyping(p.cardQuestion, p.cardResponse, true)
		end
	end)

	local askReasonBtn = makeButton(
		loketFrame,
		"2. Tanya Tujuan",
		UDim2.new(0, 154, 0, 154),
		UDim2.new(0, 134, 0, 38),
		COLOR_BTN_BROWN,
		15
	)
	addStroke(askReasonBtn, Color3.fromRGB(95, 76, 56), 1)
	askReasonBtn.MouseButton1Click:Connect(function()
		if latestState and latestState.currentVisitor then
			local p = latestState.currentVisitor.profile
			quirkSubMenuOpen = false
			if sendAction then
				sendAction(RemoteNames.ACTIONS.ASK_REASON, {})
			end
			playVisitorDialogueWithTyping(p.reasonQuestion, p.reasonResponse, true)
		end
	end)

	local askQuirkBtn = makeButton(
		loketFrame,
		"3. Ajukan Pertanyaan",
		UDim2.new(0, 294, 0, 154),
		UDim2.new(0, 160, 0, 38),
		COLOR_BTN_BROWN,
		14
	)
	addStroke(askQuirkBtn, Color3.fromRGB(95, 76, 56), 1)
	askQuirkBtn.MouseButton1Click:Connect(function()
		quirkSubMenuOpen = not quirkSubMenuOpen
		UIController.Refresh()
	end)

	local acceptBtn = makeButton(
		loketFrame,
		"TERIMA",
		UDim2.new(0, 462, 0, 154),
		UDim2.new(0, 78, 0, 62),
		COLOR_BTN_GREEN,
		16,
		FONT_UI_BOLD
	)
	addStroke(acceptBtn, Color3.fromRGB(85, 175, 105), 1.5)
	acceptBtn.MouseButton1Click:Connect(function()
		if decisionPending then
			return
		end
		decisionPending = true
		if sendAction then
			sendAction(RemoteNames.ACTIONS.DECISION, { accept = true })
		end
	end)

	local rejectBtn = makeButton(
		loketFrame,
		"TOLAK",
		UDim2.new(0, 546, 0, 154),
		UDim2.new(0, 78, 0, 62),
		COLOR_BTN_RED,
		16,
		FONT_UI_BOLD
	)
	addStroke(rejectBtn, Color3.fromRGB(205, 85, 85), 1.5)
	rejectBtn.MouseButton1Click:Connect(function()
		if decisionPending then
			return
		end
		decisionPending = true
		if sendAction then
			sendAction(RemoteNames.ACTIONS.DECISION, { accept = false })
		end
	end)

	local hintLabel = Instance.new("TextLabel")
	hintLabel.Position = UDim2.new(0, 16, 0, 198)
	hintLabel.Size = UDim2.new(0, 438, 0, 22)
	hintLabel.BackgroundTransparency = 1
	hintLabel.Text = "Cocokkan kartu, Laptop, Telepon Asrama, & CCTV sebelum memilih."
	hintLabel.TextColor3 = COLOR_TEXT_MUTED
	hintLabel.Font = FONT_UI_MEDIUM
	hintLabel.TextSize = 13
	hintLabel.TextTruncate = Enum.TextTruncate.AtEnd
	hintLabel.TextXAlignment = Enum.TextXAlignment.Left
	hintLabel.Parent = loketFrame

	-- 3. Kartu Identitas Polosan + Ikon Kaca Pembesar (🔍) saja untuk memperbesar ke tengah layar
	cardFrame = Instance.new("Frame")
	cardFrame.Position = UDim2.new(0, 20, 0.5, -145)
	cardFrame.Size = UDim2.new(0, 390, 0, 245)
	cardFrame.BackgroundColor3 = Color3.fromRGB(210, 216, 224)
	cardFrame.BorderSizePixel = 0
	cardFrame.Visible = false
	cardFrame.ZIndex = 8
	cardFrame.Parent = screenGui
	addCorner(cardFrame, 7)
	addStroke(cardFrame, COLOR_BORDER_BRASS, 1.5)

	local cardTop = Instance.new("Frame")
	cardTop.Size = UDim2.new(1, 0, 0, 54)
	cardTop.BackgroundColor3 = Color3.fromRGB(28, 42, 66)
	cardTop.BorderSizePixel = 0
	cardTop.ZIndex = 9
	cardTop.Parent = cardFrame
	addCorner(cardTop, 7)

	cardHeaderLabel = Instance.new("TextLabel")
	cardHeaderLabel.Position = UDim2.new(0, 14, 0, 5)
	cardHeaderLabel.Size = UDim2.new(1, -92, 1, -10)
	cardHeaderLabel.BackgroundTransparency = 1
	cardHeaderLabel.Text = "INSTITUT TEKNOLOGI KALIMANTAN\nKTM"
	cardHeaderLabel.TextColor3 = Color3.fromRGB(232, 238, 245)
	cardHeaderLabel.Font = FONT_UI_BOLD
	cardHeaderLabel.TextSize = 15
	cardHeaderLabel.TextWrapped = true
	cardHeaderLabel.TextXAlignment = Enum.TextXAlignment.Left
	cardHeaderLabel.ZIndex = 10
	cardHeaderLabel.Parent = cardTop

	cardZoomBtn =
		makeButton(cardTop, "🔍", UDim2.new(1, -72, 0, 12), UDim2.new(0, 30, 0, 30), Color3.fromRGB(48, 70, 104), 16)
	cardZoomBtn.ZIndex = 10
	cardZoomBtn.MouseButton1Click:Connect(function()
		cardZoomed = not cardZoomed
		if cardZoomed then
			cardFrame.Position = UDim2.new(0.5, -265, 0.5, -170)
			cardFrame.Size = UDim2.new(0, 530, 0, 330)
			cardBodyLabel.TextSize = 19
		else
			cardFrame.Position = UDim2.new(0, 20, 0.5, -145)
			cardFrame.Size = UDim2.new(0, 390, 0, 245)
			cardBodyLabel.TextSize = 15
		end
	end)

	local closeCardBtn =
		makeButton(cardTop, "X", UDim2.new(1, -36, 0, 12), UDim2.new(0, 30, 0, 30), COLOR_BTN_CLOSE, 15)
	closeCardBtn.ZIndex = 10
	closeCardBtn.Modal = true
	closeCardBtn.MouseButton1Click:Connect(function()
		cardOpen = false
		cardZoomed = false
		UIController.Refresh()
	end)

	cardBodyLabel = Instance.new("TextLabel")
	cardBodyLabel.Position = UDim2.new(0, 16, 0, 64)
	cardBodyLabel.Size = UDim2.new(1, -32, 1, -74)
	cardBodyLabel.BackgroundTransparency = 1
	cardBodyLabel.Text = ""
	cardBodyLabel.TextColor3 = Color3.fromRGB(24, 20, 18)
	cardBodyLabel.Font = FONT_MONO_TECH
	cardBodyLabel.TextSize = 15
	cardBodyLabel.TextWrapped = true
	cardBodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	cardBodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	cardBodyLabel.ZIndex = 9
	cardBodyLabel.Parent = cardFrame

	-- 4. Layar Laptop Data Kampus (5 Tab + Kotak Pencarian)
	laptopFrame = Instance.new("Frame")
	laptopFrame.Position = UDim2.new(0.5, -340, 0.5, -210)
	laptopFrame.Size = UDim2.new(0, 680, 0, 420)
	laptopFrame.BackgroundColor3 = COLOR_PANEL_BG
	laptopFrame.BorderSizePixel = 0
	laptopFrame.Visible = false
	laptopFrame.Parent = screenGui
	addCorner(laptopFrame, 7)
	addStroke(laptopFrame, COLOR_BORDER_BRASS, 2)

	local compTitle = Instance.new("TextLabel")
	compTitle.Position = UDim2.new(0, 16, 0, 10)
	compTitle.Size = UDim2.new(0, 260, 0, 28)
	compTitle.BackgroundTransparency = 1
	compTitle.Text = "💻 DATA KAMPUS ITK"
	compTitle.TextColor3 = COLOR_TEXT_AMBER
	compTitle.Font = FONT_HORROR_TITLE
	compTitle.TextSize = 20
	compTitle.TextXAlignment = Enum.TextXAlignment.Left
	compTitle.Parent = laptopFrame

	laptopSearchBox = Instance.new("TextBox")
	laptopSearchBox.Position = UDim2.new(0, 285, 0, 10)
	laptopSearchBox.Size = UDim2.new(0, 295, 0, 28)
	laptopSearchBox.BackgroundColor3 = COLOR_PANEL_INSET
	laptopSearchBox.BorderSizePixel = 0
	laptopSearchBox.PlaceholderText = "🔍 Cari nama / NIM / no. telp / ruang..."
	laptopSearchBox.PlaceholderColor3 = Color3.fromRGB(145, 135, 120)
	laptopSearchBox.Text = ""
	laptopSearchBox.TextColor3 = COLOR_TEXT_CREAM
	laptopSearchBox.Font = FONT_UI_MEDIUM
	laptopSearchBox.TextSize = 14
	laptopSearchBox.ClearTextOnFocus = false
	laptopSearchBox.Parent = laptopFrame
	addCorner(laptopSearchBox, 5)
	addStroke(laptopSearchBox, COLOR_BORDER_BRASS, 1)

	laptopSearchBox:GetPropertyChangedSignal("Text"):Connect(function()
		laptopSearchQuery = laptopSearchBox.Text
		refreshLaptopContent()
	end)

	local closeCompBtn =
		makeButton(laptopFrame, "Tutup", UDim2.new(1, -82, 0, 10), UDim2.new(0, 66, 0, 28), COLOR_BTN_CLOSE, 14)
	closeCompBtn.MouseButton1Click:Connect(function()
		laptopOpen = false
		UIController.Refresh()
	end)

	closeCompBtn.Modal = true

	local tabLabels = { "1. Asrama", "2. Pinjam Ruang", "3. Kegiatan", "4. Dosen & Staf", "5. Paket & Teknisi" }
	for i, lbl in ipairs(tabLabels) do
		local b = makeButton(
			laptopFrame,
			lbl,
			UDim2.new(0, 16 + (i - 1) * 130, 0, 46),
			UDim2.new(0, 124, 0, 32),
			COLOR_BTN_BROWN,
			14
		)
		addStroke(b, Color3.fromRGB(92, 74, 54), 1)
		b.MouseButton1Click:Connect(function()
			activeComputerTab = i
			refreshLaptopContent()
		end)
		table.insert(tabButtons, b)
	end

	laptopScroll = Instance.new("ScrollingFrame")
	laptopScroll.Position = UDim2.new(0, 16, 0, 88)
	laptopScroll.Size = UDim2.new(1, -32, 1, -102)
	laptopScroll.BackgroundTransparency = 1
	laptopScroll.BorderSizePixel = 0
	laptopScroll.ScrollBarThickness = 6
	laptopScroll.Parent = laptopFrame

	-- 4B. Panel Keypad Telepon Interkom Asrama (HANYA terbuka dari objek 3D landline phone)
	phoneFrame = Instance.new("Frame")
	phoneFrame.Position = UDim2.new(0.5, -200, 0.5, -205)
	phoneFrame.Size = UDim2.new(0, 400, 0, 410)
	phoneFrame.BackgroundColor3 = COLOR_PANEL_BG
	phoneFrame.BorderSizePixel = 0
	phoneFrame.Visible = false
	phoneFrame.Parent = screenGui
	addCorner(phoneFrame, 8)
	addStroke(phoneFrame, COLOR_BORDER_BRASS, 2)

	local phoneTitle = Instance.new("TextLabel")
	phoneTitle.Position = UDim2.new(0, 16, 0, 10)
	phoneTitle.Size = UDim2.new(1, -96, 0, 26)
	phoneTitle.BackgroundTransparency = 1
	phoneTitle.Text = "☎️ INTERKOM ASRAMA"
	phoneTitle.TextColor3 = COLOR_TEXT_AMBER
	phoneTitle.Font = FONT_HORROR_TITLE
	phoneTitle.TextSize = 19
	phoneTitle.TextXAlignment = Enum.TextXAlignment.Left
	phoneTitle.Parent = phoneFrame

	local closePhoneBtn =
		makeButton(phoneFrame, "Tutup", UDim2.new(1, -76, 0, 10), UDim2.new(0, 60, 0, 26), COLOR_BTN_CLOSE, 14)
	closePhoneBtn.Modal = true
	closePhoneBtn.MouseButton1Click:Connect(function()
		phoneOpen = false
		UIController.Refresh()
	end)

	phoneDialDisplayLabel = Instance.new("TextLabel")
	phoneDialDisplayLabel.Position = UDim2.new(0, 24, 0, 44)
	phoneDialDisplayLabel.Size = UDim2.new(1, -48, 0, 42)
	phoneDialDisplayLabel.BackgroundColor3 = COLOR_PANEL_INSET
	phoneDialDisplayLabel.TextColor3 = Color3.fromRGB(105, 240, 150)
	phoneDialDisplayLabel.Font = FONT_MONO_TECH
	phoneDialDisplayLabel.TextSize = 21
	phoneDialDisplayLabel.Text = "NO. KAMAR: ___"
	phoneDialDisplayLabel.Parent = phoneFrame
	addCorner(phoneDialDisplayLabel, 5)
	addStroke(phoneDialDisplayLabel, COLOR_BORDER_BRASS, 1.5)

	local function updateDialDisplay()
		if dialedDigits == "" then
			phoneDialDisplayLabel.Text = "NO. KAMAR: ___"
		else
			phoneDialDisplayLabel.Text = "NO. KAMAR: " .. dialedDigits
		end
	end

	local keypadContainer = Instance.new("Frame")
	keypadContainer.Position = UDim2.new(0.5, -147, 0, 96)
	keypadContainer.Size = UDim2.new(0, 294, 0, 196)
	keypadContainer.BackgroundTransparency = 1
	keypadContainer.Parent = phoneFrame

	local keypadLayout = {
		{ "1", "2", "3" },
		{ "4", "5", "6" },
		{ "7", "8", "9" },
		{ "Hapus", "0", "📞 Panggil" },
	}

	for rIdx, rowKeys in ipairs(keypadLayout) do
		for cIdx, keyLabel in ipairs(rowKeys) do
			local btnColor = COLOR_BTN_BROWN
			if keyLabel == "Hapus" then
				btnColor = COLOR_BTN_RED
			elseif keyLabel == "📞 Panggil" then
				btnColor = COLOR_BTN_GREEN
			end

			local kBtn = makeButton(
				keypadContainer,
				keyLabel,
				UDim2.new(0, (cIdx - 1) * 100, 0, (rIdx - 1) * 49),
				UDim2.new(0, 94, 0, 43),
				btnColor,
				if string.len(keyLabel) == 1 then 19 else 14,
				if string.len(keyLabel) == 1 then FONT_MONO_TECH else FONT_UI_BOLD
			)
			addStroke(kBtn, COLOR_BORDER_BRASS, 1)

			kBtn.MouseButton1Click:Connect(function()
				if isCallingPhone then
					return
				end
				AudioController.PlayKeypadBeepSound()
				if keyLabel == "Hapus" then
					dialedDigits = ""
					updateDialDisplay()
				elseif keyLabel == "📞 Panggil" then
					if dialedDigits == "" then
						phoneTranscriptLabel.Text =
							"Masukkan nomor telepon kamar asrama terlebih dahulu (Contoh: 101, 201, 104, 105)."
						return
					end
					isCallingPhone = true
					local numToCall = dialedDigits
					AudioController.PlayPhoneRingSound()
					phoneTranscriptLabel.Text = "🔔 Tuuut... Tuuut... Menghubungi nomor kamar ["
						.. numToCall
						.. "]..."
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
				else
					if string.len(dialedDigits) < 4 then
						dialedDigits = dialedDigits .. keyLabel
						updateDialDisplay()
					end
				end
			end)
		end
	end

	local transcriptBox = Instance.new("Frame")
	transcriptBox.Position = UDim2.new(0, 16, 0, 300)
	transcriptBox.Size = UDim2.new(1, -32, 0, 96)
	transcriptBox.BackgroundColor3 = COLOR_PANEL_INSET
	transcriptBox.BorderSizePixel = 0
	transcriptBox.Parent = phoneFrame
	addCorner(transcriptBox, 5)
	addStroke(transcriptBox, Color3.fromRGB(78, 62, 46), 1.5)

	phoneTranscriptLabel = Instance.new("TextLabel")
	phoneTranscriptLabel.Position = UDim2.new(0, 10, 0, 6)
	phoneTranscriptLabel.Size = UDim2.new(1, -20, 1, -12)
	phoneTranscriptLabel.BackgroundTransparency = 1
	phoneTranscriptLabel.TextColor3 = Color3.fromRGB(168, 238, 185)
	phoneTranscriptLabel.Font = FONT_UI_MEDIUM
	phoneTranscriptLabel.TextSize = 14
	phoneTranscriptLabel.TextWrapped = true
	phoneTranscriptLabel.TextXAlignment = Enum.TextXAlignment.Left
	phoneTranscriptLabel.TextYAlignment = Enum.TextYAlignment.Top
	phoneTranscriptLabel.Text =
		"Ketik nomor telepon kamar penghuni asrama (cek di Tab 1 Laptop) lalu tekan [📞 Panggil]."
	phoneTranscriptLabel.Parent = transcriptBox

	-- 4C. Panel Toko Warung Malam (Hanya buka saat selesai shift / Lobby Hasil Shift)
	shopFrame = Instance.new("Frame")
	shopFrame.Position = UDim2.new(0.5, -280, 0.5, -205)
	shopFrame.Size = UDim2.new(0, 560, 0, 410)
	shopFrame.BackgroundColor3 = COLOR_PANEL_BG
	shopFrame.BorderSizePixel = 0
	shopFrame.Visible = false
	shopFrame.ZIndex = 10
	shopFrame.Parent = screenGui
	addCorner(shopFrame, 7)
	addStroke(shopFrame, COLOR_BORDER_BRASS, 2)

	local shopTitle = Instance.new("TextLabel")
	shopTitle.Position = UDim2.new(0, 16, 0, 10)
	shopTitle.Size = UDim2.new(0, 270, 0, 26)
	shopTitle.BackgroundTransparency = 1
	shopTitle.Text = "🛒 WARUNG MALAM"
	shopTitle.TextColor3 = COLOR_TEXT_AMBER
	shopTitle.Font = FONT_HORROR_TITLE
	shopTitle.TextSize = 20
	shopTitle.TextXAlignment = Enum.TextXAlignment.Left
	shopTitle.ZIndex = 11
	shopTitle.Parent = shopFrame

	shopCoinsLabel = Instance.new("TextLabel")
	shopCoinsLabel.Position = UDim2.new(0, 290, 0, 10)
	shopCoinsLabel.Size = UDim2.new(0, 170, 0, 26)
	shopCoinsLabel.BackgroundTransparency = 1
	shopCoinsLabel.Text = "💰 Coins: 0"
	shopCoinsLabel.TextColor3 = COLOR_TEXT_AMBER
	shopCoinsLabel.Font = FONT_MONO_TECH
	shopCoinsLabel.TextSize = 16
	shopCoinsLabel.TextXAlignment = Enum.TextXAlignment.Right
	shopCoinsLabel.ZIndex = 11
	shopCoinsLabel.Parent = shopFrame

	local closeShopBtn =
		makeButton(shopFrame, "Kembali", UDim2.new(1, -84, 0, 10), UDim2.new(0, 68, 0, 26), COLOR_BTN_CLOSE, 14)
	closeShopBtn.ZIndex = 11
	closeShopBtn.Modal = true
	closeShopBtn.MouseButton1Click:Connect(function()
		shopOpen = false
		UIController.Refresh()
	end)

	local shopSub = Instance.new("TextLabel")
	shopSub.Position = UDim2.new(0, 16, 0, 42)
	shopSub.Size = UDim2.new(1, -32, 0, 32)
	shopSub.BackgroundTransparency = 1
	shopSub.Text = "Persiapan Shift Berikutnya (Pentungan Warung: 1x Pakai | Pentungan Pos Robux: 3x Pakai):"
	shopSub.TextColor3 = COLOR_TEXT_MUTED
	shopSub.Font = FONT_UI_MEDIUM
	shopSub.TextSize = 14
	shopSub.TextWrapped = true
	shopSub.TextXAlignment = Enum.TextXAlignment.Left
	shopSub.ZIndex = 11
	shopSub.Parent = shopFrame

	shopRowsContainer = Instance.new("Frame")
	shopRowsContainer.Position = UDim2.new(0, 16, 0, 80)
	shopRowsContainer.Size = UDim2.new(1, -32, 1, -92)
	shopRowsContainer.BackgroundTransparency = 1
	shopRowsContainer.ZIndex = 11
	shopRowsContainer.Parent = shopFrame

	-- 5. Navigasi CCTV + Layar Mati Listrik + Layar Gangguan Statik & Reset CCTV
	cctvBar = Instance.new("Frame")
	cctvBar.Position = UDim2.new(0.5, -260, 1, -110)
	cctvBar.Size = UDim2.new(0, 520, 0, 54)
	cctvBar.BackgroundColor3 = COLOR_PANEL_BG
	cctvBar.BackgroundTransparency = 0.06
	cctvBar.BorderSizePixel = 0
	cctvBar.Visible = false
	cctvBar.ZIndex = 5
	cctvBar.Parent = screenGui
	addCorner(cctvBar, 6)
	addStroke(cctvBar, COLOR_BORDER_BRASS, 2)

	cctvTitleLabel = Instance.new("TextLabel")
	cctvTitleLabel.Position = UDim2.new(0, 114, 0, 14)
	cctvTitleLabel.Size = UDim2.new(1, -228, 0, 26)
	cctvTitleLabel.BackgroundTransparency = 1
	cctvTitleLabel.Text = "CCTV 1 — Gerbang Utama"
	cctvTitleLabel.TextColor3 = COLOR_TEXT_CREAM
	cctvTitleLabel.Font = FONT_MONO_TECH
	cctvTitleLabel.TextSize = 16
	cctvTitleLabel.ZIndex = 6
	cctvTitleLabel.Parent = cctvBar

	cctvHintBanner = Instance.new("Frame")
	cctvHintBanner.Position = UDim2.new(0.5, -275, 0, 110)
	cctvHintBanner.Size = UDim2.new(0, 550, 0, 42)
	cctvHintBanner.BackgroundColor3 = COLOR_BTN_RED
	cctvHintBanner.BorderSizePixel = 0
	cctvHintBanner.Visible = false
	cctvHintBanner.ZIndex = 5
	cctvHintBanner.Parent = screenGui
	addCorner(cctvHintBanner, 5)
	addStroke(cctvHintBanner, COLOR_TEXT_AMBER, 1.5)

	cctvHintLabel = Instance.new("TextLabel")
	cctvHintLabel.Size = UDim2.new(1, -16, 1, 0)
	cctvHintLabel.Position = UDim2.new(0, 8, 0, 0)
	cctvHintLabel.BackgroundTransparency = 1
	cctvHintLabel.Text = ""
	cctvHintLabel.TextColor3 = COLOR_TEXT_CREAM
	cctvHintLabel.Font = FONT_UI_BOLD
	cctvHintLabel.TextSize = 14
	cctvHintLabel.TextWrapped = true
	cctvHintLabel.ZIndex = 6
	cctvHintLabel.Parent = cctvHintBanner

	cctvBlackoutScreen = Instance.new("Frame")
	cctvBlackoutScreen.Size = UDim2.new(1, 0, 1, 0)
	cctvBlackoutScreen.BackgroundColor3 = Color3.fromRGB(6, 6, 8)
	cctvBlackoutScreen.BorderSizePixel = 0
	cctvBlackoutScreen.Visible = false
	cctvBlackoutScreen.ZIndex = 2
	cctvBlackoutScreen.Parent = screenGui

	local cctvBlackoutText = Instance.new("TextLabel")
	cctvBlackoutText.Size = UDim2.new(1, -40, 1, 0)
	cctvBlackoutText.Position = UDim2.new(0, 20, 0, 0)
	cctvBlackoutText.BackgroundTransparency = 1
	cctvBlackoutText.Text =
		"⚠️ SINYAL CCTV TERPUTUS (NO SIGNAL)\n\nSumber daya listrik pos satpam padam!\nIkuti Highlight Kuning ke Gardu Listrik untuk menyambung kabel yang putus."
	cctvBlackoutText.TextColor3 = Color3.fromRGB(240, 75, 75)
	cctvBlackoutText.Font = FONT_MONO_TECH
	cctvBlackoutText.TextSize = 20
	cctvBlackoutText.TextWrapped = true
	cctvBlackoutText.ZIndex = 3
	cctvBlackoutText.Parent = cctvBlackoutScreen

	cctvGlitchScreen = Instance.new("Frame")
	cctvGlitchScreen.Size = UDim2.new(1, 0, 1, 0)
	cctvGlitchScreen.BackgroundColor3 = Color3.fromRGB(20, 22, 26)
	cctvGlitchScreen.BackgroundTransparency = 0.15
	cctvGlitchScreen.BorderSizePixel = 0
	cctvGlitchScreen.Visible = false
	cctvGlitchScreen.ZIndex = 2
	cctvGlitchScreen.Parent = screenGui

	local glitchText = Instance.new("TextLabel")
	glitchText.Position = UDim2.new(0.5, -260, 0.5, -65)
	glitchText.Size = UDim2.new(0, 520, 0, 75)
	glitchText.BackgroundTransparency = 1
	glitchText.Text = "📺 GANGGUAN FREKUENSI STATIK CCTV!\nSinyal video mengalami distorsi elektromagnetik anomali."
	glitchText.TextColor3 = COLOR_TEXT_AMBER
	glitchText.Font = FONT_MONO_TECH
	glitchText.TextSize = 18
	glitchText.TextWrapped = true
	glitchText.ZIndex = 3
	glitchText.Parent = cctvGlitchScreen

	local resetCctvBtn = makeButton(
		cctvGlitchScreen,
		"🔧 Reset & Pulihkan Sinyal CCTV",
		UDim2.new(0.5, -145, 0.5, 22),
		UDim2.new(0, 290, 0, 42),
		COLOR_BTN_GREEN,
		16,
		FONT_UI_BOLD
	)
	resetCctvBtn.ZIndex = 4
	resetCctvBtn.MouseButton1Click:Connect(function()
		if sendAction then
			sendAction(RemoteNames.ACTIONS.RESET_CCTV, {})
		end
	end)

	local prevCctvBtn =
		makeButton(cctvBar, "< Kamera", UDim2.new(0, 10, 0, 11), UDim2.new(0, 96, 0, 32), COLOR_BTN_BROWN, 15)
	prevCctvBtn.ZIndex = 6
	prevCctvBtn.MouseButton1Click:Connect(function()
		CameraController.StepCctv(-1)
		UIController.Refresh()
	end)

	local nextCctvBtn =
		makeButton(cctvBar, "Kamera >", UDim2.new(1, -206, 0, 11), UDim2.new(0, 96, 0, 32), COLOR_BTN_BROWN, 15)
	nextCctvBtn.ZIndex = 6
	nextCctvBtn.MouseButton1Click:Connect(function()
		CameraController.StepCctv(1)
		UIController.Refresh()
	end)

	local closeCctvBtn =
		makeButton(cctvBar, "Tutup", UDim2.new(1, -100, 0, 11), UDim2.new(0, 90, 0, 32), COLOR_BTN_CLOSE, 15)
	closeCctvBtn.ZIndex = 6
	closeCctvBtn.Modal = true
	closeCctvBtn.MouseButton1Click:Connect(function()
		CameraController.StopCctv()
		UIController.Refresh()
	end)

	-- ============================================================================
	-- 6. MINI-GAME GARDU LISTRIK: VISUAL 6 KABEL PUTUS (BUKAN BALOK WARNA)
	--    & TEKS STATUS TETAP (SISA WAKTU + JUMLAH KABEL TERSAMBUNG)
	-- ============================================================================
	wiringFrame = Instance.new("Frame")
	wiringFrame.Position = UDim2.new(0.5, -270, 0.5, -215)
	wiringFrame.Size = UDim2.new(0, 540, 0, 430)
	wiringFrame.BackgroundColor3 = COLOR_PANEL_BG
	wiringFrame.BorderSizePixel = 0
	wiringFrame.Visible = false
	wiringFrame.Parent = screenGui
	addCorner(wiringFrame, 8)
	addStroke(wiringFrame, COLOR_BORDER_BRASS, 1.5)

	local wiringTitle = Instance.new("TextLabel")
	wiringTitle.Position = UDim2.new(0, 16, 0, 10)
	wiringTitle.Size = UDim2.new(1, -96, 0, 26)
	wiringTitle.BackgroundTransparency = 1
	wiringTitle.Text = "⚡ PANEL GARDU LISTRIK"
	wiringTitle.TextColor3 = COLOR_TEXT_AMBER
	wiringTitle.Font = FONT_HORROR_TITLE
	wiringTitle.TextSize = 19
	wiringTitle.TextXAlignment = Enum.TextXAlignment.Left
	wiringTitle.ZIndex = 12
	wiringTitle.Parent = wiringFrame

	local closeWiringBtn =
		makeButton(wiringFrame, "Tutup", UDim2.new(1, -74, 0, 10), UDim2.new(0, 58, 0, 26), COLOR_BTN_CLOSE, 14)
	closeWiringBtn.ZIndex = 15
	closeWiringBtn.Modal = true
	closeWiringBtn.MouseButton1Click:Connect(function()
		wiringFrame.Visible = false
		activeWiringSessionId = nil
	end)

	local statusHeaderBox = Instance.new("Frame")
	statusHeaderBox.Position = UDim2.new(0, 16, 0, 42)
	statusHeaderBox.Size = UDim2.new(1, -32, 0, 34)
	statusHeaderBox.BackgroundColor3 = COLOR_PANEL_INSET
	statusHeaderBox.BorderSizePixel = 0
	statusHeaderBox.ZIndex = 10
	statusHeaderBox.Parent = wiringFrame
	addCorner(statusHeaderBox, 5)
	addStroke(statusHeaderBox, COLOR_BORDER_BRASS, 1)

	wiringStatusHeaderLabel = Instance.new("TextLabel")
	wiringStatusHeaderLabel.Size = UDim2.new(1, -16, 1, 0)
	wiringStatusHeaderLabel.Position = UDim2.new(0, 8, 0, 0)
	wiringStatusHeaderLabel.BackgroundTransparency = 1
	wiringStatusHeaderLabel.Text = "⏳ Waktu Tersisa: 45 dtk   |   🔌 Kabel Tersambung: 0 / 6"
	wiringStatusHeaderLabel.TextColor3 = COLOR_TEXT_AMBER
	wiringStatusHeaderLabel.Font = FONT_MONO_TECH
	wiringStatusHeaderLabel.TextSize = 15
	wiringStatusHeaderLabel.ZIndex = 11
	wiringStatusHeaderLabel.Parent = statusHeaderBox

	local wireCanvas = Instance.new("Frame")
	wireCanvas.Position = UDim2.new(0, 0, 0, 0)
	wireCanvas.Size = UDim2.new(1, 0, 1, 0)
	wireCanvas.BackgroundTransparency = 1
	wireCanvas.Active = false
	wireCanvas.ZIndex = 4
	wireCanvas.Parent = wiringFrame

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
		lineFrame.Size = UDim2.new(0, math.max(6, dist), 0, 14)
		lineFrame.Rotation = angleDeg
	end

	local function getUiScaleFactor(): number
		return if screenUiScale and screenUiScale.Scale > 0.1 then screenUiScale.Scale else 1
	end

	local function screenToWiringLocal(screenPos: Vector2): Vector2
		return (screenPos - wiringFrame.AbsolutePosition) / getUiScaleFactor()
	end

	local function getCopperTipCenterInWiringFrame(tipFrame: GuiObject): Vector2
		local tipPos = tipFrame.AbsolutePosition
		local tipSize = tipFrame.AbsoluteSize
		local centerScreen = Vector2.new(tipPos.X + tipSize.X * 0.5, tipPos.Y + tipSize.Y * 0.5)
		return screenToWiringLocal(centerScreen)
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
			newLine.ZIndex = 4
			newLine.Parent = wireCanvas
			addCorner(newLine, 6)
			addStroke(newLine, Color3.fromRGB(15, 14, 12), 1.5)
			lineFrame = newLine
		end

		local startPt = getCopperTipCenterInWiringFrame(lNode.copperTip)
		local endPt = getCopperTipCenterInWiringFrame(rNode.copperTip)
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

	-- Visual 6 pasang kabel putus tanpa tulisan nama warna (murni pencocokan warna visual kabel)
	for i = 1, 6 do
		local w = WIRE_COLORS_6[i]
		local rowY = 86 + (i - 1) * 54

		local leftSleeve = Instance.new("Frame")
		leftSleeve.Position = UDim2.new(0, 16, 0, rowY + 8)
		leftSleeve.Size = UDim2.new(0, 32, 0, 22)
		leftSleeve.BackgroundColor3 = Color3.fromRGB(32, 36, 44)
		leftSleeve.BorderSizePixel = 0
		leftSleeve.ZIndex = 3
		leftSleeve.Parent = wiringFrame
		addCorner(leftSleeve, 4)
		addStroke(leftSleeve, COLOR_BORDER_BRASS, 1)

		local leftWireCore = Instance.new("Frame")
		leftWireCore.Position = UDim2.new(0, 46, 0, rowY + 12)
		leftWireCore.Size = UDim2.new(0, 68, 0, 14)
		leftWireCore.BackgroundColor3 = w.color
		leftWireCore.BorderSizePixel = 0
		leftWireCore.ZIndex = 3
		leftWireCore.Parent = wiringFrame
		addCorner(leftWireCore, 4)
		addStroke(leftWireCore, Color3.fromRGB(15, 14, 12), 1.5)

		local leftCopperTip = Instance.new("Frame")
		leftCopperTip.Position = UDim2.new(0, 110, 0, rowY + 11)
		leftCopperTip.Size = UDim2.new(0, 16, 0, 16)
		leftCopperTip.BackgroundColor3 = Color3.fromRGB(230, 165, 85)
		leftCopperTip.BorderSizePixel = 0
		leftCopperTip.ZIndex = 5
		leftCopperTip.Parent = wiringFrame
		addCorner(leftCopperTip, 8)
		addStroke(leftCopperTip, Color3.fromRGB(85, 50, 20), 1.5)

		local leftHitBtn = Instance.new("TextButton")
		leftHitBtn.Position = UDim2.new(0, 16, 0, rowY + 2)
		leftHitBtn.Size = UDim2.new(0, 128, 0, 36)
		leftHitBtn.BackgroundTransparency = 1
		leftHitBtn.AutoButtonColor = false
		leftHitBtn.Text = ""
		leftHitBtn.ZIndex = 6
		leftHitBtn:SetAttribute("ColorName", w.name)
		leftHitBtn:SetAttribute("WireIndex", i)
		leftHitBtn.Parent = wiringFrame

		leftCables[i] = {
			hitBtn = leftHitBtn,
			wireCore = leftWireCore,
			copperTip = leftCopperTip,
		}

		local rightSleeve = Instance.new("Frame")
		rightSleeve.Position = UDim2.new(1, -48, 0, rowY + 8)
		rightSleeve.Size = UDim2.new(0, 32, 0, 22)
		rightSleeve.BackgroundColor3 = Color3.fromRGB(32, 36, 44)
		rightSleeve.BorderSizePixel = 0
		rightSleeve.ZIndex = 3
		rightSleeve.Parent = wiringFrame
		addCorner(rightSleeve, 4)
		addStroke(rightSleeve, COLOR_BORDER_BRASS, 1)

		local rightWireCore = Instance.new("Frame")
		rightWireCore.Position = UDim2.new(1, -114, 0, rowY + 12)
		rightWireCore.Size = UDim2.new(0, 68, 0, 14)
		rightWireCore.BackgroundColor3 = w.color
		rightWireCore.BorderSizePixel = 0
		rightWireCore.ZIndex = 3
		rightWireCore.Parent = wiringFrame
		addCorner(rightWireCore, 4)
		addStroke(rightWireCore, Color3.fromRGB(15, 14, 12), 1.5)

		local rightCopperTip = Instance.new("Frame")
		rightCopperTip.Position = UDim2.new(1, -126, 0, rowY + 11)
		rightCopperTip.Size = UDim2.new(0, 16, 0, 16)
		rightCopperTip.BackgroundColor3 = Color3.fromRGB(230, 165, 85)
		rightCopperTip.BorderSizePixel = 0
		rightCopperTip.ZIndex = 5
		rightCopperTip.Parent = wiringFrame
		addCorner(rightCopperTip, 8)
		addStroke(rightCopperTip, Color3.fromRGB(85, 50, 20), 1.5)

		local rightHitBtn = Instance.new("TextButton")
		rightHitBtn.Position = UDim2.new(1, -144, 0, rowY + 2)
		rightHitBtn.Size = UDim2.new(0, 128, 0, 36)
		rightHitBtn.BackgroundTransparency = 1
		rightHitBtn.AutoButtonColor = false
		rightHitBtn.Text = ""
		rightHitBtn.ZIndex = 6
		rightHitBtn:SetAttribute("ColorName", w.name)
		rightHitBtn:SetAttribute("WireIndex", i)
		rightHitBtn.Parent = wiringFrame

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

				-- Reset highlight ujung tembaga kiri yang sebelumnya dipilih
				for idx, node in pairs(leftCables) do
					local nodeColor = tostring(node.hitBtn:GetAttribute("ColorName") or "")
					if not activeWireConnections[nodeColor] then
						node.copperTip.BackgroundColor3 = if idx == i
							then Color3.fromRGB(255, 235, 120)
							else Color3.fromRGB(230, 165, 85)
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
				cable.ZIndex = 4
				cable.Parent = wireCanvas
				addCorner(cable, 6)
				addStroke(cable, Color3.fromRGB(15, 14, 12), 1.5)
				draggingLineFrame = cable

				local startPt = getCopperTipCenterInWiringFrame(leftCopperTip)
				local curPt = screenToWiringLocal(lastDragScreenPos)
				updateCableLine(cable, startPt, curPt)
			end
		end)

		-- Mendukung baik diseret (Hold & Drag) maupun diklik kiri lalu diklik/disentuh ke kabel kanan yang sewarna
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
			lNode.copperTip.BackgroundColor3 = Color3.fromRGB(230, 165, 85)
			lNode.hitBtn:SetAttribute("ColorName", lw.name)

			local rw = WIRE_COLORS_6[rightPerm[i]] or WIRE_COLORS_6[i]
			local rNode = rightCables[i]
			rNode.wireCore.BackgroundColor3 = rw.color
			rNode.copperTip.BackgroundColor3 = Color3.fromRGB(230, 165, 85)
			rNode.hitBtn:SetAttribute("ColorName", rw.name)
		end

		updateWiringStatusHeader()
	end
	resetWiringBoardFunc = resetWiringBoard
	resetWiringBoard(nil)

	-- Loop RenderStepped memantau posisi mouse & pelepasan klik secara langsung dari hardware
	-- sehingga tarikan kabel TIDAK PERNAH macet meskipun dilepas di atas tombol lain!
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
			local startPt = getCopperTipCenterInWiringFrame(lNode.copperTip)
			local curPt = screenToWiringLocal(lastDragScreenPos)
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

	-- ============================================================================
	-- 7. LAYAR GAME OVER FULL GELAP (TANPA LAYAR MERAH KEDIP BERTULISKAN JUMPSCARE)
	--    Latar gelap penuh, tulisan besar "GAME OVER" di tengah, dan penjelasan penyebab kematian.
	-- ============================================================================
	gameOverFrame = Instance.new("Frame")
	gameOverFrame.Position = UDim2.new(0, 0, 0, -40)
	gameOverFrame.Size = UDim2.new(1, 0, 1, 80)
	gameOverFrame.BackgroundColor3 = Color3.fromRGB(6, 5, 6)
	gameOverFrame.BackgroundTransparency = 0.03
	gameOverFrame.BorderSizePixel = 0
	gameOverFrame.Visible = false
	gameOverFrame.ZIndex = 20
	gameOverFrame.Parent = screenGui

	local gameOverCenterCard = Instance.new("Frame")
	gameOverCenterCard.Position = UDim2.new(0.5, -290, 0.5, -170)
	gameOverCenterCard.Size = UDim2.new(0, 580, 0, 340)
	gameOverCenterCard.BackgroundColor3 = COLOR_PANEL_BG
	gameOverCenterCard.BackgroundTransparency = 0.08
	gameOverCenterCard.BorderSizePixel = 0
	gameOverCenterCard.ZIndex = 21
	gameOverCenterCard.Parent = gameOverFrame
	addCorner(gameOverCenterCard, 8)
	addStroke(gameOverCenterCard, COLOR_BORDER_CRIMSON, 2)

	local goTitle = Instance.new("TextLabel")
	goTitle.Position = UDim2.new(0, 20, 0, 22)
	goTitle.Size = UDim2.new(1, -40, 0, 56)
	goTitle.BackgroundTransparency = 1
	goTitle.Text = "GAME OVER"
	goTitle.TextColor3 = Color3.fromRGB(225, 48, 48)
	goTitle.Font = FONT_HORROR_TITLE
	goTitle.TextSize = 52
	goTitle.TextXAlignment = Enum.TextXAlignment.Center
	goTitle.ZIndex = 22
	goTitle.Parent = gameOverCenterCard

	gameOverSubtitleLabel = Instance.new("TextLabel")
	gameOverSubtitleLabel.Position = UDim2.new(0, 24, 0, 82)
	gameOverSubtitleLabel.Size = UDim2.new(1, -48, 0, 28)
	gameOverSubtitleLabel.BackgroundTransparency = 1
	gameOverSubtitleLabel.Text = "SHIFT GAGAL"
	gameOverSubtitleLabel.TextColor3 = COLOR_TEXT_AMBER
	gameOverSubtitleLabel.Font = FONT_UI_BOLD
	gameOverSubtitleLabel.TextSize = 18
	gameOverSubtitleLabel.TextWrapped = true
	gameOverSubtitleLabel.TextXAlignment = Enum.TextXAlignment.Center
	gameOverSubtitleLabel.ZIndex = 22
	gameOverSubtitleLabel.Parent = gameOverCenterCard

	local goDivider = Instance.new("Frame")
	goDivider.Position = UDim2.new(0.5, -220, 0, 118)
	goDivider.Size = UDim2.new(0, 440, 0, 2)
	goDivider.BackgroundColor3 = COLOR_BORDER_CRIMSON
	goDivider.BorderSizePixel = 0
	goDivider.ZIndex = 22
	goDivider.Parent = gameOverCenterCard

	gameOverBodyLabel = Instance.new("TextLabel")
	gameOverBodyLabel.Position = UDim2.new(0, 32, 0, 132)
	gameOverBodyLabel.Size = UDim2.new(1, -64, 0, 130)
	gameOverBodyLabel.BackgroundTransparency = 1
	gameOverBodyLabel.Text = ""
	gameOverBodyLabel.TextColor3 = COLOR_TEXT_CREAM
	gameOverBodyLabel.Font = FONT_UI_MEDIUM
	gameOverBodyLabel.TextSize = 17
	gameOverBodyLabel.TextWrapped = true
	gameOverBodyLabel.TextXAlignment = Enum.TextXAlignment.Center
	gameOverBodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	gameOverBodyLabel.ZIndex = 22
	gameOverBodyLabel.Parent = gameOverCenterCard

	local retryBtn = makeButton(
		gameOverCenterCard,
		"Ulangi Shift Ini",
		UDim2.new(0.5, -110, 1, -58),
		UDim2.new(0, 220, 0, 42),
		COLOR_BTN_RED,
		17,
		FONT_UI_BOLD
	)
	retryBtn.ZIndex = 22
	retryBtn.Modal = true
	addStroke(retryBtn, COLOR_BORDER_BRASS, 1.5)
	retryBtn.MouseButton1Click:Connect(function()
		AudioController.StopHorrorSounds()
		gameOverFrame.Visible = false
		if sendAction then
			sendAction(RemoteNames.ACTIONS.RETRY_SHIFT, {})
		end
	end)

	-- 8. Ringkasan Selesai Shift (Lobby Antar-Shift)
	resultFrame = Instance.new("Frame")
	resultFrame.Position = UDim2.new(0.5, -260, 0.5, -210)
	resultFrame.Size = UDim2.new(0, 520, 0, 420)
	resultFrame.BackgroundColor3 = COLOR_PANEL_BG
	resultFrame.BorderSizePixel = 0
	resultFrame.Visible = false
	resultFrame.Parent = screenGui
	addCorner(resultFrame, 7)
	addStroke(resultFrame, COLOR_BORDER_BRASS, 2)

	local resultTitle = Instance.new("TextLabel")
	resultTitle.Position = UDim2.new(0, 22, 0, 14)
	resultTitle.Size = UDim2.new(1, -44, 0, 28)
	resultTitle.BackgroundTransparency = 1
	resultTitle.Text = "📋 LAPORAN SELESAI SHIFT"
	resultTitle.TextColor3 = COLOR_TEXT_AMBER
	resultTitle.Font = FONT_HORROR_TITLE
	resultTitle.TextSize = 21
	resultTitle.TextXAlignment = Enum.TextXAlignment.Left
	resultTitle.Parent = resultFrame

	resultBodyLabel = Instance.new("TextLabel")
	resultBodyLabel.Position = UDim2.new(0, 22, 0, 50)
	resultBodyLabel.Size = UDim2.new(1, -44, 1, -112)
	resultBodyLabel.BackgroundTransparency = 1
	resultBodyLabel.Text = ""
	resultBodyLabel.TextColor3 = COLOR_TEXT_CREAM
	resultBodyLabel.Font = FONT_MONO_TECH
	resultBodyLabel.TextSize = 15
	resultBodyLabel.TextWrapped = true
	resultBodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	resultBodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	resultBodyLabel.Parent = resultFrame

	local nextBtn = makeButton(
		resultFrame,
		"Lanjut Shift Berikutnya ▶",
		UDim2.new(0.5, -125, 1, -52),
		UDim2.new(0, 250, 0, 40),
		COLOR_BTN_GREEN,
		16,
		FONT_UI_BOLD
	)
	nextBtn.Modal = true
	addStroke(nextBtn, COLOR_BORDER_BRASS, 1.5)
	nextBtn.MouseButton1Click:Connect(function()
		shopOpen = false
		if sendAction then
			sendAction(RemoteNames.ACTIONS.NEXT_SHIFT, {})
		end
	end)

	-- 9. Popup Konfirmasi Pembelian Robux (Untuk Mesin Kopi & Pentungan 3x Pakai di Pos Satpam)
	robuxConfirmFrame = Instance.new("Frame")
	robuxConfirmFrame.Position = UDim2.new(0.5, -230, 0.5, -135)
	robuxConfirmFrame.Size = UDim2.new(0, 460, 0, 270)
	robuxConfirmFrame.BackgroundColor3 = COLOR_PANEL_BG
	robuxConfirmFrame.BackgroundTransparency = 0.02
	robuxConfirmFrame.BorderSizePixel = 0
	robuxConfirmFrame.Visible = false
	robuxConfirmFrame.ZIndex = 16
	robuxConfirmFrame.Parent = screenGui
	addCorner(robuxConfirmFrame, 8)
	addStroke(robuxConfirmFrame, COLOR_BORDER_BRASS, 2)

	local rcHeader = Instance.new("Frame")
	rcHeader.Size = UDim2.new(1, 0, 0, 44)
	rcHeader.BackgroundColor3 = COLOR_PANEL_INSET
	rcHeader.BorderSizePixel = 0
	rcHeader.ZIndex = 17
	rcHeader.Parent = robuxConfirmFrame
	addCorner(rcHeader, 8)

	local rcTitle = Instance.new("TextLabel")
	rcTitle.Position = UDim2.new(0, 16, 0, 8)
	rcTitle.Size = UDim2.new(1, -32, 0, 28)
	rcTitle.BackgroundTransparency = 1
	rcTitle.Text = "KONFIRMASI PEMBELIAN ROBUX"
	rcTitle.TextColor3 = COLOR_TEXT_AMBER
	rcTitle.Font = FONT_HORROR_TITLE
	rcTitle.TextSize = 19
	rcTitle.TextXAlignment = Enum.TextXAlignment.Center
	rcTitle.ZIndex = 18
	rcTitle.Parent = rcHeader

	robuxConfirmItemLabel = Instance.new("TextLabel")
	robuxConfirmItemLabel.Position = UDim2.new(0, 20, 0, 56)
	robuxConfirmItemLabel.Size = UDim2.new(1, -40, 0, 30)
	robuxConfirmItemLabel.BackgroundTransparency = 1
	robuxConfirmItemLabel.Text = "🏏 Pentungan Taktis Satpam (3x Pakai)"
	robuxConfirmItemLabel.TextColor3 = COLOR_TEXT_CREAM
	robuxConfirmItemLabel.Font = FONT_UI_BOLD
	robuxConfirmItemLabel.TextSize = 18
	robuxConfirmItemLabel.TextWrapped = true
	robuxConfirmItemLabel.TextXAlignment = Enum.TextXAlignment.Center
	robuxConfirmItemLabel.ZIndex = 17
	robuxConfirmItemLabel.Parent = robuxConfirmFrame

	robuxConfirmDescLabel = Instance.new("TextLabel")
	robuxConfirmDescLabel.Position = UDim2.new(0, 24, 0, 92)
	robuxConfirmDescLabel.Size = UDim2.new(1, -48, 0, 104)
	robuxConfirmDescLabel.BackgroundTransparency = 1
	robuxConfirmDescLabel.Text = "Apakah kamu ingin membeli item ini menggunakan Robux?"
	robuxConfirmDescLabel.TextColor3 = COLOR_TEXT_MUTED
	robuxConfirmDescLabel.Font = FONT_UI_MEDIUM
	robuxConfirmDescLabel.TextSize = 15
	robuxConfirmDescLabel.TextWrapped = true
	robuxConfirmDescLabel.TextXAlignment = Enum.TextXAlignment.Center
	robuxConfirmDescLabel.TextYAlignment = Enum.TextYAlignment.Top
	robuxConfirmDescLabel.ZIndex = 17
	robuxConfirmDescLabel.Parent = robuxConfirmFrame

	robuxConfirmBuyBtn = makeButton(
		robuxConfirmFrame,
		"R$ Beli (49 Robux)",
		UDim2.new(0.5, -195, 1, -56),
		UDim2.new(0, 185, 0, 40),
		COLOR_BTN_GREEN,
		16,
		FONT_UI_BOLD
	)
	robuxConfirmBuyBtn.ZIndex = 18
	addStroke(robuxConfirmBuyBtn, COLOR_BORDER_BRASS, 1.5)
	robuxConfirmBuyBtn.MouseButton1Click:Connect(function()
		robuxConfirmFrame.Visible = false
		if sendAction and pendingRobuxItemType ~= "" then
			sendAction(RemoteNames.ACTIONS.BUY_ROBUX_ITEM, {
				itemType = pendingRobuxItemType,
			})
		end
	end)

	local robuxCancelBtn = makeButton(
		robuxConfirmFrame,
		"Batal",
		UDim2.new(0.5, 10, 1, -56),
		UDim2.new(0, 185, 0, 40),
		COLOR_BTN_CLOSE,
		16,
		FONT_UI_BOLD
	)
	robuxCancelBtn.ZIndex = 18
	robuxCancelBtn.Modal = true
	addStroke(robuxCancelBtn, COLOR_BORDER_BRASS, 1.5)
	robuxCancelBtn.MouseButton1Click:Connect(function()
		robuxConfirmFrame.Visible = false
	end)

	-- Ticker 1 detik agar tampilan hitung mundur cooldown item di Hotbar selalu ter-update secara real-time
	task.spawn(function()
		while screenGui and screenGui.Parent do
			task.wait(1.0)
			local st = latestState
			local invShop = if st then st.inventoryShop else nil
			if hotbarFrame and hotbarFrame.Visible and invShop then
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
