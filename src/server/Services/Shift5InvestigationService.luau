--!strict
-- Shift5InvestigationService.luau
-- Mengelola alur investigasi Shift 5:
-- 1. Pengunjung terakhir selesai -> memunculkan Laporan/Jurnal Penyelidikan di tengah layar.
-- 2. Interaksi menggunakan model 3D asli 'Motor Supri' di samping Pos Satpam (serta klon Motor Supri yang diparkir di teras gedung).
-- 3. Teleport ke pintu masuk asli Gedung A atau Gedung B + penempatan 1 Kunci & 3 Barang Bukti tepat di dalam ruangan gedung.
-- 4. Gangguan lampu berkedip -> Kembali ke Motor Supri -> Cutscene Ending & Laporan Selesai Shift 5.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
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

type BuildingPlan = {
	building: BuildingTarget,
	roomCode: string,
	entrancePos: Vector3,
	entranceLookAt: Vector3,
	motorParkPos: Vector3,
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
		keyId = "KEY_GA_209",
		keyTitle = "Kunci A-209",
		keyRoomHint = "Ruang Layanan Dokumen (Lt. 1)",
		keyAnchorName = "GA_L1_LayananDokumen",
		keyFallbackPos = Vector3.new(-993.85, 55.5, 143.07),
		briefingText = "Laporan darurat masuk dari Gedung A. Lampu koridor berkedip tidak wajar dan Ruang Rapat A-209 terkunci dari dalam. Pergi ke Gedung A menggunakan Motor Patroli di samping Pos Satpam.",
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
		keyId = "KEY_GB_102",
		keyTitle = "Kunci B-102",
		keyRoomHint = "Lounge Terbuka / Aula (Lt. 2)",
		keyAnchorName = "GB_L2_AulaEntry",
		keyFallbackPos = Vector3.new(-935.76, 58.5, -110.81),
		briefingText = "Laporan darurat masuk dari Gedung B. Terdengar suara langkah dan gangguan lampu dari sekitar Atrium serta Lab Komp B-102. Pergi ke Gedung B menggunakan Motor Patroli di samping Pos Satpam.",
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

-- Fallback bentuk motor sederhana jika dijalankan di map kosong tanpa Motor Supri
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
	bb.Size = UDim2.new(0, 210, 0, 52)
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
	prompt.HoldDuration = 0.6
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

-- Membuat prop 3D barang bukti / kunci yang autentik di dalam ruangan gedung (bukan kubus neon besar)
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

	-- Alas meja / map dokumen kecil agar terlihat jelas di atas lantai atau meja ruangan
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
	prompt.HoldDuration = 0.45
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

local function startFlickerLoop(myToken: number, plan: BuildingPlan)
	stopFlickerLoop()
	flickerThread = task.spawn(function()
		while isActive and isInBuilding and myToken == sessionToken do
			task.wait(math.random(25, 35))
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

			latestNote = "Lampu koridor " .. plan.building .. " berkedip dan padam sesaat! Tetap tenang (-3% Sanity)."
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

			task.wait(3.65)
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
		"Kembali ke Pos Satpam",
		"Motor Patroli Satpam",
		"MOTOR PATROLI — PULANG KE POS",
		false
	)
end

local function spawnBuildingObjectives(plan: BuildingPlan, myToken: number)
	local folder = runtimeFolder
	if not folder then
		return
	end

	local buildingModel = EnvironmentService.FindBuildingModel(plan.building)

	-- 1. Kunci Ruangan di dalam gedung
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
		latestNote = plan.keyTitle .. " ditemukan di " .. plan.keyRoomHint .. ". Ruang " .. plan.roomCode .. " kini bisa dibuka."
		pushJournalEntry(plan.keyTitle .. " ditemukan (" .. plan.keyRoomHint .. ")")
		InvestigationService.RecordFinding(player, plan.building, plan.keyTitle, latestNote)
		sendHudUpdate(false)
		if onBroadcastState then
			onBroadcastState()
		end
	end)

	-- 2. Tiga Barang Bukti di dalam ruangan gedung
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
				latestNote = "Seluruh bukti (3/3) berhasil diamankan! Segera kembali ke Motor Patroli di teras pintu masuk gedung!"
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

	-- 3. Klon Motor Supri yang terparkir di teras pintu masuk gedung untuk kembali ke Pos Satpam
	local returnMotorPrompt = spawnParkedReturnMotor(folder, plan)
	returnMotorPrompt.Triggered:Connect(function(_player: Player)
		if myToken ~= sessionToken or not isInBuilding then
			return
		end
		if collectedCount < #plan.evidences then
			latestNote = string.format(
				"Bukti belum lengkap (%d/%d). Kumpulkan seluruh 3 barang bukti di dalam %s sebelum kembali ke Pos Satpam!",
				collectedCount,
				#plan.evidences,
				plan.building
			)
			sendHudUpdate(false)
			return
		end

		isInBuilding = false
		isActive = false
		returnMotorPrompt.Enabled = false
		stopFlickerLoop()

		teleportAllPlayers(MapWaypoints.LOKET_STAND, MapWaypoints.LOKET_LOOK_AT)
		clearRuntimeObjects()
		EnvironmentService.SetBuildingTriggerPromptsEnabled(true)

		local summaryLabel = "Ruang " .. plan.roomCode .. " (" .. plan.building .. ")"
		if cutsceneEvent then
			cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_HUD_UPDATE, { active = false })
			cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_ENDING, {
				building = plan.building,
				roomCode = plan.roomCode,
				collectedCount = collectedCount,
				posCamPos = MapWaypoints.LOKET_STAND + Vector3.new(10, 4, -10),
				posCamLookAt = MapWaypoints.LOKET_LOOK_AT,
			})
		end

		if onInvestigationFinished then
			onInvestigationFinished(summaryLabel, collectedCount)
		end
	end)
end

function Shift5InvestigationService.Init(
	cutsceneRemote: RemoteEvent?,
	broadcastCallback: () -> (),
	finishedCallback: (string, number) -> ()
)
	cutsceneEvent = cutsceneRemote
	onBroadcastState = broadcastCallback
	onInvestigationFinished = finishedCallback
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
	stopFlickerLoop()
	clearRuntimeObjects()
	EnvironmentService.SetBuildingTriggerPromptsEnabled(true)
	if cutsceneEvent then
		cutsceneEvent:FireAllClients(RemoteNames.CUTSCENE.SHIFT5_HUD_UPDATE, { active = false })
	end
end

function Shift5InvestigationService.StartInvestigationPhase()
	Shift5InvestigationService.Reset()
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
	}

	local folder = Instance.new("Folder")
	folder.Name = "Shift5InvestigationRuntime"
	folder.Parent = Workspace
	runtimeFolder = folder

	-- Gunakan model 3D 'Motor Supri' asli di samping Pos Satpam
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
			latestNote = "Tiba di teras " .. chosen .. ". Masuk ke dalam gedung untuk mencari " .. plan.keyTitle .. " (" .. plan.keyRoomHint .. ") dan 3 barang bukti."
			pushJournalEntry("Tiba di pintu masuk " .. chosen)
			sendHudUpdate(false)
		end)
	end)

	-- Kirim openReportModal = true agar Jurnal/Laporan Penyelidikan muncul di TENGAH layar terlebih dahulu!
	sendHudUpdate(true)
end

return Shift5InvestigationService
