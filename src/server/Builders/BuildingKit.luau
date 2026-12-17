--!strict
-- BuildingKit.luau
-- Kumpulan helper modular untuk membangun gedung 3D ITK (GedungA & GedungB) secara presisi:
-- - Zero Z-fighting (semua kotak dihitung edge-to-edge tanpa tumpang tindih bidang)
-- - Bukaan pintu & jendela asli (memecah tembok, bukan menempel part di tembok solid)
-- - Tangga U-shape ramah R6, railing stainless, papan nama SurfaceGui, lampu malam, dan Trigger marker.

local BuildingKit = {}

export type WallOpening = {
	a1: number, -- posisi awal sepanjang sumbu dinding
	a2: number, -- posisi akhir sepanjang sumbu dinding
	y1: number, -- tinggi bawah relatif terhadap yBot
	y2: number, -- tinggi atas relatif terhadap yBot
	kind: "Door" | "Window" | "Open",
	style: ("Exterior" | "Corridor" | "Simple")?,
	openPositive: boolean?,
}

export type TriggerMarkerAttrs = {
	TriggerType: "Evidence" | "AnomalyPoint" | "RoomEntry" | "CctvMount",
	EvidenceId: string,
	Building: "Gedung A" | "Gedung B",
	Title: string,
	ActionText: string,
}

BuildingKit.Palette = {
	ConcretePlinth = Color3.fromRGB(165, 165, 160),
	ConcreteCol = Color3.fromRGB(205, 204, 196),
	Slab = Color3.fromRGB(224, 222, 214),
	SlabTrim = Color3.fromRGB(185, 185, 180),
	WallCream = Color3.fromRGB(238, 242, 236),
	WallWarm = Color3.fromRGB(244, 243, 228),
	WallInterior = Color3.fromRGB(232, 235, 232),
	AcpCharcoal = Color3.fromRGB(56, 62, 70),
	AcpTosca = Color3.fromRGB(0, 168, 156),
	RoofMetal = Color3.fromRGB(158, 164, 170),
	RoofDark = Color3.fromRGB(68, 74, 82),
	GlassDark = Color3.fromRGB(78, 86, 98),
	SkylightGlass = Color3.fromRGB(185, 200, 210),
	Stainless = Color3.fromRGB(186, 190, 194),
	WoodDoor = Color3.fromRGB(190, 134, 96),
	WoodDark = Color3.fromRGB(115, 76, 48),
	RedCarpet = Color3.fromRGB(150, 38, 42),
	BlueSeat = Color3.fromRGB(45, 78, 135),
	BlackMetal = Color3.fromRGB(36, 40, 46),
	SignBg = Color3.fromRGB(26, 36, 50),
	SignText = Color3.fromRGB(240, 244, 248),
}

function BuildingKit.SetCommonProps(
	part: BasePart,
	name: string,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	transparency: number?,
	canCollide: boolean?
)
	part.Name = name
	part.Anchored = true
	part.CanCollide = if canCollide ~= nil then canCollide else true
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
end

