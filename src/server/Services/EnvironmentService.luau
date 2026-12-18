--!strict
-- EnvironmentService.luau
-- Service Server yang mengatur seluruh objek 3D lingkungan Pos Satpam & Kampus ITK di Workspace:
-- 1. Pembersihan script bawaan Free Model (Runtime / InputOverlay)
-- 2. Animasi 2 daun pintu Gerbang Utama ITK + Panah & Beam Tutorial
-- 3. Gardu Listrik (Workspace.Furnitur.Transformator), Highlight saat mati lampu, dan lampu Pos Satpam
-- 4. Interaksi 3D: Laptop Meja Depan, Telepon Asrama (landline phone), PC Monitor CCTV Belakang, dan Loket Pemeriksaan.

local GeometryService = game:GetService("GeometryService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local MapWaypoints = require(Shared:WaitForChild("Constants"):WaitForChild("MapWaypoints"))

local EnvironmentService = {}

type GatePartData = {
	part: BasePart,
	origCf: CFrame,
	origTransparency: number,
	origCanCollide: boolean,
	role: "LockOrChain" | "RightLeaf" | "LeftLeaf" | "StaticPost",
}

export type BuildingTriggerData = {
	part: BasePart,
	prompt: ProximityPrompt?,
	triggerType: "Evidence" | "AnomalyPoint" | "RoomEntry" | "CctvMount",
	evidenceId: string,
	building: "Gedung A" | "Gedung B",
	title: string,
	actionText: string,
	maxDistance: number,
}

export type EnvironmentCallbacks = {
	onOpenGateStartShift: (player: Player) -> (),
	onInteractLoket: (player: Player) -> (),
	onInteractLaptopData: (player: Player) -> (),
	onInteractPcCctv: (player: Player) -> (),
	onInteractPowerPanel: (player: Player) -> (),
	onInteractPhoneAsrama: (player: Player) -> (),
	onInteractWaterDispenser: (player: Player) -> (),
	onInteractCoffeeMachineRobux: (player: Player) -> (),
	onInteractPentunganRobux: (player: Player) -> (),
	onRegisterBuildingTrigger: ((triggerData: BuildingTriggerData) -> ())?,
	onInteractBuildingTrigger: ((player: Player, triggerData: BuildingTriggerData) -> ())?,
}

type SavedPosLight = {
	light: Light,
	origEnabled: boolean,
}

type FloorChevron = {
	unionPart: BasePart?,
	leftFallback: WedgePart?,
	rightFallback: WedgePart?,
}

type TutorialArrowEntry = {
	character: Model,
	container: Model,
	chevrons: { FloorChevron },
	lastFloorY: number?,
}

local gateParts: { GatePartData } = {}
local gateIsOpen = false
local gateAnimConn: RBXScriptConnection? = nil

local gatePromptNode: Part? = nil
local gatePrompt: ProximityPrompt? = nil
local gateArrowBillboard: BillboardGui? = nil
local tutorialBeamFolder: Folder? = nil
local tutorialArrowEntries: { TutorialArrowEntry } = {}
local tutorialUpdateConn: RBXScriptConnection? = nil
local cachedArrowTemplate: UnionOperation? = nil
local cachedArrowOffset: CFrame = CFrame.identity
local arrowTemplateBuilt = false
local arrowTemplateBuilding = false
local posLights: { SavedPosLight } = {}
local blackoutActive = false
local powerIndicatorLight: PointLight? = nil
local powerIndicatorPart: Part? = nil
local powerHighlight: Highlight? = nil
local loketPrompt: ProximityPrompt? = nil
local visitorPrompt: ProximityPrompt? = nil
local flickerToken = 0

type BuildingCctvMount = {
	building: "Gedung A" | "Gedung B",
	displayName: string,
	cf: CFrame,
}

local savedBuildingCallbacks: {
	onRegister: ((triggerData: BuildingTriggerData) -> ())?,
	onInteract: ((player: Player, triggerData: BuildingTriggerData) -> ())?,
} = {}
local boundTriggerParts: { [BasePart]: boolean } = {}
local watchedTriggerContainers: { [Instance]: boolean } = {}
local buildingWatcherConnected = false
local playersMovementLocked = false

type SavedShift5Visual = {
	inst: Instance,
	origEnabled: boolean,
}
local hiddenShift5Visuals: { SavedShift5Visual } = {}

local function cleanFreeModelScripts()
	Workspace:SetAttribute("runtime-object-defaults", true)
	ProximityPromptService.Enabled = true
	for _, child in ipairs(ProximityPromptService:GetChildren()) do
		child:Destroy()
	end
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if
			obj.Name == "Runtime"
			or obj.Name == "RuntimeInput"
			or obj.Name == "ScreenBuilder"
			or obj.Name == "ClosetDoorScript"
			or obj.Name == "Read me!"
		then
			obj:Destroy()
		elseif obj:IsA("Script") and obj.Name == "Script" and obj:FindFirstAncestor("Camera") then
			obj:Destroy()
		elseif obj:IsA("ClickDetector") and obj:FindFirstAncestor("Transformator") then
			obj:Destroy()
		end
	end
end

local function ensurePlayerCanMove(character: Model)
	task.defer(function()
		if not character.Parent then
			return
		end
		for _, part in ipairs(character:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Anchored = false
			end
		end
		local hum = character:FindFirstChildOfClass("Humanoid")
		if not hum then
			local waited = character:WaitForChild("Humanoid", 5)
			if waited and waited:IsA("Humanoid") then
				hum = waited
			end
		end
		if hum then
			hum.WalkSpeed = if playersMovementLocked then 0 else 16
			hum.JumpPower = if playersMovementLocked then 0 else 50
			hum.PlatformStand = false
			hum.Sit = false
		end
	end)
end

local function updatePosLightsState()
	local isPowerOn = not blackoutActive
	for _, entry in ipairs(posLights) do
		local l = entry.light
		if l and l.Parent then
			l.Enabled = if isPowerOn then entry.origEnabled else false
		end
	end
end

local function ensurePowerPanel(onRepairInteract: (Player) -> ()): ProximityPrompt
	local oldCustom = Workspace:FindFirstChild("GarduListrik", true)
	if oldCustom and oldCustom:IsA("Model") and oldCustom.Parent and oldCustom.Parent.Name == "Barang Interaktif" then
		oldCustom:Destroy()
	end

	local targetModel: Instance? = nil
	local attachPart: BasePart? = nil

	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("Model") and (desc.Name == "Transformator" or desc.Name == "Gardu" or desc.Name == "GarduListrik") then
			local powerBox = desc:FindFirstChild("PowerBox", true)
			if powerBox then
				targetModel = desc
				local doorPart = powerBox:FindFirstChild("Doorpart1", true)
				if doorPart and doorPart:IsA("BasePart") then
					attachPart = doorPart
				else
					attachPart = powerBox:FindFirstChildWhichIsA("BasePart", true)
				end
				break
			end
			local anyPart = desc:FindFirstChildWhichIsA("BasePart", true)
			if anyPart and anyPart.Position.Y < 90 and not targetModel then
				targetModel = desc
				attachPart = anyPart
			end
		end
	end

	if targetModel and not attachPart then
		if targetModel:IsA("BasePart") then
			attachPart = targetModel
		elseif targetModel:IsA("Model") then
			attachPart = targetModel.PrimaryPart or targetModel:FindFirstChildWhichIsA("BasePart", true)
		end
	end

	local resolvedTargetModel: Instance
	local resolvedAttachPart: BasePart
	if attachPart and targetModel then
		resolvedAttachPart = attachPart
		resolvedTargetModel = targetModel
	elseif attachPart then
		resolvedAttachPart = attachPart
		resolvedTargetModel = attachPart
	else
		local existingFolder = Workspace:FindFirstChild("Furnitur")
		local folder: Instance
		if existingFolder then
			folder = existingFolder
		else
			local newFolder = Instance.new("Folder")
			newFolder.Name = "Furnitur"
			newFolder.Parent = Workspace
			folder = newFolder
		end

		local panelModel = Instance.new("Model")
		panelModel.Name = "Transformator"

		local panelBox = Instance.new("Part")
		panelBox.Name = "TransformatorBase"
		panelBox.Size = Vector3.new(2.5, 3.5, 2.0)
		panelBox.CFrame = CFrame.new(MapWaypoints.FALLBACK_TRAFO_POS)
		panelBox.Color = Color3.fromRGB(60, 65, 72)
		panelBox.Material = Enum.Material.Metal
		panelBox.Anchored = true
		panelBox.CanCollide = true
		panelBox.Parent = panelModel

		panelModel.PrimaryPart = panelBox
		panelModel.Parent = folder
		resolvedTargetModel = panelModel
		resolvedAttachPart = panelBox
	end

	for _, child in ipairs(resolvedAttachPart:GetChildren()) do
		if child.Name == "PowerPrompt" or child.Name == "GarduStatusLight" or child.Name == "GarduIndicatorPart" then
			child:Destroy()
		end
	end

	local indPart = Instance.new("Part")
	indPart.Name = "GarduIndicatorPart"
	indPart.Size = Vector3.new(0.35, 0.35, 0.35)
	indPart.Position = resolvedAttachPart.Position + Vector3.new(0, 1.2, 0)
	indPart.Color = Color3.fromRGB(60, 220, 80)
	indPart.Material = Enum.Material.Neon
	indPart.Anchored = true
	indPart.CanCollide = false
	indPart.Parent = resolvedAttachPart
	powerIndicatorPart = indPart

	local light = Instance.new("PointLight")
	light.Name = "GarduStatusLight"
	light.Color = Color3.fromRGB(60, 220, 80)
	light.Brightness = 1.5
	light.Range = 10
	light.Parent = indPart
	powerIndicatorLight = light

	local oldHl = resolvedTargetModel:FindFirstChild("GarduHighlight")
	if oldHl then
		oldHl:Destroy()
	end

	local hl = Instance.new("Highlight")
	hl.Name = "GarduHighlight"
	hl.FillColor = Color3.fromRGB(255, 195, 40)
	hl.OutlineColor = Color3.fromRGB(255, 240, 100)
	hl.FillTransparency = 0.45
	hl.OutlineTransparency = 0
	hl.Enabled = false
	hl.Adornee = resolvedTargetModel
	hl.Parent = resolvedTargetModel
	powerHighlight = hl

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PowerPrompt"
	prompt.ObjectText = "Gardu Listrik"
	prompt.ActionText = "Perbaiki Panel Kabel"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = indPart

	prompt.Triggered:Connect(onRepairInteract)
	return prompt
end

local function ensureFrontDeskLaptop(): BasePart
	local existingLaptop = Workspace:FindFirstChild("Laptop", true)
	if existingLaptop then
		if existingLaptop:IsA("BasePart") then
			return existingLaptop
		elseif existingLaptop:IsA("Model") then
			local part = existingLaptop.PrimaryPart or existingLaptop:FindFirstChildWhichIsA("BasePart", true)
			if part then
				return part
			end
		end
	end

	local laptopModel = Instance.new("Model")
	laptopModel.Name = "Laptop"

	local base = Instance.new("Part")
	base.Name = "LaptopBase"
	base.Size = Vector3.new(1.8, 0.1, 1.3)
	base.CFrame = CFrame.new(MapWaypoints.FALLBACK_LAPTOP_POS)
	base.Color = Color3.fromRGB(40, 44, 52)
	base.Material = Enum.Material.SmoothPlastic
	base.Anchored = true
	base.CanCollide = false
	base.Parent = laptopModel

	laptopModel.PrimaryPart = base
	laptopModel.Parent = Workspace
	return base
end

local function createPromptNode(
	name: string,
	position: Vector3,
	objectText: string,
	actionText: string,
	holdDuration: number,
	callback: (Player) -> (),
	maxDist: number?
): (Part, ProximityPrompt)
	local existingFolder = Workspace:FindFirstChild("InteractionPrompts")
	local folder: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		if existingFolder then
			existingFolder:Destroy()
		end
		local newFolder = Instance.new("Folder")
		newFolder.Name = "InteractionPrompts"
		newFolder.Parent = Workspace
		folder = newFolder
	end

	local existing = folder:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end

	local node = Instance.new("Part")
	node.Name = name
	node.Size = Vector3.new(1, 1, 1)
	node.Position = position
	node.Anchored = true
	node.CanCollide = false
	node.CanQuery = false
	node.CanTouch = false
	node.Transparency = 1
	node.Parent = folder

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = objectText
	prompt.ActionText = actionText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = holdDuration
	prompt.MaxActivationDistance = maxDist or 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = node

	prompt.Triggered:Connect(callback)
	return node, prompt
end

local TUTORIAL_CHEVRON_COUNT = 7
local TUTORIAL_CHEVRON_START_DIST = 3.0
local TUTORIAL_CHEVRON_STEP_DIST = 3.8
local TUTORIAL_ARROW_HALF_WIDTH = 0.95
local TUTORIAL_ARROW_LENGTH = 1.45
local TUTORIAL_ARROW_HEIGHT = 0.08
local TUTORIAL_COLOR = Color3.fromRGB(255, 228, 45)

local function stopTutorialUpdateLoop()
	if tutorialUpdateConn then
		tutorialUpdateConn:Disconnect()
		tutorialUpdateConn = nil
	end
	for _, entry in ipairs(tutorialArrowEntries) do
		if entry.container and entry.container.Parent then
			entry.container:Destroy()
		end
	end
	table.clear(tutorialArrowEntries)
end

local function makeTutorialArrowHalf(name: string, parent: Instance): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = Vector3.new(TUTORIAL_ARROW_HEIGHT, TUTORIAL_ARROW_HALF_WIDTH + 0.02, TUTORIAL_ARROW_LENGTH)
	wedge.Color = TUTORIAL_COLOR
	wedge.Material = Enum.Material.Neon
	wedge.Transparency = 0.3
	wedge.Anchored = true
	wedge.CanCollide = false
	wedge.CanQuery = false
	wedge.CanTouch = false
	wedge.CastShadow = false
	wedge.Parent = parent
	return wedge
end

local function ensureUnionArrowTemplate()
	if arrowTemplateBuilt then
		return
	end
	while arrowTemplateBuilding do
		task.wait()
	end
	if arrowTemplateBuilt then
		return
	end
	arrowTemplateBuilding = true

	local tempFolder = Instance.new("Folder")
	tempFolder.Name = "_ArrowUnionTemp"
	tempFolder.Parent = Workspace

	local originCf = CFrame.new(0, 500, 0)
	local halfOffset = (TUTORIAL_ARROW_HALF_WIDTH * 0.5) - 0.005

	local leftHalf = makeTutorialArrowHalf("Left", tempFolder)
	leftHalf.CFrame = originCf * CFrame.new(-halfOffset, 0, 0) * CFrame.Angles(0, 0, math.rad(90))

	local rightHalf = makeTutorialArrowHalf("Right", tempFolder)
	rightHalf.CFrame = originCf * CFrame.new(halfOffset, 0, 0) * CFrame.Angles(0, 0, math.rad(-90))

	local unionOpResult: UnionOperation? = nil
	local ok, rawResult = pcall(function(): { Instance }
		return GeometryService:UnionAsync(leftHalf, { rightHalf }, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
	end)

	if ok and type(rawResult) == "table" then
		local first = (rawResult :: { unknown })[1]
		if typeof(first) == "Instance" and first:IsA("UnionOperation") then
			unionOpResult = first
		end
	end

	if unionOpResult then
		unionOpResult.UsePartColor = true
		unionOpResult.Color = TUTORIAL_COLOR
		unionOpResult.Material = Enum.Material.Neon
		unionOpResult.Transparency = 0.3
		unionOpResult.Anchored = true
		unionOpResult.CanCollide = false
		unionOpResult.CanQuery = false
		unionOpResult.CanTouch = false
		unionOpResult.CastShadow = false
		cachedArrowOffset = originCf:Inverse() * unionOpResult.CFrame
		unionOpResult.Parent = nil
		cachedArrowTemplate = unionOpResult
	end

	tempFolder:Destroy()
	arrowTemplateBuilt = true
	arrowTemplateBuilding = false
end

local function setChevronVisual(chev: FloorChevron, baseCf: CFrame, trans: number)
	if chev.unionPart then
		chev.unionPart.CFrame = baseCf * cachedArrowOffset
		chev.unionPart.Transparency = trans
	elseif chev.leftFallback and chev.rightFallback then
		local halfOffset = TUTORIAL_ARROW_HALF_WIDTH * 0.5
		chev.leftFallback.CFrame = baseCf * CFrame.new(-halfOffset, 0, 0) * CFrame.Angles(0, 0, math.rad(90))
		chev.rightFallback.CFrame = baseCf * CFrame.new(halfOffset, 0, 0) * CFrame.Angles(0, 0, math.rad(-90))
		chev.leftFallback.Transparency = trans
		chev.rightFallback.Transparency = trans
	end
end

local function hideChevron(chev: FloorChevron)
	if chev.unionPart then
		chev.unionPart.Transparency = 1
	end
	if chev.leftFallback then
		chev.leftFallback.Transparency = 1
	end
	if chev.rightFallback then
		chev.rightFallback.Transparency = 1
	end
end

local function updateTutorialChevrons()
	local promptNode = gatePromptNode
	if not tutorialBeamFolder or not promptNode or not gatePrompt or not gatePrompt.Enabled then
		stopTutorialUpdateLoop()
		if tutorialBeamFolder then
			tutorialBeamFolder:ClearAllChildren()
		end
		return
	end

	local excludeList: { Instance } = { tutorialBeamFolder }
	local promptsFolder = Workspace:FindFirstChild("InteractionPrompts")
	if promptsFolder then
		table.insert(excludeList, promptsFolder)
	end
	local visitorsFolder = Workspace:FindFirstChild("ActiveVisitors")
	if visitorsFolder then
		table.insert(excludeList, visitorsFolder)
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excludeList, plr.Character)
		end
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = excludeList
	rayParams.IgnoreWater = true

	local now = os.clock()

	for idx = #tutorialArrowEntries, 1, -1 do
		local entry = tutorialArrowEntries[idx]
		local char = entry.character
		local hrpInst = if char and char.Parent then char:FindFirstChild("HumanoidRootPart") else nil
		local hrp = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
		local hum = if char and char.Parent then char:FindFirstChildOfClass("Humanoid") else nil

		if not hrp or not entry.container.Parent then
			if entry.container and entry.container.Parent then
				entry.container:Destroy()
			end
			table.remove(tutorialArrowEntries, idx)
			continue
		end

		-- Lacak tinggi lantai tepat di bawah kaki pemain agar panah tidak pernah melompat ke atas meja/tembok/barang
		local footRay = Workspace:Raycast(hrp.Position, Vector3.new(0, -10, 0), rayParams)
		local isGrounded = hum ~= nil and hum.FloorMaterial ~= Enum.Material.Air
		if footRay and (hrp.Position.Y - footRay.Position.Y) <= 4.5 then
			if isGrounded or entry.lastFloorY == nil then
				entry.lastFloorY = footRay.Position.Y
			end
		end
		local playerFloorY = entry.lastFloorY or (if footRay then footRay.Position.Y else (hrp.Position.Y - 3.0))

		local delta = promptNode.Position - hrp.Position
		local flatDelta = Vector3.new(delta.X, 0, delta.Z)
		local flatDist = flatDelta.Magnitude
		local flatDir = if flatDist > 0.1 then flatDelta / flatDist else Vector3.new(1, 0, 0)

		for chevIdx, chev in ipairs(entry.chevrons) do
			local distAlong = TUTORIAL_CHEVRON_START_DIST + (chevIdx - 1) * TUTORIAL_CHEVRON_STEP_DIST
			if flatDist < 2.5 or distAlong > (flatDist - 1.5) then
				hideChevron(chev)
			else
				local samplePos = hrp.Position + flatDir * distAlong
				-- Raycast dimulai setinggi mata kaki (playerFloorY + 0.55) sehingga menembus benda penghalang dan tetap menempel di lantai
				local rayOrigin = Vector3.new(samplePos.X, playerFloorY + 0.55, samplePos.Z)
				local hit = Workspace:Raycast(rayOrigin, Vector3.new(0, -3.0, 0), rayParams)
				local groundY = playerFloorY + 0.06
				if hit and math.abs(hit.Position.Y - playerFloorY) <= 0.45 then
					groundY = hit.Position.Y + 0.06
				end

				local groundPos = Vector3.new(samplePos.X, groundY, samplePos.Z)
				local baseCf = CFrame.lookAt(groundPos, groundPos + flatDir)

				local wave = 0.5 + 0.5 * math.sin(now * 7.0 - chevIdx * 0.75)
				local trans = 0.28 + (1 - wave) * 0.58
				setChevronVisual(chev, baseCf, trans)
			end
		end
	end

	if #tutorialArrowEntries == 0 then
		stopTutorialUpdateLoop()
	end
end

local function attachTutorialBeamToCharacter(character: Model)
	local promptNode = gatePromptNode
	if not tutorialBeamFolder or not promptNode or not gatePrompt or not gatePrompt.Enabled then
		return
	end
	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	if not hrp or not hrp:IsA("BasePart") or not character.Parent then
		return
	end

	ensureUnionArrowTemplate()

	local currentGatePrompt = gatePrompt
	if not character.Parent or not tutorialBeamFolder or not currentGatePrompt or not currentGatePrompt.Enabled then
		return
	end

	for i = #tutorialArrowEntries, 1, -1 do
		if tutorialArrowEntries[i].character == character then
			if tutorialArrowEntries[i].container and tutorialArrowEntries[i].container.Parent then
				tutorialArrowEntries[i].container:Destroy()
			end
			table.remove(tutorialArrowEntries, i)
		end
	end

	local container = Instance.new("Model")
	container.Name = "GateFloorArrows_" .. character.Name
	container.Parent = tutorialBeamFolder

	local chevrons: { FloorChevron } = {}
	local arrowTmpl = cachedArrowTemplate
	for i = 1, TUTORIAL_CHEVRON_COUNT do
		if arrowTmpl then
			local clone = arrowTmpl:Clone()
			clone.Name = "Arrow_" .. tostring(i)
			clone.Parent = container
			local chev: FloorChevron = {
				unionPart = clone,
			}
			table.insert(chevrons, chev)
		else
			local chev: FloorChevron = {
				leftFallback = makeTutorialArrowHalf("ArrowLeft_" .. tostring(i), container),
				rightFallback = makeTutorialArrowHalf("ArrowRight_" .. tostring(i), container),
			}
			table.insert(chevrons, chev)
		end
	end

	table.insert(tutorialArrowEntries, {
		character = character,
		container = container,
		chevrons = chevrons,
		lastFloorY = nil,
	})

	if not tutorialUpdateConn then
		tutorialUpdateConn = RunService.Heartbeat:Connect(updateTutorialChevrons)
	end
	updateTutorialChevrons()
end

local function setupCctvCameraNodes()
	local existingCctv = ReplicatedStorage:FindFirstChild("CCTVNodes")
	if existingCctv then
		existingCctv:Destroy()
	end
	local cctvFolder = Instance.new("Folder")
	cctvFolder.Name = "CCTVNodes"
	cctvFolder.Parent = ReplicatedStorage

	type FoundCctvEntry = { pos: Vector3, cf: CFrame }
	local foundCameras: { FoundCctvEntry } = {}

	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("Model") and string.find(obj.Name, "^Camera") ~= nil then
			local unionInst = obj:FindFirstChild("Union", true)
			local unionPart = if unionInst and unionInst:IsA("BasePart") then unionInst else nil
			local lensModel = obj:FindFirstChild("Model")
			if unionPart and lensModel then
				local bodyPos = unionPart.Position
				local lensPos: Vector3? = nil
				local maxDist = -1

				for _, sub in ipairs(lensModel:GetDescendants()) do
					if sub:IsA("BasePart") and sub ~= unionPart and sub.Name ~= "PrimaryPart" then
						local d = (sub.Position - bodyPos).Magnitude
						if d > maxDist then
							maxDist = d
							lensPos = sub.Position
						end
					end
				end

				if lensPos and maxDist > 0.05 then
					local forwardDir = (lensPos - bodyPos).Unit
					local eyePos = lensPos + forwardDir * 1.5
					local camCf = CFrame.lookAt(eyePos, eyePos + forwardDir * 40)
					table.insert(foundCameras, {
						pos = bodyPos,
						cf = camCf,
					})
				end
			end
		end
	end

	-- Urutkan 5 kamera dari Gerbang Utama (X > -100) lalu dari depan ke belakang pos (Z menurun)
	table.sort(foundCameras, function(a: FoundCctvEntry, b: FoundCctvEntry): boolean
		local aIsGate = (a.pos.X > -100)
		local bIsGate = (b.pos.X > -100)
		if aIsGate ~= bIsGate then
			return aIsGate
		end
		return a.pos.Z > b.pos.Z
	end)

	local baseSlots = math.max(5, #foundCameras)
	for id = 1, baseSlots do
		local cfVal = Instance.new("CFrameValue")
		cfVal.Name = "Camera_" .. tostring(id)
		local entry = foundCameras[id]
		cfVal.Value = if entry
			then entry.cf
			else (MapWaypoints.DEFAULT_CCTV_CFRAMES[id] or MapWaypoints.DEFAULT_CCTV_CFRAMES[5])
		cfVal.Parent = cctvFolder
	end

	-- Kumpulkan CctvMount dari Workspace.GedungA & GedungB (termasuk jika model Gedung B bernama 'Model' di Studio)
	local buildingMounts: { [string]: { BuildingCctvMount } } = {
		["Gedung A"] = {},
		["Gedung B"] = {},
	}
	local buildingList: { "Gedung A" | "Gedung B" } = { "Gedung A", "Gedung B" }
	for _, bTarget in ipairs(buildingList) do
		local bModel = EnvironmentService.FindBuildingModel(bTarget)
		if bModel then
			local searchRoot = bModel:FindFirstChild("Triggers") or bModel
			for _, desc in ipairs(searchRoot:GetDescendants()) do
				if desc:IsA("BasePart") then
					local rawType = desc:GetAttribute("TriggerType")
					local isCctvPart = (rawType == "CctvMount") or (string.find(desc.Name, "CCTV", 1, true) ~= nil and (string.sub(desc.Name, 1, 3) == "GA_" or string.sub(desc.Name, 1, 3) == "GB_"))
					if isCctvPart then
						local rawBuilding = desc:GetAttribute("Building")
						local bName: "Gedung A" | "Gedung B" = if rawBuilding == "Gedung A"
							then "Gedung A"
							elseif rawBuilding == "Gedung B" then "Gedung B"
							else bTarget
						local rawTitle = desc:GetAttribute("Title")
						local disp = if type(rawTitle) == "string" and rawTitle ~= ""
							then rawTitle
							else ("CCTV — " .. bName)
						table.insert(buildingMounts[bName], {
							building = bName,
							displayName = disp,
							cf = desc.CFrame,
						})
					end
				end
			end
		end
	end

	local nextId = baseSlots
	for _, bTarget in ipairs(buildingList) do
		local mounts = buildingMounts[bTarget]
		if mounts and #mounts > 0 then
			for _, mount in ipairs(mounts) do
				nextId += 1
				local cfVal = Instance.new("CFrameValue")
				cfVal.Name = "Camera_" .. tostring(nextId)
				cfVal.Value = mount.cf
				cfVal:SetAttribute("DisplayName", mount.displayName)
				cfVal.Parent = cctvFolder
			end
		elseif MapWaypoints.BUILDING_CCTV_FALLBACKS then
			for _, fb in ipairs(MapWaypoints.BUILDING_CCTV_FALLBACKS) do
				if fb.building == bTarget then
					nextId += 1
					local cfVal = Instance.new("CFrameValue")
					cfVal.Name = "Camera_" .. tostring(nextId)
					cfVal.Value = fb.cframe
					cfVal:SetAttribute("DisplayName", fb.displayName)
					cfVal.Parent = cctvFolder
				end
			end
		end
	end
end

local function normalizeBuildingTriggerType(
	raw: unknown
): "Evidence" | "AnomalyPoint" | "RoomEntry" | "CctvMount"
	if raw == "Evidence" then
		return "Evidence"
	elseif raw == "AnomalyPoint" then
		return "AnomalyPoint"
	elseif raw == "RoomEntry" then
		return "RoomEntry"
	elseif raw == "CctvMount" then
		return "CctvMount"
	end
	if raw ~= nil then
		warn(string.format("[EnvironmentService] TriggerType tidak dikenal (%s), fallback ke 'Evidence'.", tostring(raw)))
	end
	return "Evidence"
end

local function getDefaultActionText(triggerType: "Evidence" | "AnomalyPoint" | "RoomEntry" | "CctvMount"): string
	if triggerType == "AnomalyPoint" then
		return "Selidiki Anomali"
	elseif triggerType == "RoomEntry" then
		return "Periksa Ruangan"
	elseif triggerType == "CctvMount" then
		return ""
	end
	return "Periksa Bukti"
end

local function stripStrayScriptsFromTrigger(part: BasePart)
	for _, desc in ipairs(part:GetDescendants()) do
		if desc:IsA("Script") or desc:IsA("LocalScript") then
			warn(string.format("[EnvironmentService] Menghapus script liar '%s' di marker trigger '%s'.", desc.Name, part.Name))
			desc:Destroy()
		end
	end
end

local function bindSingleBuildingTriggerPart(part: BasePart, defaultBuilding: "Gedung A" | "Gedung B"): boolean
	if not part.Parent or boundTriggerParts[part] then
		return false
	end

	stripStrayScriptsFromTrigger(part)
	part.Anchored = true
	part.CanCollide = false
	part.Transparency = 1

	local triggerType = normalizeBuildingTriggerType(part:GetAttribute("TriggerType"))
	local rawId = part:GetAttribute("EvidenceId")
	local evidenceId = if type(rawId) == "string" and rawId ~= "" then rawId else part.Name

	local rawBuilding = part:GetAttribute("Building")
	local building: "Gedung A" | "Gedung B" = if rawBuilding == "Gedung A"
		then "Gedung A"
		elseif rawBuilding == "Gedung B" then "Gedung B"
		else defaultBuilding

	local rawTitle = part:GetAttribute("Title")
	local title = if type(rawTitle) == "string" and rawTitle ~= "" then rawTitle else evidenceId

	local rawAction = part:GetAttribute("ActionText")
	local actionText = if type(rawAction) == "string" and rawAction ~= ""
		then rawAction
		else getDefaultActionText(triggerType)

	boundTriggerParts[part] = true
	part.AncestryChanged:Connect(function(_, newParent)
		if not newParent then
			boundTriggerParts[part] = nil
		end
	end)

	local oldPrompt = part:FindFirstChild("BuildingTriggerPrompt")
	if oldPrompt then
		oldPrompt:Destroy()
	end

	if triggerType == "CctvMount" then
		return true
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BuildingTriggerPrompt"
	prompt.ObjectText = title
	prompt.ActionText = actionText
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = if triggerType == "Evidence" then 0.4 elseif triggerType == "AnomalyPoint" then 0.5 else 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	local triggerData: BuildingTriggerData = {
		part = part,
		prompt = prompt,
		triggerType = triggerType,
		evidenceId = evidenceId,
		building = building,
		title = title,
		actionText = actionText,
		maxDistance = 10,
	}

	if savedBuildingCallbacks.onRegister then
		savedBuildingCallbacks.onRegister(triggerData)
	end

	prompt.Triggered:Connect(function(player: Player)
		if savedBuildingCallbacks.onInteract then
			savedBuildingCallbacks.onInteract(player, triggerData)
		end
	end)

	return false
end

function EnvironmentService.FindBuildingModel(building: "Gedung A" | "Gedung B"): Instance?
	local aliases = if building == "Gedung A"
		then { "GedungA", "Gedung A" }
		else { "GedungB", "Gedung B" }
	for _, alias in ipairs(aliases) do
		local direct = Workspace:FindFirstChild(alias)
		if direct then
			return direct
		end
	end
	local signature = if building == "Gedung A" then "GA_L1_Absensi" else "GB_L1_LogB102"
	for _, child in ipairs(Workspace:GetChildren()) do
		if child:IsA("Model") or child:IsA("Folder") then
			if child:FindFirstChild(signature, true) then
				return child
			end
		end
	end
	return nil
end

function EnvironmentService.SetBuildingTriggerPromptsEnabled(enabled: boolean)
	for part, _ in pairs(boundTriggerParts) do
		if part and part.Parent then
			local p = part:FindFirstChild("BuildingTriggerPrompt")
			if p and p:IsA("ProximityPrompt") then
				p.Enabled = enabled
			end
		end
	end
end

-- Saat Shift 5 memilih 1 gedung (Gedung A atau Gedung B), matikan SEMUA highlight/billboard/prompt
-- di gedung yang TIDAK terpilih agar tidak ada barang di gedung lain yang tersorot.
function EnvironmentService.SetBuildingShift5Isolation(chosenBuilding: ("Gedung A" | "Gedung B")?)
	for i = #hiddenShift5Visuals, 1, -1 do
		local entry = hiddenShift5Visuals[i]
		hiddenShift5Visuals[i] = nil
		local inst = entry.inst
		if inst and inst.Parent then
			if inst:IsA("Highlight") then
				inst.Enabled = entry.origEnabled
			elseif inst:IsA("BillboardGui") then
				inst.Enabled = entry.origEnabled
			elseif inst:IsA("ProximityPrompt") then
				inst.Enabled = entry.origEnabled
			elseif inst:IsA("SelectionBox") then
				inst.Visible = entry.origEnabled
			end
		end
	end

	if not chosenBuilding then
		return
	end

	local otherBuilding: "Gedung A" | "Gedung B" = if chosenBuilding == "Gedung A" then "Gedung B" else "Gedung A"
	local otherModel = EnvironmentService.FindBuildingModel(otherBuilding)
	if otherModel then
		for _, desc in ipairs(otherModel:GetDescendants()) do
			if desc:IsA("Highlight") then
				table.insert(hiddenShift5Visuals, { inst = desc, origEnabled = desc.Enabled })
				desc.Enabled = false
			elseif desc:IsA("BillboardGui") then
				table.insert(hiddenShift5Visuals, { inst = desc, origEnabled = desc.Enabled })
				desc.Enabled = false
			elseif desc:IsA("ProximityPrompt") then
				table.insert(hiddenShift5Visuals, { inst = desc, origEnabled = desc.Enabled })
				desc.Enabled = false
			elseif desc:IsA("SelectionBox") then
				table.insert(hiddenShift5Visuals, { inst = desc, origEnabled = desc.Visible })
				desc.Visible = false
			end
		end
	end
end

function EnvironmentService.SetPlayersMovementLocked(locked: boolean)
	playersMovementLocked = locked
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if hum then
			hum.WalkSpeed = if locked then 0 else 16
			hum.JumpPower = if locked then 0 else 50
		end
	end
end

function EnvironmentService.TeleportAllPlayersToPosSatpam()
	local targetPos = MapWaypoints.LOKET_PROMPT_POS
	local spawnLoc = Workspace:FindFirstChildOfClass("SpawnLocation")
	if spawnLoc then
		targetPos = spawnLoc.Position + Vector3.new(0, 3.5, 0)
	else
		targetPos = Vector3.new(MapWaypoints.LOKET_PROMPT_POS.X, MapWaypoints.LOKET_PROMPT_POS.Y + 2.5, MapWaypoints.LOKET_PROMPT_POS.Z)
	end

	local targetCf = CFrame.lookAt(targetPos, Vector3.new(MapWaypoints.GATE_PROMPT_POS.X, targetPos.Y, MapWaypoints.GATE_PROMPT_POS.Z))
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			hrp.CFrame = targetCf
		end
	end
end

function EnvironmentService.ScanBuildingTriggers()
	local buildingTargets: { "Gedung A" | "Gedung B" } = { "Gedung A", "Gedung B" }

	for _, bName in ipairs(buildingTargets) do
		local model = EnvironmentService.FindBuildingModel(bName)
		if not model then
			continue
		end

		for _, desc in ipairs(model:GetDescendants()) do
			if desc:IsA("Script") or desc:IsA("LocalScript") then
				desc:Destroy()
			end
		end

		if not watchedTriggerContainers[model] then
			watchedTriggerContainers[model] = true
			model.ChildAdded:Connect(function(child: Instance)
				if child.Name == "Triggers" then
					task.defer(EnvironmentService.ScanBuildingTriggers)
				end
			end)
		end

		local triggersFolder = model:FindFirstChild("Triggers")
		if triggersFolder then
			for _, desc in ipairs(triggersFolder:GetDescendants()) do
				if desc:IsA("BasePart") then
					bindSingleBuildingTriggerPart(desc, bName)
				end
			end
		else
			local prefix = if bName == "Gedung A" then "GA_" else "GB_"
			for _, desc in ipairs(model:GetDescendants()) do
				if desc:IsA("BasePart") and string.sub(desc.Name, 1, 3) == prefix then
					bindSingleBuildingTriggerPart(desc, bName)
				end
			end
		end
	end

	setupCctvCameraNodes()
end

function EnvironmentService.SetBlackout(active: boolean)
	local stateChanged = (blackoutActive ~= active)
	blackoutActive = active
	if stateChanged then
		updatePosLightsState()
	end

	local prompt = if powerIndicatorPart and powerIndicatorPart.Parent
		then powerIndicatorPart:FindFirstChildWhichIsA("ProximityPrompt", true)
		else nil
	if prompt then
		prompt.Enabled = active
	end

	if powerHighlight and powerHighlight.Parent then
		powerHighlight.Enabled = active
	end

	if powerIndicatorLight and powerIndicatorLight.Parent and powerIndicatorPart and powerIndicatorPart.Parent then
		if active then
			powerIndicatorLight.Color = Color3.fromRGB(255, 45, 45)
			powerIndicatorLight.Brightness = 4.0
			powerIndicatorLight.Range = 22
			powerIndicatorPart.Color = Color3.fromRGB(255, 45, 45)
		else
			powerIndicatorLight.Color = Color3.fromRGB(60, 220, 80)
			powerIndicatorLight.Brightness = 1.5
			powerIndicatorLight.Range = 10
			powerIndicatorPart.Color = Color3.fromRGB(60, 220, 80)
		end
	end
end

function EnvironmentService.IsBlackout(): boolean
	return blackoutActive
end

function EnvironmentService.SetLoketPromptActive(active: boolean)
	if loketPrompt and loketPrompt.Parent then
		loketPrompt.Enabled = active
	end
	if visitorPrompt and visitorPrompt.Parent then
		visitorPrompt.Enabled = active
	end
end

function EnvironmentService.RegisterVisitorPrompt(prompt: ProximityPrompt?)
	visitorPrompt = prompt
end

function EnvironmentService.GetTutorialBeamFolder(): Folder?
	return tutorialBeamFolder
end

function EnvironmentService.SetGateTutorialActive(active: boolean)
	if gatePrompt then
		gatePrompt.Enabled = active
	end
	if gateArrowBillboard then
		gateArrowBillboard.Enabled = active
	end
	stopTutorialUpdateLoop()
	if tutorialBeamFolder then
		tutorialBeamFolder:ClearAllChildren()
	end

	if active then
		for _, player in ipairs(Players:GetPlayers()) do
			if player.Character then
				task.spawn(attachTutorialBeamToCharacter, player.Character)
			end
		end
	end
end

function EnvironmentService.SetGateOpen(open: boolean)
	if gateIsOpen == open then
		return
	end
	gateIsOpen = open

	if gateAnimConn then
		gateAnimConn:Disconnect()
		gateAnimConn = nil
	end

	for _, item in ipairs(gateParts) do
		if item.part and item.part.Parent then
			if item.role == "LockOrChain" then
				item.part.Transparency = if open then 1 else item.origTransparency
				item.part.CanCollide = if open then false else item.origCanCollide
			elseif item.role == "RightLeaf" or item.role == "LeftLeaf" then
				item.part.CanCollide = not open
			end
		end
	end

	local startAlpha = if open then 0 else 1
	local targetAlpha = if open then 1 else 0
	local elapsed = 0
	local duration = 1.25

	gateAnimConn = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		local t = math.clamp(elapsed / duration, 0, 1)
		local smoothT = t * t * (3 - 2 * t)
		local alpha = startAlpha + (targetAlpha - startAlpha) * smoothT

		local rightSwing = CFrame.Angles(0, math.rad(-85 * alpha), 0)
		local leftSwing = CFrame.Angles(0, math.rad(85 * alpha), 0)

		for _, item in ipairs(gateParts) do
			if item.part and item.part.Parent then
				if item.role == "RightLeaf" then
					local rel = MapWaypoints.RIGHT_GATE_HINGE:Inverse() * item.origCf
					item.part.CFrame = MapWaypoints.RIGHT_GATE_HINGE * rightSwing * rel
				elseif item.role == "LeftLeaf" then
					local rel = MapWaypoints.LEFT_GATE_HINGE:Inverse() * item.origCf
					item.part.CFrame = MapWaypoints.LEFT_GATE_HINGE * leftSwing * rel
				end
			end
		end

		if t >= 1 and gateAnimConn then
			gateAnimConn:Disconnect()
			gateAnimConn = nil
		end
	end)
end

function EnvironmentService.TriggerWeirdFlicker()
	flickerToken += 1
	local myToken = flickerToken
	task.spawn(function()
		for _ = 1, 8 do
			if myToken ~= flickerToken then
				return
			end
			for _, entry in ipairs(posLights) do
				if entry.light and entry.light.Parent then
					entry.light.Enabled = false
				end
			end
			task.wait(0.12)
			if myToken ~= flickerToken then
				return
			end
			updatePosLightsState()
			task.wait(0.18)
		end
	end)
end

-- Menghitung titik tengah koordinat 3D (World Position) dari objek di Workspace secara akurat
local function getObjectWorldCenter(
	targetObj: Instance?,
	preferredSubPartName: string?,
	yOffset: number,
	fallbackPos: Vector3
): Vector3
	if targetObj then
		if targetObj:IsA("BasePart") then
			return targetObj.Position + Vector3.new(0, yOffset, 0)
		elseif targetObj:IsA("Model") then
			if preferredSubPartName then
				local sub = targetObj:FindFirstChild(preferredSubPartName, true)
				if sub and sub:IsA("BasePart") then
					return sub.Position + Vector3.new(0, yOffset, 0)
				end
			end
			local targetModel: Model = targetObj
			local ok, boxCf, _boxSize = pcall(function()
				return targetModel:GetBoundingBox()
			end)
			if ok and boxCf then
				return boxCf.Position + Vector3.new(0, yOffset, 0)
			end
			local part = targetObj.PrimaryPart or targetObj:FindFirstChildWhichIsA("BasePart", true)
			if part then
				return part.Position + Vector3.new(0, yOffset, 0)
			end
		end
	end
	return fallbackPos
end

function EnvironmentService.Init(callbacks: EnvironmentCallbacks)
	cleanFreeModelScripts()

	savedBuildingCallbacks = {
		onRegister = callbacks.onRegisterBuildingTrigger,
		onInteract = callbacks.onInteractBuildingTrigger,
	}

	EnvironmentService.ScanBuildingTriggers()
	if not buildingWatcherConnected then
		buildingWatcherConnected = true
		Workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == "GedungA" or child.Name == "GedungB" then
				task.defer(EnvironmentService.ScanBuildingTriggers)
			end
		end)
	end
	ensurePowerPanel(callbacks.onInteractPowerPanel)

	local existingBeamFolder = Workspace:FindFirstChild("TutorialBeams")
	if existingBeamFolder and existingBeamFolder:IsA("Folder") then
		tutorialBeamFolder = existingBeamFolder
	else
		if existingBeamFolder then
			existingBeamFolder:Destroy()
		end
		local newBeamFolder = Instance.new("Folder")
		newBeamFolder.Name = "TutorialBeams"
		newBeamFolder.Parent = Workspace
		tutorialBeamFolder = newBeamFolder
	end

	-- Simpan referensi semua lampu di Workspace tanpa mengubah properti cahaya maupun bayangan asli Studio
	posLights = {}
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("PointLight") or obj:IsA("SpotLight") or obj:IsA("SurfaceLight") then
			if not powerIndicatorLight or obj ~= powerIndicatorLight then
				table.insert(posLights, {
					light = obj,
					origEnabled = obj.Enabled,
				})
			end
		end
	end

	gateParts = {}
	local foundGate = Workspace:FindFirstChild("fence gate", true)
	if foundGate and foundGate:IsA("Model") then
		local padlockModel = foundGate:FindFirstChild("Model")
		for _, desc in ipairs(foundGate:GetDescendants()) do
			if desc:IsA("BasePart") then
				desc.Anchored = true
				local z = desc.Position.Z
				local role: "LockOrChain" | "RightLeaf" | "LeftLeaf" | "StaticPost" = "StaticPost"

				if (padlockModel and desc:IsDescendantOf(padlockModel)) or desc.Name == "chain link" then
					role = "LockOrChain"
				elseif z > 1.85 and z < MapWaypoints.GATE_CENTER_Z then
					role = "RightLeaf"
				elseif z >= MapWaypoints.GATE_CENTER_Z and z < 31.15 then
					role = "LeftLeaf"
				else
					role = "StaticPost"
				end

				table.insert(gateParts, {
					part = desc,
					origCf = desc.CFrame,
					origTransparency = desc.Transparency,
					origCanCollide = desc.CanCollide,
					role = role,
				})
			end
		end
	end

	-- 1. Prompt Gerbang Utama
	local gNode, gPrompt = createPromptNode(
		"Prompt_Gerbang",
		MapWaypoints.GATE_PROMPT_POS,
		"Gerbang Kampus ITK",
		"Buka Gerbang (Tahan E)",
		1.5,
		function(player: Player)
			callbacks.onOpenGateStartShift(player)
		end,
		11
	)
	gatePromptNode = gNode
	gatePrompt = gPrompt

	local arrowGui = Instance.new("BillboardGui")
	arrowGui.Name = "GateTutorialArrow"
	arrowGui.Size = UDim2.new(0, 200, 0, 65)
	arrowGui.StudsOffset = Vector3.new(0, 4.5, 0)
	arrowGui.AlwaysOnTop = true
	arrowGui.MaxDistance = 120
	arrowGui.Parent = gNode

	local arrowText = Instance.new("TextLabel")
	arrowText.Size = UDim2.new(1, 0, 1, 0)
	arrowText.BackgroundTransparency = 1
	arrowText.Text = "BUKA GERBANG DULU\n[Tahan E]\n▼"
	arrowText.TextColor3 = Color3.fromRGB(255, 220, 65)
	arrowText.TextStrokeTransparency = 0.2
	arrowText.Font = Enum.Font.SourceSansBold
	arrowText.TextSize = 20
	arrowText.Parent = arrowGui
	gateArrowBillboard = arrowGui

	-- 2. Prompt Laptop di Meja Depan (tepat di tengah objek Laptop)
	local existingLaptopObj = Workspace:FindFirstChild("Laptop", true) or ensureFrontDeskLaptop()
	local laptopPromptPos = getObjectWorldCenter(existingLaptopObj, nil, 0.15, MapWaypoints.FALLBACK_LAPTOP_POS)
	createPromptNode(
		"Prompt_LaptopDepan",
		laptopPromptPos,
		"Laptop Pos Satpam",
		"Buka Data Kampus",
		0,
		callbacks.onInteractLaptopData,
		8
	)

	-- 3. Prompt Telepon Asrama (tepat pada objek 3D landline phone)
	local existingPhoneObj = Workspace:FindFirstChild("landline phone", true)
	local phonePromptPos = getObjectWorldCenter(existingPhoneObj, "Telephone", 0.15, MapWaypoints.FALLBACK_PHONE_POS)
	createPromptNode(
		"Prompt_TeleponAsrama",
		phonePromptPos,
		"Telepon Interkom Asrama",
		"Tekan Nomor Kamar Asrama",
		0,
		callbacks.onInteractPhoneAsrama,
		8
	)

	-- 4. Prompt PC di Ruang Belakang untuk melihat CCTV
	createPromptNode(
		"Prompt_PCBelakang",
		MapWaypoints.PC_BELAKANG_PROMPT_POS,
		"PC Monitor Belakang",
		"Lihat Kamera CCTV",
		0,
		callbacks.onInteractPcCctv,
		9
	)

	-- 5. Prompt Meja Loket Depan (Hanya aktif ketika pengunjung telah sampai di depan loket)
	local _loketNode, lPrompt = createPromptNode(
		"Prompt_LoketDepan",
		MapWaypoints.LOKET_PROMPT_POS,
		"Loket Pemeriksaan",
		"Bicara dengan Pengunjung",
		0,
		callbacks.onInteractLoket,
		8
	)
	lPrompt.Enabled = false
	loketPrompt = lPrompt

	-- 6. Prompt Dispenser Air Putih di Pos Satpam (tepat di bodi Base keran WaterCooler, bukan di atas galon)
	local waterCoolerObj = Workspace:FindFirstChild("WaterCooler", true) or Workspace:FindFirstChild("Dispenser", true)
	local waterPromptPos = getObjectWorldCenter(waterCoolerObj, "Base", 0.75, MapWaypoints.FALLBACK_WATER_DISPENSER_POS)
	createPromptNode(
		"Prompt_DispenserAir",
		waterPromptPos,
		"Galon Dispenser Air Putih",
		"Ambil Air Putih (Gratis, CD 1m)",
		0.3,
		callbacks.onInteractWaterDispenser,
		8
	)

	-- 7. Prompt Mesin Kopi di Pos Satpam (tepat di titik tengah bodi Coffee Machine)
	local coffeeMachineObj = Workspace:FindFirstChild("Coffee Machine", true) or Workspace:FindFirstChild("Mesin Kopi", true)
	local coffeePromptPos = getObjectWorldCenter(coffeeMachineObj, nil, 0, MapWaypoints.FALLBACK_COFFEE_POS)
	createPromptNode(
		"Prompt_MesinKopiRobux",
		coffeePromptPos,
		"Mesin Kopi Pos [Robux]",
		string.format("Beli Kopi +35 Sanity (%d Robux)", GameConfig.FACILITY.COFFEE_ROBUX_PRICE),
		0.2,
		callbacks.onInteractCoffeeMachineRobux,
		8
	)

	-- 8. Prompt & Objek Pentungan Taktis Satpam (3x Pakai - Robux) di dalam Pos Satpam
	local oldBatonDisplay = Workspace:FindFirstChild("PentunganRobuxDisplay")
	if oldBatonDisplay then
		oldBatonDisplay:Destroy()
	end

	-- Cek apakah di map Studio sudah ada objek Pentungan / Baton
	local studioBatonObj: Instance? = nil
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if (desc:IsA("Model") or desc:IsA("BasePart") or desc:IsA("Tool")) and desc.Name ~= "PentunganRobuxDisplay" then
			local lower = string.lower(desc.Name)
			if
				string.find(lower, "pentung", 1, true)
				or string.find(lower, "baton", 1, true)
				or string.find(lower, "tongkat", 1, true)
				or string.find(lower, "nightstick", 1, true)
			then
				studioBatonObj = desc
				break
			end
		end
	end

	local batonPromptPos = Vector3.new(-98.05, 69.86, -27.75)
	if studioBatonObj then
		batonPromptPos = getObjectWorldCenter(studioBatonObj, nil, 0, batonPromptPos)
	else
		local batonModel = Instance.new("Model")
		batonModel.Name = "PentunganRobuxDisplay"

		local batonHandle = Instance.new("Part")
		batonHandle.Name = "BatonBody"
		batonHandle.Size = Vector3.new(0.24, 0.24, 2.0)
		batonHandle.CFrame = CFrame.new(batonPromptPos) * CFrame.Angles(0, math.rad(20), 0)
		batonHandle.Color = Color3.fromRGB(28, 30, 36)
		batonHandle.Material = Enum.Material.Metal
		batonHandle.Anchored = true
		batonHandle.CanCollide = false
		batonHandle.Parent = batonModel

		local batonGrip = Instance.new("Part")
		batonGrip.Name = "BatonGrip"
		batonGrip.Size = Vector3.new(0.3, 0.3, 0.62)
		batonGrip.CFrame = batonHandle.CFrame * CFrame.new(0, 0, 0.62)
		batonGrip.Color = Color3.fromRGB(185, 145, 45)
		batonGrip.Material = Enum.Material.SmoothPlastic
		batonGrip.Anchored = true
		batonGrip.CanCollide = false
		batonGrip.Parent = batonModel

		batonModel.PrimaryPart = batonHandle
		batonModel.Parent = Workspace
	end

	createPromptNode(
		"Prompt_PentunganRobux",
		batonPromptPos,
		"Pentungan Taktis Pos (3x Pakai)",
		string.format("Beli dengan Robux (%d Robux)", GameConfig.FACILITY.PENTUNGAN_ROBUX_PRICE),
		0.2,
		callbacks.onInteractPentunganRobux,
		8
	)

	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(char)
			ensurePlayerCanMove(char)
			task.delay(0.5, function()
				if gatePrompt and gatePrompt.Enabled then
					attachTutorialBeamToCharacter(char)
				end
			end)
		end)
		if player.Character then
			ensurePlayerCanMove(player.Character)
		end
	end)

	for _, player in ipairs(Players:GetPlayers()) do
		player.CharacterAdded:Connect(function(char)
			ensurePlayerCanMove(char)
			task.delay(0.5, function()
				if gatePrompt and gatePrompt.Enabled then
					attachTutorialBeamToCharacter(char)
				end
			end)
		end)
		if player.Character then
			ensurePlayerCanMove(player.Character)
			if gatePrompt and gatePrompt.Enabled then
				task.spawn(attachTutorialBeamToCharacter, player.Character)
			end
		end
	end
end

return EnvironmentService
