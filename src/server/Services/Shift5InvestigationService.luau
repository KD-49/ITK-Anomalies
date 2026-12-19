--!strict
-- Shift5InvestigationService.luau
-- Mengelola alur investigasi akhir Shift 5 secara penuh, rapi, & anti-bug:
-- 1. Memilih 1 gedung (Gedung A atau Gedung B); gedung lain diisolasi penuh.
-- 2. Deteksi motor berdasarkan posisi (Pos Satpam / Gedung A / Gedung B) tanpa klon asal di dalam gedung.
--    Highlight motor Pos Satpam aktif di awal -> mati saat sudah di gedung -> aktif lagi hanya saat bukti 3/3!
-- 3. Tanpa BillboardGui melayang pada barang bukti, kunci, pintu, atau motor (cukup model 3D, Highlight halus, & ProximityPrompt).
-- 4. Pintu ruangan terkunci fisik (A-209 / B-102) yang terkunci rapat dengan gembok emas;
--    Kunci masuk ke Inventori & harus dipegang di tangan untuk membuka pintu dengan animasi ayun!
-- 5. Spawn item (Kunci + 2 bukti terbuka) diacak ke ruangan valid Gedung A/B dengan validasi ruang bebas (dijamin 3/3 ada).
-- 6. Jaminan HANYA 1 Anomali OwO di Workspace, diskalakan proporsional agar muat melewati pintu,
--    dilengkapi audio 3D langkah & dengung horor, serta AI Patrol -> Chase -> Investigate anti-nyangkut.
-- 7. Multiplayer: jika tertangkap saat masih ada teman hidup, cooldown respawn 30 detik; jika semua mati -> Game Over.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local MapWaypoints = require(Shared:WaitForChild("Constants"):WaitForChild("MapWaypoints"))
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local EnvironmentService = require(script.Parent:WaitForChild("EnvironmentService"))
local InventoryShopService = require(script.Parent:WaitForChild("InventoryShopService"))
local InvestigationService = require(script.Parent:WaitForChild("InvestigationService"))
local SanityService = require(script.Parent:WaitForChild("SanityService"))

local Shift5InvestigationService = {}

export type BuildingTarget = "Gedung A" | "Gedung B"

type PropKind = "Key" | "Book" | "Recorder" | "Photo"

type EvidenceSpec = {
	id: string,
	title: string,
	roomHint: string,
	note: string,
	triggerAnchorName: string,
	fallbackPos: Vector3,
	requiresKey: boolean,
	propKind: PropKind,
}

type BuildingBounds = {
	minX: number,
	maxX: number,
	minY: number,
	maxY: number,
	minZ: number,
	maxZ: number,
	barrierZ: number,
}

type BuildingPlan = {
	building: BuildingTarget,
	roomCode: string,
	lockedDoorPrefix: string,
	lockedRoomSkipTokens: { string },
	entrancePos: Vector3,
	entranceLookAt: Vector3,
	motorParkPos: Vector3,
	owoFallbackSpawnPos: Vector3,
	bounds: BuildingBounds,
	keyId: string,
	keyTitle: string,
	keyRoomHint: string,
	keyAnchorName: string,
	keyFallbackPos: Vector3,
	briefingText: string,
	evidences: { EvidenceSpec },
}

type SavedDoorPartState = {
	part: BasePart,
	origTransparency: number,
	origCanCollide: boolean,
}

type UnlockedSpot = {
	roomName: string,
	pos: Vector3,
}

local ALL_SHIFT5_EVIDENCE_IDS: { string } = {
	"S5_GA_CATATAN",
	"S5_GA_REKAMAN",
	"S5_GA_FOTO",
	"S5_GB_CATATAN",
	"S5_GB_REKAMAN",
	"S5_GB_FOTO",
}

local BUILDING_PLANS: { [BuildingTarget]: BuildingPlan } = {
	["Gedung A"] = {
		building = "Gedung A",
		roomCode = "A-209",
		lockedDoorPrefix = "WallTimur_Lt2_Door_2",
		lockedRoomSkipTokens = { "209", "rapat" },
		entrancePos = MapWaypoints.GEDUNG_A_ENTRANCE,
		entranceLookAt = Vector3.new(-945.18, 55.0, 143.32),
		motorParkPos = MapWaypoints.GEDUNG_A_MOTOR_PARK,
		owoFallbackSpawnPos = Vector3.new(-745.0, 56.0, 138.0),
		bounds = {
			minX = -1085,
			maxX = -690,
			minY = 32,
			maxY = 128,
			minZ = 14,
			maxZ = 346,
			barrierZ = 14,
		},
		keyId = "KEY_GA_209",
		keyTitle = "Kunci A-209",
		keyRoomHint = "Ruang Layanan Dokumen (Lt. 1)",
		keyAnchorName = "GA_L1_LayananDokumen",
		keyFallbackPos = Vector3.new(-963.5, 56.2, 132.2),
		briefingText = "Laporan darurat masuk dari Gedung A! Lampu koridor berkedip dan sosok Anomali OwO berkeliaran di dalam gedung. Naik Motor Patroli di samping Pos Satpam, temukan Kunci A-209 & 3 Bukti, lalu segera kembali ke motor!",
		evidences = {
			{
				id = "S5_GA_CATATAN",
				title = "Buku Absensi Malam",
				roomHint = "Ruang Perpustakaan (Lt. 1)",
				note = "Buku Absensi Malam ditemukan: Nama pengunjung yang ditolak di gerbang tercatat masuk gedung pukul 02:14.",
				triggerAnchorName = "GA_L1_Absensi",
				fallbackPos = Vector3.new(-784.8, 56.2, 80.8),
				requiresKey = false,
				propKind = "Book",
			},
			{
				id = "S5_GA_REKAMAN",
				title = "Flashdisk Rekaman CCTV",
				roomHint = "Ruang 101 / Server (Lt. 1)",
				note = "Flashdisk Rekaman CCTV ditemukan: Sosok berseragam satpam tampak berdiri diam di depan Ruang A-209 selama 2 jam.",
				triggerAnchorName = "GA_L1_ServerAnomaly",
				fallbackPos = Vector3.new(-854.8, 56.2, 84.0),
				requiresKey = false,
				propKind = "Recorder",
			},
			{
				id = "S5_GA_FOTO",
				title = "Foto Polaroid Insiden",
				roomHint = "Ruang Rapat A-209 (Lt. 2 - Terkunci)",
				note = "Foto Polaroid di Ruang A-209 ditemukan: Foto petugas satpam shift sebelumnya dengan wajah tercoret tinta hitam.",
				triggerAnchorName = "GA_L2_Rapat209",
				fallbackPos = Vector3.new(-951.5, 75.2, 131.3),
				requiresKey = true,
				propKind = "Photo",
			},
		},
	},
	["Gedung B"] = {
		building = "Gedung B",
		roomCode = "B-102",
		lockedDoorPrefix = "KoridorWallBJ_1_2_Door_2",
		lockedRoomSkipTokens = { "102", "b.102" },
		entrancePos = MapWaypoints.GEDUNG_B_ENTRANCE,
		entranceLookAt = Vector3.new(-1027.0, 39.5, -125.0),
		motorParkPos = MapWaypoints.GEDUNG_B_MOTOR_PARK,
		owoFallbackSpawnPos = Vector3.new(-1010.0, 40.5, -135.0),
		bounds = {
			minX = -1180,
			maxX = -845,
			minY = 18,
			maxY = 115,
			minZ = -296,
			maxZ = 18,
			barrierZ = 18,
		},
		keyId = "KEY_GB_102",
		keyTitle = "Kunci B-102",
		keyRoomHint = "Lounge Terbuka (Lt. 2)",
		keyAnchorName = "GB_L2_AulaEntry",
		keyFallbackPos = Vector3.new(-917.4, 59.9, -110.8),
		briefingText = "Laporan darurat masuk dari Gedung B! Terdengar suara langkah cepat Anomali OwO di sekitar Atrium & Lab B-102. Naik Motor Patroli di samping Pos Satpam, temukan Kunci B-102 & 3 Bukti, lalu segera kembali ke motor!",
		evidences = {
			{
				id = "S5_GB_CATATAN",
				title = "Notulensi Rapat Malam",
				roomHint = "Ruang B-102 Lab Komp (Lt. 1 - Terkunci)",
				note = "Notulensi Rapat di Ruang B-102 ditemukan: Kolom tanda tangan terakhir berisi tulisan merah 'JANGAN BUKA GERBANG'.",
				triggerAnchorName = "GB_L1_LogB102",
				fallbackPos = Vector3.new(-1013.9, 40.9, -66.2),
				requiresKey = true,
				propKind = "Book",
			},
			{
				id = "S5_GB_REKAMAN",
				title = "Rekaman Suara HP",
				roomHint = "Jembatan Tengah Atrium (Lt. 2)",
				note = "Rekaman Suara HP ditemukan: Terdengar suara meniru petugas satpam memanggil dari jembatan atrium Gedung B.",
				triggerAnchorName = "GB_L2_AtriumAnomaly",
				fallbackPos = Vector3.new(-1046.2, 59.9, -125.6),
				requiresKey = false,
				propKind = "Recorder",
			},
			{
				id = "S5_GB_FOTO",
				title = "Foto Kegiatan Lama",
				roomHint = "Sekretariat Himpunan (Lantai Bawah)",
				note = "Foto Kegiatan Lama ditemukan: Di latar belakang foto terlihat siluet tinggi bermata kosong di selasar himpunan.",
				triggerAnchorName = "GB_LB_SekreHimpunan",
				fallbackPos = Vector3.new(-1038.0, 25.9, -192.6),
				requiresKey = false,
				propKind = "Photo",
			},
		},
	},
}

local cutsceneEvent: RemoteEvent? = nil
local onBroadcastState: (() -> ())? = nil
local onInvestigationFinished: ((string, number) -> ())? = nil
local onPlayerCaughtByOwO: ((string) -> ())? = nil

local isActive = false
local isInBuilding = false
local sessionToken = 0
local activePlan: BuildingPlan? = nil
local hasKey = false
local keyHolderPlayer: Player? = nil
local activeKeySpawnPos: Vector3? = nil
local activeBuildingSpawnPos: Vector3? = nil
local activeKeyRoomHint = ""
local activeEvidenceRoomHints: { [string]: string } = {}
local unlockedRoomOpened = false
local collectedMap: { [string]: boolean } = {}
local collectedCount = 0
local latestNote = ""
local journalEntries: { string } = {}

local runtimeFolder: Folder? = nil
local externalMotorAttachments: { Instance } = {}
local hiddenOriginalDoorParts: { SavedDoorPartState } = {}
local activeReturnMotorHighlight: Highlight? = nil
local flickerThread: thread? = nil
local currentlyDisabledLights: { Light } = {}

-- OwO Template Cache & Chase State
local owoTemplatesCached = false
local owoTemplateFolder: Folder? = nil
local owoTemplates: { [BuildingTarget]: Model? } = {
	["Gedung A"] = nil,
	["Gedung B"] = nil,
}
local owoOriginalSpawnPos: { [BuildingTarget]: Vector3? } = {
	["Gedung A"] = nil,
	["Gedung B"] = nil,
}
local activeOwOChaseConn: RBXScriptConnection? = nil
local activeOwOPathThread: thread? = nil
local activeOwOModel: Model? = nil

-- Status kematian & cooldown respawn 30 detik per-pemain selama pengejaran Shift 5
local deadPlayersRespawnAt: { [Player]: number } = {}
local deadPlayerRespawnThreads: { [Player]: thread } = {}
local owoAllDeadTriggered = false

local function fireSfx(kind: string, targetPlayer: Player?)
	if not cutsceneEvent then
		return
	end
	if targetPlayer and targetPlayer.Parent then
		cutsceneEvent:FireClient(targetPlayer, RemoteNames.CUTSCENE.SHIFT5_SFX, { kind = kind })
	else
		cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_SFX, { kind = kind })
	end
end

local function isPlayerDeadInShift5(player: Player): boolean
	local t = deadPlayersRespawnAt[player]
	return t ~= nil and t > os.clock()
end

local function countAlivePlayersInShift5(): number
	local alive = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if not isPlayerDeadInShift5(plr) then
			alive += 1
		end
	end
	return alive
end

local function restorePlayerFromShift5Death(player: Player, teleportPos: Vector3?, lookAtPos: Vector3?)
	deadPlayersRespawnAt[player] = nil
	local th = deadPlayerRespawnThreads[player]
	deadPlayerRespawnThreads[player] = nil
	if th and th ~= coroutine.running() then
		pcall(task.cancel, th)
	end
	local char = player.Character
	if char then
		local hrp = char:FindFirstChild("HumanoidRootPart")
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hrp and hrp:IsA("BasePart") then
			hrp.Anchored = false
			hrp.AssemblyLinearVelocity = Vector3.zero
			if teleportPos then
				local targetCf = if lookAtPos
					then CFrame.lookAt(teleportPos, Vector3.new(lookAtPos.X, teleportPos.Y, lookAtPos.Z))
					else CFrame.new(teleportPos)
				hrp.CFrame = targetCf
			end
		end
		if hum then
			hum.PlatformStand = false
			hum.WalkSpeed = (GameConfig.SHIFT5_OWO and GameConfig.SHIFT5_OWO.PLAYER_WALK_SPEED) or 16
			hum.JumpPower = 50
		end
	end
end

local function clearAllShift5DeadStates()
	for plr, th in pairs(deadPlayerRespawnThreads) do
		deadPlayerRespawnThreads[plr] = nil
		if th and th ~= coroutine.running() then
			pcall(task.cancel, th)
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if deadPlayersRespawnAt[plr] ~= nil then
			restorePlayerFromShift5Death(plr, nil, nil)
		end
	end
	table.clear(deadPlayersRespawnAt)
	table.clear(deadPlayerRespawnThreads)
	owoAllDeadTriggered = false
end

function Shift5InvestigationService.GetPlayerRespawnRemaining(player: Player): number
	local t = deadPlayersRespawnAt[player]
	if not t then
		return 0
	end
	return math.max(0, math.ceil(t - os.clock()))
end

local function isPositionInsideBounds(pos: Vector3, b: BuildingBounds): boolean
	return pos.X >= b.minX
		and pos.X <= b.maxX
		and pos.Y >= b.minY
		and pos.Y <= b.maxY
		and pos.Z >= b.minZ
		and pos.Z <= b.maxZ
end

local function clampPositionToBounds(pos: Vector3, b: BuildingBounds): Vector3
	return Vector3.new(
		math.clamp(pos.X, b.minX + 2, b.maxX - 2),
		math.clamp(pos.Y, b.minY + 1, b.maxY - 2),
		math.clamp(pos.Z, b.minZ + 2, b.maxZ - 2)
	)
end

