--!strict
-- VisitorService.luau
-- Service Server yang mengelola siklus pengunjung:
-- 1. Pembuatan antrean pengunjung tiap shift secara acak penuh (Full Random)
-- 2. Spawning model 3D Avatar R6 manusia lengkap + animasi jalan + penghindaran pemain
-- 3. Ceklis Catatan Shift ringkas (hanya garis besar pemeriksaan, dan item Telepon Asrama hanya muncul jika pengunjung berkaitan dengan asrama)
-- 4. Pencocokan nomor keypad Telepon Asrama (101, 201, 104, 105) dari objek landline phone

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CampusDatabase = require(Shared:WaitForChild("Config"):WaitForChild("CampusDatabase"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local MapWaypoints = require(Shared:WaitForChild("Constants"):WaitForChild("MapWaypoints"))
local R6AvatarBuilder = require(Shared:WaitForChild("Utilities"):WaitForChild("R6AvatarBuilder"))
local VisitorGenerator = require(Shared:WaitForChild("Utilities"):WaitForChild("VisitorGenerator"))

local EnvironmentService = require(script.Parent:WaitForChild("EnvironmentService"))

local VisitorService = {}

export type ChecklistItem = {
	id: number,
	label: string,
	status: "Belum" | "Dilakukan" | "Cocok" | "Janggal",
}

export type CurrentVisitorState = {
	profile: VisitorGenerator.VisitorProfile,
	model: Model?,
	arrivedAtLoket: boolean,
	cardRequested: boolean,
	cardRequestCount: number,
	reasonAsked: boolean,
	quirkAsked: boolean,
	checklist: { ChecklistItem },
	findingsNotes: { string },
	lastPhoneTranscript: string,
}

export type ClientVisitorData = {
	profile: VisitorGenerator.ClientVisitorProfile,
	arrivedAtLoket: boolean,
	cardRequested: boolean,
	cardRequestCount: number,
	checklist: { ChecklistItem },
	findingsNotes: { string },
	lastPhoneTranscript: string,
}

local activeNpcFolder: Folder? = nil
local visitorList: { VisitorGenerator.VisitorProfile } = {}
local shiftCampusData: VisitorGenerator.ShiftCampusData? = nil
local currentVisitorIndex = 0
local currentVisitor: CurrentVisitorState? = nil
local motionGeneration = 0
local activeMotionConnections: { RBXScriptConnection } = {}
local activeChaseStrikeHandler: ((striker: Player) -> boolean)? = nil

local function trackMotionConnection(conn: RBXScriptConnection)
	table.insert(activeMotionConnections, conn)
end

local function disconnectAllMotion()
	motionGeneration += 1
	activeChaseStrikeHandler = nil
	for i = #activeMotionConnections, 1, -1 do
		local conn = activeMotionConnections[i]
		activeMotionConnections[i] = nil
		if conn.Connected then
			conn:Disconnect()
		end
	end
end

local function safeFlatUnit(vec: Vector3, fallback: Vector3): Vector3
	local flat = Vector3.new(vec.X, 0, vec.Z)
	if flat.Magnitude > 0.001 then
		return flat.Unit
	end
	local fb = Vector3.new(fallback.X, 0, fallback.Z)
	if fb.Magnitude > 0.001 then
		return fb.Unit
	end
	return Vector3.new(0, 0, -1)
end

local function safeVec2Unit(vec: Vector2, fallback: Vector2): Vector2
	if vec.Magnitude > 0.001 then
		return vec.Unit
	end
	if fallback.Magnitude > 0.001 then
		return fallback.Unit
	end
	return Vector2.new(0, -1)
end

local function safeLookAt(pos: Vector3, lookAtPos: Vector3, fallbackDir: Vector3): CFrame
	local diff = lookAtPos - pos
	if diff.Magnitude > 0.001 then
		return CFrame.lookAt(pos, lookAtPos)
	end
	local dir = safeFlatUnit(fallbackDir, Vector3.new(0, 0, -1))
	return CFrame.lookAt(pos, pos + dir)
end

local function findBasePart(parent: Instance?, name: string): BasePart?
	if not parent then
		return nil
	end
	local child = parent:FindFirstChild(name)
	if child and child:IsA("BasePart") then
		return child
	end
	return nil
end

local function findMotor6D(parent: Instance?, name: string): Motor6D?
	if not parent then
		return nil
	end
	local child = parent:FindFirstChild(name)
	if child and child:IsA("Motor6D") then
		return child
	end
	return nil
end

-- Ceklis 5 poin ringkas bergaya clipboard verifikasi (poin 5 Asrama & CCTV muncul relevan/otomatis)
local function createFreshChecklist(profile: VisitorGenerator.VisitorProfile): { ChecklistItem }
	local labels = {
		"1. Kartu Identitas (KTM / KTP)",
		"2. Penampilan & Sikap",
		"3. Keperluan Masuk",
		"4. Data Laptop Kampus",
	}
	if profile.relatedDormCode ~= nil or profile.cctvHintText ~= nil or profile.causesCctvGlitch == true then
		table.insert(labels, "5. Asrama & CCTV")
	end

	local list: { ChecklistItem } = {}
	for i, lbl in ipairs(labels) do
		local item: ChecklistItem = {
			id = i,
			label = lbl,
			status = "Belum",
		}
		table.insert(list, item)
	end
	return list
end

local function ensureAsramaCctvChecklistItem(state: CurrentVisitorState)
	if #state.checklist < 5 then
		local item: ChecklistItem = {
			id = 5,
			label = "5. Asrama & CCTV",
			status = "Belum",
		}
		table.insert(state.checklist, item)
	end
end

local function addFindingNote(state: CurrentVisitorState, note: string)
	if note == "" then
		return
	end
	for _, existing in ipairs(state.findingsNotes) do
		if existing == note then
			return
		end
	end
	table.insert(state.findingsNotes, note)
end

local function setChecklistItemAutoDone(state: CurrentVisitorState, itemId: number)
	local item = state.checklist[itemId]
	if item and item.status == "Belum" then
		item.status = "Dilakukan"
	end
end

local function getGroundHrpY(npc: Model, x: number, z: number, fallbackY: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludeList: { Instance } = { npc }
	if activeNpcFolder then
		table.insert(excludeList, activeNpcFolder)
	end
	local promptsFolder = Workspace:FindFirstChild("InteractionPrompts")
	if promptsFolder then
		table.insert(excludeList, promptsFolder)
	end
	local beamFolder = EnvironmentService.GetTutorialBeamFolder()
	if beamFolder then
		table.insert(excludeList, beamFolder)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(excludeList, player.Character)
		end
	end
	params.FilterDescendantsInstances = excludeList
	params.IgnoreWater = true

	local rayOriginY = math.max(73.5, fallbackY + 2.5)
	local result = Workspace:Raycast(Vector3.new(x, rayOriginY, z), Vector3.new(0, -10, 0), params)
	if result and result.Position then
		return result.Position.Y + 3.0
	end
	return fallbackY
end

local function getPlayerAvoidanceOffset(npcPos: Vector3, forwardDir: Vector3): Vector2
	local avoidTarget = Vector2.zero
	local closestDist = 999
	local flatFwd = safeVec2Unit(Vector2.new(forwardDir.X, forwardDir.Z), Vector2.new(0, -1))

	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local hrp = findBasePart(char, "HumanoidRootPart")
		if hrp and (not hum or hum.Health > 0) then
			local diff = hrp.Position - npcPos
			local flatDiff = Vector2.new(diff.X, diff.Z)
			local dist = flatDiff.Magnitude

			if dist < 5.2 and dist < closestDist then
				closestDist = dist
				local dot = flatFwd:Dot(flatDiff)
				if dot > -0.5 then
					local sideCross = flatFwd.X * flatDiff.Y - flatFwd.Y * flatDiff.X
					local sideSign = if sideCross >= 0 then -1 else 1
					local pushAmount = math.clamp(4.5 - dist * 0.7, 1.8, 3.8)
					local rightVec = Vector2.new(flatFwd.Y, -flatFwd.X)
					avoidTarget = rightVec * (sideSign * pushAmount)
				end
			end
		end
	end

	return avoidTarget
end

local function walkVisitorPath(
	npc: Model,
	waypoints: { Vector3 },
	finalLookAt: Vector3,
	speedStudsPerSec: number,
	onDone: (() -> ())?
)
	if not npc or not npc.Parent or #waypoints < 2 then
		if onDone then
			onDone()
		end
		return
	end

	local rootPart = findBasePart(npc, "HumanoidRootPart") or npc.PrimaryPart
	if not rootPart then
		if onDone then
			onDone()
		end
		return
	end

	disconnectAllMotion()
	local myGen = motionGeneration

	local torso = npc:FindFirstChild("Torso")
	local rightHip = findMotor6D(torso, "Right Hip")
	local leftHip = findMotor6D(torso, "Left Hip")
	local rightShoulder = findMotor6D(torso, "Right Shoulder")
	local leftShoulder = findMotor6D(torso, "Left Shoulder")

	local origRightHipC0 = if rightHip then rightHip.C0 else CFrame.identity
	local origLeftHipC0 = if leftHip then leftHip.C0 else CFrame.identity
	local origRightShoulderC0 = if rightShoulder then rightShoulder.C0 else CFrame.identity
	local origLeftShoulderC0 = if leftShoulder then leftShoulder.C0 else CFrame.identity

	local function resetLimbs()
		if rightHip then
			rightHip.C0 = origRightHipC0
		end
		if leftHip then
			leftHip.C0 = origLeftHipC0
		end
		if rightShoulder then
			rightShoulder.C0 = origRightShoulderC0
		end
		if leftShoulder then
			leftShoulder.C0 = origLeftShoulderC0
		end
	end

	local segIndex = 1
	local segElapsed = 0
	local totalWalkDist = 0

	local startPos = waypoints[1]
	local nextPos = waypoints[2]
	local flatStart = Vector3.new(startPos.X, 0, startPos.Z)
	local flatNext = Vector3.new(nextPos.X, 0, nextPos.Z)
	local segLength = math.max(0.01, (flatNext - flatStart).Magnitude)
	local segDuration = segLength / math.max(1, speedStudsPerSec)
	local currentLookDir = safeFlatUnit(flatNext - flatStart, Vector3.new(0, 0, -1))
	local avoidOffset = Vector2.zero

	local conn: RBXScriptConnection? = nil
	conn = RunService.Heartbeat:Connect(function(rawDt: number)
		if myGen ~= motionGeneration or not npc or not npc.Parent or not rootPart or not rootPart.Parent then
			if conn and conn.Connected then
				conn:Disconnect()
			end
			return
		end

		local dt = math.min(rawDt, 0.1)
		segElapsed += dt
		totalWalkDist += dt * speedStudsPerSec
		local alpha = math.clamp(segElapsed / segDuration, 0, 1)

		local baseInterpX = startPos.X + (nextPos.X - startPos.X) * alpha
		local baseInterpZ = startPos.Z + (nextPos.Z - startPos.Z) * alpha
		local interpFallbackY = startPos.Y + (nextPos.Y - startPos.Y) * alpha

		local targetAvoid = getPlayerAvoidanceOffset(Vector3.new(baseInterpX, interpFallbackY, baseInterpZ), currentLookDir)
		avoidOffset = avoidOffset:Lerp(targetAvoid, math.clamp(dt * 6, 0, 1))

		local interpX = baseInterpX + avoidOffset.X
		local interpZ = baseInterpZ + avoidOffset.Y
		local groundY = getGroundHrpY(npc, interpX, interpZ, interpFallbackY)

		local targetDir = safeFlatUnit(flatNext - flatStart, currentLookDir)
		if avoidOffset.Magnitude > 0.3 then
			local detourVec = Vector2.new(flatNext.X - interpX, flatNext.Z - interpZ)
			if detourVec.Magnitude > 0.1 then
				local detourDir = safeVec2Unit(detourVec, Vector2.new(targetDir.X, targetDir.Z))
				targetDir = Vector3.new(detourDir.X, 0, detourDir.Y)
			end
		end
		currentLookDir = safeFlatUnit(currentLookDir:Lerp(targetDir, math.clamp(dt * 8, 0, 1)), targetDir)

		local stridePhase = totalWalkDist * 1.65
		local swingAngle = math.sin(stridePhase) * math.rad(36)
		local verticalBob = math.abs(math.cos(stridePhase)) * 0.08

		if rightHip then
			rightHip.C0 = origRightHipC0 * CFrame.Angles(0, 0, swingAngle)
		end
		if leftHip then
			leftHip.C0 = origLeftHipC0 * CFrame.Angles(0, 0, swingAngle)
		end
		if rightShoulder then
			rightShoulder.C0 = origRightShoulderC0 * CFrame.Angles(0, 0, -swingAngle * 0.75)
		end
		if leftShoulder then
			leftShoulder.C0 = origLeftShoulderC0 * CFrame.Angles(0, 0, -swingAngle * 0.75)
		end

		local posNow = Vector3.new(interpX, groundY + verticalBob, interpZ)
		rootPart.CFrame = safeLookAt(posNow, posNow + currentLookDir, currentLookDir)

		if alpha >= 1 then
			segIndex += 1
			if segIndex < #waypoints then
				startPos = waypoints[segIndex]
				nextPos = waypoints[segIndex + 1]
				flatStart = Vector3.new(startPos.X, 0, startPos.Z)
				flatNext = Vector3.new(nextPos.X, 0, nextPos.Z)
				segLength = math.max(0.01, (flatNext - flatStart).Magnitude)
				segDuration = segLength / math.max(1, speedStudsPerSec)
				segElapsed = 0
			else
				if conn and conn.Connected then
					conn:Disconnect()
				end
				conn = nil
				resetLimbs()
				local endY = getGroundHrpY(npc, nextPos.X, nextPos.Z, nextPos.Y)
				local finalPos = Vector3.new(nextPos.X, endY, nextPos.Z)
				local finalLook = Vector3.new(finalLookAt.X, endY, finalLookAt.Z)
				rootPart.CFrame = safeLookAt(finalPos, finalLook, currentLookDir)
				if onDone and myGen == motionGeneration then
					onDone()
				end
			end
		end
	end)
	if conn then
		trackMotionConnection(conn)
	end
end

local function spawnSingleVisitorModel(
	displayName: string,
	visitorType: string,
	anomalyType: string?,
	shirtColor: Color3,
	onInteract: (player: Player) -> (),
	onArrivedAtLoket: () -> ()
): Model
	if activeNpcFolder then
		activeNpcFolder:ClearAllChildren()
	end

	-- Selalu gunakan R6AvatarBuilder agar setiap pengunjung dihias lengkap sesuai outfit & tipe pengunjungnya
	local npc: Model = R6AvatarBuilder.Build(shirtColor, visitorType, anomalyType)
	npc.Name = displayName

	local rootPart: BasePart? = findBasePart(npc, "HumanoidRootPart")
		or npc.PrimaryPart
		or npc:FindFirstChildWhichIsA("BasePart")
	if rootPart then
		npc.PrimaryPart = rootPart
	end

	for _, desc in ipairs(npc:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = (desc == rootPart)
			desc.CanCollide = false
		elseif desc:IsA("LocalScript") or desc:IsA("Script") then
			desc:Destroy()
		end
	end

	local hum = npc:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayName = displayName .. " (" .. visitorType .. ")"
		hum.NameDisplayDistance = 35
		hum.HealthDisplayDistance = 0
		hum.PlatformStand = true
	end

	if rootPart then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = displayName .. " (" .. visitorType .. ")"
		prompt.ActionText = "Periksa Pengunjung"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Enabled = false
		prompt.Parent = rootPart

		EnvironmentService.RegisterVisitorPrompt(prompt)
		prompt.Triggered:Connect(onInteract)
	end

	local startY = getGroundHrpY(npc, MapWaypoints.SPAWN_OUTSIDE_GATE.X, MapWaypoints.SPAWN_OUTSIDE_GATE.Z, MapWaypoints.SPAWN_OUTSIDE_GATE.Y)
	local startPos = Vector3.new(MapWaypoints.SPAWN_OUTSIDE_GATE.X, startY, MapWaypoints.SPAWN_OUTSIDE_GATE.Z)
	if rootPart then
		rootPart.CFrame = safeLookAt(startPos, Vector3.new(MapWaypoints.ROAD_TURN_POINT.X, startY, MapWaypoints.ROAD_TURN_POINT.Z), Vector3.new(-1, 0, 0))
	end
	npc.Parent = activeNpcFolder

	local arrivalPath = {
		MapWaypoints.SPAWN_OUTSIDE_GATE,
		MapWaypoints.ROAD_TURN_POINT,
		MapWaypoints.LOKET_STAND,
	}

	walkVisitorPath(npc, arrivalPath, MapWaypoints.LOKET_LOOK_AT, 7.5, function()
		onArrivedAtLoket()
	end)

	return npc
end

function VisitorService.Init()
	local existingRig = Workspace:FindFirstChild("Rig", true)
	if existingRig and existingRig:IsA("Model") then
		existingRig:Destroy()
	end

	local existingFolder = Workspace:FindFirstChild("ActiveVisitors")
	if existingFolder and existingFolder:IsA("Folder") then
		existingFolder:ClearAllChildren()
		activeNpcFolder = existingFolder
	else
		if existingFolder then
			existingFolder:Destroy()
		end
		local npcFolder = Instance.new("Folder")
		npcFolder.Name = "ActiveVisitors"
		npcFolder.Parent = Workspace
		activeNpcFolder = npcFolder
	end
end

function VisitorService.CleanupAllVisitors()
	disconnectAllMotion()
	currentVisitor = nil
	EnvironmentService.RegisterVisitorPrompt(nil)
	EnvironmentService.SetLoketPromptActive(false)
	if activeNpcFolder then
		activeNpcFolder:ClearAllChildren()
	end
end

function VisitorService.PrepareShiftVisitors(visitorsPerShift: number, shiftNum: number): (number, number)
	VisitorService.CleanupAllVisitors()
	currentVisitorIndex = 0
	local generatedList, generatedCampusData = VisitorGenerator.GenerateShiftRoster(visitorsPerShift, shiftNum)
	visitorList = generatedList
	shiftCampusData = generatedCampusData

	local anomalyCount = 0
	for _, v in ipairs(visitorList) do
		if v.isAnomaly then
			anomalyCount += 1
		end
	end

	return #visitorList, anomalyCount
end

function VisitorService.GetShiftCampusData(): VisitorGenerator.ShiftCampusData?
	return shiftCampusData
end

function VisitorService.GetCurrentVisitor(): CurrentVisitorState?
	return currentVisitor
end

function VisitorService.GetCurrentVisitorIndex(): number
	return currentVisitorIndex
end

function VisitorService.HasRemainingVisitors(): boolean
	return currentVisitorIndex < #visitorList
end

function VisitorService.MarkCardRequested(): boolean
	if currentVisitor and currentVisitor.arrivedAtLoket then
		currentVisitor.cardRequested = true
		currentVisitor.cardRequestCount += 1
		setChecklistItemAutoDone(currentVisitor, 1)

		local c = currentVisitor.profile.card
		if currentVisitor.cardRequestCount >= 2 and c.mutatedNomorId and c.mutatedProdi then
			c.nomorId = c.mutatedNomorId
			c.prodiAtauUnit = c.mutatedProdi
		end
		addFindingNote(currentVisitor, string.format("Kartu: %s (%s: %s)", c.nama, c.labelNomorId, c.nomorId))
		return true
	end
	return false
end

function VisitorService.MarkReasonAsked(): boolean
	if currentVisitor and currentVisitor.arrivedAtLoket then
		currentVisitor.reasonAsked = true
		setChecklistItemAutoDone(currentVisitor, 3)
		addFindingNote(currentVisitor, currentVisitor.profile.findingNote)
		return true
	end
	return false
end

function VisitorService.MarkQuirkAsked(_subCategory: string?): boolean
	if currentVisitor and currentVisitor.arrivedAtLoket then
		currentVisitor.quirkAsked = true
		setChecklistItemAutoDone(currentVisitor, 2)
		return true
	end
	return false
end

function VisitorService.MarkFacilityChecked(facilityType: "Laptop" | "CCTV")
	if not currentVisitor or not currentVisitor.arrivedAtLoket then
		return
	end
	if facilityType == "Laptop" then
		setChecklistItemAutoDone(currentVisitor, 4)
	elseif facilityType == "CCTV" then
		ensureAsramaCctvChecklistItem(currentVisitor)
		setChecklistItemAutoDone(currentVisitor, 5)
	end
end

function VisitorService.ToggleChecklistItemStatus(itemId: number, desiredStatus: string?): boolean
	if not currentVisitor or not currentVisitor.arrivedAtLoket then
		return false
	end
	if type(itemId) ~= "number" or itemId < 1 or math.floor(itemId) ~= itemId then
		return false
	end
	local item = currentVisitor.checklist[itemId]
	if not item then
		return false
	end

	if desiredStatus == "Cocok" then
		item.status = if item.status == "Cocok" then "Dilakukan" else "Cocok"
	elseif desiredStatus == "Janggal" then
		item.status = if item.status == "Janggal" then "Dilakukan" else "Janggal"
	else
		if item.status == "Belum" or item.status == "Dilakukan" then
			item.status = "Cocok"
		elseif item.status == "Cocok" then
			item.status = "Janggal"
		else
			item.status = "Dilakukan"
		end
	end
	return true
end

-- Menghubungi kamar asrama menggunakan nomor keypad yang diketik pemain (101, 201, 104, 105)
-- Menampilkan status panggilan secara jelas: TERHUBUNG (beserta balasan penghuni), GAGAL TERHUBUNG, atau SALAH NOMOR.
function VisitorService.CallDormRoom(dialedInput: string): string
	local cleanNum = string.gsub(dialedInput, "%s+", "")
	local activeAsramaList: { any } = if shiftCampusData and shiftCampusData.PenghuniAsrama
		then shiftCampusData.PenghuniAsrama
		else CampusDatabase.PenghuniAsrama

	local targetResident: any = nil
	local availablePhones: { string } = {}
	for _, r in ipairs(activeAsramaList) do
		table.insert(availablePhones, tostring(r.nomorTelepon))
		if r.nomorTelepon == cleanNum or ("0" .. r.nomorTelepon) == cleanNum or r.kodeKamar == cleanNum then
			targetResident = r
		end
	end

	-- 1. SALAH NOMOR (Nomor tidak terdaftar di interkom asrama pada shift ini)
	if not targetResident then
		local hintPhones = if #availablePhones > 0
			then ("Nomor terdaftar malam ini di Tab 1 Laptop: " .. table.concat(availablePhones, ", "))
			else "Tidak ada penghuni asrama yang dijadwalkan keluar/menerima tamu pada shift ini."
		return string.format(
			"❌ STATUS: SALAH NOMOR\nNomor [%s] tidak terdaftar di arsip asrama shift ini.\n(%s)",
			cleanNum,
			hintPhones
		)
	end

	local responseText = ""
	local isMatchedWithCurrentVisitor = false

	if currentVisitor and currentVisitor.arrivedAtLoket then
		ensureAsramaCctvChecklistItem(currentVisitor)
		setChecklistItemAutoDone(currentVisitor, 5)
		local prof = currentVisitor.profile

		if prof.relatedDormCode == targetResident.kodeKamar then
			isMatchedWithCurrentVisitor = true
			if prof.isAnomaly and prof.anomalyType == "Mimic" then
				responseText = string.format(
					'✅ STATUS: TERHUBUNG (%s - No. %s)\n💬 Balasan %s: "Halo Pak Satpam?! Saya %s yang asli! Saya dari jam 20:00 di dalam kamar %s tidak pernah keluar! Jangan-jangan yang di depan loket Bapak itu peniru?!"',
					targetResident.kamar,
					targetResident.nomorTelepon,
					targetResident.nama,
					targetResident.nama,
					targetResident.kodeKamar
				)
				addFindingNote(currentVisitor, "📞 Telp " .. targetResident.nomorTelepon .. " (TERHUBUNG): Penghuni asli ADA DI KAMAR!")
			elseif not prof.isAnomaly and prof.visitorType == "Penghuni Asrama" then
				responseText = string.format(
					"📵 STATUS: GAGAL TERHUBUNG (TIDAK DIANGKAT)\nPanggilan ke %s (No. %s - %s) berdering panjang tetapi tidak ada yang mengangkat karena penghuni sedang berada di luar kamar / di loket.",
					targetResident.kamar,
					targetResident.nomorTelepon,
					targetResident.nama
				)
				addFindingNote(currentVisitor, "📞 Telp " .. targetResident.nomorTelepon .. " (GAGAL TERHUBUNG): Kamar kosong (Sedang di luar).")
			elseif not prof.isAnomaly and prof.visitorType == "Orang Tua / Wali" then
				responseText = string.format(
					'✅ STATUS: TERHUBUNG (%s - No. %s)\n💬 Balasan %s: "Halo Pak Satpam... iya benar, saya %s sedang demam di kamar %s. Bapak saya (Pak Suryo) memang saya minta datang mengantar obat."',
					targetResident.kamar,
					targetResident.nomorTelepon,
					targetResident.nama,
					targetResident.nama,
					targetResident.kodeKamar
				)
				addFindingNote(currentVisitor, "📞 Telp " .. targetResident.nomorTelepon .. " (TERHUBUNG): Bagas konfirmasi ayahnya datang.")
			else
				isMatchedWithCurrentVisitor = false
			end
		end
	end

	-- 2. Jika memanggil kamar asrama lain (atau saat belum cocok dengan pengunjung di loket)
	if not isMatchedWithCurrentVisitor or responseText == "" then
		if targetResident.statusTeleponDefault == "DiLuar" then
			responseText = string.format(
				"📵 STATUS: GAGAL TERHUBUNG (TIDAK DIANGKAT)\nPanggilan ke %s (No. %s - %s) berdering tetapi tidak diangkat. (%s)",
				targetResident.kamar,
				targetResident.nomorTelepon,
				targetResident.nama,
				targetResident.pesanTeleponDefault
			)
		else
			responseText = string.format(
				"✅ STATUS: TERHUBUNG (%s - No. %s)\n💬 Balasan: %s",
				targetResident.kamar,
				targetResident.nomorTelepon,
				targetResident.pesanTeleponDefault
			)
		end

		if currentVisitor and currentVisitor.arrivedAtLoket then
			addFindingNote(
				currentVisitor,
				"📞 Telp " .. targetResident.nomorTelepon .. " (" .. targetResident.kodeKamar .. ") dihubungi."
			)
		end
	end

	if currentVisitor then
		currentVisitor.lastPhoneTranscript = responseText
	end

	return responseText
end

function VisitorService.GetClientVisitorData(): ClientVisitorData?
	if not currentVisitor then
		return nil
	end
	return {
		profile = VisitorGenerator.SanitizeForClient(currentVisitor.profile, currentVisitor.cardRequested),
		arrivedAtLoket = currentVisitor.arrivedAtLoket,
		cardRequested = currentVisitor.cardRequested,
		cardRequestCount = currentVisitor.cardRequestCount,
		checklist = currentVisitor.checklist,
		findingsNotes = currentVisitor.findingsNotes,
		lastPhoneTranscript = currentVisitor.lastPhoneTranscript,
	}
end

function VisitorService.SpawnNextVisitor(
	onInteractVisitorLoket: (player: Player) -> (),
	onVisitorArrivedCallback: (profile: VisitorGenerator.VisitorProfile) -> ()
): CurrentVisitorState?
	if currentVisitor ~= nil or currentVisitorIndex >= #visitorList then
		return nil
	end

	currentVisitorIndex += 1
	local profile = visitorList[currentVisitorIndex]

	local newState: CurrentVisitorState = {
		profile = profile,
		model = nil,
		arrivedAtLoket = false,
		cardRequested = false,
		cardRequestCount = 0,
		reasonAsked = false,
		quirkAsked = false,
		checklist = createFreshChecklist(profile),
		findingsNotes = {},
		lastPhoneTranscript = "",
	}
	currentVisitor = newState

	newState.model = spawnSingleVisitorModel(
		profile.displayName,
		profile.visitorType,
		profile.anomalyType,
		profile.shirtColor,
		function(player: Player)
			if currentVisitor == newState and newState.arrivedAtLoket then
				onInteractVisitorLoket(player)
			end
		end,
		function()
			if currentVisitor == newState then
				newState.arrivedAtLoket = true
				EnvironmentService.SetLoketPromptActive(true)
				addFindingNote(newState, profile.displayName .. " (" .. profile.visitorType .. ")")
				onVisitorArrivedCallback(profile)
			end
		end
	)

	return newState
end

function VisitorService.TakeCurrentVisitorForDecision(): CurrentVisitorState?
	local activeVis = currentVisitor
	currentVisitor = nil
	return activeVis
end

function VisitorService.DismissVisitor(npc: Model?, accepted: boolean, onFinished: () -> ())
	EnvironmentService.RegisterVisitorPrompt(nil)
	EnvironmentService.SetLoketPromptActive(false)
	if not npc or not npc.Parent then
		onFinished()
		return
	end

	for _, desc in ipairs(npc:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			desc:Destroy()
		end
	end

	if accepted then
		local acceptPath = {
			MapWaypoints.LOKET_STAND,
			MapWaypoints.ROAD_TURN_POINT,
			MapWaypoints.ACCEPT_CAMPUS_DEST,
		}
		walkVisitorPath(npc, acceptPath, MapWaypoints.ACCEPT_CAMPUS_DEST + Vector3.new(-10, 0, 0), 8.0, function()
			if npc and npc.Parent then
				npc:Destroy()
			end
			onFinished()
		end)
	else
		local rejectPath = {
			MapWaypoints.LOKET_STAND,
			MapWaypoints.ROAD_TURN_POINT,
			MapWaypoints.REJECT_OUTSIDE_DEST,
		}
		walkVisitorPath(npc, rejectPath, MapWaypoints.REJECT_OUTSIDE_DEST + Vector3.new(10, 0, 0), 8.0, function()
			if npc and npc.Parent then
				npc:Destroy()
			end
			onFinished()
		end)
	end
end

-- Transformasi visual horor saat anomali agresif bersiap menyerang pemain
local function morphNpcIntoAggressiveHorror(npc: Model)
	local head = findBasePart(npc, "Head")
	if head then
		head.Color = Color3.fromRGB(165, 160, 160)
		local eyeL = Instance.new("Part")
		eyeL.Name = "HorrorEyeL"
		eyeL.Size = Vector3.new(0.18, 0.14, 0.1)
		eyeL.Color = Color3.fromRGB(255, 25, 25)
		eyeL.Material = Enum.Material.Neon
		eyeL.CanCollide = false
		eyeL.Massless = true
		eyeL.Anchored = false
		eyeL.Parent = npc
		local wL = Instance.new("Weld")
		wL.Part0 = head
		wL.Part1 = eyeL
		wL.C0 = CFrame.new(-0.22, 0.15, -0.58)
		wL.Parent = eyeL

		local eyeR = Instance.new("Part")
		eyeR.Name = "HorrorEyeR"
		eyeR.Size = Vector3.new(0.18, 0.14, 0.1)
		eyeR.Color = Color3.fromRGB(255, 25, 25)
		eyeR.Material = Enum.Material.Neon
		eyeR.CanCollide = false
		eyeR.Massless = true
		eyeR.Anchored = false
		eyeR.Parent = npc
		local wR = Instance.new("Weld")
		wR.Part0 = head
		wR.Part1 = eyeR
		wR.C0 = CFrame.new(0.22, 0.15, -0.58)
		wR.Parent = eyeR

		-- Mulut menganga gelap untuk efek menggigit/menerkam
		local maw = Instance.new("Part")
		maw.Name = "HorrorMaw"
		maw.Size = Vector3.new(0.56, 0.36, 0.12)
		maw.Color = Color3.fromRGB(15, 5, 5)
		maw.Material = Enum.Material.SmoothPlastic
		maw.CanCollide = false
		maw.Massless = true
		maw.Anchored = false
		maw.Parent = npc
		local wM = Instance.new("Weld")
		wM.Part0 = head
		wM.Part1 = maw
		wM.C0 = CFrame.new(0, -0.22, -0.56)
		wM.Parent = maw
	end

	local hl = Instance.new("Highlight")
	hl.Name = "AggressiveHorrorHighlight"
	hl.FillColor = Color3.fromRGB(180, 15, 20)
	hl.OutlineColor = Color3.fromRGB(255, 45, 45)
	hl.FillTransparency = 0.55
	hl.OutlineTransparency = 0.1
	hl.Adornee = npc
	hl.Parent = npc
end

-- Cutscene sinematik: Anomali agresif berhenti, menoleh ke arah SATU pemain target, lalu mengejar (pintar menghindari rintangan) dan menerkam/menggigit lalu menghilang!
function VisitorService.ChaseAndAttackPlayer(
	npc: Model?,
	profile: VisitorGenerator.VisitorProfile,
	preferredTarget: Player?,
	isPlayerTargetable: ((player: Player) -> boolean)?,
	onChaseStart: (npcModel: Model, targetPlayer: Player?) -> (),
	onCaughtOrBitten: (npcModel: Model, victim: Player?) -> (),
	onCheckPentunganDefend: (defender: Player) -> boolean,
	onDefended: () -> ()
)
	disconnectAllMotion()
	EnvironmentService.RegisterVisitorPrompt(nil)
	EnvironmentService.SetLoketPromptActive(false)

	local targetNpc: Model
	if npc and npc.Parent then
		targetNpc = npc
	else
		targetNpc = R6AvatarBuilder.Build(profile.shirtColor, profile.visitorType, profile.anomalyType)
		targetNpc.Name = profile.displayName
		local rp = findBasePart(targetNpc, "HumanoidRootPart") or targetNpc.PrimaryPart
		if rp then
			local sy = getGroundHrpY(targetNpc, MapWaypoints.LOKET_STAND.X, MapWaypoints.LOKET_STAND.Z, MapWaypoints.LOKET_STAND.Y)
			rp.CFrame = CFrame.new(MapWaypoints.LOKET_STAND.X, sy, MapWaypoints.LOKET_STAND.Z)
		end
		targetNpc.Parent = activeNpcFolder
	end

	for _, desc in ipairs(targetNpc:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			desc:Destroy()
		end
	end

	local rootPart = findBasePart(targetNpc, "HumanoidRootPart") or targetNpc.PrimaryPart
	if not rootPart then
		onCaughtOrBitten(targetNpc, preferredTarget)
		return
	end

	local torso = targetNpc:FindFirstChild("Torso")
	local neck = findMotor6D(torso, "Neck")
	local rightHip = findMotor6D(torso, "Right Hip")
	local leftHip = findMotor6D(torso, "Left Hip")
	local rightShoulder = findMotor6D(torso, "Right Shoulder")
	local leftShoulder = findMotor6D(torso, "Left Shoulder")

	local origNeckC0 = if neck then neck.C0 else CFrame.identity
	local origRightHipC0 = if rightHip then rightHip.C0 else CFrame.identity
	local origLeftHipC0 = if leftHip then leftHip.C0 else CFrame.identity
	local origRightShoulderC0 = if rightShoulder then rightShoulder.C0 else CFrame.identity
	local origLeftShoulderC0 = if leftShoulder then leftShoulder.C0 else CFrame.identity

	local function isTargetValid(player: Player?): (boolean, BasePart?)
		if not player or not player.Parent then
			return false, nil
		end
		if isPlayerTargetable and not isPlayerTargetable(player) then
			return false, nil
		end
		local char = player.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		local hrp = findBasePart(char, "HumanoidRootPart")
		if hrp and (not hum or hum.Health > 0) then
			return true, hrp
		end
		return false, nil
	end

	-- Kunci HANYA 1 target hidup (prioritas pemain yang menerima pengunjung / terdekat)
	local lockedTarget: Player? = nil
	local function resolveSingleTarget(fromPos: Vector3): (Player?, BasePart?)
		local okLocked, lockedHrp = isTargetValid(lockedTarget)
		if okLocked and lockedHrp then
			return lockedTarget, lockedHrp
		end
		local okPref, prefHrp = isTargetValid(preferredTarget)
		if okPref and prefHrp then
			lockedTarget = preferredTarget
			return preferredTarget, prefHrp
		end
		local bestPlr: Player? = nil
		local bestHrp: BasePart? = nil
		local bestDist = math.huge
		for _, player in ipairs(Players:GetPlayers()) do
			local okP, hrp = isTargetValid(player)
			if okP and hrp then
				local d = (hrp.Position - fromPos).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlr = player
					bestHrp = hrp
				end
			end
		end
		lockedTarget = bestPlr
		return bestPlr, bestHrp
	end

	-- Raycast penghindaran dinding/furnitur untuk pergerakan mengejar yang tidak nyangkut
	local function steerAroundObstacles(curPos: Vector3, desiredDir: Vector3): Vector3
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local excludes: { Instance } = { targetNpc }
		if activeNpcFolder then
			table.insert(excludes, activeNpcFolder)
		end
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then
				table.insert(excludes, p.Character)
			end
		end
		params.FilterDescendantsInstances = excludes
		params.IgnoreWater = true

		local eye = curPos + Vector3.new(0, 0.3, 0)
		local centerHit = Workspace:Raycast(eye, desiredDir * 3.6, params)
		if not centerHit then
			return desiredDir
		end

		local angles = { 35, -35, 65, -65, 90, -90 }
		for _, deg in ipairs(angles) do
			local cf = CFrame.Angles(0, math.rad(deg), 0)
			local testDir = safeFlatUnit((cf:VectorToWorldSpace(desiredDir)), desiredDir)
			if not Workspace:Raycast(eye, testDir * 3.8, params) then
				return testDir
			end
		end
		return desiredDir
	end

	-- Langkah 1: Jalan beberapa langkah seolah masuk kampus, lalu mendadak berhenti!
	local fakeOutPoint = MapWaypoints.LOKET_STAND:Lerp(MapWaypoints.ROAD_TURN_POINT, 0.35)
	walkVisitorPath(targetNpc, { MapWaypoints.LOKET_STAND, fakeOutPoint }, MapWaypoints.ROAD_TURN_POINT, 7.5, function()
		if not targetNpc or not targetNpc.Parent or not rootPart or not rootPart.Parent then
			return
		end

		local chaseGen = motionGeneration
		local initialTarget, _ = resolveSingleTarget(rootPart.Position)
		morphNpcIntoAggressiveHorror(targetNpc)
		EnvironmentService.TriggerWeirdFlicker()
		onChaseStart(targetNpc, initialTarget)

		-- Langkah 2: Fase Reveal (1.4 detik) — Kepala miring tak wajar & berbalik badan menatap pemain target
		local revealDuration = math.max(0.1, GameConfig.CHASE.REVEAL_DURATION)
		local revealElapsed = 0
		local startCf = rootPart.CFrame

		local revealConn: RBXScriptConnection? = nil
		local chaseConn: RBXScriptConnection? = nil
		local chasePathThread: thread? = nil
		local chaseResolved = false

		local function stopPathThread()
			local t = chasePathThread
			chasePathThread = nil
			if t and t ~= coroutine.running() then
				pcall(task.cancel, t)
			end
		end

		local function playKnockbackDefend(towardPlayerDir: Vector3)
			stopPathThread()
			local knockbackStart = rootPart.Position
			local knockbackEnd = knockbackStart - towardPlayerDir * 10
			local kbElapsed = 0
			local kbConn: RBXScriptConnection? = nil
			kbConn = RunService.Heartbeat:Connect(function(rawKbDt: number)
				if chaseGen ~= motionGeneration or not targetNpc or not targetNpc.Parent or not rootPart or not rootPart.Parent then
					if kbConn and kbConn.Connected then
						kbConn:Disconnect()
					end
					return
				end
				local kbDt = math.min(rawKbDt, 0.1)
				kbElapsed += kbDt
				local kbAlpha = math.clamp(kbElapsed / 0.45, 0, 1)
				local kbXZ = knockbackStart:Lerp(knockbackEnd, kbAlpha)
				local kbY = getGroundHrpY(targetNpc, kbXZ.X, kbXZ.Z, knockbackStart.Y)
				local kbPos = Vector3.new(kbXZ.X, kbY, kbXZ.Z)
				rootPart.CFrame = safeLookAt(kbPos, kbPos + towardPlayerDir, towardPlayerDir)

				if kbAlpha >= 1 then
					if kbConn and kbConn.Connected then
						kbConn:Disconnect()
					end
					kbConn = nil
					if targetNpc and targetNpc.Parent then
						targetNpc:Destroy()
					end
					if chaseGen == motionGeneration then
						onDefended()
					end
				end
			end)
			if kbConn then
				trackMotionConnection(kbConn)
			end
		end

		activeChaseStrikeHandler = function(striker: Player): boolean
			if chaseResolved or chaseGen ~= motionGeneration or not targetNpc or not targetNpc.Parent or not rootPart or not rootPart.Parent then
				return false
			end
			local okStriker, strikerHrp = isTargetValid(striker)
			if not okStriker or not strikerHrp then
				return false
			end
			-- Pentungan hanya mengenai anomali jika jarak striker cukup dekat (<= 14 stud)
			local flatDiff = Vector3.new(strikerHrp.Position.X - rootPart.Position.X, 0, strikerHrp.Position.Z - rootPart.Position.Z)
			if flatDiff.Magnitude > 14.0 then
				return false
			end
			if not onCheckPentunganDefend(striker) then
				return false
			end
			chaseResolved = true
			activeChaseStrikeHandler = nil
			stopPathThread()
			if revealConn and revealConn.Connected then
				revealConn:Disconnect()
			end
			revealConn = nil
			if chaseConn and chaseConn.Connected then
				chaseConn:Disconnect()
			end
			chaseConn = nil

			local dir = safeFlatUnit(flatDiff, Vector3.new(0, 0, -1))
			playKnockbackDefend(dir)
			return true
		end

		revealConn = RunService.Heartbeat:Connect(function(rawDt: number)
			if chaseResolved or chaseGen ~= motionGeneration or not targetNpc or not targetNpc.Parent or not rootPart or not rootPart.Parent then
				if revealConn and revealConn.Connected then
					revealConn:Disconnect()
				end
				return
			end

			local dt = math.min(rawDt, 0.1)
			revealElapsed += dt
			local alpha = math.clamp(revealElapsed / revealDuration, 0, 1)
			local _, playerHrp = resolveSingleTarget(rootPart.Position)
			local targetLookPos = if playerHrp
				then Vector3.new(playerHrp.Position.X, rootPart.Position.Y, playerHrp.Position.Z)
				else Vector3.new(MapWaypoints.LOKET_LOOK_AT.X, rootPart.Position.Y, MapWaypoints.LOKET_LOOK_AT.Z)

			local desiredCf = safeLookAt(rootPart.Position, targetLookPos, Vector3.new(0, 0, -1))
			rootPart.CFrame = startCf:Lerp(desiredCf, alpha)

			if neck then
				local twitch = math.sin(revealElapsed * 24) * math.rad(12)
				neck.C0 = origNeckC0 * CFrame.Angles(0, twitch, math.rad(28 * alpha))
			end
			if rightShoulder and leftShoulder then
				rightShoulder.C0 = origRightShoulderC0 * CFrame.Angles(0, 0, math.rad(85 * alpha))
				leftShoulder.C0 = origLeftShoulderC0 * CFrame.Angles(0, 0, math.rad(-85 * alpha))
			end

			if alpha >= 1 then
				if revealConn and revealConn.Connected then
					revealConn:Disconnect()
				end
				revealConn = nil

				-- Langkah 3: Fase Sprint Mengejar SATU Target dengan Pathfinding + Penghindaran Rintangan!
				local chaseSpeed = GameConfig.CHASE.START_SPEED
				local chaseElapsed = 0
				local totalRunDist = 0
				local lastMoveDir = safeFlatUnit(rootPart.CFrame.LookVector, Vector3.new(0, 0, -1))
				local pathWaypoints: { Vector3 } = {}
				local pathWpIdx = 1
				local lastPathAt = 0

				chasePathThread = task.spawn(function()
					while not chaseResolved and chaseGen == motionGeneration and targetNpc.Parent and rootPart.Parent do
						local _, pHrp = resolveSingleTarget(rootPart.Position)
						if pHrp then
							local path = PathfindingService:CreatePath({
								AgentRadius = 1.6,
								AgentHeight = 5.0,
								AgentCanJump = false,
								WaypointSpacing = 3.5,
							})
							local ok = pcall(function()
								path:ComputeAsync(rootPart.Position, pHrp.Position)
							end)
							if ok and path.Status == Enum.PathStatus.Success then
								local raw = path:GetWaypoints()
								if #raw >= 2 then
									local pts: { Vector3 } = {}
									for i = 2, #raw do
										table.insert(pts, raw[i].Position)
									end
									pathWaypoints = pts
									pathWpIdx = 1
									lastPathAt = os.clock()
								end
							end
						end
						task.wait(0.32)
					end
				end)

				chaseConn = RunService.Heartbeat:Connect(function(rawChaseDt: number)
					if chaseResolved or chaseGen ~= motionGeneration or not targetNpc or not targetNpc.Parent or not rootPart or not rootPart.Parent then
						stopPathThread()
						if chaseConn and chaseConn.Connected then
							chaseConn:Disconnect()
						end
						return
					end

					local chaseDt = math.min(rawChaseDt, 0.1)
					chaseElapsed += chaseDt
					chaseSpeed = math.min(GameConfig.CHASE.MAX_SPEED, chaseSpeed + GameConfig.CHASE.ACCELERATION * chaseDt)
					totalRunDist += chaseSpeed * chaseDt

					local victimPlr, pHrp = resolveSingleTarget(rootPart.Position)
					local targetPos = if pHrp then pHrp.Position else MapWaypoints.LOKET_PROMPT_POS
					local curPos = rootPart.Position
					local flatDiffToPlayer = Vector3.new(targetPos.X - curPos.X, 0, targetPos.Z - curPos.Z)
					local flatDist = flatDiffToPlayer.Magnitude

					local goalPos = targetPos
					if flatDist > 7.0 and (os.clock() - lastPathAt) <= 1.5 and pathWpIdx <= #pathWaypoints then
						while pathWpIdx < #pathWaypoints do
							local wp = pathWaypoints[pathWpIdx]
							local wpDist = Vector3.new(wp.X - curPos.X, 0, wp.Z - curPos.Z).Magnitude
							if wpDist <= 2.8 then
								pathWpIdx += 1
							else
								break
							end
						end
						if pathWaypoints[pathWpIdx] then
							goalPos = pathWaypoints[pathWpIdx]
						end
					end

					local rawDir = safeFlatUnit(Vector3.new(goalPos.X - curPos.X, 0, goalPos.Z - curPos.Z), lastMoveDir)
					local moveDir = if flatDist > 4.2 then steerAroundObstacles(curPos, rawDir) else rawDir
					lastMoveDir = moveDir
					local stepDist = math.min(flatDist, chaseSpeed * chaseDt)
					local nextXZ = curPos + moveDir * stepDist
					local groundY = getGroundHrpY(targetNpc, nextXZ.X, nextXZ.Z, targetPos.Y)

					local runPhase = totalRunDist * 2.4
					local legSwing = math.sin(runPhase) * math.rad(55)
					local armReach = math.rad(95) + math.sin(runPhase * 1.3) * math.rad(18)
					local bodyBob = math.abs(math.cos(runPhase)) * 0.14

					if rightHip then
						rightHip.C0 = origRightHipC0 * CFrame.Angles(0, 0, legSwing)
					end
					if leftHip then
						leftHip.C0 = origLeftHipC0 * CFrame.Angles(0, 0, legSwing)
					end
					if rightShoulder then
						rightShoulder.C0 = origRightShoulderC0 * CFrame.Angles(0, 0, armReach)
					end
					if leftShoulder then
						leftShoulder.C0 = origLeftShoulderC0 * CFrame.Angles(0, 0, -armReach)
					end
					if neck then
						local headJerk = math.sin(chaseElapsed * 32) * math.rad(14)
						neck.C0 = origNeckC0 * CFrame.Angles(math.rad(-12), headJerk, math.rad(22))
					end

					local newPos = Vector3.new(nextXZ.X, groundY + bodyBob, nextXZ.Z)
					rootPart.CFrame = safeLookAt(newPos, newPos + moveDir, moveDir)

					-- Cek apakah sudah mencapai jarak menerkam/menggigit SATU pemain target (atau waktu habis)
					if flatDist <= GameConfig.CHASE.CATCH_DISTANCE or chaseElapsed >= GameConfig.CHASE.MAX_CHASE_TIME then
						chaseResolved = true
						activeChaseStrikeHandler = nil
						stopPathThread()
						if chaseConn and chaseConn.Connected then
							chaseConn:Disconnect()
						end
						chaseConn = nil

						-- Jika pemain target sedang memegang Pentungan, pukul mundur anomali tepat saat ia menerkam!
						if victimPlr and onCheckPentunganDefend(victimPlr) then
							playKnockbackDefend(moveDir)
						else
							-- Posisikan tepat di depan wajah korban & animasikan menerkam, lalu anomali menghilang!
							onCaughtOrBitten(targetNpc, victimPlr)
							local biteElapsed = 0
							local biteConn: RBXScriptConnection? = nil
							biteConn = RunService.Heartbeat:Connect(function(rawBiteDt: number)
								if chaseGen ~= motionGeneration or not targetNpc or not targetNpc.Parent or not rootPart or not rootPart.Parent then
									if biteConn and biteConn.Connected then
										biteConn:Disconnect()
									end
									return
								end
								local biteDt = math.min(rawBiteDt, 0.1)
								biteElapsed += biteDt
								local _, curVictimHrp = isTargetValid(victimPlr)
								if not curVictimHrp and victimPlr and victimPlr.Character then
									curVictimHrp = findBasePart(victimPlr.Character, "HumanoidRootPart")
								end
								if curVictimHrp then
									local frontDir = safeFlatUnit(curVictimHrp.CFrame.LookVector, -moveDir)
									local lungeDist = 2.0 - math.abs(math.sin(biteElapsed * 16)) * 0.45
									local bitePos = curVictimHrp.Position + frontDir * lungeDist
									rootPart.CFrame = safeLookAt(
										bitePos,
										Vector3.new(curVictimHrp.Position.X, bitePos.Y, curVictimHrp.Position.Z),
										-frontDir
									)
								end
								if neck then
									local biteSnap = math.sin(biteElapsed * 24) * math.rad(22)
									local headRoll = math.cos(biteElapsed * 19) * math.rad(16)
									neck.C0 = origNeckC0 * CFrame.Angles(biteSnap, headRoll, math.rad(18))
								end
								if rightShoulder and leftShoulder then
									local clawGrab = math.rad(105) + math.sin(biteElapsed * 20) * math.rad(25)
									rightShoulder.C0 = origRightShoulderC0 * CFrame.Angles(0, math.rad(15), clawGrab)
									leftShoulder.C0 = origLeftShoulderC0 * CFrame.Angles(0, math.rad(-15), -clawGrab)
								end
								if biteElapsed >= GameConfig.CHASE.CAUGHT_TO_GAMEOVER_DELAY then
									if biteConn and biteConn.Connected then
										biteConn:Disconnect()
									end
									biteConn = nil
								end
							end)
							if biteConn then
								trackMotionConnection(biteConn)
							end
						end
					end
				end)
				if chaseConn then
					trackMotionConnection(chaseConn)
				end
			end
		end)
		if revealConn then
			trackMotionConnection(revealConn)
		end
	end)
end

function VisitorService.TryActivePentunganStrike(striker: Player): boolean
	if activeChaseStrikeHandler then
		return activeChaseStrikeHandler(striker)
	end
	return false
end

return VisitorService
