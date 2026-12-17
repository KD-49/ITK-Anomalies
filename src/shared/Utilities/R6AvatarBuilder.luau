--!strict
-- R6AvatarBuilder.luau
-- Utilitas untuk membangun model Avatar R6 manusia lengkap secara prosedural
-- lengkap dengan pakaian, rambut/topi, sepatu, tas, lanyard KTM, kacamata, dasi, atau kotak paket
-- yang menyesuaikan tipe pengunjung (visitorType) dan anomali.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local R6AvatarBuilder = {}

local function normalizeModelKey(raw: string): string
	return string.lower((string.gsub(raw, "[^%w]", "")))
end

local function findCustomNpcTemplate(folder: Instance, candidateName: string?): Model?
	if not candidateName or candidateName == "" then
		return nil
	end

	local exact = folder:FindFirstChild(candidateName)
	if exact and exact:IsA("Model") then
		return exact
	end

	local targetKey = normalizeModelKey(candidateName)
	if targetKey == "" then
		return nil
	end

	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Model") and normalizeModelKey(child.Name) == targetKey then
			return child
		end
	end

	return nil
end

local function tryCloneCustomNpcModel(visitorType: string?, anomalyType: string?): Model?
	local npcModelsFolder = ReplicatedStorage:FindFirstChild("NPCModels")
	if not npcModelsFolder then
		return nil
	end

	local template = findCustomNpcTemplate(npcModelsFolder, anomalyType)
		or findCustomNpcTemplate(npcModelsFolder, visitorType)
	if not template then
		return nil
	end

	-- Pastikan model template adalah rig R6 valid yang memiliki HumanoidRootPart
	local templateHrp = template:FindFirstChild("HumanoidRootPart")
	local templateTorso = template:FindFirstChild("Torso")
	local templateHum = template:FindFirstChildOfClass("Humanoid")
	if not (templateHrp and templateHrp:IsA("BasePart")) then
		return nil
	end
	if not (templateTorso and templateTorso:IsA("BasePart")) and not templateHum then
		return nil
	end

	local cloned = template:Clone()
	cloned.Name = "VisitorR6"

	local clonedHrp = cloned:FindFirstChild("HumanoidRootPart")
	if not (clonedHrp and clonedHrp:IsA("BasePart")) then
		cloned:Destroy()
		return nil
	end

	for _, desc in ipairs(cloned:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.Anchored = false
		end
	end

	cloned.PrimaryPart = clonedHrp

	if not cloned:FindFirstChildOfClass("Humanoid") then
		local hum = Instance.new("Humanoid")
		hum.Name = "Humanoid"
		hum.PlatformStand = true
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		hum.Parent = cloned
	end

	return cloned
end

local function attachAccessoryPart(
	model: Model,
	parentLimb: BasePart,
	name: string,
	size: Vector3,
	color: Color3,
	c0Offset: CFrame,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.Massless = true
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = model

	local weld = Instance.new("Weld")
	weld.Name = name .. "_Weld"
	weld.Part0 = parentLimb
	weld.Part1 = part
	weld.C0 = c0Offset
	weld.Parent = part

	return part
end

local function addHairStyle(model: Model, head: BasePart, hairColor: Color3, isFormal: boolean)
	-- Rambut bagian atas (Crown)
	attachAccessoryPart(
		model,
		head,
		"HairTop",
		Vector3.new(1.32, 0.42, 1.32),
		hairColor,
		CFrame.new(0, 0.52, 0.02)
	)
	-- Rambut bagian belakang
	attachAccessoryPart(
		model,
		head,
		"HairBack",
		Vector3.new(1.28, 0.78, 0.35),
		hairColor,
		CFrame.new(0, 0.12, 0.52)
	)
	-- Poni depan / samping
	if isFormal then
		attachAccessoryPart(
			model,
			head,
			"HairSideL",
			Vector3.new(0.22, 0.5, 1.15),
			hairColor,
			CFrame.new(-0.58, 0.22, 0.02)
		)
		attachAccessoryPart(
			model,
			head,
			"HairSideR",
			Vector3.new(0.22, 0.5, 1.15),
			hairColor,
			CFrame.new(0.58, 0.22, 0.02)
		)
	else
		attachAccessoryPart(
			model,
			head,
			"HairBangs",
			Vector3.new(1.24, 0.26, 0.32),
			hairColor,
			CFrame.new(0, 0.38, -0.52)
		)
	end
end

local function addCap(model: Model, head: BasePart, capColor: Color3, visorColor: Color3)
	-- Kubah topi
	attachAccessoryPart(
		model,
		head,
		"CapDome",
		Vector3.new(1.34, 0.46, 1.34),
		capColor,
		CFrame.new(0, 0.48, 0)
	)
	-- Moncong topi (Visor) ke arah depan (-Z)
	attachAccessoryPart(
		model,
		head,
		"CapVisor",
		Vector3.new(1.18, 0.14, 0.55),
		visorColor,
		CFrame.new(0, 0.32, -0.78)
	)
end

local function addLanyardAndBadge(model: Model, torso: BasePart, strapColor: Color3, badgeColor: Color3)
	-- Tali lanyard kiri & kanan di dada
	attachAccessoryPart(
		model,
		torso,
		"LanyardLeft",
		Vector3.new(0.1, 0.85, 0.06),
		strapColor,
		CFrame.new(-0.22, 0.45, -0.52) * CFrame.Angles(0, 0, math.rad(14))
	)
	attachAccessoryPart(
		model,
		torso,
		"LanyardRight",
		Vector3.new(0.1, 0.85, 0.06),
		strapColor,
		CFrame.new(0.22, 0.45, -0.52) * CFrame.Angles(0, 0, math.rad(-14))
	)
	-- Kartu KTM / ID menggantung di dada tengah
	attachAccessoryPart(
		model,
		torso,
		"IdBadgeHolder",
		Vector3.new(0.42, 0.56, 0.06),
		Color3.fromRGB(30, 35, 45),
		CFrame.new(0, -0.1, -0.53)
	)
	attachAccessoryPart(
		model,
		torso,
		"IdBadgeCard",
		Vector3.new(0.34, 0.46, 0.07),
		badgeColor,
		CFrame.new(0, -0.1, -0.54)
	)
end

function R6AvatarBuilder.Build(shirtColor: Color3, visitorType: string?, anomalyType: string?): Model
	local customNpc = tryCloneCustomNpcModel(visitorType, anomalyType)
	if customNpc then
		return customNpc
	end

	local npc = Instance.new("Model")
	npc.Name = "VisitorR6"

	local vType = visitorType or "Mahasiswa"
	local isVoid = (anomalyType == "The Void")
	local isDosenGaib = (anomalyType == "Dosen Gaib")

	local skinColor = Color3.fromRGB(242, 202, 172)
	if isVoid then
		skinColor = Color3.fromRGB(45, 48, 58)
	elseif isDosenGaib or anomalyType == "Mahasigma" then
		skinColor = Color3.fromRGB(215, 220, 225)
	end

	local pantsColor = Color3.fromRGB(35, 40, 52)
	if vType == "Dosen" then
		pantsColor = Color3.fromRGB(28, 30, 36)
	elseif vType == "Teknisi" or vType == "Staf Kampus" then
		pantsColor = Color3.fromRGB(42, 52, 68)
	elseif vType == "Kurir" then
		pantsColor = Color3.fromRGB(48, 44, 40)
	elseif vType == "Orang Tua / Wali" then
		pantsColor = Color3.fromRGB(58, 50, 42)
	end

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.Transparency = 1
	hrp.CanCollide = false
	hrp.Anchored = true
	hrp.Parent = npc

	local torso = Instance.new("Part")
	torso.Name = "Torso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.Color = shirtColor
	torso.Material = Enum.Material.SmoothPlastic
	torso.CanCollide = false
	torso.Anchored = false
	torso.Parent = npc

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(2, 1, 1)
	head.Color = skinColor
	head.Material = Enum.Material.SmoothPlastic
	head.CanCollide = false
	head.Anchored = false
	head.Parent = npc

	local specialMesh = Instance.new("SpecialMesh")
	specialMesh.MeshType = Enum.MeshType.Head
	specialMesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	specialMesh.Parent = head

	local face = Instance.new("Decal")
	face.Name = "face"
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = head

	-- Lengan dengan lengan baju (sleeves) dan telapak tangan warna kulit
	local leftArm = Instance.new("Part")
	leftArm.Name = "Left Arm"
	leftArm.Size = Vector3.new(1, 2, 1)
	leftArm.Color = shirtColor
	leftArm.Material = Enum.Material.SmoothPlastic
	leftArm.CanCollide = false
	leftArm.Anchored = false
	leftArm.Parent = npc

	local rightArm = Instance.new("Part")
	rightArm.Name = "Right Arm"
	rightArm.Size = Vector3.new(1, 2, 1)
	rightArm.Color = shirtColor
	rightArm.Material = Enum.Material.SmoothPlastic
	rightArm.CanCollide = false
	rightArm.Anchored = false
	rightArm.Parent = npc

	-- Telapak tangan (Hands)
	attachAccessoryPart(npc, leftArm, "LeftHandSkin", Vector3.new(1.02, 0.55, 1.02), skinColor, CFrame.new(0, -0.74, 0))
	attachAccessoryPart(npc, rightArm, "RightHandSkin", Vector3.new(1.02, 0.55, 1.02), skinColor, CFrame.new(0, -0.74, 0))

	local leftLeg = Instance.new("Part")
	leftLeg.Name = "Left Leg"
	leftLeg.Size = Vector3.new(1, 2, 1)
	leftLeg.Color = pantsColor
	leftLeg.Material = Enum.Material.SmoothPlastic
	leftLeg.CanCollide = false
	leftLeg.Anchored = false
	leftLeg.Parent = npc

	local rightLeg = Instance.new("Part")
	rightLeg.Name = "Right Leg"
	rightLeg.Size = Vector3.new(1, 2, 1)
	rightLeg.Color = pantsColor
	rightLeg.Material = Enum.Material.SmoothPlastic
	rightLeg.CanCollide = false
	rightLeg.Anchored = false
	rightLeg.Parent = npc

	-- Sepatu pada kedua kaki
	local shoeColor = Color3.fromRGB(24, 26, 30)
	attachAccessoryPart(npc, leftLeg, "LeftShoe", Vector3.new(1.05, 0.36, 1.18), shoeColor, CFrame.new(0, -0.83, -0.06))
	attachAccessoryPart(npc, rightLeg, "RightShoe", Vector3.new(1.05, 0.36, 1.18), shoeColor, CFrame.new(0, -0.83, -0.06))

	-- Sabuk / ikat pinggang
	attachAccessoryPart(
		npc,
		torso,
		"Belt",
		Vector3.new(2.04, 0.22, 1.04),
		Color3.fromRGB(28, 25, 22),
		CFrame.new(0, -0.88, 0)
	)
	attachAccessoryPart(
		npc,
		torso,
		"BeltBuckle",
		Vector3.new(0.32, 0.24, 0.08),
		Color3.fromRGB(200, 175, 95),
		CFrame.new(0, -0.88, -0.52),
		Enum.Material.Metal
	)

	-- Kerah baju dasar
	attachAccessoryPart(
		npc,
		torso,
		"ShirtCollar",
		Vector3.new(1.1, 0.18, 1.06),
		Color3.fromRGB(230, 235, 242),
		CFrame.new(0, 0.92, 0)
	)

	-- ============================================================================
	-- DEKORASI OUTFIT KHUSUS SESUAI TIPE PENGUNJUNG (VISITOR TYPE)
	-- ============================================================================
	if vType == "Teknisi" then
		-- Helm Proyek Kuning (Safety Hard-Hat)
		addCap(npc, head, Color3.fromRGB(240, 190, 25), Color3.fromRGB(215, 160, 15))
		-- Strip Rompi Safety Reflektif
		local vestNeon = Color3.fromRGB(195, 235, 55)
		attachAccessoryPart(npc, torso, "SafetyStripeL", Vector3.new(0.28, 1.75, 1.06), vestNeon, CFrame.new(-0.58, 0.05, 0))
		attachAccessoryPart(npc, torso, "SafetyStripeR", Vector3.new(0.28, 1.75, 1.06), vestNeon, CFrame.new(0.58, 0.05, 0))
		attachAccessoryPart(npc, torso, "SafetyStripeH", Vector3.new(2.05, 0.24, 1.06), vestNeon, CFrame.new(0, -0.35, 0))
		-- Tas Perkakas Teknisi di pinggang kiri
		attachAccessoryPart(
			npc,
			torso,
			"Toolbag",
			Vector3.new(0.55, 0.85, 0.95),
			Color3.fromRGB(55, 60, 70),
			CFrame.new(-1.15, -0.45, 0.15)
		)
		addLanyardAndBadge(npc, torso, Color3.fromRGB(220, 140, 25), Color3.fromRGB(240, 245, 250))

	elseif vType == "Kurir" then
		-- Topi Kurir + Kotak Paket di depan/tangan kanan
		local capCol = if anomalyType == "Kurir Gaib" then Color3.fromRGB(25, 20, 30) else Color3.fromRGB(185, 65, 35)
		addCap(npc, head, capCol, Color3.fromRGB(30, 30, 35))
		-- Strip jaket kurir
		attachAccessoryPart(
			npc,
			torso,
			"CourierStripe",
			Vector3.new(2.04, 0.26, 1.04),
			Color3.fromRGB(235, 185, 70),
			CFrame.new(0, 0.25, 0)
		)
		-- Kotak Paket (Kardus Cokelat untuk kurir normal, Kotak Hitam untuk Kurir Gaib)
		local boxColor = if anomalyType == "Kurir Gaib"
			then Color3.fromRGB(22, 18, 28)
			else Color3.fromRGB(175, 130, 82)
		local labelColor = if anomalyType == "Kurir Gaib"
			then Color3.fromRGB(180, 35, 45)
			else Color3.fromRGB(245, 245, 240)
		attachAccessoryPart(
			npc,
			torso,
			"ParcelBox",
			Vector3.new(1.25, 0.95, 0.95),
			boxColor,
			CFrame.new(0.25, -0.05, -0.95)
		)
		attachAccessoryPart(
			npc,
			torso,
			"ParcelLabel",
			Vector3.new(0.65, 0.42, 0.05),
			labelColor,
			CFrame.new(0.25, 0.05, -1.43)
		)

	elseif vType == "Dosen" then
		-- Rambut rapi + Kacamata + Dasi + Jas/Kemeja Dosen
		local hairCol = if isDosenGaib then Color3.fromRGB(150, 155, 165) else Color3.fromRGB(45, 40, 38)
		addHairStyle(npc, head, hairCol, true)
		-- Frame Kacamata
		local glassColor = Color3.fromRGB(30, 32, 38)
		attachAccessoryPart(npc, head, "GlassesBridge", Vector3.new(0.88, 0.08, 0.08), glassColor, CFrame.new(0, 0.14, -0.62))
		attachAccessoryPart(npc, head, "GlassesLensL", Vector3.new(0.32, 0.22, 0.06), Color3.fromRGB(185, 215, 240), CFrame.new(-0.24, 0.12, -0.63))
		attachAccessoryPart(npc, head, "GlassesLensR", Vector3.new(0.32, 0.22, 0.06), Color3.fromRGB(185, 215, 240), CFrame.new(0.24, 0.12, -0.63))
		-- Dasi formal di dada
		attachAccessoryPart(
			npc,
			torso,
			"NeckTie",
			Vector3.new(0.24, 1.15, 0.06),
			Color3.fromRGB(145, 35, 40),
			CFrame.new(0, 0.22, -0.53)
		)
		-- Lapel jas kiri & kanan
		local blazerCol = Color3.fromRGB(
			math.clamp(math.floor(shirtColor.R * 255 * 0.75), 18, 220),
			math.clamp(math.floor(shirtColor.G * 255 * 0.75), 18, 220),
			math.clamp(math.floor(shirtColor.B * 255 * 0.75), 18, 220)
		)
		attachAccessoryPart(npc, torso, "BlazerLeft", Vector3.new(0.65, 1.75, 1.05), blazerCol, CFrame.new(-0.68, 0.02, 0))
		attachAccessoryPart(npc, torso, "BlazerRight", Vector3.new(0.65, 1.75, 1.05), blazerCol, CFrame.new(0.68, 0.02, 0))
		addLanyardAndBadge(npc, torso, Color3.fromRGB(35, 85, 165), Color3.fromRGB(245, 248, 255))

	elseif vType == "Staf Kampus" then
		-- Topi Staf + Lanyard ID + Saku Seragam
		addCap(npc, head, Color3.fromRGB(45, 68, 95), Color3.fromRGB(32, 48, 68))
		attachAccessoryPart(
			npc,
			torso,
			"UniformPocketL",
			Vector3.new(0.45, 0.45, 0.06),
			Color3.fromRGB(55, 80, 108),
			CFrame.new(-0.48, 0.28, -0.52)
		)
		addLanyardAndBadge(npc, torso, Color3.fromRGB(40, 145, 95), Color3.fromRGB(240, 250, 245))

	elseif vType == "Orang Tua / Wali" or vType == "Tamu Kampus" then
		-- Rambut rapi + Motif Batik/Saku Dada + Kartu Tamu
		addHairStyle(npc, head, Color3.fromRGB(52, 44, 38), true)
		attachAccessoryPart(
			npc,
			torso,
			"FormalPlacket",
			Vector3.new(0.26, 1.72, 0.05),
			Color3.fromRGB(165, 135, 95),
			CFrame.new(0, 0.02, -0.52)
		)
		attachAccessoryPart(
			npc,
			torso,
			"ChestPocket",
			Vector3.new(0.45, 0.48, 0.05),
			Color3.fromRGB(145, 115, 78),
			CFrame.new(0.52, 0.28, -0.52)
		)
		addLanyardAndBadge(npc, torso, Color3.fromRGB(185, 140, 45), Color3.fromRGB(250, 245, 230))

	elseif vType == "Mahasiswa Organisasi" then
		-- Rambut mahasiswa + Jaket Almamater/Himpunan + Lanyard KTM + Map Berkas LPJ
		addHairStyle(npc, head, Color3.fromRGB(32, 30, 35), false)
		local lapelColor = if anomalyType == "Salah Kampus"
			then Color3.fromRGB(175, 35, 45)
			else Color3.fromRGB(25, 85, 165)
		attachAccessoryPart(npc, torso, "AlmamaterSideL", Vector3.new(0.58, 1.75, 1.05), lapelColor, CFrame.new(-0.71, 0.02, 0))
		attachAccessoryPart(npc, torso, "AlmamaterSideR", Vector3.new(0.58, 1.75, 1.05), lapelColor, CFrame.new(0.71, 0.02, 0))
		addLanyardAndBadge(npc, torso, lapelColor, Color3.fromRGB(235, 245, 255))
		-- Map berkas rapat di tangan kiri
		attachAccessoryPart(
			npc,
			leftArm,
			"OrgFolder",
			Vector3.new(0.14, 0.95, 0.72),
			Color3.fromRGB(215, 175, 75),
			CFrame.new(-0.56, -0.35, -0.1)
		)

	else
		-- Mahasiswa & Penghuni Asrama: Rambut + Lanyard KTM Biru ITK + Tas Ransel Kampus
		addHairStyle(npc, head, Color3.fromRGB(28, 28, 32), false)
		addLanyardAndBadge(npc, torso, Color3.fromRGB(0, 115, 215), Color3.fromRGB(235, 245, 255))
		-- Tas Ransel di punggung (Z positif)
		attachAccessoryPart(
			npc,
			torso,
			"BackpackMain",
			Vector3.new(1.45, 1.55, 0.65),
			Color3.fromRGB(38, 44, 56),
			CFrame.new(0, 0.08, 0.78)
		)
		attachAccessoryPart(
			npc,
			torso,
			"BackpackPocket",
			Vector3.new(1.15, 0.75, 0.22),
			Color3.fromRGB(52, 60, 76),
			CFrame.new(0, -0.18, 1.15)
		)
	end

	-- Motor6D joints standar R6 agar tangan dan kaki dapat berayun saat berjalan
	local rootJoint = Instance.new("Motor6D")
	rootJoint.Name = "RootJoint"
	rootJoint.Part0 = hrp
	rootJoint.Part1 = torso
	rootJoint.C0 = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	rootJoint.C1 = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	rootJoint.Parent = hrp

	local neck = Instance.new("Motor6D")
	neck.Name = "Neck"
	neck.Part0 = torso
	neck.Part1 = head
	neck.C0 = CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	neck.C1 = CFrame.new(0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0)
	neck.Parent = torso

	local leftShoulder = Instance.new("Motor6D")
	leftShoulder.Name = "Left Shoulder"
	leftShoulder.Part0 = torso
	leftShoulder.Part1 = leftArm
	leftShoulder.C0 = CFrame.new(-1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	leftShoulder.C1 = CFrame.new(0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	leftShoulder.Parent = torso

	local rightShoulder = Instance.new("Motor6D")
	rightShoulder.Name = "Right Shoulder"
	rightShoulder.Part0 = torso
	rightShoulder.Part1 = rightArm
	rightShoulder.C0 = CFrame.new(1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	rightShoulder.C1 = CFrame.new(-0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	rightShoulder.Parent = torso

	local leftHip = Instance.new("Motor6D")
	leftHip.Name = "Left Hip"
	leftHip.Part0 = torso
	leftHip.Part1 = leftLeg
	leftHip.C0 = CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	leftHip.C1 = CFrame.new(-0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
	leftHip.Parent = torso

	local rightHip = Instance.new("Motor6D")
	rightHip.Name = "Right Hip"
	rightHip.Part0 = torso
	rightHip.Part1 = rightLeg
	rightHip.C0 = CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	rightHip.C1 = CFrame.new(0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
	rightHip.Parent = torso

	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.PlatformStand = true
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
	humanoid.Parent = npc

	npc.PrimaryPart = hrp
	return npc
end

return R6AvatarBuilder