local function getModelWorldPos(m: Model): Vector3?
	local hrp = m:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	if m.PrimaryPart then
		return m.PrimaryPart.Position
	end
	local ok, cf = pcall(function()
		return m:GetPivot()
	end)
	if ok and cf then
		return cf.Position
	end
	return nil
end

local function isPlayerCharacterOrVisitor(model: Model): boolean
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character == model then
			return true
		end
	end
	local av = Workspace:FindFirstChild("ActiveVisitors")
	if av and model:IsDescendantOf(av) then
		return true
	end
	return false
end

local function isOwOModelCandidate(inst: Instance): boolean
	if not inst:IsA("Model") then
		return false
	end
	if isPlayerCharacterOrVisitor(inst) then
		return false
	end
	local low = string.lower(inst.Name)
	local nameHit = string.find(low, "owo", 1, true) ~= nil
		or string.find(low, "wowo", 1, true) ~= nil
		or string.find(low, "prabowo", 1, true) ~= nil
	if not nameHit then
		return false
	end
	return inst:FindFirstChild("HumanoidRootPart") ~= nil
		or inst:FindFirstChildOfClass("Humanoid") ~= nil
		or inst:FindFirstChild("Head") ~= nil
end

local function ensureOwOTemplateFolder(): Folder
	if owoTemplateFolder and owoTemplateFolder.Parent then
		return owoTemplateFolder
	end
	local existingStore = ServerStorage:FindFirstChild("_ITK_OwOTemplates")
	if existingStore and existingStore:IsA("Folder") then
		owoTemplateFolder = existingStore
		return existingStore
	end
	if existingStore then
		existingStore:Destroy()
	end
	local nf = Instance.new("Folder")
	nf.Name = "_ITK_OwOTemplates"
	nf.Parent = ServerStorage
	owoTemplateFolder = nf
	return nf
end

-- Jaminan HANYA 1 Anomali OwO di Workspace (semua model OwO sisa dipindah ke ServerStorage atau dihapus)
local function purgeStrayOwOsFromWorkspace()
	local storeFolder = ensureOwOTemplateFolder()
	local toHandle: { Model } = {}
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("Model") and desc ~= activeOwOModel and isOwOModelCandidate(desc) then
			if not activeOwOModel or not desc:IsDescendantOf(activeOwOModel) then
				table.insert(toHandle, desc)
			end
		end
	end
	for _, m in ipairs(toHandle) do
		local pos = getModelWorldPos(m)
		local target: BuildingTarget? = nil
		if pos then
			if isPositionInsideBounds(pos, BUILDING_PLANS["Gedung A"].bounds) then
				target = "Gedung A"
			elseif isPositionInsideBounds(pos, BUILDING_PLANS["Gedung B"].bounds) then
				target = "Gedung B"
			end
		end
		if target and owoTemplates[target] == nil then
			if pos then
				owoOriginalSpawnPos[target] = pos
			end
			m.Parent = storeFolder
			owoTemplates[target] = m
		else
			m:Destroy()
		end
	end
end

local function ensureOwOTemplatesCached()
	if owoTemplatesCached then
		purgeStrayOwOsFromWorkspace()
		return
	end
	owoTemplatesCached = true
	local storeFolder = ensureOwOTemplateFolder()

	local foundModels: { Model } = {}
	local function scanForOwO(root: Instance)
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("Model") and not desc:IsDescendantOf(storeFolder) and isOwOModelCandidate(desc) then
				table.insert(foundModels, desc)
			end
		end
	end

	scanForOwO(Workspace)
	scanForOwO(ReplicatedStorage)
	scanForOwO(ServerStorage)

	local gedungAModel = EnvironmentService.FindBuildingModel("Gedung A")
	local gedungBModel = EnvironmentService.FindBuildingModel("Gedung B")

	local unassigned: { Model } = {}
	for _, m in ipairs(foundModels) do
		local low = string.lower(m.Name)
		local pos = getModelWorldPos(m)
		local target: BuildingTarget? = nil

		if
			string.find(low, "a_owo", 1, true)
			or string.find(low, "owo_a", 1, true)
			or string.find(low, "owoa", 1, true)
			or (gedungAModel ~= nil and m:IsDescendantOf(gedungAModel))
			or (pos ~= nil and isPositionInsideBounds(pos, BUILDING_PLANS["Gedung A"].bounds))
		then
			target = "Gedung A"
		elseif
			string.find(low, "b_owo", 1, true)
			or string.find(low, "owo_b", 1, true)
			or string.find(low, "owob", 1, true)
			or (gedungBModel ~= nil and m:IsDescendantOf(gedungBModel))
			or (pos ~= nil and isPositionInsideBounds(pos, BUILDING_PLANS["Gedung B"].bounds))
		then
			target = "Gedung B"
		end

		if target and owoTemplates[target] == nil then
			if pos and isPositionInsideBounds(pos, BUILDING_PLANS[target].bounds) then
				owoOriginalSpawnPos[target] = pos
			end
			m.Parent = storeFolder
			owoTemplates[target] = m
		else
			table.insert(unassigned, m)
		end
	end

	for _, m in ipairs(unassigned) do
		local pos = getModelWorldPos(m)
		if owoTemplates["Gedung A"] == nil then
			if pos and isPositionInsideBounds(pos, BUILDING_PLANS["Gedung A"].bounds) then
				owoOriginalSpawnPos["Gedung A"] = pos
			end
			m.Parent = storeFolder
			owoTemplates["Gedung A"] = m
		elseif owoTemplates["Gedung B"] == nil then
			if pos and isPositionInsideBounds(pos, BUILDING_PLANS["Gedung B"].bounds) then
				owoOriginalSpawnPos["Gedung B"] = pos
			end
			m.Parent = storeFolder
			owoTemplates["Gedung B"] = m
		else
			m:Destroy()
		end
	end

	if owoTemplates["Gedung A"] ~= nil and owoTemplates["Gedung B"] == nil then
		local cloneB = (owoTemplates["Gedung A"] :: Model):Clone()
		cloneB.Name = "B_OwO"
		cloneB.Parent = storeFolder
		owoTemplates["Gedung B"] = cloneB
	elseif owoTemplates["Gedung B"] ~= nil and owoTemplates["Gedung A"] == nil then
		local cloneA = (owoTemplates["Gedung B"] :: Model):Clone()
		cloneA.Name = "A_OwO"
		cloneA.Parent = storeFolder
		owoTemplates["Gedung A"] = cloneA
	end

	purgeStrayOwOsFromWorkspace()
end

local function buildFallbackOwOModel(name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = false
	hrp.Parent = m

	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.Color = Color3.fromRGB(30, 30, 35)
	torso.CanCollide = false
	torso.Parent = m

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.5, 1.5, 1.5)
	head.Color = Color3.fromRGB(235, 200, 170)
	head.CanCollide = false
	head.Parent = m

	local w1 = Instance.new("Weld")
	w1.Part0 = hrp
	w1.Part1 = torso
	w1.Parent = hrp

	local w2 = Instance.new("Weld")
	w2.Part0 = torso
	w2.Part1 = head
	w2.C0 = CFrame.new(0, 1.7, 0)
	w2.Parent = torso

	m.PrimaryPart = hrp
	return m
end

local function stopOwOChase()
	if activeOwOChaseConn then
		activeOwOChaseConn:Disconnect()
		activeOwOChaseConn = nil
	end
	if activeOwOPathThread then
		local t = activeOwOPathThread
		activeOwOPathThread = nil
		if t ~= coroutine.running() then
			pcall(task.cancel, t)
		end
	end
	if activeOwOModel and activeOwOModel.Parent then
		activeOwOModel:Destroy()
	end
	activeOwOModel = nil
end

local function pushJournalEntry(entryText: string)
	for _, existing in ipairs(journalEntries) do
		if existing == entryText then
			return
		end
	end
	table.insert(journalEntries, entryText)
end

local function buildHudPayload(openReportModal: boolean?): { [string]: any }
	local plan = activePlan
	if not isActive or not plan then
		return { active = false }
	end
	local evidenceItems: { { title: string, collected: boolean, requiresKey: boolean } } = {}
	for _, ev in ipairs(plan.evidences) do
		table.insert(evidenceItems, {
			title = ev.title,
			collected = collectedMap[ev.id] == true,
			requiresKey = ev.requiresKey,
		})
	end
	return {
		active = true,
		openReportModal = openReportModal == true,
		inBuilding = isInBuilding,
		building = plan.building,
		roomCode = plan.roomCode,
		keyTitle = plan.keyTitle,
		keyRoomHint = if activeKeyRoomHint ~= "" then activeKeyRoomHint else plan.keyRoomHint,
		hasKey = hasKey,
		unlockedRoomOpened = unlockedRoomOpened,
		collectedCount = collectedCount,
		totalEvidence = #plan.evidences,
		evidenceItems = evidenceItems,
		canReturnToMotor = collectedCount >= #plan.evidences,
		latestNote = latestNote,
		journalEntries = journalEntries,
	}
end

local function sendHudUpdate(openReportModal: boolean?)
	if not cutsceneEvent then
		return
	end
	cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_HUD_UPDATE, buildHudPayload(openReportModal))
end

local function restoreFlickeredLights()
	for i = #currentlyDisabledLights, 1, -1 do
		local light = currentlyDisabledLights[i]
		currentlyDisabledLights[i] = nil
		if light and light.Parent then
			light.Enabled = true
		end
	end
end

local function stopFlickerLoop()
	local t = flickerThread
	flickerThread = nil
	if t and t ~= coroutine.running() then
		pcall(task.cancel, t)
	end
	restoreFlickeredLights()
end

local function restoreHiddenDoorParts()
	for i = #hiddenOriginalDoorParts, 1, -1 do
		local saved = hiddenOriginalDoorParts[i]
		hiddenOriginalDoorParts[i] = nil
		if saved.part and saved.part.Parent then
			saved.part.Transparency = saved.origTransparency
			saved.part.CanCollide = saved.origCanCollide
		end
	end
end

local function clearExternalMotorAttachments()
	for i = #externalMotorAttachments, 1, -1 do
		local inst = externalMotorAttachments[i]
		externalMotorAttachments[i] = nil
		if inst and inst.Parent then
			inst:Destroy()
		end
	end
end

local function stripMotorDecorations(motorModel: Model)
	for _, desc in ipairs(motorModel:GetDescendants()) do
		if desc.Name == "Shift5MotorPrompt" or desc.Name == "Shift5MotorBillboard" or desc.Name == "Shift5MotorHighlight" then
			desc:Destroy()
		end
	end
end

local function clearRuntimeObjects()
	activeReturnMotorHighlight = nil
	restoreHiddenDoorParts()
	clearExternalMotorAttachments()
	if runtimeFolder and runtimeFolder.Parent then
		runtimeFolder:Destroy()
	end
	runtimeFolder = nil
end

local function buildIgnoreParams(extraIgnores: { Instance }?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = {}
	if extraIgnores then
		for _, inst in ipairs(extraIgnores) do
			table.insert(excludes, inst)
		end
	end
	if runtimeFolder then
		table.insert(excludes, runtimeFolder)
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excludes, plr.Character)
		end
	end
	local av = Workspace:FindFirstChild("ActiveVisitors")
	if av then
		table.insert(excludes, av)
	end
	params.FilterDescendantsInstances = excludes
	params.IgnoreWater = true
	return params
end

-- Raycast permukaan padat (melewati part trigger/plang/non-colliding)
local function raycastSurfaceY(origin: Vector3, ignoreInstances: { Instance }): number
	local excludes: { Instance } = {}
	for _, inst in ipairs(ignoreInstances) do
		table.insert(excludes, inst)
	end
	local curOrigin = origin + Vector3.new(0, 2.5, 0)
	local remaining = 16.0
	for _ = 1, 5 do
		local params = buildIgnoreParams(excludes)
		local hit = Workspace:Raycast(curOrigin, Vector3.new(0, -remaining, 0), params)
		if not hit then
			break
		end
		local inst = hit.Instance
		local nm = inst.Name
		local isTriggerLike = (string.sub(nm, 1, 3) == "GA_" or string.sub(nm, 1, 3) == "GB_" or string.sub(nm, 1, 6) == "Plang_" or not inst.CanCollide)
		if isTriggerLike then
			table.insert(excludes, inst)
			local stepDown = math.max(0.1, (curOrigin.Y - hit.Position.Y) + 0.05)
			curOrigin = Vector3.new(origin.X, hit.Position.Y - 0.05, origin.Z)
			remaining = math.max(0.2, remaining - stepDown)
		else
			return hit.Position.Y
		end
	end
	return origin.Y
end

local function isSpotFreeOfFurniture(surfacePos: Vector3, extraIgnores: { Instance }): boolean
	local ov = OverlapParams.new()
	ov.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = {}
	for _, inst in ipairs(extraIgnores) do
		table.insert(excludes, inst)
	end
	if runtimeFolder then
		table.insert(excludes, runtimeFolder)
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excludes, plr.Character)
		end
	end
	ov.FilterDescendantsInstances = excludes
	local boxCf = CFrame.new(surfacePos.X, surfacePos.Y + 1.35, surfacePos.Z)
	local hits = Workspace:GetPartBoundsInBox(boxCf, Vector3.new(2.2, 2.0, 2.2), ov)
	for _, part in ipairs(hits) do
		if part.CanCollide and part.Transparency < 0.95 then
			local nm = part.Name
			if string.sub(nm, 1, 3) ~= "GA_" and string.sub(nm, 1, 3) ~= "GB_" and string.sub(nm, 1, 6) ~= "Plang_" then
				return false
			end
		end
	end
	return true
end

-- Mencari titik lantai/meja yang benar-benar kosong agar barang tidak pernah tenggelam/tersembunyi di dalam rak/tembok
local function findClearFloorSpot(rawPos: Vector3, extraIgnores: { Instance }): Vector3
	local baseY = raycastSurfaceY(rawPos, extraIgnores)
	local baseSpot = Vector3.new(rawPos.X, baseY + 0.08, rawPos.Z)
	if isSpotFreeOfFurniture(baseSpot, extraIgnores) then
		return baseSpot
	end

	local offsets = {
		Vector3.new(3.0, 0, 0),
		Vector3.new(-3.0, 0, 0),
		Vector3.new(0, 0, 3.0),
		Vector3.new(0, 0, -3.0),
		Vector3.new(4.8, 0, 2.0),
		Vector3.new(-4.8, 0, 2.0),
		Vector3.new(2.0, 0, -4.8),
		Vector3.new(-2.0, 0, 4.8),
	}
	for _, off in ipairs(offsets) do
		local cand = rawPos + off
		local cy = raycastSurfaceY(cand, extraIgnores)
		if math.abs(cy - baseY) <= 3.5 then
			local spot = Vector3.new(cand.X, cy + 0.08, cand.Z)
			if isSpotFreeOfFurniture(spot, extraIgnores) then
				return spot
			end
		end
	end
	return baseSpot