function BuildingKit.MakeBoxLocal(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	minY: number,
	maxY: number,
	minZ: number,
	maxZ: number,
	name: string,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	transparency: number?,
	canCollide: boolean?
): Part?
	local sx = maxX - minX
	local sy = maxY - minY
	local sz = maxZ - minZ
	if sx <= 0.01 or sy <= 0.01 or sz <= 0.01 then
		return nil
	end

	local part = Instance.new("Part")
	part.Size = Vector3.new(sx, sy, sz)
	part.CFrame = frameCF * CFrame.new((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)
	BuildingKit.SetCommonProps(part, name, color, material, parent, transparency, canCollide)
	return part
end

function BuildingKit.MakeWedgeLocal(
	frameCF: CFrame,
	center: Vector3,
	size: Vector3,
	rotAngles: CFrame,
	name: string,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Size = size
	wedge.CFrame = frameCF * CFrame.new(center) * rotAngles
	BuildingKit.SetCommonProps(wedge, name, color, material, parent)
	return wedge
end

function BuildingKit.MakeHorizontalTriangularSlab(
	frameCF: CFrame,
	x1: number,
	x2: number,
	zAnchor: number,
	zDropWest: number,
	minY: number,
	maxY: number,
	name: string,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): WedgePart
	local lengthX = x2 - x1
	local thicknessY = maxY - minY
	local wedge = Instance.new("WedgePart")
	wedge.Size = Vector3.new(thicknessY, zDropWest, lengthX)
	local cx = (x1 + x2) * 0.5
	local cy = (minY + maxY) * 0.5
	local cz = zAnchor - zDropWest * 0.5
	wedge.CFrame = frameCF * CFrame.new(cx, cy, cz) * CFrame.Angles(0, -math.pi / 2, math.pi / 2)
	BuildingKit.SetCommonProps(wedge, name, color, material, parent)
	return wedge
end

function BuildingKit.AddColumnGrid(
	frameCF: CFrame,
	xCoords: { number },
	zCoords: { number },
	yBottom: number,
	yTop: number,
	colWidth: number,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	prefix: string
)
	local half = colWidth * 0.5
	for xi, cx in ipairs(xCoords) do
		for zi, cz in ipairs(zCoords) do
			BuildingKit.MakeBoxLocal(
				frameCF,
				cx - half,
				cx + half,
				yBottom,
				yTop,
				cz - half,
				cz + half,
				string.format("%s_Col_%d_%d", prefix, xi, zi),
				color,
				material,
				parent
			)
		end
	end
end

function BuildingKit.AddBeamGrid(
	frameCF: CFrame,
	xCoords: { number },
	zCoords: { number },
	yBeamBottom: number,
	yBeamTop: number,
	colWidth: number,
	beamWidth: number,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	prefix: string
)
	local colHalf = colWidth * 0.5
	local beamHalf = beamWidth * 0.5

	for zi, cz in ipairs(zCoords) do
		for xi = 1, #xCoords - 1 do
			BuildingKit.MakeBoxLocal(
				frameCF,
				xCoords[xi] + colHalf,
				xCoords[xi + 1] - colHalf,
				yBeamBottom,
				yBeamTop,
				cz - beamHalf,
				cz + beamHalf,
				string.format("%s_BeamX_%d_%d", prefix, xi, zi),
				color,
				material,
				parent
			)
		end
	end

	for xi, cx in ipairs(xCoords) do
		for zi = 1, #zCoords - 1 do
			BuildingKit.MakeBoxLocal(
				frameCF,
				cx - beamHalf,
				cx + beamHalf,
				yBeamBottom,
				yBeamTop,
				zCoords[zi] + colHalf,
				zCoords[zi + 1] - colHalf,
				string.format("%s_BeamZ_%d_%d", prefix, xi, zi),
				color,
				material,
				parent
			)
		end
	end
end

local function insertDoorLeaf(
	frameCF: CFrame,
	hingeX: number,
	hingeZ: number,
	yBot: number,
	doorWidth: number,
	doorHeight: number,
	wallThickness: number,
	alongX: boolean,
	openPositive: boolean,
	name: string,
	parent: Instance
)
	local halfFrameT = wallThickness * 0.5 + 0.08
	local jambW = 0.32
	local dirSign = if openPositive then 1 else -1

	-- Kusen pintu Charcoal rapi di tepi bukaan (tanpa tumpang tindih dengan lintel atas)
	if alongX then
		BuildingKit.MakeBoxLocal(frameCF, hingeX, hingeX + jambW, yBot, yBot + doorHeight, hingeZ - halfFrameT, hingeZ + halfFrameT, name .. "_JambL", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, hingeX + doorWidth - jambW, hingeX + doorWidth, yBot, yBot + doorHeight, hingeZ - halfFrameT, hingeZ + halfFrameT, name .. "_JambR", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, hingeX + jambW, hingeX + doorWidth - jambW, yBot + doorHeight - 0.3, yBot + doorHeight, hingeZ - halfFrameT, hingeZ + halfFrameT, name .. "_Head", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
	else
		BuildingKit.MakeBoxLocal(frameCF, hingeX - halfFrameT, hingeX + halfFrameT, yBot, yBot + doorHeight, hingeZ, hingeZ + jambW, name .. "_JambL", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, hingeX - halfFrameT, hingeX + halfFrameT, yBot, yBot + doorHeight, hingeZ + doorWidth - jambW, hingeZ + doorWidth, name .. "_JambR", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, hingeX - halfFrameT, hingeX + halfFrameT, yBot + doorHeight - 0.3, yBot + doorHeight, hingeZ + jambW, hingeZ + doorWidth - jambW, name .. "_Head", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
	end

	-- Daun pintu tunggal terbuka 72 derajat ke dalam ruangan (abu-abu gelap/slate khas ITK + kaca intip vertikal)
	local leafW = math.max(1.5, doorWidth - jambW * 2 - 0.15)
	local leafH = math.max(4.0, doorHeight - 0.35)
	local leafColor = Color3.fromRGB(58, 64, 72)

	local leaf = Instance.new("Part")
	leaf.Size = Vector3.new(leafW, leafH, 0.28)
	local swingModelAngle = if alongX
		then (if dirSign > 0 then math.rad(-72) else math.rad(72))
		else (if dirSign > 0 then math.rad(18) else math.rad(162))

	local pivotLocal = if alongX
		then Vector3.new(hingeX + jambW + 0.08, yBot + leafH * 0.5, hingeZ + dirSign * (wallThickness * 0.35))
		else Vector3.new(hingeX + dirSign * (wallThickness * 0.35), yBot + leafH * 0.5, hingeZ + jambW + 0.08)

	local leafCF = frameCF * CFrame.new(pivotLocal) * CFrame.Angles(0, swingModelAngle, 0) * CFrame.new(leafW * 0.5, 0, 0)
	leaf.CFrame = leafCF
	BuildingKit.SetCommonProps(leaf, name .. "_Leaf", leafColor, Enum.Material.SmoothPlastic, parent)

	-- Kaca intip & gagang pintu stainless
	local vision = Instance.new("Part")
	vision.Size = Vector3.new(0.65, leafH * 0.48, 0.32)
	vision.CFrame = leafCF * CFrame.new(leafW * 0.22, leafH * 0.12, 0)
	BuildingKit.SetCommonProps(vision, name .. "_Glass", BuildingKit.Palette.GlassDark, Enum.Material.Glass, parent, 0.45, false)

	local handle = Instance.new("Part")
	handle.Size = Vector3.new(0.24, 0.85, 0.52)
	handle.CFrame = leafCF * CFrame.new(leafW * 0.40, -0.4, 0)
	BuildingKit.SetCommonProps(handle, name .. "_Handle", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent, 0, false)
end

local function insertWindowAssembly(
	frameCF: CFrame,
	alongX: boolean,
	posFixed: number,
	wallThickness: number,
	a1: number,
	a2: number,
	y1: number,
	y2: number,
	style: ("Exterior" | "Corridor" | "Simple")?,
	name: string,
	parent: Instance
)
	local span = a2 - a1
	local h = y2 - y1
	if span <= 0.4 or h <= 0.4 then
		return
	end

	local winStyle = style or "Exterior"
	local frameCol = if winStyle == "Corridor" then BuildingKit.Palette.WallCream else BuildingKit.Palette.AcpCharcoal
	local frameMat = if winStyle == "Corridor" then Enum.Material.SmoothPlastic else Enum.Material.Metal
	local glassTr = if winStyle == "Corridor" then 0.48 else 0.36
	local proudHalf = wallThickness * 0.5 + 0.06
	local stepSpan = if winStyle == "Corridor" then 4.2 else 4.8
	local transomFrac = if winStyle == "Corridor" then 0.42 else 0.65
	local transomY = y1 + h * transomFrac

	if alongX then
		BuildingKit.MakeBoxLocal(
			frameCF,
			a1 + 0.16,
			a2 - 0.16,
			y1 + 0.18,
			y2 - 0.18,
			posFixed - 0.08,
			posFixed + 0.08,
			name .. "_Glass",
			BuildingKit.Palette.GlassDark,
			Enum.Material.Glass,
			parent,
			glassTr,
			true
		)
		BuildingKit.MakeBoxLocal(frameCF, a1, a2, y1, y1 + 0.24, posFixed - proudHalf, posFixed + proudHalf, name .. "_Sill", frameCol, frameMat, parent)
		BuildingKit.MakeBoxLocal(frameCF, a1, a2, y2 - 0.24, y2, posFixed - proudHalf, posFixed + proudHalf, name .. "_Head", frameCol, frameMat, parent)
		if h >= 3.2 and winStyle ~= "Simple" then
			BuildingKit.MakeBoxLocal(frameCF, a1 + 0.2, a2 - 0.2, transomY - 0.12, transomY + 0.12, posFixed - proudHalf * 0.9, posFixed + proudHalf * 0.9, name .. "_Transom", frameCol, frameMat, parent)
		end
		local cols = math.max(1, math.floor(span / stepSpan))
		for i = 0, cols do
			local mx = a1 + (span * i / cols)
			BuildingKit.MakeBoxLocal(
				frameCF,
				mx - 0.11,
				mx + 0.11,
				y1 + 0.22,
				y2 - 0.22,
				posFixed - proudHalf * 0.92,
				posFixed + proudHalf * 0.92,
				string.format("%s_Mul_%d", name, i),
				frameCol,
				frameMat,
				parent
			)
		end
	else
		BuildingKit.MakeBoxLocal(
			frameCF,
			posFixed - 0.08,
			posFixed + 0.08,
			y1 + 0.18,
			y2 - 0.18,
			a1 + 0.16,
			a2 - 0.16,
			name .. "_Glass",
			BuildingKit.Palette.GlassDark,
			Enum.Material.Glass,
			parent,
			glassTr,
			true
		)
		BuildingKit.MakeBoxLocal(frameCF, posFixed - proudHalf, posFixed + proudHalf, y1, y1 + 0.24, a1, a2, name .. "_Sill", frameCol, frameMat, parent)
		BuildingKit.MakeBoxLocal(frameCF, posFixed - proudHalf, posFixed + proudHalf, y2 - 0.24, y2, a1, a2, name .. "_Head", frameCol, frameMat, parent)
		if h >= 3.2 and winStyle ~= "Simple" then
			BuildingKit.MakeBoxLocal(frameCF, posFixed - proudHalf * 0.9, posFixed + proudHalf * 0.9, transomY - 0.12, transomY + 0.12, a1 + 0.2, a2 - 0.2, name .. "_Transom", frameCol, frameMat, parent)
		end
		local cols = math.max(1, math.floor(span / stepSpan))
		for i = 0, cols do
			local mz = a1 + (span * i / cols)
			BuildingKit.MakeBoxLocal(
				frameCF,
				posFixed - proudHalf * 0.92,
				posFixed + proudHalf * 0.92,
				y1 + 0.22,
				y2 - 0.22,
				mz - 0.11,
				mz + 0.11,
				string.format("%s_Mul_%d", name, i),
				frameCol,
				frameMat,
				parent
			)
		end
	end
end

local function normalizeOpeningY(yBot: number, yTop: number, opY1: number, opY2: number): (number, number)
	local rel1 = opY1
	local rel2 = opY2
	if math.abs(yBot) > 0.5 and math.abs(opY1 - yBot) < 0.05 and opY2 > yBot then
		rel1 = 0
		rel2 = opY2 - yBot
	end
	local oy1 = math.clamp(yBot + rel1, yBot, yTop)
	local oy2 = math.clamp(yBot + rel2, oy1, yTop)
	return oy1, oy2
end

-- Bangun dinding sepanjang X pada posisi Z tetap dengan bukaan nyata
function BuildingKit.BuildWallWithOpeningsX(
	frameCF: CFrame,
	x1: number,
	x2: number,
	yBot: number,
	yTop: number,
	zCenter: number,
	thickness: number,
	openings: { WallOpening },
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	prefix: string
)
	local halfT = thickness * 0.5
	local sorted = table.clone(openings)
	table.sort(sorted, function(a, b)
		return a.a1 < b.a1
	end)

	local curX = x1
	for idx, op in ipairs(sorted) do
		local ox1 = math.clamp(op.a1, curX, x2)
		local ox2 = math.clamp(op.a2, ox1, x2)
		if ox1 - curX > 0.02 then
			BuildingKit.MakeBoxLocal(frameCF, curX, ox1, yBot, yTop, zCenter - halfT, zCenter + halfT, string.format("%s_Seg_%d", prefix, idx), color, material, parent)
		end
		if ox2 - ox1 > 0.05 then
			local oy1, oy2 = normalizeOpeningY(yBot, yTop, op.y1, op.y2)
			BuildingKit.MakeBoxLocal(frameCF, ox1, ox2, yBot, oy1, zCenter - halfT, zCenter + halfT, string.format("%s_Sill_%d", prefix, idx), color, material, parent)
			BuildingKit.MakeBoxLocal(frameCF, ox1, ox2, oy2, yTop, zCenter - halfT, zCenter + halfT, string.format("%s_Lintel_%d", prefix, idx), color, material, parent)

			if op.kind == "Window" then
				insertWindowAssembly(frameCF, true, zCenter, thickness, ox1, ox2, oy1, oy2, op.style, string.format("%s_Win_%d", prefix, idx), parent)
			elseif op.kind == "Door" then
				local openPos = if op.openPositive ~= nil then op.openPositive else true
				insertDoorLeaf(frameCF, ox1, zCenter, oy1, ox2 - ox1, oy2 - oy1, thickness, true, openPos, string.format("%s_Door_%d", prefix, idx), parent)
			end
		end
		curX = ox2
	end

	if x2 - curX > 0.02 then
		BuildingKit.MakeBoxLocal(frameCF, curX, x2, yBot, yTop, zCenter - halfT, zCenter + halfT, prefix .. "_End", color, material, parent)
	end
end

-- Bangun dinding sepanjang Z pada posisi X tetap dengan bukaan nyata
function BuildingKit.BuildWallWithOpeningsZ(
	frameCF: CFrame,
	z1: number,
	z2: number,
	yBot: number,
	yTop: number,
	xCenter: number,
	thickness: number,
	openings: { WallOpening },
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	prefix: string
)
	local halfT = thickness * 0.5
	local sorted = table.clone(openings)
	table.sort(sorted, function(a, b)
		return a.a1 < b.a1
	end)

	local curZ = z1
	for idx, op in ipairs(sorted) do
		local oz1 = math.clamp(op.a1, curZ, z2)
		local oz2 = math.clamp(op.a2, oz1, z2)
		if oz1 - curZ > 0.02 then
			BuildingKit.MakeBoxLocal(frameCF, xCenter - halfT, xCenter + halfT, yBot, yTop, curZ, oz1, string.format("%s_Seg_%d", prefix, idx), color, material, parent)
		end
		if oz2 - oz1 > 0.05 then
			local oy1, oy2 = normalizeOpeningY(yBot, yTop, op.y1, op.y2)
			BuildingKit.MakeBoxLocal(frameCF, xCenter - halfT, xCenter + halfT, yBot, oy1, oz1, oz2, string.format("%s_Sill_%d", prefix, idx), color, material, parent)
			BuildingKit.MakeBoxLocal(frameCF, xCenter - halfT, xCenter + halfT, oy2, yTop, oz1, oz2, string.format("%s_Lintel_%d", prefix, idx), color, material, parent)

			if op.kind == "Window" then
				insertWindowAssembly(frameCF, false, xCenter, thickness, oz1, oz2, oy1, oy2, op.style, string.format("%s_Win_%d", prefix, idx), parent)
			elseif op.kind == "Door" then
				local openPos = if op.openPositive ~= nil then op.openPositive else true
				insertDoorLeaf(frameCF, xCenter, oz1, oy1, oz2 - oz1, oy2 - oy1, thickness, false, openPos, string.format("%s_Door_%d", prefix, idx), parent)
			end
		end
		curZ = oz2
	end

	if z2 - curZ > 0.02 then
		BuildingKit.MakeBoxLocal(frameCF, xCenter - halfT, xCenter + halfT, yBot, yTop, curZ, z2, prefix .. "_End", color, material, parent)
	end
end

-- Railing stainless horizontal (curb beton rendah + 4 pipa tipis + hand-rail atas + tiang)
function BuildingKit.BuildRailingLine(
	frameCF: CFrame,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	yFloor: number,
	height: number,
	name: string,
	parent: Instance
)
	local p1 = Vector3.new(x1, 0, z1)
	local p2 = Vector3.new(x2, 0, z2)
	local delta = p2 - p1
	local len = delta.Magnitude
	if len < 0.5 then
		return
	end

	local dir = delta.Unit
	local railMid = (p1 + p2) * 0.5
	local lookCf = CFrame.lookAt(Vector3.zero, dir)

	local curbH = 0.45
	local curb = Instance.new("Part")
	curb.Size = Vector3.new(0.48, curbH, len)
	curb.CFrame = frameCF * CFrame.new(railMid.X, yFloor + curbH * 0.5, railMid.Z) * lookCf
	BuildingKit.SetCommonProps(curb, name .. "_Curb", BuildingKit.Palette.WallCream, Enum.Material.Concrete, parent)

	local topRail = Instance.new("Part")
	topRail.Size = Vector3.new(0.28, 0.28, len)
	topRail.CFrame = frameCF * CFrame.new(railMid.X, yFloor + height - 0.14, railMid.Z) * lookCf
	BuildingKit.SetCommonProps(topRail, name .. "_TopBar", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)

	for idx, frac in ipairs({ 0.28, 0.46, 0.64, 0.82 }) do
		local bar = Instance.new("Part")
		bar.Size = Vector3.new(0.13, 0.13, len)
		bar.CFrame = frameCF * CFrame.new(railMid.X, yFloor + height * frac, railMid.Z) * lookCf
		BuildingKit.SetCommonProps(bar, string.format("%s_Bar_%d", name, idx), BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
	end

	local posts = math.max(2, math.floor(len / 7.5) + 1)
	for i = 0, posts - 1 do
		local t = i / (posts - 1)
		local pt = p1:Lerp(p2, t)
		local post = Instance.new("Part")
		post.Size = Vector3.new(0.24, height - curbH, 0.24)
		post.CFrame = frameCF * CFrame.new(pt.X, yFloor + curbH + (height - curbH) * 0.5, pt.Z)
		BuildingKit.SetCommonProps(post, string.format("%s_Post_%d", name, i + 1), BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
	end
end

local function addRiserSticker(
	frameCF: CFrame,
	alongXAxis: boolean,
	posPositive: boolean,
	faceCoord: number,
	minCross: number,
	maxCross: number,
	yTop: number,
	rise: number,
	stepIndex: number,
	prefix: string,
	parent: Instance
)
	if stepIndex % 3 ~= 1 then
		return
	end
	local span = maxCross - minCross
	local centerCross = (minCross + maxCross) * 0.5
	local stickerW = math.min(3.2, math.max(1.2, span * 0.36))
	local h = math.min(0.45, math.max(0.22, rise * 0.52))
	local yMid = yTop - rise * 0.5
	local y1, y2 = yMid - h * 0.5, yMid + h * 0.5
	local off1 = if posPositive then faceCoord + 0.01 else faceCoord - 0.05
	local off2 = if posPositive then faceCoord + 0.05 else faceCoord - 0.01
	local isOrange = (math.floor(stepIndex / 3) % 2 == 0)
	local col = if isOrange then Color3.fromRGB(218, 126, 38) else BuildingKit.Palette.AcpCharcoal
	local arrowCol = Color3.fromRGB(32, 138, 72)

	if alongXAxis then
		BuildingKit.MakeBoxLocal(
			frameCF,
			off1,
			off2,
			y1,
			y2,
			centerCross - stickerW * 0.5,
			centerCross + stickerW * 0.5,
			prefix .. "_Warn_" .. stepIndex,
			col,
			Enum.Material.SmoothPlastic,
			parent,
			0,
			false
		)
		BuildingKit.MakeBoxLocal(
			frameCF,
			off1,
			off2,
			y1,
			y2,
			minCross + 0.4,
			minCross + 1.0,
			prefix .. "_Arrow_" .. stepIndex,
			arrowCol,
			Enum.Material.SmoothPlastic,
			parent,
			0,
			false
		)
	else
		BuildingKit.MakeBoxLocal(
			frameCF,
			centerCross - stickerW * 0.5,
			centerCross + stickerW * 0.5,
			y1,
			y2,
			off1,
			off2,
			prefix .. "_Warn_" .. stepIndex,
			col,
			Enum.Material.SmoothPlastic,
			parent,
			0,
			false
		)
		BuildingKit.MakeBoxLocal(
			frameCF,
			minCross + 0.4,
			minCross + 1.0,
			y1,
			y2,
			off1,
			off2,
			prefix .. "_Arrow_" .. stepIndex,
			arrowCol,
			Enum.Material.SmoothPlastic,
			parent,
			0,
			false
		)
	end
end

-- Tangga beton U-shape 2 arah ramah R6 (naik dari yStart ke yEnd dalam kotak lubang minX..maxX, minZ..maxZ)
-- enterFromMaxZ = false/nil: masuk & keluar dari sisi minZ (bordes di maxZ)
-- enterFromMaxZ = true: masuk & keluar dari sisi maxZ (bordes di minZ)
function BuildingKit.BuildUStaircase(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	yStart: number,
	yEnd: number,
	minZ: number,
	maxZ: number,
	name: string,
	parent: Instance,
	enterFromMaxZ: boolean?
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local midX = (minX + maxX) * 0.5
	local yMid = (yStart + yEnd) * 0.5
	local landingDepth = math.min(7.0, (maxZ - minZ) * 0.26)
	local stepsPerFlight = 12
	local rise1 = (yMid - yStart) / stepsPerFlight
	local rise2 = (yEnd - yMid) / stepsPerFlight

	if enterFromMaxZ then
		local zBordesEnd = minZ + landingDepth
		local zFlightStart = maxZ - 2.0
		local flightLenZ = math.max(8.0, zFlightStart - zBordesEnd)
		local runZ = flightLenZ / stepsPerFlight

		BuildingKit.MakeBoxLocal(frameCF, minX + 0.2, midX - 0.3, yStart - 1.2, yStart, zFlightStart, maxZ, "PadBawah", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		for i = 1, stepsPerFlight do
			local syTop = yStart + i * rise1
			local syBot = math.max(yStart - 1.2, syTop - 1.5)
			local sz2 = zFlightStart - (i - 1) * runZ
			local sz1 = sz2 - runZ
			BuildingKit.MakeBoxLocal(
				frameCF,
				minX + 0.25,
				midX - 0.3,
				syBot,
				syTop,
				sz1,
				sz2,
				string.format("Step1_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, false, true, sz2, minX + 0.25, midX - 0.3, syTop, rise1, i, "St1", model)
		end

		BuildingKit.MakeBoxLocal(
			frameCF,
			minX + 0.15,
			maxX - 0.15,
			yMid - 1.3,
			yMid,
			minZ + 0.15,
			zBordesEnd,
			"BordesTengah",
			BuildingKit.Palette.SlabTrim,
			Enum.Material.Concrete,
			model
		)

		for i = 1, stepsPerFlight do
			local syTop = yMid + i * rise2
			local syBot = math.max(yMid - 1.2, syTop - 1.5)
			local sz1 = zBordesEnd + (i - 1) * runZ
			local sz2 = sz1 + runZ
			BuildingKit.MakeBoxLocal(
				frameCF,
				midX + 0.3,
				maxX - 0.25,
				syBot,
				syTop,
				sz1,
				sz2,
				string.format("Step2_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, false, false, sz1, midX + 0.3, maxX - 0.25, syTop, rise2, i, "St2", model)
		end

		BuildingKit.MakeBoxLocal(frameCF, midX + 0.3, maxX - 0.2, yEnd - 1.5, yEnd, zFlightStart, maxZ, "BordesAtas", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		BuildingKit.BuildRailingLine(frameCF, midX, zBordesEnd + 0.4, midX, zFlightStart - 0.4, yMid, 3.2, "RailMid", model)
		BuildingKit.BuildRailingLine(frameCF, minX + 0.3, minZ + 0.35, maxX - 0.3, minZ + 0.35, yMid, 3.3, "RailBordesLuar", model)
	else
		local zBordesStart = maxZ - landingDepth
		local zFlightStart = minZ + 2.0
		local flightLenZ = math.max(8.0, zBordesStart - zFlightStart)
		local runZ = flightLenZ / stepsPerFlight

		BuildingKit.MakeBoxLocal(frameCF, minX + 0.2, midX - 0.3, yStart - 1.2, yStart, minZ, zFlightStart, "PadBawah", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		for i = 1, stepsPerFlight do
			local syTop = yStart + i * rise1
			local syBot = math.max(yStart - 1.2, syTop - 1.5)
			local sz1 = zFlightStart + (i - 1) * runZ
			local sz2 = sz1 + runZ
			BuildingKit.MakeBoxLocal(
				frameCF,
				minX + 0.25,
				midX - 0.3,
				syBot,
				syTop,
				sz1,
				sz2,
				string.format("Step1_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, false, false, sz1, minX + 0.25, midX - 0.3, syTop, rise1, i, "St1", model)
		end

		BuildingKit.MakeBoxLocal(
			frameCF,
			minX + 0.15,
			maxX - 0.15,
			yMid - 1.3,
			yMid,
			zBordesStart,
			maxZ - 0.15,
			"BordesTengah",
			BuildingKit.Palette.SlabTrim,
			Enum.Material.Concrete,
			model
		)

		for i = 1, stepsPerFlight do
			local syTop = yMid + i * rise2
			local syBot = math.max(yMid - 1.2, syTop - 1.5)
			local sz2 = zBordesStart - (i - 1) * runZ
			local sz1 = sz2 - runZ
			BuildingKit.MakeBoxLocal(
				frameCF,
				midX + 0.3,
				maxX - 0.25,
				syBot,
				syTop,
				sz1,
				sz2,
				string.format("Step2_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, false, true, sz2, midX + 0.3, maxX - 0.25, syTop, rise2, i, "St2", model)
		end

		BuildingKit.MakeBoxLocal(frameCF, midX + 0.3, maxX - 0.2, yEnd - 1.5, yEnd, minZ, zFlightStart, "BordesAtas", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		BuildingKit.BuildRailingLine(frameCF, midX, zFlightStart + 0.4, midX, zBordesStart - 0.4, yMid, 3.2, "RailMid", model)
		BuildingKit.BuildRailingLine(frameCF, minX + 0.3, maxZ - 0.35, maxX - 0.3, maxZ - 0.35, yMid, 3.3, "RailBordesLuar", model)
	end

	return model
end

-- Tangga U 2-flight sejajar sumbu X (enterFromMaxX = true berarti naik/keluar di sisi maxX / Timur)
function BuildingKit.BuildUStaircaseX(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	yStart: number,
	yEnd: number,
	minZ: number,
	maxZ: number,
	name: string,
	parent: Instance,
	enterFromMaxX: boolean?
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local midZ = (minZ + maxZ) * 0.5
	local yMid = (yStart + yEnd) * 0.5
	local landingDepth = math.min(7.0, (maxX - minX) * 0.26)
	local stepsPerFlight = 12
	local rise1 = (yMid - yStart) / stepsPerFlight
	local rise2 = (yEnd - yMid) / stepsPerFlight

	if enterFromMaxX then
		local xBordesEnd = minX + landingDepth
		local xFlightStart = maxX - 2.0
		local flightLenX = math.max(8.0, xFlightStart - xBordesEnd)
		local runX = flightLenX / stepsPerFlight

		BuildingKit.MakeBoxLocal(frameCF, xFlightStart, maxX, yStart - 1.2, yStart, minZ + 0.2, midZ - 0.3, "PadBawah", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		for i = 1, stepsPerFlight do
			local syTop = yStart + i * rise1
			local syBot = math.max(yStart - 1.2, syTop - 1.5)
			local sx2 = xFlightStart - (i - 1) * runX
			local sx1 = sx2 - runX
			BuildingKit.MakeBoxLocal(
				frameCF,
				sx1,
				sx2,
				syBot,
				syTop,
				minZ + 0.25,
				midZ - 0.3,
				string.format("Step1_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, true, true, sx2, minZ + 0.25, midZ - 0.3, syTop, rise1, i, "StX1", model)
		end

		BuildingKit.MakeBoxLocal(
			frameCF,
			minX + 0.15,
			xBordesEnd,
			yMid - 1.3,
			yMid,
			minZ + 0.15,
			maxZ - 0.15,
			"BordesTengah",
			BuildingKit.Palette.SlabTrim,
			Enum.Material.Concrete,
			model
		)

		for i = 1, stepsPerFlight do
			local syTop = yMid + i * rise2
			local syBot = math.max(yMid - 1.2, syTop - 1.5)
			local sx1 = xBordesEnd + (i - 1) * runX
			local sx2 = sx1 + runX
			BuildingKit.MakeBoxLocal(
				frameCF,
				sx1,
				sx2,
				syBot,
				syTop,
				midZ + 0.3,
				maxZ - 0.25,
				string.format("Step2_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, true, false, sx1, midZ + 0.3, maxZ - 0.25, syTop, rise2, i, "StX2", model)
		end

		BuildingKit.MakeBoxLocal(frameCF, xFlightStart, maxX, yEnd - 1.5, yEnd, midZ + 0.3, maxZ - 0.2, "BordesAtas", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		BuildingKit.BuildRailingLine(frameCF, xBordesEnd + 0.4, midZ, xFlightStart - 0.4, midZ, yMid, 3.2, "RailMid", model)
		BuildingKit.BuildRailingLine(frameCF, minX + 0.35, minZ + 0.3, minX + 0.35, maxZ - 0.3, yMid, 3.3, "RailBordesLuar", model)
	else
		local xBordesStart = maxX - landingDepth
		local xFlightStart = minX + 2.0
		local flightLenX = math.max(8.0, xBordesStart - xFlightStart)
		local runX = flightLenX / stepsPerFlight

		BuildingKit.MakeBoxLocal(frameCF, minX, xFlightStart, yStart - 1.2, yStart, minZ + 0.2, midZ - 0.3, "PadBawah", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		for i = 1, stepsPerFlight do
			local syTop = yStart + i * rise1
			local syBot = math.max(yStart - 1.2, syTop - 1.5)
			local sx1 = xFlightStart + (i - 1) * runX
			local sx2 = sx1 + runX
			BuildingKit.MakeBoxLocal(
				frameCF,
				sx1,
				sx2,
				syBot,
				syTop,
				minZ + 0.25,
				midZ - 0.3,
				string.format("Step1_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, true, false, sx1, minZ + 0.25, midZ - 0.3, syTop, rise1, i, "StX1", model)
		end

		BuildingKit.MakeBoxLocal(
			frameCF,
			xBordesStart,
			maxX - 0.15,
			yMid - 1.3,
			yMid,
			minZ + 0.15,
			maxZ - 0.15,
			"BordesTengah",
			BuildingKit.Palette.SlabTrim,
			Enum.Material.Concrete,
			model
		)

		for i = 1, stepsPerFlight do
			local syTop = yMid + i * rise2
			local syBot = math.max(yMid - 1.2, syTop - 1.5)
			local sx2 = xBordesStart - (i - 1) * runX
			local sx1 = sx2 - runX
			BuildingKit.MakeBoxLocal(
				frameCF,
				sx1,
				sx2,
				syBot,
				syTop,
				midZ + 0.3,
				maxZ - 0.25,
				string.format("Step2_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
			addRiserSticker(frameCF, true, true, sx2, midZ + 0.3, maxZ - 0.25, syTop, rise2, i, "StX2", model)
		end

		BuildingKit.MakeBoxLocal(frameCF, minX, xFlightStart, yEnd - 1.5, yEnd, midZ + 0.3, maxZ - 0.2, "BordesAtas", BuildingKit.Palette.SlabTrim, Enum.Material.Concrete, model)

		BuildingKit.BuildRailingLine(frameCF, xFlightStart + 0.4, midZ, xBordesStart - 0.4, midZ, yMid, 3.2, "RailMid", model)
		BuildingKit.BuildRailingLine(frameCF, maxX - 0.35, minZ + 0.3, maxX - 0.35, maxZ - 0.3, yMid, 3.3, "RailBordesLuar", model)
	end

	return model
end

-- Tangga lurus beton untuk jembatan penyeberangan atau tangga turun ke parkiran bawah
function BuildingKit.BuildStraightStaircase(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	yStart: number,
	yEnd: number,
	minZ: number,
	maxZ: number,
	alongX: boolean,
	ascendToMax: boolean,
	steps: number,
	name: string,
	parent: Instance
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local count = math.max(2, steps)
	local rise = (yEnd - yStart) / count
	local yBase = math.min(yStart, yEnd)

	if alongX then
		local run = (maxX - minX) / count
		for i = 1, count do
			local sx1 = if ascendToMax then (minX + (i - 1) * run) else (maxX - i * run)
			local sx2 = if ascendToMax then (minX + i * run) else (maxX - (i - 1) * run)
			local syTop = yStart + i * rise
			local syBot = math.max(yBase - 0.5, syTop - 1.6)
			BuildingKit.MakeBoxLocal(
				frameCF,
				sx1,
				sx2,
				syBot,
				syTop,
				minZ,
				maxZ,
				string.format("Step_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
		end
	else
		local run = (maxZ - minZ) / count
		for i = 1, count do
			local sz1 = if ascendToMax then (minZ + (i - 1) * run) else (maxZ - i * run)
			local sz2 = if ascendToMax then (minZ + i * run) else (maxZ - (i - 1) * run)
			local syTop = yStart + i * rise
			local syBot = math.max(yBase - 0.5, syTop - 1.6)
			BuildingKit.MakeBoxLocal(
				frameCF,
				minX,
				maxX,
				syBot,
				syTop,
				sz1,
				sz2,
				string.format("Step_%d", i),
				BuildingKit.Palette.Slab,
				Enum.Material.Concrete,
				model
			)
		end
	end

	return model
end

-- Blok WC Ganda berjejer: WC Pria dan WC Wanita (2 pintu terpisah + sekat bilik + plang)
function BuildingKit.BuildDualToiletBlock(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	yBot: number,
	yTop: number,
	minZ: number,
	maxZ: number,
	doorOnMinZ: boolean,
	labelPrefix: string,
	wallParent: Instance,
	interiorParent: Instance
)
	local midX = (minX + maxX) * 0.5
	local width = maxX - minX
	local depth = maxZ - minZ
	local doorZ = if doorOnMinZ then minZ else maxZ
	local backZ = if doorOnMinZ then maxZ else minZ
	local dirToBack = if doorOnMinZ then 1 else -1

	-- Sekat tengah pemisah WC Pria & WC Wanita
	BuildingKit.MakeBoxLocal(
		frameCF,
		midX - 0.4,
		midX + 0.4,
		yBot,
		yTop,
		minZ + 0.5,
		maxZ - 0.5,
		"SekatWCTengah_" .. labelPrefix,
		BuildingKit.Palette.WallInterior,
		Enum.Material.Concrete,
		wallParent
	)

	-- Dinding depan menghadap koridor dengan 2 bukaan pintu terpisah (y1/y2 relatif terhadap yBot!)
	local doorWidth = math.min(4.5, width * 0.24)
	local pDoorCenter = (minX + midX) * 0.5
	local wDoorCenter = (midX + maxX) * 0.5
	BuildingKit.BuildWallWithOpeningsX(
		frameCF,
		minX,
		maxX,
		yBot,
		yTop,
		doorZ,
		0.85,
		{
			{ a1 = pDoorCenter - doorWidth * 0.5, a2 = pDoorCenter + doorWidth * 0.5, y1 = 0, y2 = 8.6, kind = "Door", openPositive = doorOnMinZ },
			{ a1 = wDoorCenter - doorWidth * 0.5, a2 = wDoorCenter + doorWidth * 0.5, y1 = 0, y2 = 8.6, kind = "Door", openPositive = doorOnMinZ },
		},
		BuildingKit.Palette.WallInterior,
		Enum.Material.Concrete,
		wallParent,
		"WallWC_" .. labelPrefix
	)

	-- Bilik toilet + meja wastafel di masing-masing sisi
	local stallStartZ = backZ - dirToBack * math.min(7.5, depth * 0.34)
	local stallZ1 = math.min(backZ, stallStartZ)
	local stallZ2 = math.max(backZ, stallStartZ)
	local sinkZ1 = if doorOnMinZ then (doorZ + 2.0) else (doorZ - 4.2)
	local sinkZ2 = if doorOnMinZ then (doorZ + 4.2) else (doorZ - 2.0)

	local sides = {
		{ x1 = minX + 0.5, x2 = midX - 0.5, signText = labelPrefix .. " WC PRIA", doorC = pDoorCenter },
		{ x1 = midX + 0.5, x2 = maxX - 0.5, signText = labelPrefix .. " WC WANITA", doorC = wDoorCenter },
	}
	for idx, side in ipairs(sides) do
		local sxMid = (side.x1 + side.x2) * 0.5
		-- Sekat antar bilik + daun pintu bilik
		BuildingKit.MakeBoxLocal(
			frameCF,
			sxMid - 0.25,
			sxMid + 0.25,
			yBot,
			yBot + 7.2,
			stallZ1,
			stallZ2,
			string.format("BilikWC_%s_%d", labelPrefix, idx),
			BuildingKit.Palette.WallCream,
			Enum.Material.SmoothPlastic,
			interiorParent
		)
		BuildingKit.MakeBoxLocal(
			frameCF,
			side.x1 + 0.6,
			side.x2 - 0.6,
			yBot + 0.4,
			yBot + 6.8,
			stallStartZ - 0.2,
			stallStartZ + 0.2,
			string.format("PintuBilik_%s_%d", labelPrefix, idx),
			BuildingKit.Palette.WoodDoor,
			Enum.Material.Wood,
			interiorParent
		)
		-- Meja wastafel
		BuildingKit.MakeBoxLocal(
			frameCF,
			side.x1 + 1.0,
			side.x1 + 3.2,
			yBot,
			yBot + 3.1,
			sinkZ1,
			sinkZ2,
			string.format("Wastafel_%s_%d", labelPrefix, idx),
			BuildingKit.Palette.SlabTrim,
			Enum.Material.SmoothPlastic,
			interiorParent
		)
		-- Plang WC Pria / WC Wanita menggantung di luar koridor
		local signZ = if doorOnMinZ then (doorZ - 1.5) else (doorZ + 1.5)
		BuildingKit.AddRoomSign(frameCF, Vector3.new(side.doorC, yBot + 10.6, signZ), 90, side.signText, interiorParent)
	end
end

-- Papan nama ruangan gantung koridor (SurfaceGui 2 sisi)
function BuildingKit.AddRoomSign(
	frameCF: CFrame,
	localPos: Vector3,
	rotYDeg: number,
	text: string,
	parent: Instance
)
	local sign = Instance.new("Part")
	sign.Size = Vector3.new(3.4, 1.3, 0.2)
	sign.CFrame = frameCF * CFrame.new(localPos) * CFrame.Angles(0, math.rad(rotYDeg), 0)
	BuildingKit.SetCommonProps(sign, "Plang_" .. text, BuildingKit.Palette.SignBg, Enum.Material.SmoothPlastic, parent, 0, false)

	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 35
		gui.Parent = sign

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, 0, 1, 0)
		lbl.BackgroundColor3 = BuildingKit.Palette.SignBg
		lbl.BorderSizePixel = 0
		lbl.Text = text
		lbl.TextColor3 = BuildingKit.Palette.SignText
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.Parent = gui
	end
end

-- Papan nama besar fasad luar ("GEDUNG A" / "GEDUNG B")
function BuildingKit.AddFacadeSign(
	frameCF: CFrame,
	localPos: Vector3,
	size: Vector3,
	rotYDeg: number,
	titleText: string,
	subText: string,
	bgColor: Color3,
	textColor: Color3,
	parent: Instance
)
	local board = Instance.new("Part")
	board.Size = size
	board.CFrame = frameCF * CFrame.new(localPos) * CFrame.Angles(0, math.rad(rotYDeg), 0)
	BuildingKit.SetCommonProps(board, "FacadeSign_" .. titleText, bgColor, Enum.Material.SmoothPlastic, parent)

	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.Parent = board

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0.65, 0)
		title.BackgroundTransparency = 1
		title.Text = titleText
		title.TextColor3 = textColor
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.Parent = gui

		local sub = Instance.new("TextLabel")
		sub.Position = UDim2.new(0, 0, 0.65, 0)
		sub.Size = UDim2.new(1, 0, 0.35, 0)
		sub.BackgroundTransparency = 1
		sub.Text = subText
		sub.TextColor3 = textColor
		sub.Font = Enum.Font.GothamBold
		sub.TextScaled = true
		sub.Parent = gui
	end
end

-- Lampu plafon malam horor (housing SmoothPlastic redup + PointLight lembut)
function BuildingKit.AddCeilingLight(
	frameCF: CFrame,
	localPos: Vector3,
	brightness: number,
	range: number,
	lightColor: Color3,
	parent: Instance
)
	local fixture = Instance.new("Part")
	fixture.Size = Vector3.new(3.2, 0.25, 0.9)
	fixture.CFrame = frameCF * CFrame.new(localPos)
	BuildingKit.SetCommonProps(fixture, "LampuPlafon", Color3.fromRGB(220, 224, 218), Enum.Material.SmoothPlastic, parent, 0, false)

	local light = Instance.new("PointLight")
	light.Color = lightColor
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = fixture
end

-- Marker Trigger 3D standar (transparan, Anchored, CanCollide=false, Attributes standar, 0 script di dalamnya)
function BuildingKit.AddTriggerMarker(
	frameCF: CFrame,
	localPos: Vector3,
	size: Vector3,
	rotYDeg: number,
	name: string,
	attrs: TriggerMarkerAttrs,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Size = size
	part.CFrame = frameCF * CFrame.new(localPos) * CFrame.Angles(0, math.rad(rotYDeg), 0)
	BuildingKit.SetCommonProps(part, name, Color3.fromRGB(255, 255, 255), Enum.Material.SmoothPlastic, parent, 1, false)
	part:SetAttribute("TriggerType", attrs.TriggerType)
	part:SetAttribute("EvidenceId", attrs.EvidenceId)
	part:SetAttribute("Building", attrs.Building)
	part:SetAttribute("Title", attrs.Title)
	part:SetAttribute("ActionText", attrs.ActionText)
	return part
end

-- Rangka atap baja segitiga putih + skylight atrium tengah + lampu gantung industri (sesuai foto Lorong lantai 3.jpg)
function BuildingKit.BuildAtriumTrussRoof(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	yBase: number,
	ridgeH: number,
	trussSpacing: number,
	parent: Instance
)
	local model = Instance.new("Model")
	model.Name = "AtapTruss_Atrium"
	model.Parent = parent

	local spanZ = maxZ - minZ
	local midZ = (minZ + maxZ) * 0.5
	local halfZ = spanZ * 0.5
	local slopeLen = math.sqrt(halfZ * halfZ + ridgeH * ridgeH)
	local slopeAngle = math.atan2(ridgeH, halfZ)
	local trussCount = math.max(2, math.floor((maxX - minX) / trussSpacing) + 1)
	local stepX = (maxX - minX) / (trussCount - 1)

	for i = 0, trussCount - 1 do
		local tx = minX + i * stepX
		-- Batang bawah horizontal
		BuildingKit.MakeBoxLocal(frameCF, tx - 0.25, tx + 0.25, yBase, yBase + 0.45, minZ, maxZ, string.format("TrussBot_%d", i), BuildingKit.Palette.WallCream, Enum.Material.Metal, model)
		-- Tiang tengah vertical (king post) & tiang seperempat
		BuildingKit.MakeBoxLocal(frameCF, tx - 0.2, tx + 0.2, yBase + 0.45, yBase + ridgeH, midZ - 0.2, midZ + 0.2, string.format("TrussKing_%d", i), BuildingKit.Palette.WallCream, Enum.Material.Metal, model)
		for _, qz in ipairs({ minZ + spanZ * 0.25, maxZ - spanZ * 0.25 }) do
			BuildingKit.MakeBoxLocal(frameCF, tx - 0.16, tx + 0.16, yBase + 0.45, yBase + ridgeH * 0.5, qz - 0.16, qz + 0.16, string.format("TrussPost_%d_%.0f", i, qz), BuildingKit.Palette.WallCream, Enum.Material.Metal, model)
		end
		-- 2 Kuda-kuda miring (top chords)
		for _, side in ipairs({ { sign = -1, cz = midZ - halfZ * 0.5 }, { sign = 1, cz = midZ + halfZ * 0.5 } }) do
			local chord = Instance.new("Part")
			chord.Size = Vector3.new(0.45, 0.45, slopeLen)
			chord.CFrame = frameCF * CFrame.new(tx, yBase + ridgeH * 0.5 + 0.1, side.cz) * CFrame.Angles(-side.sign * slopeAngle, 0, 0)
			BuildingKit.SetCommonProps(chord, string.format("TrussTop_%d_%d", i, side.sign), BuildingKit.Palette.WallCream, Enum.Material.Metal, model)
		end
		-- Lampu gantung industri di bawah truss
		if i > 0 and i < trussCount - 1 and (i % 2 == 1) then
			BuildingKit.MakeBoxLocal(frameCF, tx - 0.1, tx + 0.1, yBase - 3.6, yBase, midZ - 0.1, midZ + 0.1, "StemLampu_" .. i, BuildingKit.Palette.Stainless, Enum.Material.Metal, model, 0, false)
			BuildingKit.AddCeilingLight(frameCF, Vector3.new(tx, yBase - 3.7, midZ), 0.85, 36, Color3.fromRGB(240, 238, 224), model)
		end
	end

	-- Gording memanjang + Panel atap logam bergantian dengan Skylight kaca transparan
	for _, zFrac in ipairs({ 0.25, 0.5, 0.75 }) do
		local pz = minZ + spanZ * zFrac
		local py = yBase + ridgeH * (1 - math.abs(zFrac - 0.5) * 2)
		BuildingKit.MakeBoxLocal(frameCF, minX, maxX, py - 0.2, py + 0.15, pz - 0.2, pz + 0.2, string.format("Purlin_%.2f", zFrac), BuildingKit.Palette.WallCream, Enum.Material.Metal, model)
	end

	for i = 0, trussCount - 2 do
		local px1 = minX + i * stepX
		local px2 = px1 + stepX
		local isSky = (i % 2 == 1)
		local pCol = if isSky then BuildingKit.Palette.SkylightGlass else BuildingKit.Palette.RoofMetal
		local pMat = if isSky then Enum.Material.Glass else Enum.Material.Metal
		local pTr = if isSky then 0.45 else 0.0
		for _, side in ipairs({ { sign = -1, cz = midZ - halfZ * 0.5 }, { sign = 1, cz = midZ + halfZ * 0.5 } }) do
			local panel = Instance.new("Part")
			panel.Size = Vector3.new(stepX - 0.05, 0.35, slopeLen)
			panel.CFrame = frameCF * CFrame.new((px1 + px2) * 0.5, yBase + ridgeH * 0.5 + 0.5, side.cz) * CFrame.Angles(-side.sign * slopeAngle, 0, 0)
			BuildingKit.SetCommonProps(panel, string.format("AtapAtrium_%d_%d", i, side.sign), pCol, pMat, model, pTr)
		end
	end
end

-- Dinding sayap trapesium ACP Charcoal khas ITK (melebar ke luar di bagian atas atap)
function BuildingKit.BuildFlaredWingWall(
	frameCF: CFrame,
	xCenter: number,
	thickness: number,
	yBot: number,
	yTop: number,
	zInner: number,
	zOuterBot: number,
	zOuterTop: number,
	name: string,
	parent: Instance
)
	local halfT = thickness * 0.5
	local zMinCore = math.min(zInner, zOuterBot)
	local zMaxCore = math.max(zInner, zOuterBot)
	BuildingKit.MakeBoxLocal(
		frameCF,
		xCenter - halfT,
		xCenter + halfT,
		yBot,
		yTop,
		zMinCore,
		zMaxCore,
		name .. "_Core",
		BuildingKit.Palette.AcpCharcoal,
		Enum.Material.Metal,
		parent
	)

	local dz = math.abs(zOuterTop - zOuterBot)
	local h = yTop - yBot
	if dz > 0.2 and h > 0.2 then
		local flarePositiveZ = (zOuterTop > zOuterBot)
		local wedge = Instance.new("WedgePart")
		wedge.Size = Vector3.new(thickness, h, dz)
		local cz = (zOuterBot + zOuterTop) * 0.5
		local cy = (yBot + yTop) * 0.5
		-- math.pi pd X memutar sumbu Y & Z sehingga bidang datar berada di atas & miring ke luar (+Z)
		-- math.pi pd Z memutar sumbu X & Y sehingga sisi lebar di atas dan miring ke (-Z)
		local rot = if flarePositiveZ then CFrame.Angles(math.pi, 0, 0) else CFrame.Angles(0, 0, math.pi)
		wedge.CFrame = frameCF * CFrame.new(xCenter, cy, cz) * rot
		BuildingKit.SetCommonProps(wedge, name .. "_Flare", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
	end
end

-- Bangku tunggu logam koridor (4 dudukan, hitam & stainless)
function BuildingKit.AddWaitingBench(
	frameCF: CFrame,
	localPos: Vector3,
	alongX: boolean,
	name: string,
	parent: Instance
)
	local len = 6.2
	local depth = 1.6
	local cx, cy, cz = localPos.X, localPos.Y, localPos.Z
	if alongX then
		BuildingKit.MakeBoxLocal(frameCF, cx - len * 0.5, cx + len * 0.5, cy + 1.1, cy + 1.35, cz - depth * 0.5, cz + depth * 0.5, name .. "_Seat", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, cx - len * 0.5, cx + len * 0.5, cy + 1.35, cy + 2.5, cz - depth * 0.5, cz - depth * 0.5 + 0.25, name .. "_Back", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, cx - len * 0.42, cx - len * 0.42 + 0.25, cy, cy + 1.1, cz - 0.5, cz + 0.5, name .. "_LegL", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, cx + len * 0.42 - 0.25, cx + len * 0.42, cy, cy + 1.1, cz - 0.5, cz + 0.5, name .. "_LegR", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
	else
		BuildingKit.MakeBoxLocal(frameCF, cx - depth * 0.5, cx + depth * 0.5, cy + 1.1, cy + 1.35, cz - len * 0.5, cz + len * 0.5, name .. "_Seat", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, cx - depth * 0.5, cx - depth * 0.5 + 0.25, cy + 1.35, cy + 2.5, cz - len * 0.5, cz + len * 0.5, name .. "_Back", BuildingKit.Palette.AcpCharcoal, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, cx - 0.5, cx + 0.5, cy, cy + 1.1, cz - len * 0.42, cz - len * 0.42 + 0.25, name .. "_LegL", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
		BuildingKit.MakeBoxLocal(frameCF, cx - 0.5, cx + 0.5, cy, cy + 1.1, cz + len * 0.42 - 0.25, cz + len * 0.42, name .. "_LegR", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
	end
end

-- Tabung APAR merah + plang APAR & Jalur Evakuasi di pilar koridor (foto lantai 1 depan.jpg & ke wc.jpg)
function BuildingKit.AddAparColumnProp(
	frameCF: CFrame,
	localPos: Vector3,
	rotYDeg: number,
	parent: Instance
)
	local baseCF = frameCF * CFrame.new(localPos) * CFrame.Angles(0, math.rad(rotYDeg), 0)
	local tank = Instance.new("Part")
	tank.Shape = Enum.PartType.Cylinder
	tank.Size = Vector3.new(2.2, 0.75, 0.75)
	tank.CFrame = baseCF * CFrame.Angles(0, 0, math.pi / 2)
	BuildingKit.SetCommonProps(tank, "APAR_Tabung", Color3.fromRGB(192, 32, 32), Enum.Material.Metal, parent)

	local plaque = Instance.new("Part")
	plaque.Size = Vector3.new(1.0, 1.0, 0.12)
	plaque.CFrame = baseCF * CFrame.new(0, 2.0, -0.1)
	BuildingKit.SetCommonProps(plaque, "APAR_Sign", Color3.fromRGB(185, 30, 30), Enum.Material.SmoothPlastic, parent, 0, false)

	local evac = Instance.new("Part")
	evac.Size = Vector3.new(1.6, 0.65, 0.12)
	evac.CFrame = baseCF * CFrame.new(0, 3.2, -0.1)
	BuildingKit.SetCommonProps(evac, "Sign_JalurEvakuasi", Color3.fromRGB(28, 132, 68), Enum.Material.SmoothPlastic, parent, 0, false)
end

-- Kabinet putih rendah dengan tanaman hias hijau di atasnya (foto Gedung B aula lantai 2.jpg & lorong lantai 2)
function BuildingKit.AddPlanterCabinet(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	yFloor: number,
	minZ: number,
	maxZ: number,
	name: string,
	parent: Instance
)
	BuildingKit.MakeBoxLocal(frameCF, minX, maxX, yFloor, yFloor + 3.4, minZ, maxZ, name .. "_Cab", BuildingKit.Palette.WallCream, Enum.Material.SmoothPlastic, parent)
	BuildingKit.MakeBoxLocal(frameCF, minX + 0.3, maxX - 0.3, yFloor + 3.4, yFloor + 4.9, minZ + 0.25, maxZ - 0.25, name .. "_Plant", Color3.fromRGB(58, 118, 56), Enum.Material.Grass, parent, 0, false)
end

-- Pot putih & tanaman hijau sudut koridor (foto Gedung B Lorong lantai 2 ke depan.jpg)
function BuildingKit.AddPottedPlant(
	frameCF: CFrame,
	localPos: Vector3,
	name: string,
	parent: Instance
)
	BuildingKit.MakeBoxLocal(frameCF, localPos.X - 0.9, localPos.X + 0.9, localPos.Y, localPos.Y + 1.8, localPos.Z - 0.9, localPos.Z + 0.9, name .. "_Pot", BuildingKit.Palette.WallCream, Enum.Material.SmoothPlastic, parent)
	BuildingKit.MakeBoxLocal(frameCF, localPos.X - 1.3, localPos.X + 1.3, localPos.Y + 1.8, localPos.Y + 4.4, localPos.Z - 1.3, localPos.Z + 1.3, name .. "_Leaves", Color3.fromRGB(52, 112, 52), Enum.Material.Grass, parent, 0, false)
end

-- Meja kelompok heksagonal/modular putih + kursi abu-abu + tiang kabel plafon (foto aula lantai 2.jpg & 3.jpg)
function BuildingKit.AddClusterStudyTable(
	frameCF: CFrame,
	localPos: Vector3,
	yFloor: number,
	name: string,
	parent: Instance
)
	local cx, cz = localPos.X, localPos.Z
	BuildingKit.MakeBoxLocal(frameCF, cx - 3.6, cx + 3.6, yFloor + 2.3, yFloor + 2.55, cz - 3.6, cz + 3.6, name .. "_Top", BuildingKit.Palette.WallCream, Enum.Material.SmoothPlastic, parent)
	BuildingKit.MakeBoxLocal(frameCF, cx - 0.8, cx + 0.8, yFloor, yFloor + 2.3, cz - 0.8, cz + 0.8, name .. "_Base", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
	-- Tiang saluran listrik tipis ke plafon
	BuildingKit.MakeBoxLocal(frameCF, cx - 0.14, cx + 0.14, yFloor + 2.55, yFloor + 16.5, cz - 0.14, cz + 0.14, name .. "_Pole", BuildingKit.Palette.Stainless, Enum.Material.Metal, parent)
	-- 4 Kursi diskusi mengelilingi meja
	local offsets = {
		Vector3.new(0, 0, -4.8),
		Vector3.new(0, 0, 4.8),
		Vector3.new(-4.8, 0, 0),
		Vector3.new(4.8, 0, 0),
	}
	for idx, off in ipairs(offsets) do
		local sx, sz = cx + off.X, cz + off.Z
		BuildingKit.MakeBoxLocal(frameCF, sx - 1.0, sx + 1.0, yFloor, yFloor + 1.5, sz - 1.0, sz + 1.0, string.format("%s_Seat_%d", name, idx), BuildingKit.Palette.AcpCharcoal, Enum.Material.Fabric, parent)
	end
end

-- Kisi peneduh matahari horizontal & tiang miring V-strut fasad luar sayap kelas
function BuildingKit.AddExteriorWingLouversAndStruts(
	frameCF: CFrame,
	minX: number,
	maxX: number,
	zWall: number,
	zOverhang: number,
	yRoof: number,
	bayStep: number,
	namePrefix: string,
	parent: Instance
)
	local dirZ = if zOverhang >= zWall then 1 else -1
	local lZ1 = math.min(zWall + dirZ * 0.7, zWall + dirZ * 2.5)
	local lZ2 = math.max(zWall + dirZ * 0.7, zWall + dirZ * 2.5)
	local tZ1 = math.min(zWall + dirZ * 0.7, zWall + dirZ * 1.7)
	local tZ2 = math.max(zWall + dirZ * 0.7, zWall + dirZ * 1.7)

	-- Kisi horizontal peneduh di atas jendela Lt.1 & Lt.2 + transom kisi Lt.3
	for f = 1, 2 do
		local yBase = (f - 1) * 19.0
		for row = 0, 3 do
			local ly = yBase + 12.8 + row * 0.65
			BuildingKit.MakeBoxLocal(
				frameCF,
				minX + 1.5,
				maxX - 1.5,
				ly,
				ly + 0.14,
				lZ1,
				lZ2,
				string.format("%s_Louver_Lt%d_%d", namePrefix, f, row),
				BuildingKit.Palette.RoofMetal,
				Enum.Material.Metal,
				parent,
				0,
				false
			)
		end
	end
	for row = 0, 3 do
		local ly = 51.5 + row * 0.85
		BuildingKit.MakeBoxLocal(
			frameCF,
			minX + 1.5,
			maxX - 1.5,
			ly,
			ly + 0.14,
			tZ1,
			tZ2,
			string.format("%s_TransomLt3_%d", namePrefix, row),
			BuildingKit.Palette.RoofMetal,
			Enum.Material.Metal,
			parent,
			0,
			false
		)
	end

	-- Tiang penyangga miring menuju bibir overhang atap + balok pengikat horizontal atas
	local zStart = zWall + dirZ * 1.4
	local zEnd = zOverhang - dirZ * 0.8
	for bx = minX + bayStep * 0.5, maxX - 1.0, bayStep do
		local pStart = Vector3.new(bx, 14.5, zStart)
		local pEnd = Vector3.new(bx, yRoof, zEnd)
		local strut = Instance.new("Part")
		strut.Size = Vector3.new(0.7, 0.7, (pEnd - pStart).Magnitude)
		strut.CFrame = frameCF * CFrame.lookAt((pStart + pEnd) * 0.5, pEnd)
		BuildingKit.SetCommonProps(strut, string.format("%s_Strut_%.0f", namePrefix, bx), BuildingKit.Palette.WallCream, Enum.Material.Metal, parent)
	end
	local tieFrac = (48.2 - 14.5) / (yRoof - 14.5)
	local zTie = zStart + (zEnd - zStart) * tieFrac
	BuildingKit.MakeBoxLocal(
		frameCF,
		minX + 1.0,
		maxX - 1.0,
		47.9,
		48.5,
		zTie - 0.25,
		zTie + 0.25,
		namePrefix .. "_StrutTie",
		BuildingKit.Palette.WallCream,
		Enum.Material.Metal,
		parent
	)
end

-- Patok bollard jalan hitam-kuning di tepi trotoar & jalan kampus
function BuildingKit.AddRoadBollards(
	frameCF: CFrame,
	x1: number,
	x2: number,
	zLine: number,
	yGround: number,
	step: number,
	namePrefix: string,
	parent: Instance
)
	local span = math.abs(x2 - x1)
	if span < 0.5 then
		return
	end
	local sX = math.min(x1, x2)
	local eX = math.max(x1, x2)
	for bx = sX, eX, math.max(2.0, step) do
		BuildingKit.MakeBoxLocal(
			frameCF,
			bx - 0.35,
			bx + 0.35,
			yGround,
			yGround + 2.4,
			zLine - 0.35,
			zLine + 0.35,
			string.format("%s_Post_%.0f", namePrefix, bx),
			BuildingKit.Palette.BlackMetal,
			Enum.Material.Metal,
			parent
		)
		for bi, dy in ipairs({ 1.45, 1.95 }) do
			BuildingKit.MakeBoxLocal(
				frameCF,
				bx - 0.37,
				bx + 0.37,
				yGround + dy,
				yGround + dy + 0.30,
				zLine - 0.37,
				zLine + 0.37,
				string.format("%s_Band%d_%.0f", namePrefix, bi, bx),
				Color3.fromRGB(228, 182, 36),
				Enum.Material.SmoothPlastic,
				parent,
				0,
				false
			)
		end
	end
end

-- Memahat Terrain voxel bukit di tapak bangunan (strict di zona gedung, tidak menyentuh Pos Satpam / Gedung E)
function BuildingKit.PrepareSiteTerrain(airBoxCF: CFrame, airSize: Vector3, groundPadCF: CFrame?, groundPadSize: Vector3?)
	local Workspace = game:GetService("Workspace")
	local terrain = Workspace.Terrain
	if not terrain then
		return
	end
	pcall(function()
		terrain:FillBlock(airBoxCF, airSize, Enum.Material.Air)
		if groundPadCF and groundPadSize then
			terrain:FillBlock(groundPadCF, groundPadSize, Enum.Material.Concrete)
		end
	end)
end

-- Membersihkan part yatim (Stair / Window nyasar) & pohon yang tumbuh di tengah tapak gedung A/B
function BuildingKit.CleanupStraySiteObjects()
	local Workspace = game:GetService("Workspace")
	for _, ch in ipairs(Workspace:GetChildren()) do
		if ch.Name == "Stair" or ch.Name == "Window" then
			local pos: Vector3? = nil
			if ch:IsA("Model") then
				pos = ch:GetBoundingBox().Position
			elseif ch:IsA("BasePart") then
				pos = ch.Position
			end
			if pos and pos.X >= -755 and pos.X <= -185 and pos.Z >= 112 and pos.Z <= 455 then
				ch:Destroy()
			end
		end
	end
	local pohon = Workspace:FindFirstChild("Pohon")
	if pohon then
		for _, m in ipairs(pohon:GetChildren()) do
			local pos: Vector3? = nil
			if m:IsA("Model") then
				pos = m:GetBoundingBox().Position
			elseif m:IsA("BasePart") then
				pos = m.Position
			end
			if pos and pos.X >= -525 and pos.X <= -190 and pos.Z >= 114 and pos.Z <= 450 then
				m:Destroy()
			end
		end
	end
end

return BuildingKit
