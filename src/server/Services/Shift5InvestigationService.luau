--!strict
-- Shift5InvestigationService.luau
-- Mengelola alur investigasi akhir Shift 5 secara penuh & anti-bug:
-- 1. Memilih 1 gedung (Gedung A atau Gedung B); gedung yang tidak terpilih TIDAK di-highlight dan diblokir aksesnya.
-- 2. Interaksi menggunakan Motor Supri di Pos Satpam -> Teleport ke pintu masuk gedung terpilih.
-- 3. Menempatkan 1 Kunci & 3 Barang Bukti HANYA di gedung terpilih + klon Motor Patroli untuk kabur.
-- 4. Mengaktifkan Anomali OwO di gedung terpilih yang mengejar pemain lebih cepat dari kecepatan lari pemain,
--    TIDAK bisa keluar ke gedung lain, dan TIDAK bisa nyangkut pada furnitur/benda sekitar (Pathfinding + Breadcrumb + Kinematic).
-- 5. Jika tertangkap OwO -> Audio "Sorry ye" + Cutscene -> Game Over.
-- 6. Jika lolos dengan 3/3 bukti ke Motor Patroli -> Layar gelap -> Kembali ke Lobby.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local MapWaypoints = require(Shared:WaitForChild("Constants"):WaitForChild("MapWaypoints"))
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local EnvironmentService = require(script.Parent:WaitForChild("EnvironmentService"))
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
		entrancePos = MapWaypoints.GEDUNG_A_ENTRANCE,
		entranceLookAt = Vector3.new(-945.18, 55.0, 143.32),
		motorParkPos = MapWaypoints.GEDUNG_A_MOTOR_PARK,
		owoFallbackSpawnPos = Vector3.new(-854.77, 56.5, 118.0),
		bounds = {
			minX = -1085,
			maxX = -690,
			minY = 32,
			maxY = 128,
			minZ = 22,
			maxZ = 346,
			barrierZ = 22,
		},
		keyId = "KEY_GA_209",
		keyTitle = "Kunci A-209",
		keyRoomHint = "Ruang Layanan Dokumen (Lt. 1)",
		keyAnchorName = "GA_L1_LayananDokumen",
		keyFallbackPos = Vector3.new(-993.85, 55.5, 143.07),
		briefingText = "Laporan darurat masuk dari Gedung A! Lampu koridor berkedip dan sosok Anomali OwO berkeliaran di dalam gedung. Naik Motor Patroli di samping Pos Satpam, kumpulkan 1 Kunci & 3 Bukti, lalu segera kabur!",
		evidences = {
			{
				id = "S5_GA_CATATAN",
				title = "Buku Absensi Malam",
				roomHint = "Meja Perpustakaan / Absensi (Lt. 1)",
				note = "Buku Absensi Malam ditemukan: Nama pengunjung yang ditolak di gerbang tercatat masuk gedung pukul 02:14.",
				triggerAnchorName = "GA_L1_Absensi",
				fallbackPos = Vector3.new(-809.23, 55.5, 121.08),
				requiresKey = false,
				propKind = "Book",
			},
			{
				id = "S5_GA_REKAMAN",
				title = "Flashdisk Rekaman CCTV",
				roomHint = "Ruang 101 / Server (Lt. 1)",
				note = "Flashdisk Rekaman CCTV ditemukan: Sosok berseragam satpam tampak berdiri diam di depan Ruang A-209 selama 2 jam.",
				triggerAnchorName = "GA_L1_ServerAnomaly",
				fallbackPos = Vector3.new(-878.79, 55.5, 112.99),
				requiresKey = false,
				propKind = "Recorder",
			},
			{
				id = "S5_GA_FOTO",
				title = "Foto Polaroid Insiden",
				roomHint = "Ruang Rapat A-209 (Lt. 2 - Terkunci)",
				note = "Foto Polaroid di Ruang A-209 ditemukan: Foto petugas satpam shift sebelumnya dengan wajah tercoret tinta hitam.",
				triggerAnchorName = "GA_L2_Rapat209",
				fallbackPos = Vector3.new(-981.89, 74.5, 144.12),
				requiresKey = true,
				propKind = "Photo",
			},
		},
	},
	["Gedung B"] = {
		building = "Gedung B",
		roomCode = "B-102",
		entrancePos = MapWaypoints.GEDUNG_B_ENTRANCE,
		entranceLookAt = Vector3.new(-1027.0, 39.5, -125.0),
		motorParkPos = MapWaypoints.GEDUNG_B_MOTOR_PARK,
		owoFallbackSpawnPos = Vector3.new(-1030.0, 41.0, -125.0),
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
		keyRoomHint = "Lounge Terbuka / Aula (Lt. 2)",
		keyAnchorName = "GB_L2_AulaEntry",
		keyFallbackPos = Vector3.new(-935.76, 58.5, -110.81),
		briefingText = "Laporan darurat masuk dari Gedung B! Terdengar suara langkah cepat Anomali OwO di sekitar Atrium & Lab B-102. Naik Motor Patroli di samping Pos Satpam, kumpulkan 1 Kunci & 3 Bukti, lalu segera kabur!",
		evidences = {
			{
				id = "S5_GB_CATATAN",
				title = "Notulensi Rapat Malam",
				roomHint = "Ruang B-102 Lab Komp (Lt. 1 - Terkunci)",
				note = "Notulensi Rapat di Ruang B-102 ditemukan: Kolom tanda tangan terakhir berisi tulisan merah 'JANGAN BUKA GERBANG'.",
				triggerAnchorName = "GB_L1_LogB102",
				fallbackPos = Vector3.new(-1032.24, 39.5, -66.23),
				requiresKey = true,
				propKind = "Book",
			},
			{
				id = "S5_GB_REKAMAN",
				title = "Rekaman Suara HP",
				roomHint = "Jembatan Tengah Atrium (Lt. 2)",
				note = "Rekaman Suara HP ditemukan: Terdengar suara meniru petugas satpam memanggil dari jembatan atrium Gedung B.",
				triggerAnchorName = "GB_L2_AtriumAnomaly",
				fallbackPos = Vector3.new(-1064.54, 58.5, -125.64),
				requiresKey = false,
				propKind = "Recorder",
			},
			{
				id = "S5_GB_FOTO",
				title = "Foto Kegiatan Lama",
				roomHint = "Sekretariat Himpunan (Lantai Bawah)",
				note = "Foto Kegiatan Lama ditemukan: Di latar belakang foto terlihat siluet tinggi bermata kosong di selasar himpunan.",
				triggerAnchorName = "GB_LB_SekreHimpunan",
				fallbackPos = Vector3.new(-1056.35, 24.5, -192.61),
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
local unlockedRoomOpened = false
local collectedMap: { [string]: boolean } = {}
local collectedCount = 0
local latestNote = ""
local journalEntries: { string } = {}

local runtimeFolder: Folder? = nil
local externalMotorAttachments: { Instance } = {}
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

local function ensureOwOTemplatesCached()
	if owoTemplatesCached then
		return
	end
	owoTemplatesCached = true

	local existingStore = ServerStorage:FindFirstChild("_ITK_OwOTemplates")
	local storeFolder: Folder
	if existingStore and existingStore:IsA("Folder") then
		storeFolder = existingStore
	else
		if existingStore then
			existingStore:Destroy()
		end
		local nf = Instance.new("Folder")
		nf.Name = "_ITK_OwOTemplates"
		nf.Parent = ServerStorage
		storeFolder = nf
	end
	owoTemplateFolder = storeFolder

	local foundModels: { Model } = {}
	local function scanForOwO(root: Instance)
		for _, desc in ipairs(root:GetDescendants()) do
			if desc:IsA("Model") and not desc:IsDescendantOf(storeFolder) then
				local low = string.lower(desc.Name)
				if string.find(low, "owo", 1, true) or string.find(low, "wowo", 1, true) then
					if desc:FindFirstChild("HumanoidRootPart") or desc:FindFirstChildOfClass("Humanoid") or desc:FindFirstChild("Head") then
						table.insert(foundModels, desc)
					end
				end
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

	-- Assign sisa model OwO jika ada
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
			m.Parent = storeFolder
		end
	end

	-- Jika hanya 1 model OwO yang ditemukan di Workspace (misal A_OwO saja), klon untuk gedung lainnya!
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
	return {
		active = true,
		openReportModal = openReportModal == true,
		inBuilding = isInBuilding,
		building = plan.building,
		roomCode = plan.roomCode,
		keyTitle = plan.keyTitle,
		keyRoomHint = plan.keyRoomHint,
		hasKey = hasKey,
		unlockedRoomOpened = unlockedRoomOpened,
		collectedCount = collectedCount,
		totalEvidence = #plan.evidences,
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

local function clearRuntimeObjects()
	for i = #externalMotorAttachments, 1, -1 do
		local inst = externalMotorAttachments[i]
		externalMotorAttachments[i] = nil
		if inst and inst.Parent then
			inst:Destroy()
		end
	end
	if runtimeFolder and runtimeFolder.Parent then
		runtimeFolder:Destroy()
	end
	runtimeFolder = nil
end

local function raycastSurfaceY(origin: Vector3, ignoreInstances: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = {}
	for _, inst in ipairs(ignoreInstances) do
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
	params.FilterDescendantsInstances = excludes
	params.IgnoreWater = true

	local hit = Workspace:Raycast(origin + Vector3.new(0, 3.0, 0), Vector3.new(0, -14.0, 0), params)
	if hit and hit.Position then
		return hit.Position.Y
	end
	return origin.Y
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
	local surfaceY = raycastSurfaceY(rawPos, ignoreList)
	return Vector3.new(rawPos.X, surfaceY + 0.12, rawPos.Z)
end

-- Mencari model 3D Motor Supri asli di dekat Pos Satpam
local function findPosMotorcycleModel(): Model?
	local preferredNames = { "Motor Supri", "MotorPatroliPos", "Motor Patroli", "Motor" }
	for _, mName in ipairs(preferredNames) do
		local found = Workspace:FindFirstChild(mName, true)
		if found and found:IsA("Model") and (not runtimeFolder or not found:IsDescendantOf(runtimeFolder)) then
			return found
		end
	end
	local interaktif = Workspace:FindFirstChild("Barang Interaktif")
	local searchRoot: Instance = interaktif or Workspace
	for _, desc in ipairs(searchRoot:GetDescendants()) do
		if desc:IsA("Model") and (not runtimeFolder or not desc:IsDescendantOf(runtimeFolder)) then
			local low = string.lower(desc.Name)
			if string.find(low, "motor", 1, true) and not string.find(low, "parkir", 1, true) then
				return desc
			end
		end
	end
	return nil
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

local function attachMotorMarkersAndPrompt(
	motorModel: Model,
	actionText: string,
	objectText: string,
	billboardTitle: string,
	trackAsExternal: boolean
): ProximityPrompt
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
	for _, oldName in ipairs({ "Shift5MotorPrompt", "Shift5MotorBillboard" }) do
		local old = resolvedAttach:FindFirstChild(oldName)
		if old then
			old:Destroy()
		end
	end
	local oldHl = motorModel:FindFirstChild("Shift5MotorHighlight")
	if oldHl then
		oldHl:Destroy()
	end

	local hl = Instance.new("Highlight")
	hl.Name = "Shift5MotorHighlight"
	hl.FillColor = Color3.fromRGB(251, 176, 59)
	hl.OutlineColor = Color3.fromRGB(255, 235, 140)
	hl.FillTransparency = 0.72
	hl.OutlineTransparency = 0.05
	hl.Adornee = motorModel
	hl.Parent = motorModel

	local bb = Instance.new("BillboardGui")
	bb.Name = "Shift5MotorBillboard"
	bb.Size = UDim2.new(0, 220, 0, 52)
	bb.StudsOffset = Vector3.new(0, 3.6, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 95
	bb.Parent = resolvedAttach

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = billboardTitle .. "\n▼"
	lbl.TextColor3 = Color3.fromRGB(251, 196, 78)
	lbl.TextStrokeTransparency = 0.2
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.Parent = bb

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
		table.insert(externalMotorAttachments, bb)
		table.insert(externalMotorAttachments, prompt)
	end

	return prompt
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

-- Prop 3D barang bukti / kunci HANYA di gedung yang terpilih
local function createInvestigationProp(
	parent: Instance,
	name: string,
	surfacePos: Vector3,
	propKind: PropKind,
	actionText: string,
	objectText: string,
	roomHint: string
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

	local pad = addPart("PadBase", Vector3.new(2.2, 0.12, 1.8), CFrame.new(0, 0.06, 0), Color3.fromRGB(36, 44, 54), Enum.Material.WoodPlanks, nil)
	local accentColor = Color3.fromRGB(229, 185, 82)

	if propKind == "Key" then
		accentColor = Color3.fromRGB(245, 196, 66)
		addPart("KeyRing", Vector3.new(0.14, 0.52, 0.52), CFrame.new(-0.42, 0.22, 0) * CFrame.Angles(0, 0, math.rad(90)), accentColor, Enum.Material.Metal, Enum.PartType.Cylinder)
		addPart("KeyShaft", Vector3.new(0.95, 0.12, 0.14), CFrame.new(0.18, 0.22, 0), accentColor, Enum.Material.Metal, nil)
		addPart("KeyTooth1", Vector3.new(0.14, 0.12, 0.26), CFrame.new(0.42, 0.22, 0.16), accentColor, Enum.Material.Metal, nil)
		addPart("KeyTooth2", Vector3.new(0.14, 0.12, 0.22), CFrame.new(0.60, 0.22, 0.14), accentColor, Enum.Material.Metal, nil)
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

	local hl = Instance.new("Highlight")
	hl.Name = "PropHighlight"
	hl.FillColor = accentColor
	hl.OutlineColor = Color3.fromRGB(255, 248, 215)
	hl.FillTransparency = 0.55
	hl.OutlineTransparency = 0.0
	hl.Adornee = model
	hl.Parent = model

	local bb = Instance.new("BillboardGui")
	bb.Name = "PropTag"
	bb.Size = UDim2.new(0, 200, 0, 44)
	bb.StudsOffset = Vector3.new(0, 2.3, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 58
	bb.Parent = pad

	local tagLbl = Instance.new("TextLabel")
	tagLbl.Size = UDim2.new(1, 0, 1, 0)
	tagLbl.BackgroundTransparency = 1
	tagLbl.Text = objectText .. "\n(" .. roomHint .. ")"
	tagLbl.TextColor3 = accentColor
	tagLbl.TextStrokeTransparency = 0.15
	tagLbl.Font = Enum.Font.GothamBold
	tagLbl.TextSize = 12
	tagLbl.Parent = bb

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad

	return model, prompt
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
			hrp.CFrame = targetCf
		end
	end
end

-- =========================================================================
-- ANOMALI OwO CHASE AI (Anti-Stuck, Lebih Cepat dari Pemain, Isolasi 1 Gedung)
-- =========================================================================
local function safeLookAtFlat(pos: Vector3, target: Vector3, fallbackDir: Vector3): CFrame
	local flatDiff = Vector3.new(target.X - pos.X, 0, target.Z - pos.Z)
	local dir = if flatDiff.Magnitude > 0.01 then flatDiff.Unit else fallbackDir
	if dir.Magnitude < 0.01 then
		dir = Vector3.new(0, 0, -1)
	end
	return CFrame.lookAt(pos, pos + dir)
end

local function findMotor6D(parent: Instance?, name: string): Motor6D?
	if not parent then
		return nil
	end
	local c = parent:FindFirstChild(name)
	if c and c:IsA("Motor6D") then
		return c
	end
	return nil
end

local function startOwOChase(plan: BuildingPlan, myToken: number)
	stopOwOChase()
	ensureOwOTemplatesCached()

	local folder = runtimeFolder
	if not folder then
		return
	end

	local template = owoTemplates[plan.building]
	local owoModel: Model = if template then template:Clone() else buildFallbackOwOModel("OwO_" .. plan.building)
	owoModel.Name = if plan.building == "Gedung A" then "A_OwO_Active" else "B_OwO_Active"

	local hrpInst = owoModel:FindFirstChild("HumanoidRootPart")
	local hrp: BasePart? = if hrpInst and hrpInst:IsA("BasePart")
		then hrpInst
		else (owoModel.PrimaryPart or owoModel:FindFirstChildWhichIsA("BasePart"))
	if not hrp then
		owoModel:Destroy()
		return
	end
	owoModel.PrimaryPart = hrp

	-- Konversi seluruh AnimationConstraint -> Motor6D standar R15 & hapus BallSocketConstraint ragdoll
	-- agar animasi lari R15 berjalan 100% luwes, tidak kaku, dan tidak nyangkut!
	for _, desc in ipairs(owoModel:GetDescendants()) do
		if desc:IsA("Script") or desc:IsA("LocalScript") or desc:IsA("ProximityPrompt") or desc:IsA("Highlight") then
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
	local chaseSpeed = if owoCfg then owoCfg.CHASE_SPEED else 20.5
	local catchDist = if owoCfg then owoCfg.CATCH_DISTANCE else 3.6
	local catchMaxY = if owoCfg then owoCfg.CATCH_MAX_Y_DIFF else 4.8
	local graceSec = if owoCfg then owoCfg.START_GRACE_SECONDS else 2.0
	local caughtDelay = if owoCfg then owoCfg.CAUGHT_TO_GAMEOVER_DELAY else 2.4

	local hum = owoModel:FindFirstChildOfClass("Humanoid")
	if not hum then
		local newHum = Instance.new("Humanoid")
		newHum.Parent = owoModel
		hum = newHum
	end
	local owoHum = hum :: Humanoid
	owoHum.WalkSpeed = chaseSpeed
	owoHum.JumpPower = 52
	owoHum.AutoRotate = true
	owoHum.PlatformStand = false
	owoHum.DisplayName = "Anomali OwO"
	owoHum.NameDisplayDistance = 30
	owoHum.HealthDisplayDistance = 0
	owoHum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	owoHum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)

	-- Tentukan posisi spawn OwO di dalam gedung terpilih (cukup jauh dari pintu masuk agar adil)
	local spawnBase = plan.owoFallbackSpawnPos
	local origPos = owoOriginalSpawnPos[plan.building]
	if origPos and isPositionInsideBounds(origPos, plan.bounds) then
		local distFromEntrance = (origPos - plan.entrancePos).Magnitude
		if distFromEntrance >= 35 then
			spawnBase = origPos
		end
	end
	spawnBase = clampPositionToBounds(spawnBase, plan.bounds)
	local hipOffset = if owoHum.HipHeight > 0.5 then (owoHum.HipHeight + hrp.Size.Y * 0.5) else 3.0
	local spawnSurfaceY = raycastSurfaceY(spawnBase, { owoModel })
	local owoPos = Vector3.new(spawnBase.X, spawnSurfaceY + hipOffset + 0.5, spawnBase.Z)
	owoModel:PivotTo(safeLookAtFlat(owoPos, plan.entrancePos, Vector3.new(0, 0, -1)))
	owoModel.Parent = folder
	activeOwOModel = owoModel

	-- Pastikan fisika OwO dikendalikan penuh oleh server tanpa lag/jitter
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	-- Muat animasi lari resmi R15 melalui Animator (berjalan mulus 60 FPS di Motor6D R15!)
	local animator = owoHum:FindFirstChildOfClass("Animator")
	if not animator then
		local newAnim = Instance.new("Animator")
		newAnim.Parent = owoHum
		animator = newAnim
	end

	local runTrack: AnimationTrack? = nil
	local isR6Fallback = (owoHum.RigType == Enum.HumanoidRigType.R6)
	if not isR6Fallback and animator then
		local runAnimObj = Instance.new("Animation")
		runAnimObj.Name = "OwORunAnim"
		runAnimObj.AnimationId = "rbxassetid://507767714" -- Animasi lari standar R15 Roblox
		runAnimObj.Parent = owoHum
		local okLoad, loaded = pcall(function()
			return (animator :: Animator):LoadAnimation(runAnimObj)
		end)
		if okLoad and loaded then
			loaded.Looped = true
			loaded.Priority = Enum.AnimationPriority.Action
			runTrack = loaded
		end
	end

	-- Simpan sendi Motor6D untuk animasi lari prosedural cadangan (jika animasi online belum sempat termuat atau rig R6)
	local joints: { [string]: Motor6D } = {}
	local origC0: { [string]: CFrame } = {}
	for _, desc in ipairs(owoModel:GetDescendants()) do
		if desc:IsA("Motor6D") then
			joints[desc.Name] = desc
			origC0[desc.Name] = desc.C0
		end
	end
	local isR15MotorRig = (joints["RightHip"] ~= nil and joints["LeftHip"] ~= nil)

	local hasSpottedPlayer = false

	-- Mulai musik "Memory of Me" + Soundboard acak di client!
	if cutsceneEvent then
		cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_CHASE_START, {
			building = plan.building,
			npcModel = owoModel,
		})
	end

	local chaseStartAt = os.clock() + graceSec
	local caughtTriggered = false
	local runDist = 0
	local lastLookDir = Vector3.new(0, 0, -1)

	-- Breadcrumb trail pemain + PathfindingService waypoints (dengan info lompat)
	type WaypointNode = {
		pos: Vector3,
		jump: boolean,
	}
	local breadcrumbs: { Vector3 } = {}
	local activeWaypoints: { WaypointNode } = {}
	local activeWaypointIdx = 1
	local lastPathSuccessAt = 0
	local lastBreadcrumbAt = 0
	local lastProgressPos = owoPos
	local stuckSeconds = 0
	local lastJumpAt = 0
	local lastRelocateAt = 0

	local function getTargetPlayerInBuilding(): (Player?, BasePart?)
		local bestPlr: Player? = nil
		local bestHrp: BasePart? = nil
		local bestDist = math.huge
		local curPos = hrp.Position
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr.Character
			local pHum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			local pHrpInst = if char then char:FindFirstChild("HumanoidRootPart") else nil
			local pHrp = if pHrpInst and pHrpInst:IsA("BasePart") then pHrpInst else nil
			if pHrp and (not pHum or pHum.Health > 0) then
				local d = (pHrp.Position - curPos).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlr = plr
					bestHrp = pHrp
				end
			end
		end
		return bestPlr, bestHrp
	end

	local function hasClearLineOfSight(fromPos: Vector3, toPos: Vector3): boolean
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local excludes: { Instance } = { owoModel }
		if runtimeFolder then
			table.insert(excludes, runtimeFolder)
		end
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr.Character then
				table.insert(excludes, plr.Character)
			end
		end
		params.FilterDescendantsInstances = excludes
		params.IgnoreWater = true
		local origin = fromPos + Vector3.new(0, 1.2, 0)
		local dest = toPos + Vector3.new(0, 1.2, 0)
		local hit = Workspace:Raycast(origin, dest - origin, params)
		return hit == nil
	end

	-- Worker Pathfinding Async (mengenali dinding, pintu, tangga, dan lantai 1-3!)
	activeOwOPathThread = task.spawn(function()
		while isActive and isInBuilding and myToken == sessionToken and not caughtTriggered do
			task.wait(0.35)
			if not (isActive and isInBuilding and myToken == sessionToken) or caughtTriggered or not hrp.Parent then
				break
			end
			if os.clock() < chaseStartAt then
				continue
			end
			local _, targetHrp = getTargetPlayerInBuilding()
			if targetHrp and targetHrp.Parent then
				local targetPos = clampPositionToBounds(targetHrp.Position, plan.bounds)
				local path = PathfindingService:CreatePath({
					AgentRadius = 1.6,
					AgentHeight = 5.2,
					AgentCanJump = true,
					AgentCanClimb = false,
					WaypointSpacing = 4.0,
				})
				local ok = pcall(function()
					path:ComputeAsync(hrp.Position, targetPos)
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
					end
				end
			end
		end
	end)

	-- Loop pengejaran fisika per-frame + deteksi nyangkut/terjun lantai 2-3 + animasi jalan + cek tertangkap
	activeOwOChaseConn = RunService.Heartbeat:Connect(function(rawDt: number)
		if
			caughtTriggered
			or not isActive
			or not isInBuilding
			or myToken ~= sessionToken
			or not owoModel.Parent
			or not hrp.Parent
		then
			if runTrack and runTrack.IsPlaying then
				runTrack:Stop(0.1)
			end
			if activeOwOChaseConn then
				activeOwOChaseConn:Disconnect()
				activeOwOChaseConn = nil
			end
			return
		end

		local dt = math.min(rawDt, 0.08)
		local now = os.clock()
		owoPos = hrp.Position

		-- 1. Pastikan pemain tetap berada di dalam area gedung terpilih (tidak bisa kabur ke gedung lain)
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr.Character
			local pHrpInst = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if pHrpInst and pHrpInst:IsA("BasePart") then
				if not isPositionInsideBounds(pHrpInst.Position, plan.bounds) then
					local safeY = raycastSurfaceY(plan.entrancePos, { owoModel })
					pHrpInst.CFrame = CFrame.new(plan.entrancePos.X, safeY + 3.4, plan.entrancePos.Z)
					latestNote = "Tetap berada di dalam area " .. plan.building .. "! Kumpulkan 3 bukti lalu kembali ke Motor Patroli!"
					sendHudUpdate(false)
				end
			end
		end

		-- Pastikan OwO juga tetap di dalam batas gedung (jika jatuh keluar map, kembalikan ke lantai pintu masuk)
		if not isPositionInsideBounds(owoPos, plan.bounds) then
			local safeY = raycastSurfaceY(plan.owoFallbackSpawnPos, { owoModel })
			local resetPos = Vector3.new(plan.owoFallbackSpawnPos.X, safeY + hipOffset + 0.5, plan.owoFallbackSpawnPos.Z)
			owoModel:PivotTo(CFrame.new(resetPos))
			hrp.AssemblyLinearVelocity = Vector3.zero
			owoPos = resetPos
		end

		-- Jeda singkat di awal agar pemain siap
		if now < chaseStartAt then
			if runTrack and runTrack.IsPlaying then
				runTrack:Stop(0.15)
			end
			return
		end

		local _, targetHrp = getTargetPlayerInBuilding()
		if not targetHrp then
			return
		end

		local targetPlayerPos = clampPositionToBounds(targetHrp.Position, plan.bounds)

		-- 2. Rekam breadcrumb jalur pemain (melewati pintu, tangga, maupun titik terjun lantai 2/3!)
		if (now - lastBreadcrumbAt) >= 0.14 then
			lastBreadcrumbAt = now
			local lastBc = breadcrumbs[#breadcrumbs]
			if not lastBc or (targetPlayerPos - lastBc).Magnitude >= 2.8 then
				table.insert(breadcrumbs, targetPlayerPos)
				if #breadcrumbs > 100 then
					table.remove(breadcrumbs, 1)
				end
			end
		end

		-- Hapus breadcrumb yang sudah dilewati OwO
		while #breadcrumbs > 0 and (breadcrumbs[1] - owoPos).Magnitude <= 5.0 do
			table.remove(breadcrumbs, 1)
		end

		-- 3. Pilih titik tujuan terbaik dengan pengecekan dinding (Line-of-Sight) & lantai!
		local goalPos = targetPlayerPos
		local shouldJump = false
		local directFlatDist = Vector3.new(targetPlayerPos.X - owoPos.X, 0, targetPlayerPos.Z - owoPos.Z).Magnitude
		local directDy = math.abs(targetPlayerPos.Y - owoPos.Y)
		local clearSight = (directFlatDist <= 22 and directDy <= 4.5 and hasClearLineOfSight(owoPos, targetPlayerPos))

		if clearSight then
			-- Terlihat langsung tanpa halangan dinding di lantai yang sama: langsung kejar!
			goalPos = targetPlayerPos
		elseif (now - lastPathSuccessAt) <= 1.8 and activeWaypointIdx <= #activeWaypoints then
			while activeWaypointIdx < #activeWaypoints do
				local wp = activeWaypoints[activeWaypointIdx]
				local wpFlat = Vector3.new(wp.pos.X - owoPos.X, 0, wp.pos.Z - owoPos.Z).Magnitude
				local wpDy = math.abs(wp.pos.Y - owoPos.Y)
				if wpFlat <= 3.6 and wpDy <= 4.5 then
					activeWaypointIdx += 1
				else
					break
				end
			end
			local curWp = activeWaypoints[activeWaypointIdx]
			if curWp then
				goalPos = curWp.pos
				shouldJump = curWp.jump
			else
				goalPos = targetPlayerPos
			end
		elseif #breadcrumbs > 0 then
			-- Jika pathfinding gagal (misal pemain baru terjun dari lantai 2/3), ikuti jejak breadcrumb pemain!
			goalPos = breadcrumbs[1]
			if (owoPos.Y - targetPlayerPos.Y) >= 6.0 and (now - lastJumpAt) >= 1.2 then
				-- Pemain di lantai lebih bawah: lompat melewati tepi/pagar jika mendekati jejak terjun!
				shouldJump = true
			end
		end

		-- 4. Gerakkan OwO dengan Humanoid:MoveTo (fisika nyata, mengenali dinding, tangga & gravitasi!)
		owoHum.WalkSpeed = chaseSpeed
		owoHum:MoveTo(goalPos)
		if shouldJump and (now - lastJumpAt) >= 0.85 then
			lastJumpAt = now
			owoHum.Jump = true
		end

		local vel = hrp.AssemblyLinearVelocity
		local horizSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		if horizSpeed > 0.5 then
			lastLookDir = Vector3.new(vel.X, 0, vel.Z).Unit
			runDist += horizSpeed * dt
		end

		-- 5. Anti-Nyangkut Cerdas (termasuk saat pemain terjun mendadak dari lantai 2/3 melewati pagar!)
		local movedFromProgress = (owoPos - lastProgressPos).Magnitude
		if movedFromProgress >= 2.2 then
			lastProgressPos = owoPos
			stuckSeconds = 0
		else
			stuckSeconds += dt
			if stuckSeconds >= 1.1 and (now - lastJumpAt) >= 0.95 then
				lastJumpAt = now
				owoHum.Jump = true
				-- Lewati waypoint yang terhalang / buang breadcrumb lama agar tidak terus menabrak tembok
				if activeWaypointIdx < #activeWaypoints then
					activeWaypointIdx += 1
				elseif #breadcrumbs > 1 then
					table.remove(breadcrumbs, 1)
				end
			end
			if stuckSeconds >= 2.6 and (now - lastRelocateAt) >= 3.5 then
				lastRelocateAt = now
				stuckSeconds = 0
				-- Cari titik lantai valid dari jejak pemain yang berjarak aman (14..32 stud dari pemain) agar OwO turun/pindah lantai dengan adil!
				local chosenReloc: Vector3? = nil
				for i = #breadcrumbs, 1, -1 do
					local bc = breadcrumbs[i]
					local dToPlr = (bc - targetPlayerPos).Magnitude
					if dToPlr >= 14 and dToPlr <= 34 then
						chosenReloc = bc
						break
					end
				end
				if not chosenReloc and #breadcrumbs > 0 then
					chosenReloc = breadcrumbs[1]
				end
				if chosenReloc then
					local floorY = raycastSurfaceY(chosenReloc, { owoModel })
					local relocPos = clampPositionToBounds(
						Vector3.new(chosenReloc.X, floorY + hipOffset + 0.5, chosenReloc.Z),
						plan.bounds
					)
					owoModel:PivotTo(safeLookAtFlat(relocPos, targetPlayerPos, lastLookDir))
					hrp.AssemblyLinearVelocity = Vector3.zero
					lastProgressPos = relocPos
					owoPos = relocPos
				end
			end
		end

		-- Cek pertama kali OwO melihat / mendekati pemain -> teriak "Hey antek-antek asing!"
		if not hasSpottedPlayer and directFlatDist <= 58 and directDy <= 8.5 then
			hasSpottedPlayer = true
			if cutsceneEvent then
				cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_OWO_SPOTTED, {
					building = plan.building,
				})
			end
		end

		-- 6. Sinkronkan animasi LARI OwO berdasarkan kecepatan gerak nyata!
		local animLoaded = (runTrack ~= nil and runTrack.Length > 0)
		if runTrack and animLoaded then
			if horizSpeed > 0.8 then
				if not runTrack.IsPlaying then
					runTrack:Play(0.12, 1.0, 1.45)
				end
				runTrack:AdjustSpeed(math.clamp(horizSpeed / 12.5, 1.05, 1.85))
			else
				if runTrack.IsPlaying then
					runTrack:Stop(0.18)
				end
			end
		else
			-- Mulai track di background agar otomatis mengambil alih begitu selesai load
			if runTrack and not runTrack.IsPlaying and horizSpeed > 0.8 then
				runTrack:Play(0.12, 1.0, 1.45)
			end
			-- Sementara itu, jalankan animasi LARI prosedural penuh (lutut menekuk, badan condong ke depan, tangan mengayun cepat!)
			local runPhase = runDist * 1.65
			if isR15MotorRig and horizSpeed > 0.8 then
				local legStride = math.sin(runPhase) * math.rad(58)
				local rKneeBend = -math.max(0, math.sin(runPhase - 0.45)) * math.rad(72)
				local lKneeBend = -math.max(0, math.sin(runPhase + math.pi - 0.45)) * math.rad(72)
				local rArmSwing = -math.sin(runPhase) * math.rad(56)
				local lArmSwing = math.sin(runPhase) * math.rad(56)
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
					joints["RightShoulder"].C0 = origC0["RightShoulder"] * CFrame.Angles(rArmSwing, 0, math.rad(-6))
				end
				if joints["LeftShoulder"] then
					joints["LeftShoulder"].C0 = origC0["LeftShoulder"] * CFrame.Angles(lArmSwing, 0, math.rad(6))
				end
				if joints["RightElbow"] then
					joints["RightElbow"].C0 = origC0["RightElbow"] * CFrame.Angles(math.rad(68), 0, 0)
				end
				if joints["LeftElbow"] then
					joints["LeftElbow"].C0 = origC0["LeftElbow"] * CFrame.Angles(math.rad(68), 0, 0)
				end
				if joints["Waist"] then
					joints["Waist"].C0 = origC0["Waist"] * CFrame.Angles(math.rad(-14), math.sin(runPhase) * math.rad(8), 0)
				end
			elseif isR6Fallback and horizSpeed > 0.8 then
				local legSwing = math.sin(runPhase) * math.rad(58)
				local armSwing = math.rad(82) + math.sin(runPhase * 1.15) * math.rad(28)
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

		-- 7. Cek apakah OwO berhasil menangkap pemain!
		local pNow = targetHrp.Position
		local catchFlatDist = Vector3.new(pNow.X - owoPos.X, 0, pNow.Z - owoPos.Z).Magnitude
		local catchYDiff = math.abs(pNow.Y - owoPos.Y)
		if catchFlatDist <= catchDist and catchYDiff <= catchMaxY then
			caughtTriggered = true
			if runTrack and runTrack.IsPlaying then
				runTrack:Stop(0.1)
			end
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

			-- Posisikan wajah OwO tepat di depan pemain untuk cutscene tertangkap + audio "Sorry ye"
			local frontDir = Vector3.new(targetHrp.CFrame.LookVector.X, 0, targetHrp.CFrame.LookVector.Z)
			if frontDir.Magnitude < 0.01 then
				frontDir = -lastLookDir
			else
				frontDir = frontDir.Unit
			end
			hrp.Anchored = true
			hrp.AssemblyLinearVelocity = Vector3.zero
			local caughtPos = pNow + frontDir * 2.2
			owoModel:PivotTo(safeLookAtFlat(caughtPos, pNow, -frontDir))

			if cutsceneEvent then
				cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_OWO_CAUGHT, {
					npcModel = owoModel,
					building = plan.building,
					duration = caughtDelay,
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
			SanityService.ReduceSanity(3)
			if not (isActive and isInBuilding and myToken == sessionToken) then
				restoreFlickeredLights()
				break
			end

			latestNote = "Lampu koridor " .. plan.building .. " berkedip! Tetap lari dari Anomali OwO (-3% Sanity)."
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

local function spawnParkedReturnMotor(folder: Folder, plan: BuildingPlan): ProximityPrompt
	local sourceMotor = findPosMotorcycleModel()
	local parkedMotor: Model
	local surfaceY = raycastSurfaceY(plan.motorParkPos, {})

	if sourceMotor then
		local cloned = sourceMotor:Clone()
		cloned.Name = "MotorPatroliGedung"
		for _, desc in ipairs(cloned:GetDescendants()) do
			if desc:IsA("ProximityPrompt") or desc:IsA("BillboardGui") or desc:IsA("Highlight") or desc:IsA("Script") or desc:IsA("LocalScript") then
				desc:Destroy()
			elseif desc:IsA("BasePart") then
				desc.Anchored = true
			end
		end
		local ok, _, boxSize = pcall(function()
			return cloned:GetBoundingBox()
		end)
		local halfH = if ok and boxSize then (boxSize.Y * 0.5) else 1.6
		cloned:PivotTo(CFrame.new(plan.motorParkPos.X, surfaceY + halfH, plan.motorParkPos.Z) * CFrame.Angles(0, math.rad(25), 0))
		cloned.Parent = folder
		parkedMotor = cloned
	else
		parkedMotor = buildFallbackMotorcycleModel(folder, Vector3.new(plan.motorParkPos.X, surfaceY, plan.motorParkPos.Z))
	end

	return attachMotorMarkersAndPrompt(
		parkedMotor,
		"Kabur & Kembali ke Lobby",
		"Motor Patroli Satpam",
		"MOTOR PATROLI — KABUR DARI GEDUNG",
		false
	)
end

local function spawnBuildingObjectives(plan: BuildingPlan, myToken: number)
	local folder = runtimeFolder
	if not folder then
		return
	end

	local buildingModel = EnvironmentService.FindBuildingModel(plan.building)

	-- 0. Pembatas gedung agar tidak bisa pindah ke gedung lain
	spawnBuildingIsolationBarrier(folder, plan)

	-- 1. Kunci Ruangan HANYA di dalam gedung terpilih
	local keyPos = resolveObjectivePosition(buildingModel, plan.keyAnchorName, plan.keyFallbackPos)
	local keyModel, keyPrompt = createInvestigationProp(
		folder,
		plan.keyId,
		keyPos,
		"Key",
		"Ambil Kunci",
		plan.keyTitle,
		plan.keyRoomHint
	)
	keyPrompt.Triggered:Connect(function(player: Player)
		if myToken ~= sessionToken or hasKey then
			return
		end
		hasKey = true
		keyPrompt.Enabled = false
		keyModel:Destroy()
		latestNote = plan.keyTitle .. " ditemukan di " .. plan.keyRoomHint .. ". Ruang " .. plan.roomCode .. " kini bisa dibuka!"
		pushJournalEntry(plan.keyTitle .. " ditemukan (" .. plan.keyRoomHint .. ")")
		InvestigationService.RecordFinding(player, plan.building, plan.keyTitle, latestNote)
		sendHudUpdate(false)
		if onBroadcastState then
			onBroadcastState()
		end
	end)

	-- 2. Tiga Barang Bukti HANYA di dalam gedung terpilih
	for _, ev in ipairs(plan.evidences) do
		local evPos = resolveObjectivePosition(buildingModel, ev.triggerAnchorName, ev.fallbackPos)
		local evModel, evPrompt = createInvestigationProp(
			folder,
			ev.id,
			evPos,
			ev.propKind,
			if ev.requiresKey then ("Buka Ruang " .. plan.roomCode .. " & Ambil Bukti") else "Ambil Bukti",
			ev.title,
			ev.roomHint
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
			if ev.requiresKey and not hasKey then
				latestNote = "Ruang " .. plan.roomCode .. " terkunci! Temukan " .. plan.keyTitle .. " di " .. plan.keyRoomHint .. " terlebih dahulu."
				sendHudUpdate(false)
				return
			end

			if ev.requiresKey then
				unlockedRoomOpened = true
			end
			collectedMap[ev.id] = true
			collectedCount += 1
			evPrompt.Enabled = false

			InvestigationService.CollectEvidence(ev.id, player)
			InvestigationService.RecordFinding(player, plan.building, ev.title, ev.note)
			evModel:Destroy()

			latestNote = ev.note
			pushJournalEntry(ev.title .. " (" .. ev.roomHint .. ")")

			if collectedCount >= #plan.evidences then
				latestNote = "BUKTI 3/3 LENGKAP! Lari kembali ke Motor Patroli di pintu masuk SEKARANG!"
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

	-- 3. Motor Patroli di teras gedung terpilih untuk kabur -> Layar gelap -> Kembali ke Lobby
	local returnMotorPrompt = spawnParkedReturnMotor(folder, plan)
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
		stopOwOChase()
		stopFlickerLoop()
		clearRuntimeObjects()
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

function Shift5InvestigationService.Reset()
	sessionToken += 1
	isActive = false
	isInBuilding = false
	activePlan = nil
	hasKey = false
	unlockedRoomOpened = false
	collectedMap = {}
	collectedCount = 0
	latestNote = ""
	journalEntries = {}
	stopOwOChase()
	stopFlickerLoop()
	clearRuntimeObjects()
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
	InvestigationService.ResetEvidenceIds(ALL_SHIFT5_EVIDENCE_IDS)
	EnvironmentService.SetBuildingTriggerPromptsEnabled(false)

	sessionToken += 1
	local myToken = sessionToken

	-- Pilih HANYA 1 gedung (Gedung A atau Gedung B)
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

	-- Pastikan gedung yang TIDAK terpilih tidak memiliki highlight / billboard / prompt apa pun!
	EnvironmentService.SetBuildingShift5Isolation(chosen)

	local folder = Instance.new("Folder")
	folder.Name = "Shift5InvestigationRuntime"
	folder.Parent = Workspace
	runtimeFolder = folder

	local posMotor = findPosMotorcycleModel()
	local motorPrompt: ProximityPrompt
	if posMotor then
		motorPrompt = attachMotorMarkersAndPrompt(
			posMotor,
			"Naik Motor ke " .. chosen,
			"Motor Patroli Satpam",
			"MOTOR PATROLI — MENUJU " .. string.upper(chosen),
			true
		)
	else
		local fbMotor = buildFallbackMotorcycleModel(folder, MapWaypoints.MOTOR_PATROLI_POS_FALLBACK)
		motorPrompt = attachMotorMarkersAndPrompt(
			fbMotor,
			"Naik Motor ke " .. chosen,
			"Motor Patroli Satpam",
			"MOTOR PATROLI — MENUJU " .. string.upper(chosen),
			false
		)
	end

	motorPrompt.Triggered:Connect(function(_player: Player)
		if myToken ~= sessionToken or isInBuilding then
			return
		end
		motorPrompt.Enabled = false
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
			teleportAllPlayers(plan.entrancePos, plan.entranceLookAt)
			spawnBuildingObjectives(plan, myToken)
			startFlickerLoop(myToken, plan)
			startOwOChase(plan, myToken)
			latestNote = "⚠️ ANOMALI OwO MENGEJARMU DI " .. string.upper(chosen) .. "! Cari " .. plan.keyTitle .. " (" .. plan.keyRoomHint .. ") & 3 bukti lalu kabur ke Motor!"
			pushJournalEntry("Tiba di " .. chosen .. " — Anomali OwO terdeteksi!")
			sendHudUpdate(false)
		end)
	end)

	sendHudUpdate(true)
end

return Shift5InvestigationService