end

local function resolveObjectivePosition(
	buildingModel: Instance?,
	triggerAnchorName: string,
	fallbackPos: Vector3
): Vector3
	local rawPos = fallbackPos
	local ignoreList: { Instance } = {}
	if buildingModel and triggerAnchorName ~= "" then
		local anchor = buildingModel:FindFirstChild(triggerAnchorName, true)
		if anchor and anchor:IsA("BasePart") then
			rawPos = anchor.Position
			table.insert(ignoreList, anchor)
		end
	end
	return findClearFloorSpot(rawPos, ignoreList)
end

-- =========================================================================
-- DETEKSI MOTOR BERDASARKAN POSISI (Pos Satpam / Gedung A / Gedung B)
-- =========================================================================
type LocatedMotors = {
	posMotor: Model?,
	gedungA: Model?,
	gedungB: Model?,
}

local function findMotorsByLocation(): LocatedMotors
	local result: LocatedMotors = {
		posMotor = nil,
		gedungA = nil,
		gedungB = nil,
	}
	local bestPosDist = math.huge
	local bestADist = math.huge
	local bestBDist = math.huge

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("Model") and (not runtimeFolder or not desc:IsDescendantOf(runtimeFolder)) then
			local low = string.lower(desc.Name)
			if
				string.find(low, "motor", 1, true)
				and not string.find(low, "parkir", 1, true)
				and not string.find(low, "marka", 1, true)
				and not string.find(low, "talud", 1, true)
				and not string.find(low, "atap", 1, true)
				and not string.find(low, "tiang", 1, true)
				and not string.find(low, "lantai", 1, true)
				and desc.Name ~= "MotorPatroliGedung"
				and desc.Name ~= "MotorPatroliFallback"
			then
				if desc:FindFirstChildWhichIsA("BasePart", true) then
					local pos = getModelWorldPos(desc)
					if pos then
						if pos.X > -400 then
							local d = (pos - MapWaypoints.MOTOR_PATROLI_POS_FALLBACK).Magnitude
							if d < bestPosDist then
								bestPosDist = d
								result.posMotor = desc
							end
						elseif pos.Z >= 14 then
							local d = (pos - MapWaypoints.GEDUNG_A_ENTRANCE).Magnitude
							if d < bestADist then
								bestADist = d
								result.gedungA = desc
							end
						else
							local d = (pos - MapWaypoints.GEDUNG_B_ENTRANCE).Magnitude
							if d < bestBDist then
								bestBDist = d
								result.gedungB = desc
							end
						end
					end
				end
			end
		end
	end

	return result
end

local function buildFallbackMotorcycleModel(parent: Instance, targetPos: Vector3): Model
	local m = Instance.new("Model")
	m.Name = "MotorPatroliFallback"

	local function makePart(name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = true
		p.Parent = m
		return p
	end

	local baseY = raycastSurfaceY(targetPos, {})
	local rootCf = CFrame.new(targetPos.X, baseY + 1.4, targetPos.Z)
	local body = makePart("Body", Vector3.new(1.1, 1.1, 3.8), rootCf, Color3.fromRGB(32, 38, 46), nil)
	makePart("Seat", Vector3.new(1.0, 0.35, 1.9), rootCf * CFrame.new(0, 0.65, 0.35), Color3.fromRGB(22, 22, 24), nil)
	makePart("FrontWheel", Vector3.new(0.5, 1.7, 1.7), rootCf * CFrame.new(0, -0.55, -1.55) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(18, 18, 20), Enum.PartType.Cylinder)
	makePart("RearWheel", Vector3.new(0.55, 1.7, 1.7), rootCf * CFrame.new(0, -0.55, 1.5) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(18, 18, 20), Enum.PartType.Cylinder)
	makePart("Handlebar", Vector3.new(2.2, 0.2, 0.2), rootCf * CFrame.new(0, 1.25, -1.15), Color3.fromRGB(180, 188, 196), nil)
	local lamp = makePart("Headlight", Vector3.new(0.55, 0.4, 0.2), rootCf * CFrame.new(0, 1.05, -1.45), Color3.fromRGB(255, 232, 145), nil)
	lamp.Material = Enum.Material.Neon

	m.PrimaryPart = body
	m.Parent = parent
	return m
end

-- TANPA BillboardGui melayang! Hanya Highlight (bisa di-toggle on/off) & ProximityPrompt bersih.
local function attachMotorMarkersAndPrompt(
	motorModel: Model,
	actionText: string,
	objectText: string,
	highlightEnabled: boolean,
	trackAsExternal: boolean
): (ProximityPrompt, Highlight)
	stripMotorDecorations(motorModel)
	local attachPart = motorModel.PrimaryPart or motorModel:FindFirstChildWhichIsA("BasePart", true)
	if not attachPart then
		local dummy = Instance.new("Part")
		dummy.Name = "MotorPromptAnchor"
		dummy.Size = Vector3.new(1, 1, 1)
		dummy.Transparency = 1
		dummy.Anchored = true
		dummy.CanCollide = false
		dummy.CFrame = motorModel:GetPivot()
		dummy.Parent = motorModel
		attachPart = dummy
		if trackAsExternal then
			table.insert(externalMotorAttachments, dummy)
		end
	end

	local resolvedAttach = attachPart :: BasePart
	local hl = Instance.new("Highlight")
	hl.Name = "Shift5MotorHighlight"
	hl.FillColor = Color3.fromRGB(251, 176, 59)
	hl.OutlineColor = Color3.fromRGB(255, 235, 140)
	hl.FillTransparency = 0.72
	hl.OutlineTransparency = 0.08
	hl.Enabled = highlightEnabled
	hl.Adornee = motorModel
	hl.Parent = motorModel

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Shift5MotorPrompt"
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = resolvedAttach

	if trackAsExternal then
		table.insert(externalMotorAttachments, hl)
		table.insert(externalMotorAttachments, prompt)
	end

	return prompt, hl
end

-- Dinding pembatas transparan agar pemain & Anomali OwO tidak bisa keluar menuju gedung lainnya
local function spawnBuildingIsolationBarrier(folder: Folder, plan: BuildingPlan)
	local b = plan.bounds
	local wall = Instance.new("Part")
	wall.Name = "Shift5BuildingDividerWall"
	wall.Size = Vector3.new(600, 160, 4)
	wall.Position = Vector3.new((b.minX + b.maxX) * 0.5, (b.minY + b.maxY) * 0.5, b.barrierZ)
	wall.Anchored = true
	wall.CanCollide = true
	wall.Transparency = 1
	wall.Parent = folder
end

-- Prop 3D barang bukti / kunci TANPA tulisan melayang (BillboardGui dihapus bersih!)
local function createInvestigationProp(
	parent: Instance,
	name: string,
	surfacePos: Vector3,
	propKind: PropKind,
	actionText: string,
	objectText: string
): (Model, ProximityPrompt)
	local model = Instance.new("Model")
	model.Name = name

	local function addPart(pName: string, size: Vector3, offset: CFrame, color: Color3, mat: Enum.Material?, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = pName
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = CFrame.new(surfacePos) * offset
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide = false
		p.Parent = model
		return p
	end

	local pad = addPart("PadBase", Vector3.new(2.0, 0.12, 1.6), CFrame.new(0, 0.06, 0), Color3.fromRGB(36, 44, 54), Enum.Material.WoodPlanks, nil)
	local accentColor = Color3.fromRGB(229, 185, 82)

	if propKind == "Key" then
		accentColor = Color3.fromRGB(245, 196, 66)
		addPart("KeyRing", Vector3.new(0.16, 0.60, 0.60), CFrame.new(-0.46, 0.28, 0) * CFrame.Angles(0, 0, math.rad(90)), accentColor, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("KeyShaft", Vector3.new(1.05, 0.14, 0.16), CFrame.new(0.20, 0.28, 0), accentColor, Enum.Material.Metal, nil)
		addPart("KeyTooth1", Vector3.new(0.16, 0.14, 0.30), CFrame.new(0.46, 0.28, 0.18), accentColor, Enum.Material.Metal, nil)
		addPart("KeyTooth2", Vector3.new(0.16, 0.14, 0.24), CFrame.new(0.66, 0.28, 0.15), accentColor, Enum.Material.Metal, nil)
	elseif propKind == "Book" then
		accentColor = Color3.fromRGB(95, 195, 235)
		addPart("BookCover", Vector3.new(1.35, 0.22, 1.05), CFrame.new(0, 0.23, 0) * CFrame.Angles(0, math.rad(12), 0), Color3.fromRGB(128, 36, 36), Enum.Material.Fabric, nil)
		addPart("BookPages", Vector3.new(1.24, 0.16, 0.96), CFrame.new(0.03, 0.23, 0) * CFrame.Angles(0, math.rad(12), 0), Color3.fromRGB(240, 234, 216), Enum.Material.SmoothPlastic, nil)
		addPart("BookLabel", Vector3.new(0.7, 0.04, 0.36), CFrame.new(0, 0.35, 0) * CFrame.Angles(0, math.rad(12), 0), Color3.fromRGB(244, 236, 214), Enum.Material.SmoothPlastic, nil)
	elseif propKind == "Recorder" then
		accentColor = Color3.fromRGB(95, 195, 235)
		addPart("DeviceBody", Vector3.new(0.72, 0.18, 1.15), CFrame.new(0, 0.21, 0) * CFrame.Angles(0, math.rad(-15), 0), Color3.fromRGB(28, 32, 38), Enum.Material.Metal, nil)
		addPart("DeviceScreen", Vector3.new(0.48, 0.05, 0.44), CFrame.new(-0.03, 0.30, -0.14) * CFrame.Angles(0, math.rad(-15), 0), Color3.fromRGB(82, 168, 210), Enum.Material.Neon, nil)
		addPart("RecLed", Vector3.new(0.12, 0.08, 0.12), CFrame.new(0.16, 0.31, 0.32), Color3.fromRGB(235, 45, 45), Enum.Material.Neon, nil)
	else
		accentColor = Color3.fromRGB(95, 195, 235)
		addPart("PolaroidFrame", Vector3.new(1.1, 0.08, 1.28), CFrame.new(0, 0.17, 0) * CFrame.Angles(0, math.rad(18), 0), Color3.fromRGB(245, 243, 236), Enum.Material.SmoothPlastic, nil)
		addPart("PolaroidImage", Vector3.new(0.88, 0.09, 0.88), CFrame.new(-0.02, 0.18, -0.10) * CFrame.Angles(0, math.rad(18), 0), Color3.fromRGB(26, 30, 36), Enum.Material.SmoothPlastic, nil)
	end

	model.PrimaryPart = pad
	model.Parent = parent

	-- Highlight halus saja (tanpa BillboardGui teks melayang)
	local hl = Instance.new("Highlight")
	hl.Name = "PropHighlight"
	hl.FillColor = accentColor
	hl.OutlineColor = Color3.fromRGB(255, 248, 215)
	hl.FillTransparency = 0.80
	hl.OutlineTransparency = 0.20
	hl.Adornee = model
	hl.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.35
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad

	return model, prompt
end

-- =========================================================================
-- DISCOVERY RUANGAN RANDOM DI GEDUNG A / GEDUNG B
-- =========================================================================
local function prettyRoomName(rawSignName: string): string
	local nm = string.gsub(rawSignName, "^Plang_", "")
	return nm
end

local function buildRandomUnlockedSpotPool(buildingModel: Instance?, plan: BuildingPlan): { UnlockedSpot }
	local pool: { UnlockedSpot } = {}

	local function tryAddSpot(roomName: string, rawPos: Vector3, extraIgnores: { Instance }?)
		if not isPositionInsideBounds(rawPos, plan.bounds) then
			return
		end
		local spot = findClearFloorSpot(rawPos, extraIgnores or {})
		if not isPositionInsideBounds(spot, plan.bounds) then
			return
		end
		for _, existing in ipairs(pool) do
			if (existing.pos - spot).Magnitude < 14 then
				return
			end
		end
		table.insert(pool, { roomName = roomName, pos = spot })
	end

	-- 1. Masukkan anchor terbuka terverifikasi terlebih dahulu sebagai jaminan
	if buildingModel then
		local keyAnchor = buildingModel:FindFirstChild(plan.keyAnchorName, true)
		if keyAnchor and keyAnchor:IsA("BasePart") then
			tryAddSpot(plan.keyRoomHint, keyAnchor.Position, { keyAnchor })
		else
			tryAddSpot(plan.keyRoomHint, plan.keyFallbackPos, {})
		end
		for _, ev in ipairs(plan.evidences) do
			if not ev.requiresKey then
				local anc = buildingModel:FindFirstChild(ev.triggerAnchorName, true)
				if anc and anc:IsA("BasePart") then
					tryAddSpot(ev.roomHint, anc.Position, { anc })
				else
					tryAddSpot(ev.roomHint, ev.fallbackPos, {})
				end
			end
		end
	end

	-- 2. Scan seluruh ruangan Lt. 1 & Lt. 2 dari Plang_* dan pintu terdekatnya (lewati WC, Pintu Belakang, & ruangan terkunci!)
	if buildingModel then
		local jambLs: { [string]: BasePart } = {}
		local jambRs: { [string]: BasePart } = {}
		local leaves: { [string]: BasePart } = {}
		local plangs: { BasePart } = {}

		for _, desc in ipairs(buildingModel:GetDescendants()) do
			if desc:IsA("BasePart") then
				local nm = desc.Name
				if string.sub(nm, 1, 6) == "Plang_" then
					table.insert(plangs, desc)
				elseif string.sub(nm, -6) == "_JambL" then
					jambLs[string.sub(nm, 1, #nm - 6)] = desc
				elseif string.sub(nm, -6) == "_JambR" then
					jambRs[string.sub(nm, 1, #nm - 6)] = desc
				elseif string.sub(nm, -5) == "_Leaf" then
					leaves[string.sub(nm, 1, #nm - 5)] = desc
				end
			end
		end

		for _, plang in ipairs(plangs) do
			local low = string.lower(plang.Name)
			local skip = string.find(low, "wc", 1, true) ~= nil
				or string.find(low, "pintu", 1, true) ~= nil
				or string.find(low, "titik", 1, true) ~= nil
				or string.find(low, "gudang", 1, true) ~= nil
				or string.find(low, "sekre", 1, true) ~= nil
				or string.find(low, "301", 1, true) ~= nil
				or string.find(low, "302", 1, true) ~= nil
				or string.find(low, "303", 1, true) ~= nil
				or string.find(low, "304", 1, true) ~= nil
				or string.find(low, "305", 1, true) ~= nil
				or string.find(low, "306", 1, true) ~= nil
				or string.find(low, "307", 1, true) ~= nil
				or string.find(low, "308", 1, true) ~= nil
				or string.find(low, "309", 1, true) ~= nil
				or string.find(low, "auditorium", 1, true) ~= nil
				or string.find(low, "panel", 1, true) ~= nil
				or string.find(low, "sarpras", 1, true) ~= nil

			if not skip then
				for _, tok in ipairs(plan.lockedRoomSkipTokens) do
					if string.find(low, tok, 1, true) ~= nil then
						skip = true
						break
					end
				end
			end

			if not skip then
				local bestPrefix: string? = nil
				local bestDist = 18.0
				for prefix, jL in pairs(jambLs) do
					if prefix ~= plan.lockedDoorPrefix then
						local jR = jambRs[prefix]
						local lf = leaves[prefix]
						if jR and lf then
							local mid = (jL.Position + jR.Position) * 0.5
							local d = (mid - plang.Position).Magnitude
							if d < bestDist then
								bestDist = d
								bestPrefix = prefix
							end
						end
					end
				end

				if bestPrefix then
					local jL = jambLs[bestPrefix]
					local jR = jambRs[bestPrefix]
					local lf = leaves[bestPrefix]
					local mid = (jL.Position + jR.Position) * 0.5
					local diff = Vector3.new(lf.Position.X - mid.X, 0, lf.Position.Z - mid.Z)
					if diff.Magnitude > 0.2 then
						local inwardDir = diff.Unit
						local floorProbe = Vector3.new(mid.X + inwardDir.X * 10.0, mid.Y - 1.0, mid.Z + inwardDir.Z * 10.0)
						tryAddSpot("Ruang " .. prettyRoomName(plang.Name), floorProbe, { plang })
					end
				end
			end
		end
	end

	-- Fallback terakhir jika karena suatu hal pool kurang dari 3 titik
	if #pool < 3 then
		tryAddSpot(plan.keyRoomHint, plan.keyFallbackPos, {})
		for _, ev in ipairs(plan.evidences) do
			if not ev.requiresKey then
				tryAddSpot(ev.roomHint, ev.fallbackPos, {})
			end
		end
	end

	return pool
end

-- =========================================================================
-- PINTU RUANGAN TERKUNCI FISIK (A-209 & B-102) DENGAN GEMBOK EMAS
-- =========================================================================
local function spawnLockedRoomDoor(folder: Folder, buildingModel: Instance?, plan: BuildingPlan, myToken: number)
	if not buildingModel then
		return
	end
	local jL = buildingModel:FindFirstChild(plan.lockedDoorPrefix .. "_JambL", true)
	local jR = buildingModel:FindFirstChild(plan.lockedDoorPrefix .. "_JambR", true)
	if not (jL and jL:IsA("BasePart") and jR and jR:IsA("BasePart")) then
		return
	end

	-- Sembunyikan sementara daun pintu terbuka asli (Leaf, Glass, Handle) & simpan state untuk dipulihkan saat Reset
	for _, suffix in ipairs({ "_Leaf", "_Glass", "_Handle" }) do
		local orig = buildingModel:FindFirstChild(plan.lockedDoorPrefix .. suffix, true)
		if orig and orig:IsA("BasePart") then
			table.insert(hiddenOriginalDoorParts, {
				part = orig,
				origTransparency = orig.Transparency,
				origCanCollide = orig.CanCollide,
			})
			orig.Transparency = 1
			orig.CanCollide = false
		end
	end

	local span = jR.Position - jL.Position
	local flatSpan = Vector3.new(span.X, 0, span.Z)
	local width = flatSpan.Magnitude
	if width < 1.5 then
		return
	end
	local rightDir = flatSpan.Unit
	local upDir = Vector3.new(0, 1, 0)
	local normalDir = upDir:Cross(rightDir).Unit
	local centerPos = (jL.Position + jR.Position) * 0.5
	local doorHeight = math.max(8.2, jL.Size.Y)
	local doorThick = 0.42

	local doorModel = Instance.new("Model")
	doorModel.Name = "Shift5LockedDoor"
	doorModel.Parent = folder

	local woodColor = Color3.fromRGB(92, 58, 36)
	local trimColor = Color3.fromRGB(48, 32, 22)
	local brassColor = Color3.fromRGB(235, 188, 62)

	type LeafRig = {
		parts: { { part: BasePart, relToHinge: CFrame } },
		hingeCf: CFrame,
		swingAngle: number,
	}
	local leafRigs: { LeafRig } = {}

	local function buildLeaf(hingePos: Vector3, leafWidth: number, extendSign: number, swingAngleRad: number): (BasePart, LeafRig)
		local hingeCf = CFrame.fromMatrix(hingePos, rightDir, upDir, normalDir)
		local partsList: { { part: BasePart, relToHinge: CFrame } } = {}

		local function addLeafPart(pName: string, sz: Vector3, rel: CFrame, col: Color3, mat: Enum.Material, canCol: boolean): Part
			local p = Instance.new("Part")
			p.Name = pName
			p.Size = sz
			p.CFrame = hingeCf * rel
			p.Color = col
			p.Material = mat
			p.Anchored = true
			p.CanCollide = canCol
			p.Parent = doorModel
			table.insert(partsList, { part = p, relToHinge = rel })
			return p
		end

		local mainLeaf = addLeafPart(
			"DoorLeaf",
			Vector3.new(leafWidth, doorHeight, doorThick),
			CFrame.new(extendSign * leafWidth * 0.5, 0, 0),
			woodColor,
			Enum.Material.Wood,
			true
		)
		-- Bingkai kayu atas & bawah untuk detail visual
		addLeafPart(
			"DoorTopRail",
			Vector3.new(leafWidth, 0.35, doorThick + 0.08),
			CFrame.new(extendSign * leafWidth * 0.5, doorHeight * 0.5 - 0.25, 0),
			trimColor,
			Enum.Material.Wood,
			false
		)
		addLeafPart(
			"DoorBotRail",
			Vector3.new(leafWidth, 0.45, doorThick + 0.08),
			CFrame.new(extendSign * leafWidth * 0.5, -doorHeight * 0.5 + 0.25, 0),
			trimColor,
			Enum.Material.Wood,
			false
		)
		-- Gagang kuningan di kedua sisi
		local handleX = extendSign * math.max(0.6, leafWidth - 0.75)
		addLeafPart("DoorHandleF", Vector3.new(0.22, 0.75, 0.32), CFrame.new(handleX, -0.3, doorThick * 0.65), brassColor, Enum.Material.Metal, false)
		addLeafPart("DoorHandleB", Vector3.new(0.22, 0.75, 0.32), CFrame.new(handleX, -0.3, -doorThick * 0.65), brassColor, Enum.Material.Metal, false)

		local rig: LeafRig = {
			parts = partsList,
			hingeCf = hingeCf,
			swingAngle = swingAngleRad,
		}
		table.insert(leafRigs, rig)
		return mainLeaf, rig
	end

	local isDouble = width > 8.0
	if isDouble then
		local halfW = width * 0.5 - 0.05
		buildLeaf(jL.Position, halfW, 1, math.rad(85))
		buildLeaf(jR.Position, halfW, -1, math.rad(-85))
	else
		buildLeaf(jL.Position, width - 0.1, 1, math.rad(85))
	end

	-- Gembok emas di tengah pintu (kedua sisi) agar jelas terkunci tanpa butuh teks melayang!
	local padlockParts: { BasePart } = {}
	local centerCf = CFrame.fromMatrix(centerPos + Vector3.new(0, -0.35, 0), rightDir, upDir, normalDir)
	for _, zSign in ipairs({ 1, -1 }) do
		local body = Instance.new("Part")
		body.Name = "PadlockBody"
		body.Size = Vector3.new(0.85, 0.95, 0.32)
		body.CFrame = centerCf * CFrame.new(0, 0, zSign * (doorThick * 0.5 + 0.24))
		body.Color = brassColor
		body.Material = Enum.Material.Metal
		body.Reflectance = 0.25
		body.Anchored = true
		body.CanCollide = false
		body.Parent = doorModel
		table.insert(padlockParts, body)

		local shackle = Instance.new("Part")
		shackle.Name = "PadlockShackle"
		shackle.Size = Vector3.new(0.55, 0.55, 0.22)
		shackle.CFrame = centerCf * CFrame.new(0, 0.55, zSign * (doorThick * 0.5 + 0.24))
		shackle.Color = Color3.fromRGB(205, 212, 220)
		shackle.Material = Enum.Material.Metal
		shackle.Anchored = true
		shackle.CanCollide = false
		shackle.Parent = doorModel
		table.insert(padlockParts, shackle)
	end

	-- Node prompt tepat di tengah pintu (tanpa BillboardGui!)
	local promptAnchor = Instance.new("Part")
	promptAnchor.Name = "LockedDoorPromptAnchor"
	promptAnchor.Size = Vector3.new(1, 1, 1)
	promptAnchor.CFrame = centerCf
	promptAnchor.Transparency = 1
	promptAnchor.Anchored = true
	promptAnchor.CanCollide = false
	promptAnchor.Parent = doorModel
	doorModel.PrimaryPart = promptAnchor

	local doorPrompt = Instance.new("ProximityPrompt")
	doorPrompt.Name = "Shift5LockedDoorPrompt"
	doorPrompt.ObjectText = "Pintu Ruang " .. plan.roomCode
	doorPrompt.ActionText = "Buka Pintu (Pegang Kunci)"
	doorPrompt.KeyboardKeyCode = Enum.KeyCode.E
	doorPrompt.HoldDuration = 0.4
	doorPrompt.MaxActivationDistance = 10
	doorPrompt.RequiresLineOfSight = false
	doorPrompt.Parent = promptAnchor

	local function animateDoorsOpen()
		for _, p in ipairs(padlockParts) do
			if p.Parent then
				p:Destroy()
			end
		end
		for _, rig in ipairs(leafRigs) do
			for _, item in ipairs(rig.parts) do
				item.part.CanCollide = false
			end
		end
		local elapsed = 0
		local duration = 0.65
		local conn: RBXScriptConnection? = nil
		conn = RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			local t = math.clamp(elapsed / duration, 0, 1)
			local eased = 1 - (1 - t) * (1 - t)
			for _, rig in ipairs(leafRigs) do
				local rotCf = rig.hingeCf * CFrame.Angles(0, rig.swingAngle * eased, 0)
				for _, item in ipairs(rig.parts) do
					if item.part.Parent then
						item.part.CFrame = rotCf * item.relToHinge
					end
				end
			end
			if t >= 1 and conn then
				conn:Disconnect()
				conn = nil
			end
		end)
	end

	doorPrompt.Triggered:Connect(function(player: Player)
		if myToken ~= sessionToken or unlockedRoomOpened then
			return
		end
		if InventoryShopService.IsHoldingItem(player, "Kunci") then
			InventoryShopService.ConsumeItemById(player, "Kunci")
			unlockedRoomOpened = true
			keyHolderPlayer = nil
			doorPrompt.Enabled = false
			animateDoorsOpen()
			fireSfx("DoorUnlock", nil)
			latestNote = "Pintu Ruang " .. plan.roomCode .. " berhasil dibuka dengan " .. plan.keyTitle .. "! Ambil barang bukti di dalam."
			pushJournalEntry("Ruang " .. plan.roomCode .. " dibuka dengan " .. plan.keyTitle)
			sendHudUpdate(false)
			if onBroadcastState then
				onBroadcastState()
			end
		elseif InventoryShopService.HasItem(player, "Kunci") then
			fireSfx("DoorLocked", player)
			InventoryShopService.SetFeedback(
				"Pegang " .. plan.keyTitle .. " di tanganmu (tekan angka 1-6 di Hotbar) lalu tekan [E] untuk membuka pintu!",
				player
			)
			if onBroadcastState then
				onBroadcastState()
			end
		else
			fireSfx("DoorLocked", player)
			InventoryShopService.SetFeedback(
				"Pintu Ruang " .. plan.roomCode .. " terkunci! Temukan " .. plan.keyTitle .. " terlebih dahulu.",
				player
			)
			latestNote = "Pintu Ruang " .. plan.roomCode .. " terkunci! Cari " .. plan.keyTitle .. " di dalam " .. plan.building .. "."
			sendHudUpdate(false)
			if onBroadcastState then
				onBroadcastState()
			end
		end
	end)
end

local function spawnKeyProp(plan: BuildingPlan, keyPos: Vector3, myToken: number)
	local folder = runtimeFolder
	if not folder then
		return
	end
	activeKeySpawnPos = keyPos
	local keyModel, keyPrompt = createInvestigationProp(
		folder,
		plan.keyId,
		keyPos,
		"Key",
		"Ambil Kunci",
		plan.keyTitle
	)
	keyPrompt.Triggered:Connect(function(player: Player)
		if myToken ~= sessionToken or hasKey or unlockedRoomOpened then
			return
		end
		local ok, _slot, _msg = InventoryShopService.GiveSpecialItem(player, "Kunci", true)
		if not ok then
			if onBroadcastState then
				onBroadcastState()
			end
			return
		end
		hasKey = true
		keyHolderPlayer = player
		keyPrompt.Enabled = false
		keyModel:Destroy()
		fireSfx("KeyPickup", nil)
		latestNote = plan.keyTitle .. " diambil ke inventori oleh " .. player.DisplayName .. "! Pegang kunci di tangan & buka Pintu Ruang " .. plan.roomCode .. "."
		pushJournalEntry(plan.keyTitle .. " ditemukan (" .. (if activeKeyRoomHint ~= "" then activeKeyRoomHint else plan.keyRoomHint) .. ")")
		InvestigationService.RecordFinding(player, plan.building, plan.keyTitle, latestNote)
		sendHudUpdate(false)
		if onBroadcastState then
			onBroadcastState()
		end
	end)
end

-- Hitung titik spawn pemain yang aman tepat di dekat Motor gedung (tanpa menumpuk di dalam motor/tembok)
local function computeSpawnNearMotor(
	motorModel: Model?,
	fallbackPos: Vector3,
	lookAtPos: Vector3,
	bounds: BuildingBounds
): Vector3
	if not motorModel then
		return fallbackPos
	end
	local motorPos = getModelWorldPos(motorModel)
	if not motorPos then
		return fallbackPos
	end

	local radius = 6.5
	local okBox, _, boxSize = pcall(function()
		return motorModel:GetBoundingBox()
	end)
	if okBox and boxSize then
		radius = math.clamp(math.max(boxSize.X, boxSize.Z) * 0.5 + 4.0, 5.5, 9.0)
	end

	local towardRaw = Vector3.new(lookAtPos.X - motorPos.X, 0, lookAtPos.Z - motorPos.Z)
	local towardBuilding = if towardRaw.Magnitude > 0.1 then towardRaw.Unit else Vector3.new(0, 0, -1)

	for _, deg in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
		local dir = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(towardBuilding)
		dir = Vector3.new(dir.X, 0, dir.Z).Unit
		local cand = Vector3.new(motorPos.X + dir.X * radius, motorPos.Y, motorPos.Z + dir.Z * radius)
		if isPositionInsideBounds(cand, bounds) then
			local cy = raycastSurfaceY(cand, { motorModel })
			if math.abs(cy - motorPos.Y) <= 4.5 then
				local spot = Vector3.new(cand.X, cy + 0.08, cand.Z)
				-- Jangan kecualikan motorModel agar pemain tidak spawn di dalam bodi motor
				if isSpotFreeOfFurniture(spot, {}) then
					return spot
				end
			end
		end
	end

	return clampPositionToBounds(
		Vector3.new(motorPos.X + towardBuilding.X * radius, motorPos.Y, motorPos.Z + towardBuilding.Z * radius),
		bounds
	)
end

local function teleportAllPlayers(targetPos: Vector3, lookAtPos: Vector3?)
	local surfaceY = raycastSurfaceY(targetPos, {})
	local spawnPos = Vector3.new(targetPos.X, surfaceY + 3.4, targetPos.Z)
	local targetCf = if lookAtPos
		then CFrame.lookAt(spawnPos, Vector3.new(lookAtPos.X, spawnPos.Y, lookAtPos.Z))
		else CFrame.new(spawnPos)

	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			hrp.Anchored = false
			hrp.CFrame = targetCf
		end
	end
end

-- =========================================================================
-- ANOMALI OwO SMART AI (Hanya 1 Model, Skala Pas Pintu, Audio 3D, Anti-Stuck)
-- =========================================================================
local function safeLookAtFlat(pos: Vector3, target: Vector3, fallbackDir: Vector3): CFrame
	local flatDiff = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	local dir = if flatDiff.Magnitude > 0.01 then flatDiff.Unit else fallbackDir
	if dir.Magnitude < 0.01 then
		dir = Vector3.new(0, 0, -1)
	end
	return CFrame.lookAt(pos, pos + dir)
end

local function buildBuildingPatrolPoints(plan: BuildingPlan, owoModel: Model, unlockedPool: { UnlockedSpot }): { Vector3 }
	local points: { Vector3 } = {}

	local function tryAddPoint(rawPos: Vector3)
		if not isPositionInsideBounds(rawPos, plan.bounds) then
			return
		end
		local clamped = clampPositionToBounds(rawPos, plan.bounds)
		local floorY = raycastSurfaceY(clamped, { owoModel })
		local snapped = Vector3.new(clamped.X, floorY + 2.5, clamped.Z)
		for _, existing in ipairs(points) do
			if (existing - snapped).Magnitude < 14 then
				return
			end
		end
		table.insert(points, snapped)
	end

	tryAddPoint(plan.owoFallbackSpawnPos)
	tryAddPoint(plan.entranceLookAt)
	for _, spot in ipairs(unlockedPool) do
		tryAddPoint(spot.pos)
	end

	if #points == 0 then
		table.insert(points, plan.owoFallbackSpawnPos)
	end
	return points
end

local function startOwOChase(plan: BuildingPlan, myToken: number, unlockedPool: { UnlockedSpot })
	stopOwOChase()
	purgeStrayOwOsFromWorkspace()
	ensureOwOTemplatesCached()

	local folder = runtimeFolder
	if not folder then
		return
	end

	local template = owoTemplates[plan.building]
	local owoModel: Model = if template then template:Clone() else buildFallbackOwOModel("OwO_" .. plan.building)
	owoModel.Name = if plan.building == "Gedung A" then "A_OwO_Active" else "B_OwO_Active"

	-- Skala proporsional agar OwO raksasa (~11.2 studs) pas melewati pintu 8.4x3.8 studs tanpa mengubah HRP manual
	local okBox, _, origBoxSize = pcall(function()
		return owoModel:GetBoundingBox()
	end)
	if okBox and origBoxSize and origBoxSize.Y > 7.6 then
		local scaleFactor = math.clamp(6.8 / origBoxSize.Y, 0.45, 0.85)
		pcall(function()
			owoModel:ScaleTo(owoModel:GetScale() * scaleFactor)
		end)
	end

	local hrpInst = owoModel:FindFirstChild("HumanoidRootPart")
	local hrp: BasePart? = if hrpInst and hrpInst:IsA("BasePart")
		then hrpInst
		else (owoModel.PrimaryPart or owoModel:FindFirstChildWhichIsA("BasePart"))
	if not hrp then
		owoModel:Destroy()
		return
	end
	owoModel.PrimaryPart = hrp

	-- Konversi AnimationConstraint -> Motor6D standar R15 & pastikan hanya HRP yang CanCollide
	for _, desc in ipairs(owoModel:GetDescendants()) do
		if desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ProximityPrompt") or desc:IsA("Highlight") or desc:IsA("BillboardGui") then
			desc:Destroy()
		elseif desc:IsA("BallSocketConstraint") then
			desc:Destroy()
		elseif desc:IsA("AnimationConstraint") then
			local a0 = desc.Attachment0
			local a1 = desc.Attachment1
			if a0 and a1 and a0.Parent and a1.Parent and a0.Parent:IsA("BasePart") and a1.Parent:IsA("BasePart") then
				local m6d = Instance.new("Motor6D")
				m6d.Name = desc.Name
				m6d.Part0 = a0.Parent
				m6d.Part1 = a1.Parent
				m6d.C0 = a0.CFrame
				m6d.C1 = a1.CFrame
				m6d.Parent = desc.Parent
			end
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = false
			desc.CanTouch = false
			desc.CanQuery = false
			if desc == hrp then
				desc.CanCollide = true
				desc.Massless = false
			else
				desc.CanCollide = false
				desc.Massless = true
			end
		end
	end

	local owoCfg = GameConfig.SHIFT5_OWO
	local patrolSpeed = if owoCfg and owoCfg.PATROL_SPEED then owoCfg.PATROL_SPEED else 8.5
	local investigateSpeed = if owoCfg and owoCfg.INVESTIGATE_SPEED then owoCfg.INVESTIGATE_SPEED else 12.0
	local chaseSpeed = if owoCfg then owoCfg.CHASE_SPEED else 15.5
	local visionRange = if owoCfg and owoCfg.VISION_RANGE then owoCfg.VISION_RANGE else 72
	local hearingRange = if owoCfg and owoCfg.HEARING_RANGE then owoCfg.HEARING_RANGE else 16
	local loseSightSec = if owoCfg and owoCfg.LOSE_SIGHT_SECONDS then owoCfg.LOSE_SIGHT_SECONDS else 4.5
	local catchDist = if owoCfg then owoCfg.CATCH_DISTANCE else 3.2
	local catchMaxY = if owoCfg then owoCfg.CATCH_MAX_Y_DIFF else 4.8
	local graceSec = if owoCfg then owoCfg.START_GRACE_SECONDS else 2.0
	local caughtDelay = if owoCfg then owoCfg.CAUGHT_TO_GAMEOVER_DELAY else 2.4
	local respawnCooldown = if owoCfg and owoCfg.RESPAWN_COOLDOWN then owoCfg.RESPAWN_COOLDOWN else 30

	local hum = owoModel:FindFirstChildOfClass("Humanoid")
	if not hum then
		local newHum = Instance.new("Humanoid")
		newHum.Parent = owoModel
		hum = newHum
	end
	local owoHum = hum :: Humanoid
	owoHum.WalkSpeed = patrolSpeed
	owoHum.JumpPower = 50
	owoHum.AutoRotate = true
	owoHum.PlatformStand = false
	owoHum.DisplayName = "Anomali OwO"
	owoHum.NameDisplayDistance = 0
	owoHum.HealthDisplayDistance = 0
	owoHum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)

	-- Spawn OwO jauh dari posisi awal pemain di dekat motor gedung
	local safeSpawn = activeBuildingSpawnPos or plan.entrancePos
	local spawnBase = plan.owoFallbackSpawnPos
	local origPos = owoOriginalSpawnPos[plan.building]
	if origPos and isPositionInsideBounds(origPos, plan.bounds) then
		if (origPos - safeSpawn).Magnitude >= 40 then
			spawnBase = origPos
		end
	end
	spawnBase = clampPositionToBounds(spawnBase, plan.bounds)
	local hipOffset = if owoHum.HipHeight > 0.4 then (owoHum.HipHeight + hrp.Size.Y * 0.5) else 2.8
	local spawnSurfaceY = raycastSurfaceY(spawnBase, { owoModel })
	local owoPos = Vector3.new(spawnBase.X, spawnSurfaceY + hipOffset + 0.4, spawnBase.Z)
	owoModel:PivotTo(safeLookAtFlat(owoPos, safeSpawn, Vector3.new(0, 0, -1)))
	owoModel.Parent = folder
	activeOwOModel = owoModel

	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	-- Audio 3D Spasial langsung di tubuh OwO agar pemain bisa mendengar arah datangnya!
	local footstepSnd = Instance.new("Sound")
	footstepSnd.Name = "OwO_Footsteps"
	footstepSnd.SoundId = "rbxasset://sounds/action_footsteps_plastic.mp3"
	footstepSnd.Looped = true
	footstepSnd.Volume = 0.65
	footstepSnd.PlaybackSpeed = 0.55
	footstepSnd.RollOffMinDistance = 6
	footstepSnd.RollOffMaxDistance = 65
	footstepSnd.Parent = hrp

	local humSnd = Instance.new("Sound")
	humSnd.Name = "OwO_PresenceHum"
	humSnd.SoundId = "rbxasset://sounds/action_falling.ogg"
	humSnd.Looped = true
	humSnd.Volume = 0.35
	humSnd.PlaybackSpeed = 0.28
	humSnd.RollOffMinDistance = 5
	humSnd.RollOffMaxDistance = 52
	local humRev = Instance.new("ReverbSoundEffect")
	humRev.DecayTime = 2.6
	humRev.WetLevel = 0.35
	humRev.Parent = humSnd
	local humEq = Instance.new("EqualizerSoundEffect")
	humEq.HighGain = -16
	humEq.LowGain = 6
	humEq.Parent = humSnd
	humSnd.Parent = hrp
	humSnd:Play()

	-- Muat animasi JALAN & LARI R15 melalui Animator
	local animator = owoHum:FindFirstChildOfClass("Animator")
	if not animator then
		local newAnim = Instance.new("Animator")
		newAnim.Parent = owoHum
		animator = newAnim
	end

	local walkTrack: AnimationTrack? = nil
	local runTrack: AnimationTrack? = nil
	local isR6Fallback = (owoHum.RigType == Enum.HumanoidRigType.R6)
	if not isR6Fallback and animator then
		local walkAnimObj = Instance.new("Animation")
		walkAnimObj.Name = "OwOWalkAnim"
		walkAnimObj.AnimationId = "rbxassetid://507777826"
		walkAnimObj.Parent = owoHum
		local okWalk, loadedWalk = pcall(function()
			return (animator :: Animator):LoadAnimation(walkAnimObj)
		end)
		if okWalk and loadedWalk then
			loadedWalk.Looped = true
			loadedWalk.Priority = Enum.AnimationPriority.Action
			walkTrack = loadedWalk
		end

		local runAnimObj = Instance.new("Animation")
		runAnimObj.Name = "OwORunAnim"
		runAnimObj.AnimationId = "rbxassetid://507767714"
		runAnimObj.Parent = owoHum
		local okRun, loadedRun = pcall(function()
			return (animator :: Animator):LoadAnimation(runAnimObj)
		end)
		if okRun and loadedRun then
			loadedRun.Looped = true
			loadedRun.Priority = Enum.AnimationPriority.Action
			runTrack = loadedRun
		end
	end

	local joints: { [string]: Motor6D } = {}
	local origC0: { [string]: CFrame } = {}
	for _, desc in ipairs(owoModel:GetDescendants()) do
		if desc:IsA("Motor6D") then
			joints[desc.Name] = desc
			origC0[desc.Name] = desc.C0
		end
	end
	local isR15MotorRig = (joints["RightHip"] ~= nil and joints["LeftHip"] ~= nil)

	local patrolPoints = buildBuildingPatrolPoints(plan, owoModel, unlockedPool)
	local currentPatrolIdx = math.random(1, math.max(1, #patrolPoints))
	local patrolPauseUntil = 0

	if cutsceneEvent then
		cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_CHASE_START, {
			building = plan.building,
			npcModel = owoModel,
		})
	end

	type OwOAiState = "Patrol" | "Chase" | "Investigate"
	local aiState: OwOAiState = "Patrol"
	local chaseTargetPlayer: Player? = nil
	local lastSeenPos: Vector3? = nil
	local lastSeenAt = 0
	local investigateStartedAt = 0
	local lastSpotShoutAt = -999
	local bitePauseUntil = 0

	local chaseStartAt = os.clock() + graceSec
	local runDist = 0
	local lastLookDir = Vector3.new(0, 0, -1)

	type WaypointNode = { pos: Vector3, jump: boolean }
	local activeWaypoints: { WaypointNode } = {}
	local activeWaypointIdx = 1
	local lastPathSuccessAt = 0
	local forcePathRecompute = true
	local lastProgressPos = owoPos
	local stuckSeconds = 0
	local lastJumpAt = 0
	local lastRelocateAt = 0

	local function buildOwORayParams(): RaycastParams
		return buildIgnoreParams({ owoModel })
	end

	local function hasClearLineOfSight(fromPos: Vector3, toPos: Vector3): boolean
		local params = buildOwORayParams()
		local origin = fromPos + Vector3.new(0, 1.4, 0)
		local dest = toPos + Vector3.new(0, 1.3, 0)
		return Workspace:Raycast(origin, dest - origin, params) == nil
	end

	local function getAlivePlayerHrp(plr: Player?): BasePart?
		if not plr or not plr.Parent or isPlayerDeadInShift5(plr) then
			return nil
		end
		local char = plr.Character
		local pHum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local pHrpInst = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if pHrpInst and pHrpInst:IsA("BasePart") and (not pHum or pHum.Health > 0) then
			return pHrpInst
		end
		return nil
	end

	local function detectVisibleAlivePlayer(fromPos: Vector3, lookDir: Vector3): (Player?, BasePart?)
		local bestPlr: Player? = nil
		local bestHrp: BasePart? = nil
		local bestDist = math.huge
		local flatLook = Vector3.new(lookDir.X, 0, lookDir.Z)
		flatLook = if flatLook.Magnitude > 0.01 then flatLook.Unit else Vector3.new(0, 0, -1)

		for _, plr in ipairs(Players:GetPlayers()) do
			local pHrp = getAlivePlayerHrp(plr)
			if pHrp and isPositionInsideBounds(pHrp.Position, plan.bounds) then
				local diff = pHrp.Position - fromPos
				local flatDiff = Vector3.new(diff.X, 0, diff.Z)
				local flatDist = flatDiff.Magnitude
				local dy = math.abs(diff.Y)

				if flatDist <= visionRange and dy <= 12.0 then
					local pVel = pHrp.AssemblyLinearVelocity
					local pSpeed = Vector3.new(pVel.X, 0, pVel.Z).Magnitude
					local isCloseHeard = (flatDist <= hearingRange and dy <= 5.2)
						or (pSpeed >= 18.0 and flatDist <= (hearingRange + 10) and dy <= 5.5)

					local inVisionCone = false
					if flatDist <= 4.5 then
						inVisionCone = true
					else
						local dirToPlr = flatDiff / flatDist
						local minDot = if aiState == "Chase" then -0.45 else 0.15
						inVisionCone = (flatLook:Dot(dirToPlr) >= minDot)
					end

					if (inVisionCone or isCloseHeard) and hasClearLineOfSight(fromPos, pHrp.Position) then
						if flatDist < bestDist then
							bestDist = flatDist
							bestPlr = plr
							bestHrp = pHrp
						end
					end
				end
			end
		end
		return bestPlr, bestHrp
	end

	-- Steering ringan hanya untuk pengejaran langsung atau saat Pathfinding kosong (TIDAK menabrak kusen pintu!)
	local function computeLightSteering(curPos: Vector3, rawDir: Vector3): (Vector3, boolean)
		local flatDir = Vector3.new(rawDir.X, 0, rawDir.Z)
		if flatDir.Magnitude < 0.01 then
			return lastLookDir, false
		end
		flatDir = flatDir.Unit
		local params = buildOwORayParams()
		local chestOrigin = curPos + Vector3.new(0, 0.5, 0)
		local kneeOrigin = curPos + Vector3.new(0, -1.0, 0)
		local probeDist = 2.8

		local chestHit = Workspace:Raycast(chestOrigin, flatDir * probeDist, params)
		local kneeHit = Workspace:Raycast(kneeOrigin, flatDir * (probeDist - 0.3), params)
		if not chestHit and not kneeHit then
			return flatDir, false
		end
		if kneeHit and not chestHit then
			return flatDir, true
		end

		local bestDir: Vector3? = nil
		local bestClear = -1
		for _, deg in ipairs({ 26, -26, 50, -50 }) do
			local cand = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(flatDir)
			cand = Vector3.new(cand.X, 0, cand.Z).Unit
			local hc = Workspace:Raycast(chestOrigin, cand * (probeDist + 1.0), params)
			local hk = Workspace:Raycast(kneeOrigin, cand * (probeDist + 0.5), params)
			local clearance = math.min(if hc then hc.Distance else (probeDist + 1.0), if hk then hk.Distance else (probeDist + 0.5))
			if clearance > bestClear then
				bestClear = clearance
				bestDir = cand
			end
		end
		if bestDir and bestClear >= 1.8 then
			return bestDir, false
		end
		forcePathRecompute = true
		return flatDir, false
	end

	local function pickNextPatrolPoint(fromPos: Vector3)
		if #patrolPoints <= 1 then
			currentPatrolIdx = 1
			return
		end
		local candidates: { number } = {}
		for i, pt in ipairs(patrolPoints) do
			if i ~= currentPatrolIdx and (pt - fromPos).Magnitude >= 16 then
				table.insert(candidates, i)
			end
		end
		if #candidates > 0 then
			currentPatrolIdx = candidates[math.random(1, #candidates)]
		else
			currentPatrolIdx = (currentPatrolIdx % #patrolPoints) + 1
		end
		forcePathRecompute = true
	end

	local function getDesiredDestination(): Vector3?
		if aiState == "Chase" then
			local tHrp = getAlivePlayerHrp(chaseTargetPlayer)
			if tHrp then
				return clampPositionToBounds(tHrp.Position, plan.bounds)
			end
			if lastSeenPos then
				return clampPositionToBounds(lastSeenPos, plan.bounds)
			end
		elseif aiState == "Investigate" and lastSeenPos then
			return clampPositionToBounds(lastSeenPos, plan.bounds)
		end
		local pt = patrolPoints[currentPatrolIdx]
		return if pt then clampPositionToBounds(pt, plan.bounds) else nil
	end

	-- Async Pathfinding (AgentRadius ramping agar mudah lewat pintu 3.8 stud!)
	activeOwOPathThread = task.spawn(function()
		while isActive and isInBuilding and myToken == sessionToken and not owoAllDeadTriggered do
			local waitInterval = if forcePathRecompute then 0.08 elseif aiState == "Chase" then 0.28 else 0.65
			task.wait(waitInterval)
			if not (isActive and isInBuilding and myToken == sessionToken) or owoAllDeadTriggered or not hrp.Parent then
				break
			end
			local now = os.clock()
			if now < chaseStartAt or now < bitePauseUntil then
				continue
			end

			local destPos = getDesiredDestination()
			if not destPos then
				continue
			end
			forcePathRecompute = false

			local path = PathfindingService:CreatePath({
				AgentRadius = 1.25,
				AgentHeight = 6.5,
				AgentCanJump = true,
				AgentCanClimb = false,
				WaypointSpacing = 3.0,
			})
			local ok = pcall(function()
				path:ComputeAsync(hrp.Position, destPos)
			end)
			if ok and path.Status == Enum.PathStatus.Success then
				local rawWps = path:GetWaypoints()
				if #rawWps >= 2 then
					local nextList: { WaypointNode } = {}
					for i = 2, #rawWps do
						table.insert(nextList, {
							pos = clampPositionToBounds(rawWps[i].Position, plan.bounds),
							jump = (rawWps[i].Action == Enum.PathWaypointAction.Jump),
						})
					end
					activeWaypoints = nextList
					activeWaypointIdx = 1
					lastPathSuccessAt = os.clock()

					path.Blocked:Connect(function(blockedIdx: number)
						if blockedIdx >= activeWaypointIdx then
							forcePathRecompute = true
						end
					end)
				end
			elseif aiState == "Patrol" then
				pickNextPatrolPoint(hrp.Position)
			end
		end
	end)

	local function handlePlayerCaughtByOwO(victim: Player, victimHrp: BasePart)
		if isPlayerDeadInShift5(victim) or owoAllDeadTriggered then
			return
		end
		local now = os.clock()
		deadPlayersRespawnAt[victim] = now + respawnCooldown
		local remainingAlive = countAlivePlayersInShift5()

		local pNow = victimHrp.Position
		local frontDir = Vector3.new(victimHrp.CFrame.LookVector.X, 0, victimHrp.CFrame.LookVector.Z)
		frontDir = if frontDir.Magnitude > 0.01 then frontDir.Unit else -lastLookDir

		local vChar = victim.Character
		local vHum = if vChar then vChar:FindFirstChildOfClass("Humanoid") else nil
		if vHum then
			vHum.WalkSpeed = 0
			vHum.JumpPower = 0
		end
		victimHrp.AssemblyLinearVelocity = Vector3.zero

		if remainingAlive <= 0 then
			owoAllDeadTriggered = true
			if runTrack and runTrack.IsPlaying then
				runTrack:Stop(0.1)
			end
			if walkTrack and walkTrack.IsPlaying then
				walkTrack:Stop(0.1)
			end
			footstepSnd:Stop()
			humSnd:Stop()
			if activeOwOChaseConn then
				activeOwOChaseConn:Disconnect()
				activeOwOChaseConn = nil
			end
			if activeOwOPathThread then
				local t = activeOwOPathThread
				activeOwOPathThread = nil
				if t ~= coroutine.running() then
					pcall(task.cancel, t)
				end
			end
			stopFlickerLoop()

			hrp.Anchored = true
			hrp.AssemblyLinearVelocity = Vector3.zero
			owoModel:PivotTo(safeLookAtFlat(pNow + frontDir * 2.2, pNow, -frontDir))

			if cutsceneEvent then
				cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_OWO_CAUGHT, {
					npcModel = owoModel,
					building = plan.building,
					duration = caughtDelay,
					isAllDead = true,
				})
			end
			task.delay(caughtDelay, function()
				if myToken ~= sessionToken then
					return
				end
				local caughtBuilding = plan.building
				Shift5InvestigationService.Reset()
				if onPlayerCaughtByOwO then
					onPlayerCaughtByOwO(caughtBuilding)
				end
			end)
		else
			bitePauseUntil = now + 1.65
			hrp.AssemblyLinearVelocity = Vector3.zero
			owoHum:MoveTo(hrp.Position)
			aiState = "Patrol"
			chaseTargetPlayer = nil
			lastSeenPos = nil
			forcePathRecompute = true

			if cutsceneEvent then
				cutsceneEvent:FireClient(victim, RemoteNames.CUTSCENE.SHIFT5_OWO_CAUGHT, {
					npcModel = owoModel,
					building = plan.building,
					duration = caughtDelay,
					isAllDead = false,
					respawnCooldown = respawnCooldown,
				})
			end

			latestNote = string.format(
				"⚠️ %s tertangkap Anomali OwO! Akan hidup kembali dalam %d detik selama masih ada teman yang bertahan!",
				victim.DisplayName,
				respawnCooldown
			)
			sendHudUpdate(false)
			if onBroadcastState then
				onBroadcastState()
			end

			task.delay(caughtDelay, function()
				if myToken ~= sessionToken or not isActive or owoAllDeadTriggered or not victim.Parent or not isPlayerDeadInShift5(victim) then
					return
				end
				local c = victim.Character
				local h = if c then c:FindFirstChild("HumanoidRootPart") else nil
				local hm = if c then c:FindFirstChildOfClass("Humanoid") else nil
				if h and h:IsA("BasePart") then
					h.Anchored = true
					h.CFrame = CFrame.new(MapWaypoints.LOKET_PROMPT_POS + Vector3.new(0, 3.0, 0))
				end
				if hm then
					hm.WalkSpeed = 0
					hm.JumpPower = 0
				end
				local remNow = Shift5InvestigationService.GetPlayerRespawnRemaining(victim)
				if cutsceneEvent then
					cutsceneEvent:FireClient(victim, RemoteNames.CUTSCENE.SHIFT5_RESPAWN_WAIT, {
						remainingSeconds = remNow,
						building = plan.building,
					})
				end
			end)

			deadPlayerRespawnThreads[victim] = task.spawn(function()
				while myToken == sessionToken and isActive and isInBuilding and not owoAllDeadTriggered and victim.Parent do
					if Shift5InvestigationService.GetPlayerRespawnRemaining(victim) <= 0 then
						break
					end
					task.wait(1.0)
					if onBroadcastState then
						onBroadcastState()
					end
				end
				if myToken ~= sessionToken or not isActive or not isInBuilding or owoAllDeadTriggered or not victim.Parent then
					return
				end
				local respawnBase = activeBuildingSpawnPos or plan.entrancePos
				local safeY = raycastSurfaceY(respawnBase, { owoModel })
				restorePlayerFromShift5Death(victim, Vector3.new(respawnBase.X, safeY + 3.4, respawnBase.Z), plan.entranceLookAt)
				if SanityService.GetSanity(victim) < 60 then
					SanityService.SetSanity(victim, 60)
				end
				if cutsceneEvent then
					cutsceneEvent:FireClient(victim, RemoteNames.CUTSCENE.SHIFT5_RESPAWNED, { building = plan.building })
				end
				latestNote = string.format("✨ %s telah hidup kembali di dekat motor %s!", victim.DisplayName, plan.building)
				sendHudUpdate(false)
				if onBroadcastState then
					onBroadcastState()
				end
			end)
		end
	end

	-- Loop AI per-frame
	activeOwOChaseConn = RunService.Heartbeat:Connect(function(rawDt: number)
		if
			owoAllDeadTriggered
			or not isActive
			or not isInBuilding
			or myToken ~= sessionToken
			or not owoModel.Parent
			or not hrp.Parent
		then
			if runTrack and runTrack.IsPlaying then
				runTrack:Stop(0.1)
			end
			if walkTrack and walkTrack.IsPlaying then
				walkTrack:Stop(0.1)
			end
			footstepSnd:Stop()
			humSnd:Stop()
			if activeOwOChaseConn then
				activeOwOChaseConn:Disconnect()
				activeOwOChaseConn = nil
			end
			return
		end

		local dt = math.min(rawDt, 0.08)
		local now = os.clock()
		owoPos = hrp.Position

		for _, plr in ipairs(Players:GetPlayers()) do
			if not isPlayerDeadInShift5(plr) then
				local pHrp = getAlivePlayerHrp(plr)
				if pHrp and not isPositionInsideBounds(pHrp.Position, plan.bounds) then
					local returnBase = activeBuildingSpawnPos or plan.entrancePos
					local safeY = raycastSurfaceY(returnBase, { owoModel })
					pHrp.CFrame = CFrame.new(returnBase.X, safeY + 3.4, returnBase.Z)
					latestNote = "Tetap berada di dalam area " .. plan.building .. "! Kumpulkan 3 bukti lalu kembali ke Motor!"
					sendHudUpdate(false)
				end
			end
		end

		if not isPositionInsideBounds(owoPos, plan.bounds) then
			local safeY = raycastSurfaceY(plan.owoFallbackSpawnPos, { owoModel })
			local resetPos = Vector3.new(plan.owoFallbackSpawnPos.X, safeY + hipOffset + 0.4, plan.owoFallbackSpawnPos.Z)
			owoModel:PivotTo(CFrame.new(resetPos))
			hrp.AssemblyLinearVelocity = Vector3.zero
			owoPos = resetPos
			forcePathRecompute = true
		end

		if now < chaseStartAt or now < bitePauseUntil then
			if runTrack and runTrack.IsPlaying then
				runTrack:Stop(0.15)
			end
			if walkTrack and walkTrack.IsPlaying then
				walkTrack:Stop(0.15)
			end
			if footstepSnd.IsPlaying then
				footstepSnd:Stop()
			end
			return
		end

		local currentFaceDir = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
		currentFaceDir = if currentFaceDir.Magnitude > 0.01 then currentFaceDir.Unit else lastLookDir

		local seenPlr, seenHrp = detectVisibleAlivePlayer(owoPos, currentFaceDir)
		if seenPlr and seenHrp then
			local wasNotChasing = (aiState ~= "Chase")
			aiState = "Chase"
			chaseTargetPlayer = seenPlr
			lastSeenPos = clampPositionToBounds(seenHrp.Position, plan.bounds)
			lastSeenAt = now
			if wasNotChasing then
				forcePathRecompute = true
				if (now - lastSpotShoutAt) >= 10.0 then
					lastSpotShoutAt = now
					if cutsceneEvent then
						cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_OWO_SPOTTED, { building = plan.building })
					end
				end
			end
		elseif aiState == "Chase" then
			if not getAlivePlayerHrp(chaseTargetPlayer) then
				aiState = "Patrol"
				chaseTargetPlayer = nil
				lastSeenPos = nil
				forcePathRecompute = true
			elseif (now - lastSeenAt) >= loseSightSec then
				aiState = "Investigate"
				investigateStartedAt = now
				forcePathRecompute = true
			end
		elseif aiState == "Investigate" then
			local reachedLast = lastSeenPos ~= nil and (owoPos - lastSeenPos).Magnitude <= 5.0
			if reachedLast or (now - investigateStartedAt) >= 6.0 or lastSeenPos == nil then
				aiState = "Patrol"
				chaseTargetPlayer = nil
				lastSeenPos = nil
				patrolPauseUntil = now + 1.2
				pickNextPatrolPoint(owoPos)
			end
		end

		local targetSpeed = if aiState == "Chase"
			then chaseSpeed
			elseif aiState == "Investigate" then investigateSpeed
			else patrolSpeed

		local goalPos: Vector3? = nil
		local shouldJump = false
		local usingPathWaypoint = false

		if aiState == "Patrol" and now < patrolPauseUntil then
			owoHum:MoveTo(owoPos)
		else
			local directChaseHrp = if aiState == "Chase" then getAlivePlayerHrp(chaseTargetPlayer) else nil
			local directClear = false
			if directChaseHrp then
				local pPos = clampPositionToBounds(directChaseHrp.Position, plan.bounds)
				local flatD = Vector3.new(pPos.X - owoPos.X, 0, pPos.Z - owoPos.Z).Magnitude
				if flatD <= 20 and math.abs(pPos.Y - owoPos.Y) <= 4.2 and hasClearLineOfSight(owoPos, pPos) then
					directClear = true
					goalPos = pPos
				end
			end

			if not directClear then
				if (now - lastPathSuccessAt) <= 2.4 and activeWaypointIdx <= #activeWaypoints then
					while activeWaypointIdx < #activeWaypoints do
						local wp = activeWaypoints[activeWaypointIdx]
						if Vector3.new(wp.pos.X - owoPos.X, 0, wp.pos.Z - owoPos.Z).Magnitude <= 3.0 and math.abs(wp.pos.Y - owoPos.Y) <= 4.5 then
							activeWaypointIdx += 1
						else
							break
						end
					end
					local curWp = activeWaypoints[activeWaypointIdx]
					if curWp then
						goalPos = curWp.pos
						shouldJump = curWp.jump
						usingPathWaypoint = true
					end
				end
				if not goalPos then
					goalPos = getDesiredDestination()
				end
			end

			if aiState == "Patrol" then
				local patrolTarget = patrolPoints[currentPatrolIdx]
				if patrolTarget and Vector3.new(patrolTarget.X - owoPos.X, 0, patrolTarget.Z - owoPos.Z).Magnitude <= 5.0 and math.abs(patrolTarget.Y - owoPos.Y) <= 5.0 then
					patrolPauseUntil = now + 1.3
					pickNextPatrolPoint(owoPos)
					goalPos = nil
				end
			end
		end

		-- Percaya Pathfinding melewati pintu; steering ringan hanya saat direct chase atau tanpa path
		local isMovingIntent = (goalPos ~= nil)
		if goalPos then
			local rawDelta = Vector3.new(goalPos.X - owoPos.X, 0, goalPos.Z - owoPos.Z)
			if rawDelta.Magnitude > 0.25 then
				owoHum.WalkSpeed = targetSpeed
				if usingPathWaypoint then
					owoHum:MoveTo(goalPos)
				else
					local steeredDir, lowObsJump = computeLightSteering(owoPos, rawDelta)
					if lowObsJump then
						shouldJump = true
					end
					local step = math.min(rawDelta.Magnitude, 7.0)
					owoHum:MoveTo(Vector3.new(owoPos.X + steeredDir.X * step, goalPos.Y, owoPos.Z + steeredDir.Z * step))
				end
				if shouldJump and (now - lastJumpAt) >= 0.8 then
					lastJumpAt = now
					owoHum.Jump = true
				end
			end
		end

		local vel = hrp.AssemblyLinearVelocity
		local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		if horizSpeed > 0.5 then
			lastLookDir = Vector3.new(vel.X, 0, vel.Z).Unit
			runDist += horizSpeed * dt
		end

		-- Sinkronisasi audio langkah 3D OwO
		if horizSpeed > 0.8 then
			footstepSnd.PlaybackSpeed = if aiState == "Chase" then 0.95 else 0.55
			footstepSnd.Volume = if aiState == "Chase" then 0.78 else 0.52
			if not footstepSnd.IsPlaying then
				footstepSnd:Play()
			end
		elseif footstepSnd.IsPlaying then
			footstepSnd:Stop()
		end

		-- Anti-Nyangkut 3 Tahap (0.6s lompat+recompute, 1.5s loncat ke waypoint bersih, 2.6s relokasi ke node patroli aman)
		if isMovingIntent then
			if (owoPos - lastProgressPos).Magnitude >= 1.4 then
				lastProgressPos = owoPos
				stuckSeconds = 0
			else
				stuckSeconds += dt
				if stuckSeconds >= 0.60 and (now - lastJumpAt) >= 0.85 then
					lastJumpAt = now
					owoHum.Jump = true
					forcePathRecompute = true
				end
				if stuckSeconds >= 1.50 and stuckSeconds < 2.55 and activeWaypointIdx < #activeWaypoints then
					activeWaypointIdx += 1
					local nextWp = activeWaypoints[activeWaypointIdx]
					if nextWp and (now - lastRelocateAt) >= 1.2 then
						lastRelocateAt = now
						local tooClose = false
						for _, plr in ipairs(Players:GetPlayers()) do
							local ph = getAlivePlayerHrp(plr)
							if ph and (ph.Position - nextWp.pos).Magnitude < 16 then
								tooClose = true
								break
							end
						end
						if not tooClose then
							local fy = raycastSurfaceY(nextWp.pos, { owoModel })
							local rp = clampPositionToBounds(Vector3.new(nextWp.pos.X, fy + hipOffset + 0.4, nextWp.pos.Z), plan.bounds)
							owoModel:PivotTo(safeLookAtFlat(rp, rp + lastLookDir, lastLookDir))
							hrp.AssemblyLinearVelocity = Vector3.zero
							lastProgressPos = rp
							owoPos = rp
						end
					end
				elseif stuckSeconds >= 2.60 and (now - lastRelocateAt) >= 2.2 then
					lastRelocateAt = now
					stuckSeconds = 0
					forcePathRecompute = true
					-- Pilih node patroli aman >= 20 stud dari seluruh pemain hidup
					local safePt: Vector3? = nil
					for _, pt in ipairs(patrolPoints) do
						local okDist = true
						for _, plr in ipairs(Players:GetPlayers()) do
							local ph = getAlivePlayerHrp(plr)
							if ph and (ph.Position - pt).Magnitude < 20 then
								okDist = false
								break
							end
						end
						if okDist then
							safePt = pt
							break
						end
					end
					if safePt then
						local fy = raycastSurfaceY(safePt, { owoModel })
						local rp = clampPositionToBounds(Vector3.new(safePt.X, fy + hipOffset + 0.4, safePt.Z), plan.bounds)
						owoModel:PivotTo(safeLookAtFlat(rp, rp + lastLookDir, lastLookDir))
						hrp.AssemblyLinearVelocity = Vector3.zero
						lastProgressPos = rp
						owoPos = rp
					end
				end
			end
		else
			lastProgressPos = owoPos
			stuckSeconds = 0
		end

		-- Animasi Jalan / Lari
		local isChasingAnim = (aiState == "Chase")
		if horizSpeed > 0.6 then
			if isChasingAnim and runTrack and runTrack.Length > 0 then
				if walkTrack and walkTrack.IsPlaying then
					walkTrack:Stop(0.12)
				end
				if not runTrack.IsPlaying then
					runTrack:Play(0.12, 1.0, 1.45)
				end
				runTrack:AdjustSpeed(math.clamp(horizSpeed / 11.5, 1.0, 1.65))
			elseif (not isChasingAnim) and walkTrack and walkTrack.Length > 0 then
				if runTrack and runTrack.IsPlaying then
					runTrack:Stop(0.14)
				end
				if not walkTrack.IsPlaying then
					walkTrack:Play(0.14, 1.0, 1.0)
				end
				walkTrack:AdjustSpeed(math.clamp(horizSpeed / 9.5, 0.75, 1.35))
			else
				if isChasingAnim and runTrack and not runTrack.IsPlaying then
					runTrack:Play(0.12, 1.0, 1.45)
				elseif (not isChasingAnim) and walkTrack and not walkTrack.IsPlaying then
					walkTrack:Play(0.14, 1.0, 1.0)
				end
				local strideMult = if isChasingAnim then 1.65 else 1.1
				local strideAmp = if isChasingAnim then 58 else 28
				local kneeAmp = if isChasingAnim then 72 else 26
				local leanAngle = if isChasingAnim then -14 else -3
				local phaseAnim = runDist * strideMult
				if isR15MotorRig then
					local legStride = math.sin(phaseAnim) * math.rad(strideAmp)
					local rKneeBend = -math.max(0, math.sin(phaseAnim - 0.45)) * math.rad(kneeAmp)
					local lKneeBend = -math.max(0, math.sin(phaseAnim + math.pi - 0.45)) * math.rad(kneeAmp)
					local rArmSwing = -math.sin(phaseAnim) * math.rad(strideAmp * 0.9)
					local lArmSwing = math.sin(phaseAnim) * math.rad(strideAmp * 0.9)
					if joints["RightHip"] then
						joints["RightHip"].C0 = origC0["RightHip"] * CFrame.Angles(legStride, 0, 0)
					end
					if joints["LeftHip"] then
						joints["LeftHip"].C0 = origC0["LeftHip"] * CFrame.Angles(-legStride, 0, 0)
					end
					if joints["RightKnee"] then
						joints["RightKnee"].C0 = origC0["RightKnee"] * CFrame.Angles(rKneeBend, 0, 0)
					end
					if joints["LeftKnee"] then
						joints["LeftKnee"].C0 = origC0["LeftKnee"] * CFrame.Angles(lKneeBend, 0, 0)
					end
					if joints["RightShoulder"] then
						joints["RightShoulder"].C0 = origC0["RightShoulder"] * CFrame.Angles(rArmSwing, 0, math.rad(-5))
					end
					if joints["LeftShoulder"] then
						joints["LeftShoulder"].C0 = origC0["LeftShoulder"] * CFrame.Angles(lArmSwing, 0, math.rad(5))
					end
					if joints["Waist"] then
						joints["Waist"].C0 = origC0["Waist"] * CFrame.Angles(math.rad(leanAngle), math.sin(phaseAnim) * math.rad(6), 0)
					end
				elseif isR6Fallback then
					local legSwing = math.sin(phaseAnim) * math.rad(strideAmp)
					local armSwing = if isChasingAnim
						then (math.rad(82) + math.sin(phaseAnim * 1.15) * math.rad(28))
						else (math.sin(phaseAnim) * math.rad(26))
					if joints["Right Hip"] then
						joints["Right Hip"].C0 = origC0["Right Hip"] * CFrame.Angles(0, 0, legSwing)
					end
					if joints["Left Hip"] then
						joints["Left Hip"].C0 = origC0["Left Hip"] * CFrame.Angles(0, 0, legSwing)
					end
					if joints["Right Shoulder"] then
						joints["Right Shoulder"].C0 = origC0["Right Shoulder"] * CFrame.Angles(0, 0, armSwing)
					end
					if joints["Left Shoulder"] then
						joints["Left Shoulder"].C0 = origC0["Left Shoulder"] * CFrame.Angles(0, 0, -armSwing)
					end
				end
			end
		else
			if runTrack and runTrack.IsPlaying then
				runTrack:Stop(0.18)
			end
			if walkTrack and walkTrack.IsPlaying then
				walkTrack:Stop(0.18)
			end
		end

		for _, plr in ipairs(Players:GetPlayers()) do
			local pHrp = getAlivePlayerHrp(plr)
			if pHrp then
				local pNow = pHrp.Position
				if Vector3.new(pNow.X - owoPos.X, 0, pNow.Z - owoPos.Z).Magnitude <= catchDist and math.abs(pNow.Y - owoPos.Y) <= catchMaxY then
					handlePlayerCaughtByOwO(plr, pHrp)
					break
				end
			end
		end
	end)
end

local function startFlickerLoop(myToken: number, plan: BuildingPlan)
	stopFlickerLoop()
	flickerThread = task.spawn(function()
		while isActive and isInBuilding and myToken == sessionToken do
			task.wait(math.random(24, 34))
			if not (isActive and isInBuilding and myToken == sessionToken) then
				break
			end

			local buildingModel = EnvironmentService.FindBuildingModel(plan.building)
			local targetLights: { Light } = {}
			if buildingModel then
				for _, desc in ipairs(buildingModel:GetDescendants()) do
					if desc:IsA("PointLight") or desc:IsA("SurfaceLight") or desc:IsA("SpotLight") then
						if desc.Enabled then
							table.insert(targetLights, desc)
						end
					end
				end
			end

			local function setLightsEnabled(enabled: boolean)
				for _, light in ipairs(targetLights) do
					if light.Parent then
						light.Enabled = enabled
					end
				end
			end

			table.clear(currentlyDisabledLights)
			for _, light in ipairs(targetLights) do
				table.insert(currentlyDisabledLights, light)
			end

			setLightsEnabled(false)
			SanityService.ReduceAllActiveSanity(3)
			if not (isActive and isInBuilding and myToken == sessionToken) then
				restoreFlickeredLights()
				break
			end

			latestNote = "Lampu koridor " .. plan.building .. " berkedip! Tetap waspada terhadap Anomali OwO (-3% Sanity)."
			sendHudUpdate(false)
			if onBroadcastState then
				onBroadcastState()
			end

			task.wait(0.2)
			if not (isActive and isInBuilding and myToken == sessionToken) then
				restoreFlickeredLights()
				break
			end
			setLightsEnabled(true)
			task.wait(0.15)
			if not (isActive and isInBuilding and myToken == sessionToken) then
				restoreFlickeredLights()
				break
			end
			setLightsEnabled(false)

			task.wait(3.2)
			restoreFlickeredLights()
		end
	end)
end

-- Menggunakan motor ASLI yang sudah ada di Gedung A/B (tanpa klon asal di dalam gedung!).
-- Highlight awal = FALSE, baru menyala lagi setelah 3/3 bukti terkumpul!
local function setupBuildingReturnMotor(folder: Folder, plan: BuildingPlan): (ProximityPrompt, Highlight)
	local motors = findMotorsByLocation()
	local targetMotor = if plan.building == "Gedung A" then motors.gedungA else motors.gedungB
	local otherMotor = if plan.building == "Gedung A" then motors.gedungB else motors.gedungA

	if otherMotor then
		stripMotorDecorations(otherMotor)
	end

	if targetMotor then
		return attachMotorMarkersAndPrompt(
			targetMotor,
			"Kabur & Kembali ke Lobby",
			"Motor Patroli Satpam",
			false,
			true
		)
	end

	-- Fallback hanya jika di map Studio benar-benar tidak ditemukan objek motor di gedung tersebut
	local surfaceY = raycastSurfaceY(plan.motorParkPos, {})
	local fbMotor = buildFallbackMotorcycleModel(folder, Vector3.new(plan.motorParkPos.X, surfaceY, plan.motorParkPos.Z))
	return attachMotorMarkersAndPrompt(
		fbMotor,
		"Kabur & Kembali ke Lobby",
		"Motor Patroli Satpam",
		false,
		false
	)
end

local function spawnBuildingObjectives(plan: BuildingPlan, myToken: number): { UnlockedSpot }
	local folder = runtimeFolder
	if not folder then
		return {}
	end

	local buildingModel = EnvironmentService.FindBuildingModel(plan.building)

	-- 0. Pembatas gedung & pintu terkunci fisik Ruang A-209 / B-102
	spawnBuildingIsolationBarrier(folder, plan)
	spawnLockedRoomDoor(folder, buildingModel, plan, myToken)

	-- 1. Acak lokasi Kunci + 2 Bukti terbuka di ruangan valid gedung ini!
	local unlockedPool = buildRandomUnlockedSpotPool(buildingModel, plan)
	local shuffled: { UnlockedSpot } = table.clone(unlockedPool)
	for i = #shuffled, 2, -1 do
		local j = math.random(1, i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end

	local keySpot = shuffled[1] or { roomName = plan.keyRoomHint, pos = resolveObjectivePosition(buildingModel, plan.keyAnchorName, plan.keyFallbackPos) }
	activeKeyRoomHint = keySpot.roomName
	spawnKeyProp(plan, keySpot.pos, myToken)

	-- 2. Tiga Barang Bukti (2 terbuka di lokasi acak, 1 di dalam ruangan terkunci!)
	table.clear(activeEvidenceRoomHints)
	local unlockedIdx = 2
	for _, ev in ipairs(plan.evidences) do
		local evPos: Vector3
		local evHint: string
		if ev.requiresKey then
			evPos = resolveObjectivePosition(buildingModel, ev.triggerAnchorName, ev.fallbackPos)
			evHint = ev.roomHint
		else
			local chosenSpot = shuffled[unlockedIdx]
			unlockedIdx += 1
			if chosenSpot then
				evPos = chosenSpot.pos
				evHint = chosenSpot.roomName
			else
				evPos = resolveObjectivePosition(buildingModel, ev.triggerAnchorName, ev.fallbackPos)
				evHint = ev.roomHint
			end
		end
		activeEvidenceRoomHints[ev.id] = evHint

		local evModel, evPrompt = createInvestigationProp(
			folder,
			ev.id,
			evPos,
			ev.propKind,
			"Ambil Bukti",
			ev.title
		)
		local evPrimary = evModel.PrimaryPart
		InvestigationService.RegisterMarker({
			id = ev.id,
			building = plan.building,
			title = ev.title,
			triggerType = "Evidence",
			part = evPrimary,
			prompt = evPrompt,
			maxDistance = 12,
		})

		evPrompt.Triggered:Connect(function(player: Player)
			if myToken ~= sessionToken or collectedMap[ev.id] then
				return
			end
			if ev.requiresKey and not unlockedRoomOpened then
				fireSfx("DoorLocked", player)
				latestNote = "Ruang " .. plan.roomCode .. " masih terkunci! Pegang " .. plan.keyTitle .. " dan buka pintunya terlebih dahulu."
				sendHudUpdate(false)
				return
			end

			collectedMap[ev.id] = true
			collectedCount += 1
			evPrompt.Enabled = false

			InvestigationService.CollectEvidence(ev.id, player)
			InvestigationService.RecordFinding(player, plan.building, ev.title, ev.note)
			evModel:Destroy()
			fireSfx("EvidencePickup", nil)

			latestNote = ev.note
			pushJournalEntry(ev.title .. " (" .. evHint .. ")")

			if collectedCount >= #plan.evidences then
				-- Hidupkan kembali HIGHLIGHT hanya pada motor di gedung ini!
				if activeReturnMotorHighlight and activeReturnMotorHighlight.Parent then
					activeReturnMotorHighlight.Enabled = true
				end
				latestNote = "BUKTI 3/3 LENGKAP! Lari kembali ke Motor Patroli yang menyala di " .. plan.building .. " SEKARANG!"
				if cutsceneEvent then
					cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_FINAL_ALERT, {
						building = plan.building,
						roomCode = plan.roomCode,
					})
				end
			end

			sendHudUpdate(false)
			if onBroadcastState then
				onBroadcastState()
			end
		end)
	end

	-- 3. Motor Patroli di gedung terpilih (highlight MATI selama bukti belum 3/3!)
	local returnMotorPrompt, returnMotorHl = setupBuildingReturnMotor(folder, plan)
	activeReturnMotorHighlight = returnMotorHl

	returnMotorPrompt.Triggered:Connect(function(_player: Player)
		if myToken ~= sessionToken or not isInBuilding then
			return
		end
		if collectedCount < #plan.evidences then
			latestNote = string.format(
				"Bukti belum lengkap (%d/%d). Kumpulkan seluruh 3 barang bukti di %s sebelum kabur!",
				collectedCount,
				#plan.evidences,
				plan.building
			)
			sendHudUpdate(false)
			return
		end

		local escapedBuilding = plan.building
		local escapedRoom = plan.roomCode
		local finalCount = collectedCount

		isInBuilding = false
		isActive = false
		sessionToken += 1
		returnMotorPrompt.Enabled = false
		clearAllShift5DeadStates()
		stopOwOChase()
		stopFlickerLoop()
		clearRuntimeObjects()
		InventoryShopService.RemoveItemFromAllPlayers("Kunci")
		EnvironmentService.SetBuildingShift5Isolation(nil)
		EnvironmentService.SetBuildingTriggerPromptsEnabled(true)
		EnvironmentService.TeleportAllPlayersToPosSatpam()

		if cutsceneEvent then
			cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_CHASE_STOP, {})
			cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_HUD_UPDATE, { active = false })
			cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_ENDING, {
				building = escapedBuilding,
				roomCode = escapedRoom,
				collectedCount = finalCount,
				returnToLobby = true,
			})
		end

		if onInvestigationFinished then
			onInvestigationFinished("Ruang " .. escapedRoom .. " (" .. escapedBuilding .. ")", finalCount)
		end
	end)

	return unlockedPool
end

function Shift5InvestigationService.Init(
	cutsceneRemote: RemoteEvent?,
	broadcastCallback: () -> (),
	finishedCallback: (string, number) -> (),
	caughtByOwOCallback: ((string) -> ())?
)
	cutsceneEvent = cutsceneRemote
	onBroadcastState = broadcastCallback
	onInvestigationFinished = finishedCallback
	onPlayerCaughtByOwO = caughtByOwOCallback
	ensureOwOTemplatesCached()
	purgeStrayOwOsFromWorkspace()
end

function Shift5InvestigationService.IsActive(): boolean
	return isActive
end

function Shift5InvestigationService.SyncHudToPlayer(player: Player)
	if not cutsceneEvent or not isActive then
		return
	end
	cutsceneEvent:FireClient(player, RemoteNames.CUTSCENE.SHIFT5_HUD_UPDATE, buildHudPayload(false))
end

function Shift5InvestigationService.OnPlayerRemoving(player: Player)
	deadPlayersRespawnAt[player] = nil
	local th = deadPlayerRespawnThreads[player]
	deadPlayerRespawnThreads[player] = nil
	if th and th ~= coroutine.running() then
		pcall(task.cancel, th)
	end

	-- Anti-softlock: jika pemegang kunci keluar sebelum membuka pintu, munculkan kembali kuncinya!
	if isActive and isInBuilding and not unlockedRoomOpened and hasKey and keyHolderPlayer == player then
		local plan = activePlan
		local kPos = activeKeySpawnPos
		if plan and kPos then
			hasKey = false
			keyHolderPlayer = nil
			spawnKeyProp(plan, kPos, sessionToken)
			latestNote = "Pemegang kunci keluar dari permainan — " .. plan.keyTitle .. " telah dikembalikan ke " .. (if activeKeyRoomHint ~= "" then activeKeyRoomHint else plan.keyRoomHint) .. "!"
			sendHudUpdate(false)
			if onBroadcastState then
				onBroadcastState()
			end
		end
	end

	if isActive and isInBuilding and not owoAllDeadTriggered and activePlan then
		task.defer(function()
			if isActive and isInBuilding and not owoAllDeadTriggered and #Players:GetPlayers() > 0 then
				if countAlivePlayersInShift5() <= 0 then
					owoAllDeadTriggered = true
					local bName = if activePlan then activePlan.building else "Gedung"
					Shift5InvestigationService.Reset()
					if onPlayerCaughtByOwO then
						onPlayerCaughtByOwO(bName)
					end
				end
			end
		end)
	end
end

function Shift5InvestigationService.Reset()
	sessionToken += 1
	isActive = false
	isInBuilding = false
	activePlan = nil
	hasKey = false
	keyHolderPlayer = nil
	activeKeySpawnPos = nil
	activeBuildingSpawnPos = nil
	activeKeyRoomHint = ""
	table.clear(activeEvidenceRoomHints)
	unlockedRoomOpened = false
	collectedMap = {}
	collectedCount = 0
	latestNote = ""
	journalEntries = {}
	clearAllShift5DeadStates()
	stopOwOChase()
	stopFlickerLoop()
	clearRuntimeObjects()
	InventoryShopService.RemoveItemFromAllPlayers("Kunci")
	-- Pastikan tidak ada motor yang masih menyala highlight-nya saat keluar dari fase Shift 5
	local motors = findMotorsByLocation()
	if motors.posMotor then
		stripMotorDecorations(motors.posMotor)
	end
	if motors.gedungA then
		stripMotorDecorations(motors.gedungA)
	end
	if motors.gedungB then
		stripMotorDecorations(motors.gedungB)
	end
	purgeStrayOwOsFromWorkspace()
	EnvironmentService.SetBuildingShift5Isolation(nil)
	EnvironmentService.SetBuildingTriggerPromptsEnabled(true)
	if cutsceneEvent then
		cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_CHASE_STOP, {})
		cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_HUD_UPDATE, { active = false })
	end
end

function Shift5InvestigationService.StartInvestigationPhase()
	Shift5InvestigationService.Reset()
	ensureOwOTemplatesCached()
	purgeStrayOwOsFromWorkspace()
	InvestigationService.ResetEvidenceIds(ALL_SHIFT5_EVIDENCE_IDS)
	EnvironmentService.SetBuildingTriggerPromptsEnabled(false)

	sessionToken += 1
	local myToken = sessionToken

	local chosen: BuildingTarget = if math.random(1, 2) == 1 then "Gedung A" else "Gedung B"
	local plan = BUILDING_PLANS[chosen]
	activePlan = plan
	isActive = true
	isInBuilding = false
	latestNote = plan.briefingText
	journalEntries = {
		"Laporan gangguan malam di " .. chosen,
		"Target ruangan terkunci: Ruang " .. plan.roomCode,
		"Waspada: Anomali OwO berkeliaran di dalam " .. chosen .. "!",
	}

	EnvironmentService.SetBuildingShift5Isolation(chosen)

	local folder = Instance.new("Folder")
	folder.Name = "Shift5InvestigationRuntime"
	folder.Parent = Workspace
	runtimeFolder = folder

	local motors = findMotorsByLocation()
	if motors.gedungA then
		stripMotorDecorations(motors.gedungA)
	end
	if motors.gedungB then
		stripMotorDecorations(motors.gedungB)
	end

	local motorPrompt: ProximityPrompt
	local posMotorHl: Highlight
	if motors.posMotor then
		motorPrompt, posMotorHl = attachMotorMarkersAndPrompt(
			motors.posMotor,
			"Naik Motor ke " .. chosen,
			"Motor Patroli Satpam",
			true,
			true
		)
	else
		local fbMotor = buildFallbackMotorcycleModel(folder, MapWaypoints.MOTOR_PATROLI_POS_FALLBACK)
		motorPrompt, posMotorHl = attachMotorMarkersAndPrompt(
			fbMotor,
			"Naik Motor ke " .. chosen,
			"Motor Patroli Satpam",
			true,
			false
		)
	end

	motorPrompt.Triggered:Connect(function(_player: Player)
		if myToken ~= sessionToken or isInBuilding then
			return
		end
		-- Matikan & hapus highlight + prompt motor Pos Satpam saat pemain berangkat ke gedung!
		motorPrompt.Enabled = false
		posMotorHl.Enabled = false
		clearExternalMotorAttachments()
		if motors.posMotor then
			stripMotorDecorations(motors.posMotor)
		end
		isInBuilding = true

		if cutsceneEvent then
			cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_FADE_TELEPORT, {
				message = "Mengendarai Motor Patroli menuju " .. chosen .. "...",
				duration = 1.6,
			})
		end

		task.delay(0.8, function()
			if myToken ~= sessionToken or not isActive then
				return
			end
			local currentMotors = findMotorsByLocation()
			local targetBuildingMotor = if chosen == "Gedung A" then currentMotors.gedungA else currentMotors.gedungB
			local arrivalPos = computeSpawnNearMotor(targetBuildingMotor, plan.entrancePos, plan.entranceLookAt, plan.bounds)
			activeBuildingSpawnPos = arrivalPos
			teleportAllPlayers(arrivalPos, plan.entranceLookAt)
			local unlockedPool = spawnBuildingObjectives(plan, myToken)
			startFlickerLoop(myToken, plan)
			startOwOChase(plan, myToken, unlockedPool)
			latestNote = "⚠️ ANOMALI OwO BERKELIARAN DI " .. string.upper(chosen) .. "! Cari " .. plan.keyTitle .. " (" .. (if activeKeyRoomHint ~= "" then activeKeyRoomHint else plan.keyRoomHint) .. "), buka Ruang " .. plan.roomCode .. ", & kumpulkan 3 bukti!"
			pushJournalEntry("Tiba di " .. chosen .. " — Cari " .. plan.keyTitle .. " & 3 barang bukti")
			sendHudUpdate(false)
		end)
	end)

	sendHudUpdate(true)
end

return Shift5InvestigationService
