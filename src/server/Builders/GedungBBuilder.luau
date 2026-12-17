--!strict
-- GedungBBuilder.luau
-- Builder modular presisi untuk Gedung B ITK (100% grid ortogonal, sejajar berseberangan dengan Gedung A):
-- - Kontur turunan akurat (v5): Gedung B berada 15 studs DI TURUNAN dari Gedung A:
--   Lt.1 = 35.91, Lt.2 = 54.91, Lt.3 = 73.91, LantaiBawah Himpunan = 20.91 (Y_local = -15.0),
--   sementara Jalan Kampus Atas berada di Y_local = +12.10 (world Y = 48.01, rata dengan pelataran Gedung A).
-- - Ciri utama sesuai foto referensi & denah (Denah lantai 1 & 2 gedung b.jpeg, tangga menuju gedung a dari gedung b.jpg, tangga belakang.png):
--   1. Kanopi Penghubung truss baja horizontal di atas Zebra Cross Jalan Kampus Atas + Portal Kisi Aluminium
--      lalu TURUN KE BAWAH melalui Tangga Kembar Batu Kali ber-kanopi miring langsung ke Teras Depan Lt.1 Gedung B!
--   2. Gap atrium tengah LUAS (52 studs void) + Menara Rangka Baja tengah + Lt.2 Co-Working Lounge terbuka + Lt.3 Area Diskusi terbuka (tanpa ruang Aula tertutup).
--   3. Ujung Barat/Belakang lengkap dengan DUA tangga belakang:
--      (a) Menara Kaca Tangga Belakang (TanggaBelakangBarat) lurus di ujung Koridor Belakang (Z=38..66),
--      (b) Portal Pintu Belakang B + Tangga Beton Belakang Luar (TanggaBelakangLuar_GedungB) turun ke parkiran & sekretariat Himpunan bawah!
--   4. Dual WC Lt.1-Lt.3 di kedua ujung, Taman Air Mancur Bundar di pelataran bawah (-2.40), serta jalan turunan aspal penghubung jalan atas ke parkiran bawah.

local Workspace = game:GetService("Workspace")
local BuildingKit = require(script.Parent:WaitForChild("BuildingKit"))

local GedungBBuilder = {}

local P = BuildingKit.Palette

local CONFIG = {
	ModelName = "GedungB",
	-- local (x, y, z) -> world (-274 - z, 35.91 + y, 156 + x)
	-- z_local = 200..228 -> world X = -502..-474 (Jalan Kampus Atas menempel Pelataran_DepanGedungA di X=-502)
	-- y_local = +12.10 -> world Y = 48.01 (Jalan Kampus Atas), y_local = -2.40 -> world Y = 33.51 (Pelataran Gedung B)
	OriginCFrame = CFrame.new(-274, 35.91, 156) * CFrame.Angles(0, -math.pi / 2, 0),
	FloorHeight = 17.0,
	SlabThicknessLt1 = 1.5,
	SlabThicknessUpper = 2.0,
	FloorStep = 19.0,
	BasementFloorY = -15.0,
	UpperRoadY = 12.10,
	LowerPlazaY = -2.40,
	ColumnWidth = 2.0,
	BeamWidth = 1.5,
	ExtWallT = 1.4,
	IntWallT = 1.0,
}

local function ensureHierarchy(): (Model, { [string]: Folder })
	local existing = Workspace:FindFirstChild(CONFIG.ModelName)
	if existing then
		existing:Destroy()
	end

	local root = Instance.new("Model")
	root.Name = CONFIG.ModelName
	root.Parent = Workspace

	local folderNames = { "LantaiBawah", "Lantai1", "Lantai2", "Lantai3", "Fasad", "Tangga", "Interior", "Triggers" }
	local folders: { [string]: Folder } = {}
	for _, fname in ipairs(folderNames) do
		local f = Instance.new("Folder")
		f.Name = fname
		f.Parent = root
		folders[fname] = f
	end
	return root, folders
end

local function prepareTerrainForGedungB(rootCF: CFrame)
	-- Pahat Terrain di zona Gedung B yang lebih rendah & Jalan Kampus Atas (strict Z >= 112 world)
	local airMainCF = rootCF * CFrame.new(122, 42.0, 96)
	BuildingKit.PrepareSiteTerrain(airMainCF, Vector3.new(348, 108, 286), nil, nil)
	-- Pahat zona sangat dalam (hingga y_B = -21) untuk Semi-Basement Himpunan, Taman Bawah, Tangga Luar & Parkiran Bawah
	local airLowerCF = rootCF * CFrame.new(124, -4.0, 56)
	BuildingKit.PrepareSiteTerrain(airLowerCF, Vector3.new(344, 36, 288), nil, nil)
end

-- ============================================================================
-- MODUL 1A: LANTAI BAWAH (5 SEKRETARIAT HIMPUNAN + PARKIRAN & JALAN BELAKANG BAWAH)
-- ============================================================================
local function buildBasementHimpunanAndParking(folders: { [string]: Folder }, rootCF: CFrame)
	local sb = Instance.new("Model")
	sb.Name = "Struktur_LantaiBawah_Himpunan"
	sb.Parent = folders.LantaiBawah

	local yFloor = CONFIG.BasementFloorY -- -15.0 (world Y = 20.91)
	local yBot = yFloor - 1.5
	local yCeil = -1.6

	-- Pelat Parkiran Bawah, Jalan Akses Belakang Bawah & Selasar Himpunan (X = -42..282, Z = -78..46)
	BuildingKit.MakeBoxLocal(rootCF, -42, 282, yBot, yFloor, -78, -42, "JalanAkses_ParkiranBawah", P.AcpCharcoal, Enum.Material.Asphalt, sb)
	BuildingKit.MakeBoxLocal(rootCF, 44, 282, yBot, yFloor, -42, -10, "Lantai_ParkiranBawah", Color3.fromRGB(64, 67, 72), Enum.Material.Concrete, sb)
	BuildingKit.MakeBoxLocal(rootCF, 44, 282, yBot, yFloor, -10, 46, "Pelat_SelasarHimpunan", P.Slab, Enum.Material.Concrete, sb)

	for px = 90, 268, 18 do
		BuildingKit.MakeBoxLocal(rootCF, px - 0.3, px + 0.3, yFloor, yFloor + 0.08, -40, -16, "MarkaParkirB_" .. px, P.WallCream, Enum.Material.SmoothPlastic, sb, 0, false)
	end
	for ax = -30, 268, 24 do
		BuildingKit.MakeBoxLocal(rootCF, ax, ax + 10, yFloor, yFloor + 0.08, -60.3, -59.7, "MarkaJalanBawah_" .. ax, P.WallCream, Enum.Material.SmoothPlastic, sb, 0, false)
	end

	-- Dinding Penahan Batu Kali antara Taman/Pelataran (-2.40, X < 44) & Parkiran Bawah (-15.0, X >= 44)
	BuildingKit.MakeBoxLocal(rootCF, 42.0, 45.0, yFloor, 0.2, -42, 39, "DindingBatuKali_Penahan", Color3.fromRGB(98, 94, 86), Enum.Material.Cobblestone, sb)

	-- Dinding penutup belakang & ujung blok Himpunan (X = 98..252)
	BuildingKit.MakeBoxLocal(rootCF, 98, 252, yFloor, yCeil, 44.5, 46.0, "DindingBelakang_Himpunan", P.ConcreteCol, Enum.Material.Concrete, sb)
	BuildingKit.MakeBoxLocal(rootCF, 251.5, 252.8, yFloor, yCeil, 6.0, 46.0, "DindingBarat_Himpunan", P.ConcreteCol, Enum.Material.Concrete, sb)
	BuildingKit.MakeBoxLocal(rootCF, 97.2, 98.5, yFloor, yCeil, 6.0, 46.0, "DindingTangga_Himpunan", P.ConcreteCol, Enum.Material.Concrete, sb)

	-- Kolom teras Himpunan (Z = -8) & overhang balok
	BuildingKit.AddColumnGrid(rootCF, { 98, 129, 160, 191, 221, 252 }, { -8 }, yFloor, yCeil, 1.8, P.ConcreteCol, Enum.Material.Concrete, sb, "ColHimpunan")
	BuildingKit.MakeBoxLocal(rootCF, 97, 252, yCeil - 1.4, 0.0, -10, 6, "KanopiCor_SelasarHimpunan", P.SlabTrim, Enum.Material.Concrete, sb)

	-- 5 Sekretariat Himpunan Mahasiswa Prodi (HMIF, HMSI, HMTI, HMTE, HMM)
	local himpunanList = {
		{ x1 = 98, x2 = 129, code = "HMIF", accent = Color3.fromRGB(48, 86, 140) },
		{ x1 = 129, x2 = 160, code = "HMSI", accent = Color3.fromRGB(165, 86, 42) },
		{ x1 = 160, x2 = 191, code = "HMTI", accent = Color3.fromRGB(54, 118, 74) },
		{ x1 = 191, x2 = 221, code = "HMTE", accent = Color3.fromRGB(150, 50, 50) },
		{ x1 = 221, x2 = 252, code = "HMM", accent = Color3.fromRGB(92, 92, 96) },
	}
	for i, rm in ipairs(himpunanList) do
		if i > 1 then
			BuildingKit.MakeBoxLocal(rootCF, rm.x1 - 0.5, rm.x1 + 0.5, yFloor, yCeil, 6, 44.5, "SekatHimpunan_" .. i, P.WallInterior, Enum.Material.Concrete, sb)
		end
		local doorC = rm.x1 + 7.5
		BuildingKit.BuildWallWithOpeningsX(
			rootCF,
			rm.x1,
			rm.x2,
			yFloor,
			yCeil,
			6.0,
			1.2,
			{
				{ a1 = doorC - 2.3, a2 = doorC + 2.3, y1 = 0, y2 = 8.5, kind = "Door", openPositive = true },
				{ a1 = rm.x1 + 13.0, a2 = rm.x2 - 4.0, y1 = 3.2, y2 = 9.4, kind = "Window", style = "Exterior" },
			},
			P.WallCream,
			Enum.Material.Concrete,
			sb,
			"WallHimpunan_" .. rm.code
		)
		BuildingKit.AddRoomSign(rootCF, Vector3.new(doorC, yFloor + 9.8, 4.4), 0, "SEKRE " .. rm.code, folders.Interior)
		BuildingKit.MakeBoxLocal(rootCF, rm.x1 + 10, rm.x2 - 6, yFloor, yFloor + 2.5, 22, 30, "MejaRapat_" .. rm.code, rm.accent, Enum.Material.Wood, folders.Interior)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new((rm.x1 + rm.x2) * 0.5, yCeil - 0.3, 24), 0.85, 24, Color3.fromRGB(240, 228, 195), folders.Interior)
	end

	-- Tangga Beton Lebar Timur Parkiran Bawah (30 studs lebar! Sesuai tangga menuju gedung b dari parkiran bawah.jpg)
	BuildingKit.BuildStraightStaircase(rootCF, 46, 76, yFloor, 0.0, -10, 28, false, true, 18, "Tangga_ParkiranBawah", folders.Tangga)
	local stairLen = 38.0
	local stairRise = 15.0
	local diagLen = math.sqrt(stairLen * stairLen + stairRise * stairRise)
	local pitch = math.atan2(stairRise, stairLen)
	for _, rx in ipairs({ 45.5, 61.0, 76.5 }) do
		local rib = Instance.new("Part")
		rib.Size = Vector3.new(1.0, 2.2, diagLen)
		rib.CFrame = rootCF * CFrame.new(rx, (yFloor + 0.0) * 0.5 + 0.8, (-10 + 28) * 0.5) * CFrame.Angles(-pitch, 0, 0)
		BuildingKit.SetCommonProps(rib, "PembatasTanggaBawah_" .. rx, P.ConcretePlinth, Enum.Material.Concrete, folders.Tangga)
	end
	BuildingKit.BuildRailingLine(rootCF, 44.0, 28.0, 44.0, 39.0, 0.0, 3.4, "RailBatuKali_Landing", folders.Tangga)
	BuildingKit.BuildRailingLine(rootCF, 98.0, -9.5, 253.5, -9.5, yFloor, 3.2, "RailSelasarHimpunan_Luar", folders.Tangga)

	-- Tangga Belakang Luar Barat Gedung B (X=254..272, Z=-10..26, Y=0.0 -> -15.0 sesuai Denah lantai 1 gedung b.jpeg!)
	BuildingKit.BuildStraightStaircase(rootCF, 254, 272, yFloor, 0.0, -10, 26, false, true, 18, "TanggaBelakangLuar_GedungB", folders.Tangga)
	local extLen = 36.0
	local extDiag = math.sqrt(extLen * extLen + stairRise * stairRise)
	local extPitch = math.atan2(stairRise, extLen)
	for _, rx in ipairs({ 253.6, 272.4 }) do
		local curb = Instance.new("Part")
		curb.Size = Vector3.new(0.8, 3.2, extDiag)
		curb.CFrame = rootCF * CFrame.new(rx, (yFloor + 0.0) * 0.5 + 1.2, (-10 + 26) * 0.5) * CFrame.Angles(-extPitch, 0, 0)
		BuildingKit.SetCommonProps(curb, "RailTanggaBelakangLuar_" .. rx, P.ConcretePlinth, Enum.Material.Concrete, folders.Tangga)
	end
	BuildingKit.BuildRailingLine(rootCF, 272.2, 26, 272.2, 46, 0.0, 3.4, "RailSelasarPintuBelakangB_B", folders.Tangga)
end

-- ============================================================================
-- MODUL 1B: STRUKTUR UTAMA & PELAT LANTAI 1-3 GEDUNG B
-- ============================================================================
local function buildFloor1Structure(folders: { [string]: Folder }, rootCF: CFrame)
	local s1 = Instance.new("Model")
	s1.Name = "Struktur_Lt1"
	s1.Parent = folders.Lantai1

	local ySlabBot = -CONFIG.SlabThicknessLt1
	local ySlabTop = 0.0
	local yPlinthBot = CONFIG.LowerPlazaY -- -2.40 (rata dengan Pelataran Bawah Gedung B)

	-- Plinth utama Lt.1 (menyisakan ceruk tangga bawah X=46..76, Z=-10..28 terbuka)
	BuildingKit.MakeBoxLocal(rootCF, 8, 76, yPlinthBot, ySlabBot, 46, 170, "Plinth_TerasTerbukaB", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 45, 76, yPlinthBot, ySlabBot, 28, 46, "Plinth_LandingParkiran", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, yPlinthBot, ySlabBot, 46, 170, "Plinth_TengahDanDepan", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, yPlinthBot, ySlabBot, 6, 46, "Plinth_SayapBelakang", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 252, 282, yPlinthBot, ySlabBot, 38, 130, "Plinth_UjungBaratB", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 252, 274, CONFIG.BasementFloorY, ySlabBot, 26, 38, "Penopang_PintuBelakangB", P.ConcretePlinth, Enum.Material.Concrete, s1)

	-- Pelat Lantai 1 Ortogonal Penuh (Atrium Tengah diturunkan -1.2 stud -> Ruang Ngumpul Luas!)
	BuildingKit.MakeBoxLocal(rootCF, 8, 76, ySlabBot, ySlabTop, 46, 170, "Pelat_TerasTerbuka_Lt1", P.SlabTrim, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 45, 76, ySlabBot, ySlabTop, 28, 46, "Pelat_LandingParkiran_Lt1", P.SlabTrim, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, ySlabTop, 6, 46, "Pelat_SayapBelakang_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 254, ySlabBot, ySlabTop, 46, 62, "Pelat_KoridorBelakang_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, ySlabTop, 114, 130, "Pelat_KoridorDepan_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, ySlabTop, 130, 170, "Pelat_SayapJalan_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, ySlabTop, 170, 176, "Pelat_SelasarJalan_Lt1", P.SlabTrim, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 252, 264, ySlabBot, ySlabTop, 62, 130, "Pelat_SelasarBarat_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 254, 282, ySlabBot, ySlabTop, 38, 66, "Pelat_MenaraTanggaBarat_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 252, 274, ySlabBot, ySlabTop, 26, 46, "Pelat_PintuBelakangB_Lt1", P.SlabTrim, Enum.Material.SmoothPlastic, s1)

	-- Hall Tengah Sunken Plaza (Z = 64..112, Y = -1.2) + anak tangga keliling sisi Utara, Selatan & Timur!
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, -2.5, -1.2, 64, 112, "Pelat_PlazaNgumpulB_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, -2.0, -0.6, 62, 64, "StepAtriumB_U", P.SlabTrim, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, -2.0, -0.6, 112, 114, "StepAtriumB_S", P.SlabTrim, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 74, 76, -2.0, -0.6, 64, 112, "StepAtriumB_T", P.SlabTrim, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 82, 244, -1.2, -1.12, 70, 72, "GarisUbinB_U", P.AcpCharcoal, Enum.Material.SmoothPlastic, s1, 0, false)
	BuildingKit.MakeBoxLocal(rootCF, 82, 244, -1.2, -1.12, 104, 106, "GarisUbinB_S", P.AcpCharcoal, Enum.Material.SmoothPlastic, s1, 0, false)

	-- Anak tangga keliling Teras Terbuka Gedung B (Y = -2.40 -> 0.0)
	BuildingKit.BuildStraightStaircase(rootCF, 2, 8, yPlinthBot, 0.0, 56, 168, true, true, 4, "AnakTangga_TerasTaman", s1)
	BuildingKit.BuildStraightStaircase(rootCF, 14, 70, yPlinthBot, 0.0, 170, 176, false, false, 4, "AnakTangga_TerasJalan", s1)
	BuildingKit.BuildStraightStaircase(rootCF, 10, 44, yPlinthBot, 0.0, 39, 46, false, true, 4, "AnakTangga_TerasBelakang", s1)

	-- 4 Pilar Putih Teras Terbuka + Grid Kolom & Balok Lt.1 (bebas kolom di mulut TanggaTimur & TanggaBelakangBarat)
	local yBeamBot = CONFIG.FloorHeight
	local yBeamTop = CONFIG.FloorStep
	BuildingKit.AddColumnGrid(rootCF, { 11 }, { 58, 112, 167 }, 0, 15.0, 2.6, P.WallCream, Enum.Material.Concrete, s1, "PilarTerasB_E")
	BuildingKit.AddColumnGrid(rootCF, { 46 }, { 167 }, 0, 15.0, 2.6, P.WallCream, Enum.Material.Concrete, s1, "PilarTerasB_J")
	BuildingKit.AddColumnGrid(rootCF, { 76, 116, 148, 178, 204, 230, 252 }, { 114, 130, 170 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColF_Lt1")
	BuildingKit.AddColumnGrid(rootCF, { 76, 98, 138, 168, 196, 224, 252 }, { 6, 46, 62 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColR_Lt1")

	BuildingKit.AddBeamGrid(rootCF, { 76, 252 }, { 114, 130, 170 }, yBeamBot, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "BeamF_Lt1")
	BuildingKit.AddBeamGrid(rootCF, { 76, 252 }, { 6, 46, 62 }, yBeamBot, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "BeamR_Lt1")
end

local function buildUpperFloorStructure(floorNum: number, folder: Folder, rootCF: CFrame)
	local sm = Instance.new("Model")
	sm.Name = "Struktur_Lt" .. floorNum
	sm.Parent = folder

	local yFloorTop = (floorNum - 1) * CONFIG.FloorStep
	local ySlabBot = yFloorTop - CONFIG.SlabThicknessUpper
	local yColTop = yFloorTop + CONFIG.FloorHeight
	local yBeamTop = yFloorTop + CONFIG.FloorStep

	-- Sayap Jalan & Koridor Depan (lubang TanggaTimur X=50..76, Z=130..168 terbuka!)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, yFloorTop, 114, 170, "Pelat_SayapJalan_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, yFloorTop, 170, 175, "Pelat_BalkonJalan_Lt" .. floorNum, P.SlabTrim, Enum.Material.SmoothPlastic, sm)

	-- Sayap Belakang & Koridor Belakang
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, yFloorTop, 6, 62, "Pelat_SayapBelakang_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 76, 252, ySlabBot, yFloorTop, 0, 6, "Pelat_BalkonBelakang_Lt" .. floorNum, P.SlabTrim, Enum.Material.SmoothPlastic, sm)

	-- Selasar Barat & Threshold Menara Tangga Kaca Belakang (lubang TanggaBelakangBarat X=254..282, Z=38..66 tetap terbuka!)
	BuildingKit.MakeBoxLocal(rootCF, 252, 264, ySlabBot, yFloorTop, 66, 130, "Pelat_SelasarBarat_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 246, 254, ySlabBot, yFloorTop, 46, 66, "Pelat_LandingTanggaBarat_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)

	-- Blok Curtain Wall & Lounge Terbuka Timur (X = 8..76, Z = 54..170; lubang TanggaTimur X=50..76, Z=130..168)
	BuildingKit.MakeBoxLocal(rootCF, 8, 50, ySlabBot, yFloorTop, 54, 170, "Pelat_LoungeTerbuka_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 50, 76, ySlabBot, yFloorTop, 54, 130, "Pelat_SelasarTimur_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 50, 76, ySlabBot, yFloorTop, 168, 170, "Pelat_BibirTanggaTimur_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 75.4, 76.2, yFloorTop, yColTop, 130, 170, "CladdingTanggaTimurB_Lt" .. floorNum, P.AcpCharcoal, Enum.Material.Metal, sm)

	-- 2 VOID ATRIUM BESAR BOLONG (gap bersih 52 studs: Z = 62..114!) + Jembatan Tengah (X = 152..166)
	BuildingKit.MakeBoxLocal(rootCF, 76, 80, ySlabBot, yFloorTop, 62, 114, "Pelat_TepiTimurVoid_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 152, 166, ySlabBot, yFloorTop, 62, 114, "Pelat_JembatanTengah_Lt" .. floorNum, P.SlabTrim, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 240, 252, ySlabBot, yFloorTop, 62, 114, "Pelat_SelasarBaratVoid_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)

	-- Railing 5-palang & curb putih mengelilingi Void Timur (X=80..152) & Void Barat (X=166..240)
	BuildingKit.BuildRailingLine(rootCF, 80, 62, 152, 62, yFloorTop, 3.6, "RailV1U_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 80, 114, 152, 114, yFloorTop, 3.6, "RailV1S_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 80, 62, 80, 114, yFloorTop, 3.6, "RailV1E_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 152, 62, 152, 114, yFloorTop, 3.6, "RailV1W_Lt" .. floorNum, sm)

	BuildingKit.BuildRailingLine(rootCF, 166, 62, 240, 62, yFloorTop, 3.6, "RailV2U_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 166, 114, 240, 114, yFloorTop, 3.6, "RailV2S_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 166, 62, 166, 114, yFloorTop, 3.6, "RailV2E_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 240, 62, 240, 114, yFloorTop, 3.6, "RailV2W_Lt" .. floorNum, sm)

	-- Kolom Lantai Atas (bebas kolom di mulut TanggaTimur & TanggaBelakangBarat)
	BuildingKit.AddColumnGrid(rootCF, { 10, 50 }, { 54, 114 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColA_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 10, 50 }, { 169 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColAF_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 76, 120, 166, 204, 230, 252 }, { 114, 130, 170 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColF_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 76, 98, 138, 168, 196, 224, 252 }, { 6, 46, 62 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColR_Lt" .. floorNum)

	if floorNum == 2 then
		BuildingKit.AddBeamGrid(rootCF, { 76, 252 }, { 114, 130, 170 }, yColTop, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "BeamF_Lt2")
		BuildingKit.AddBeamGrid(rootCF, { 76, 252 }, { 6, 46, 62 }, yColTop, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "BeamR_Lt2")
	end
end

-- ============================================================================
-- MODUL 2: FASAD, KANOPI & TANGGA PENGHUBUNG TURUN KE GEDUNG B, JALAN KAMPUS & TAMAN
-- ============================================================================
local function buildFacadeRoofAndCampusLink(folders: { [string]: Folder }, rootCF: CFrame)
	local ff = folders.Fasad
	local yRoof = 3 * CONFIG.FloorStep -- 57.0

	-- 1. Kanopi Teras Terbuka Lt.1 + 5 Tali Baja Penarik
	BuildingKit.MakeBoxLocal(rootCF, 0, 78, 15.0, 17.0, 46, 176, "Kanopi_TerasTerbukaB", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 0, 78, 15.0, 17.2, 175.4, 176.6, "LisKanopiB_Jalan", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, -0.5, 0.7, 15.0, 17.2, 46, 176, "LisKanopiB_Taman", P.AcpCharcoal, Enum.Material.Metal, ff)
	for lx = 18, 66, 16 do
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(lx, 14.7, 156), 1.4, 34, Color3.fromRGB(255, 244, 214), ff)
	end
	for _, tx in ipairs({ 16, 36, 56 }) do
		local pStart = Vector3.new(tx, 16.8, 174.5)
		local pEnd = Vector3.new(tx, 35.0, 169.5)
		local rod = Instance.new("Part")
		rod.Size = Vector3.new(0.28, 0.28, (pEnd - pStart).Magnitude)
		rod.CFrame = rootCF * CFrame.lookAt((pStart + pEnd) * 0.5, pEnd)
		BuildingKit.SetCommonProps(rod, "TaliBajaKanopi_Jalan_" .. tx, P.Stainless, Enum.Material.Metal, ff)
	end
	for _, tz in ipairs({ 114, 142 }) do
		local pStart = Vector3.new(1.5, 16.8, tz)
		local pEnd = Vector3.new(8.5, 35.0, tz)
		local rod = Instance.new("Part")
		rod.Size = Vector3.new(0.28, 0.28, (pEnd - pStart).Magnitude)
		rod.CFrame = rootCF * CFrame.lookAt((pStart + pEnd) * 0.5, pEnd)
		BuildingKit.SetCommonProps(rod, "TaliBajaKanopi_Taman_" .. tz, P.Stainless, Enum.Material.Metal, ff)
	end

	-- 2. Curtain Wall Kaca Gelap Blok Depan (Lt.2 & Lt.3 SAJA: Y = 17.0..59.0; Lt.1 tetap TERBUKA!)
	BuildingKit.MakeBoxLocal(rootCF, 8, 76, 17.0, yRoof + 2.0, 169.2, 170.0, "CurtainWall_JalanB", P.GlassDark, Enum.Material.Glass, ff, 0.36)
	BuildingKit.MakeBoxLocal(rootCF, 8.0, 8.8, 17.0, yRoof + 2.0, 104, 170, "CurtainWall_TamanB", P.GlassDark, Enum.Material.Glass, ff, 0.36)
	BuildingKit.MakeBoxLocal(rootCF, 8.0, 9.2, 17.0, yRoof + 2.0, 54, 104, "FasadKremTimur_GEDUNGB", P.WallCream, Enum.Material.Concrete, ff)
	for _, ly in ipairs({ 24, 43 }) do
		BuildingKit.MakeBoxLocal(rootCF, 7.6, 8.1, ly, ly + 8.5, 62, 96, "PanelKisiGedungB_" .. ly, P.SlabTrim, Enum.Material.Metal, ff)
	end
	BuildingKit.AddFacadeSign(rootCF, Vector3.new(7.4, 39.5, 79), Vector3.new(18, 5.2, 0.4), -90, "GEDUNG B", "INSTITUT TEKNOLOGI KALIMANTAN", P.WallCream, P.AcpCharcoal, ff)

	for mx = 12, 72, 6 do
		BuildingKit.MakeBoxLocal(rootCF, mx - 0.18, mx + 0.18, 17.0, yRoof + 2.0, 169.8, 170.4, "MullionBJ_V_" .. mx, P.AcpCharcoal, Enum.Material.Metal, ff)
	end
	for mz = 108, 166, 6 do
		BuildingKit.MakeBoxLocal(rootCF, 7.6, 8.2, 17.0, yRoof + 2.0, mz - 0.18, mz + 0.18, "MullionBT_V_" .. mz, P.AcpCharcoal, Enum.Material.Metal, ff)
	end
	for my = 22, 56, 6 do
		BuildingKit.MakeBoxLocal(rootCF, 8, 76, my - 0.18, my + 0.18, 169.8, 170.4, "MullionBJ_H_" .. my, P.AcpCharcoal, Enum.Material.Metal, ff)
		BuildingKit.MakeBoxLocal(rootCF, 7.6, 8.2, my - 0.18, my + 0.18, 104, 170, "MullionBT_H_" .. my, P.AcpCharcoal, Enum.Material.Metal, ff)
	end
	BuildingKit.MakeBoxLocal(rootCF, 6, 78, yRoof + 2.0, yRoof + 4.0, 52, 172, "Atap_CurtainWallB", P.RoofDark, Enum.Material.Metal, ff)

	-- Menara Rangka Baja + Tangki Atap di atas Blok Curtain Wall & Menara Rangka Tengah Atrium
	for _, tx in ipairs({ 30, 44 }) do
		for _, tz in ipairs({ 106, 120 }) do
			BuildingKit.MakeBoxLocal(rootCF, tx - 0.4, tx + 0.4, yRoof + 4.0, yRoof + 15.0, tz - 0.4, tz + 0.4, "TiangMenaraAtap_" .. tx .. "_" .. tz, P.Stainless, Enum.Material.Metal, ff)
		end
	end
	BuildingKit.MakeBoxLocal(rootCF, 29, 45, yRoof + 10.0, yRoof + 15.2, 105, 121, "BoxMenaraAtap_GedungB", P.RoofMetal, Enum.Material.Metal, ff)

	for _, tx in ipairs({ 140, 152 }) do
		for _, tz in ipairs({ 82, 94 }) do
			BuildingKit.MakeBoxLocal(rootCF, tx - 0.45, tx + 0.45, -1.2, yRoof, tz - 0.45, tz + 0.45, "PilarMenaraBaja_" .. tx .. "_" .. tz, P.RoofMetal, Enum.Material.Metal, ff)
		end
	end
	for _, ly in ipairs({ 17.5, 36.5, 52.0 }) do
		BuildingKit.MakeBoxLocal(rootCF, 140, 152, ly, ly + 1.2, 82, 82.8, "PalangMenaraU_" .. ly, P.RoofMetal, Enum.Material.Metal, ff)
		BuildingKit.MakeBoxLocal(rootCF, 140, 152, ly, ly + 1.2, 93.2, 94, "PalangMenaraS_" .. ly, P.RoofMetal, Enum.Material.Metal, ff)
	end

	-- 3. Dua Sirip ACP Charcoal Trapesium Miring Curtain Wall & Sayap Barat ACP + Menara Kaca Tangga Belakang Barat
	BuildingKit.BuildFlaredWingWall(rootCF, 77.2, 2.2, -2.4, yRoof + 4.0, 128, 170, 182, "SiripACP_JalanTengah", ff)
	BuildingKit.BuildFlaredWingWall(rootCF, 9.1, 2.2, -2.4, yRoof + 4.0, 56, 46, 35, "SiripACP_TimurTaman", ff)

	BuildingKit.BuildFlaredWingWall(rootCF, 252.8, 2.0, -2.4, yRoof + 2.5, 130, 170, 181, "SayapBaratACP_Jalan", ff)
	BuildingKit.BuildFlaredWingWall(rootCF, 252.8, 2.0, -2.4, yRoof + 2.5, 26, 6, -5, "SayapBaratACP_Belakang", ff)

	-- Menutup rapat koridor selasar Barat (X=263.4..264.2, Z=66..130 & Z=130)
	BuildingKit.MakeBoxLocal(rootCF, 263.4, 264.2, 0, yRoof + 2.0, 66, 130, "DindingKacaBarat_Atrium", P.GlassDark, Enum.Material.Glass, ff, 0.36)
	BuildingKit.MakeBoxLocal(rootCF, 252, 264, 0, yRoof + 2.0, 129.4, 130.2, "DindingSelatan_SelasarBarat", P.WallCream, Enum.Material.Concrete, ff)
	for my = 5, 55, 5 do
		BuildingKit.MakeBoxLocal(rootCF, 263.2, 264.4, my - 0.16, my + 0.16, 66, 130, "MullionAtriumBarat_" .. my, P.WallCream, Enum.Material.Metal, ff)
	end
	BuildingKit.MakeBoxLocal(rootCF, 252, 265, yRoof + 1.5, yRoof + 3.2, 65, 131, "Atap_SelasarBaratB", P.RoofDark, Enum.Material.Metal, ff)

	-- Menara Kaca Tangga Belakang Barat menonjol lurus di ujung Koridor Belakang (X=254..282, Z=38..66)
	BuildingKit.MakeBoxLocal(rootCF, 281.2, 282.0, 0, yRoof + 1.5, 38, 66, "KacaMenaraBaratB_Barat", P.GlassDark, Enum.Material.Glass, ff, 0.35)
	BuildingKit.MakeBoxLocal(rootCF, 254, 282, 0, yRoof + 1.5, 38.0, 38.8, "KacaMenaraBaratB_Utara", P.GlassDark, Enum.Material.Glass, ff, 0.35)
	BuildingKit.MakeBoxLocal(rootCF, 264, 282, 0, yRoof + 1.5, 65.2, 66.0, "KacaMenaraBaratB_Selatan", P.GlassDark, Enum.Material.Glass, ff, 0.35)
	for my = 5, 56, 5 do
		BuildingKit.MakeBoxLocal(rootCF, 281.0, 282.2, my - 0.16, my + 0.16, 38, 66, "MullionMBB_BH_" .. my, P.SlabTrim, Enum.Material.Metal, ff)
		BuildingKit.MakeBoxLocal(rootCF, 254, 282, my - 0.16, my + 0.16, 37.8, 39.0, "MullionMBB_UH_" .. my, P.SlabTrim, Enum.Material.Metal, ff)
		BuildingKit.MakeBoxLocal(rootCF, 264, 282, my - 0.16, my + 0.16, 65.0, 66.2, "MullionMBB_SH_" .. my, P.SlabTrim, Enum.Material.Metal, ff)
	end
	for mz = 43, 62, 5 do
		BuildingKit.MakeBoxLocal(rootCF, 281.0, 282.2, 0, yRoof + 1.5, mz - 0.16, mz + 0.16, "MullionMBB_BV_" .. mz, P.SlabTrim, Enum.Material.Metal, ff)
	end
	BuildingKit.MakeBoxLocal(rootCF, 253, 283, yRoof + 1.5, yRoof + 3.2, 37, 67, "Atap_MenaraBaratB", P.RoofDark, Enum.Material.Metal, ff)

	-- Kanopi Pintu Belakang B (di atas pelat X=252..274, Z=24..46)
	BuildingKit.MakeBoxLocal(rootCF, 252, 274, 12.0, 12.8, 24, 46, "Kanopi_PintuBelakangB", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.AddRoomSign(rootCF, Vector3.new(263, 10.6, 25.0), 0, "PINTU BELAKANG B", folders.Interior)
	BuildingKit.AddCeilingLight(rootCF, Vector3.new(263, 11.6, 35), 1.0, 28, Color3.fromRGB(240, 236, 224), ff)

	-- 4. Fasad Panjang Sayap Jalan (Z = 170) & Sayap Belakang (Z = 6) + Kisi Peneduh & Strut Miring
	for f = 1, 3 do
		local yBot = (f - 1) * CONFIG.FloorStep
		local yTop = yBot + CONFIG.FloorHeight
		local winsF: { BuildingKit.WallOpening } = {}
		local winsR: { BuildingKit.WallOpening } = {}
		for wx = 82, 226, 22 do
			table.insert(winsF, { a1 = wx, a2 = wx + 16, y1 = 3.2, y2 = 12.6, kind = "Window", style = "Exterior" })
		end
		for wx = 104, 226, 22 do
			table.insert(winsR, { a1 = wx, a2 = wx + 16, y1 = 3.2, y2 = 12.6, kind = "Window", style = "Exterior" })
		end

		BuildingKit.BuildWallWithOpeningsX(rootCF, 76, 252, yBot, yTop, 170.0, CONFIG.ExtWallT, winsF, P.WallCream, Enum.Material.Concrete, ff, "FasadJalan_Lt" .. f)
		BuildingKit.BuildWallWithOpeningsX(rootCF, 98, 252, yBot, yTop, 6.0, CONFIG.ExtWallT, winsR, P.WallCream, Enum.Material.Concrete, ff, "FasadBelakang_Lt" .. f)
		BuildingKit.BuildWallWithOpeningsX(
			rootCF,
			76,
			98,
			yBot,
			yTop,
			6.0,
			CONFIG.ExtWallT,
			{ { a1 = 80, a2 = 94, y1 = 10.5, y2 = 13.5, kind = "Window", style = "Exterior" } },
			P.WallCream,
			Enum.Material.Concrete,
			ff,
			"FasadWCBelakangB_Lt" .. f
		)

		if f >= 2 then
			BuildingKit.MakeBoxLocal(rootCF, 76, 252, yBot, yBot + 3.4, 174.4, 175.0, "ParapetBalkonJalan_Lt" .. f, P.SlabTrim, Enum.Material.SmoothPlastic, ff, 0.25)
			BuildingKit.MakeBoxLocal(rootCF, 76, 252, yBot, yBot + 3.4, 0.2, 1.0, "ParapetBalkonBelakangB_Lt" .. f, P.WallCream, Enum.Material.Concrete, ff)
		end
	end
	BuildingKit.AddExteriorWingLouversAndStruts(rootCF, 78, 250, 170.0, 180.0, yRoof, 34, "FasadJalanB", ff)
	BuildingKit.AddExteriorWingLouversAndStruts(rootCF, 98, 250, 6.0, -4.0, yRoof, 34, "FasadBelakangB", ff)

	-- Atap Sayap Jalan, Sayap Belakang & Rangka Atap Baja Atrium
	BuildingKit.MakeBoxLocal(rootCF, 76, 254, yRoof, yRoof + 2.2, 114, 180, "Atap_SayapJalanB", P.RoofMetal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 76, 254, yRoof - 0.5, yRoof + 2.6, 179.2, 180.8, "LisAtap_SayapJalanB", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 76, 254, yRoof, yRoof + 2.2, -4, 62, "Atap_SayapBelakangB", P.RoofMetal, Enum.Material.Metal, ff)
	BuildingKit.BuildAtriumTrussRoof(rootCF, 76, 252, 60, 116, yRoof, 5.5, 20, ff)

	-- 5. JALAN KAMPUS ATAS (Y=+12.10), TALUD BATU KALI, TANGGA PENGHUBUNG TURUN KE GEDUNG B & KANOPI BER-KISI
	local yRoadTop = CONFIG.UpperRoadY -- +12.10 (world Y = 48.01)
	local yPlazaBot = CONFIG.LowerPlazaY -- -2.40 (world Y = 33.51)

	-- Pelataran Paving Bawah Gedung B (Z = 176..182, Y = -2.40)
	BuildingKit.MakeBoxLocal(rootCF, 2, 272, yPlazaBot - 0.8, yPlazaBot, 176, 182, "PelataranBawah_DepanGedungB", P.SlabTrim, Enum.Material.Concrete, ff)
	-- Jalan Kampus Atas (menempel edge-to-edge dengan Pelataran_DepanGedungA di Z = 228!)
	BuildingKit.MakeBoxLocal(rootCF, -42, 272, yRoadTop - 0.8, yRoadTop, 200, 228, "JalanKampus_AspalAtas", P.AcpCharcoal, Enum.Material.Asphalt, ff)
	for zi = 0, 6 do
		local zx1 = 36 + zi * 4.0
		BuildingKit.MakeBoxLocal(rootCF, zx1, zx1 + 2.2, yRoadTop, yRoadTop + 0.08, 203, 225, "ZebraCross_" .. zi, Color3.fromRGB(224, 178, 42), Enum.Material.SmoothPlastic, ff, 0, false)
	end
	for mx = -30, 258, 26 do
		if mx < 28 or mx > 66 then
			BuildingKit.MakeBoxLocal(rootCF, mx, mx + 12, yRoadTop, yRoadTop + 0.06, 213.7, 214.3, "MarkaJalanKampus_" .. mx, P.WallCream, Enum.Material.SmoothPlastic, ff, 0, false)
		end
	end
	BuildingKit.AddRoadBollards(rootCF, -16, 32, 200.6, yRoadTop, 16, "BollardKampus_E", ff)
	BuildingKit.AddRoadBollards(rootCF, 66, 262, 200.6, yRoadTop, 16, "BollardKampus_W", ff)

	-- Talud Miring Batu Kali kiri & kanan Tangga Penghubung (Wedge default bersisi vertikal di +Z=200 dan miring turun ke -Z=182!)
	local taludH = yRoadTop - yPlazaBot
	BuildingKit.MakeWedgeLocal(rootCF, Vector3.new(9, yPlazaBot + taludH * 0.5, 191), Vector3.new(54, taludH, 18), CFrame.new(), "TaludBatuKali_Timur", Color3.fromRGB(98, 94, 86), Enum.Material.Cobblestone, ff)
	BuildingKit.MakeWedgeLocal(rootCF, Vector3.new(167, yPlazaBot + taludH * 0.5, 191), Vector3.new(210, taludH, 18), CFrame.new(), "TaludBatuKali_Barat", Color3.fromRGB(98, 94, 86), Enum.Material.Cobblestone, ff)
	BuildingKit.MakeBoxLocal(rootCF, 62, 272, yPlazaBot, yPlazaBot + 1.4, 182, 183, "CurbBawah_Talud", P.ConcretePlinth, Enum.Material.Concrete, ff)

	-- TANGGA KEMBAR PENGHUBUNG TURUN DARI GEDUNG A KE GEDUNG B (X = 36..62, Z = 182..200, Y = 12.10 -> -2.40!)
	BuildingKit.BuildStraightStaircase(rootCF, 36, 62, yPlazaBot, yRoadTop, 182, 200, false, true, 16, "TanggaPenghubung_TurunKeGedungB", folders.Tangga)
	local twLen, twRise = 18.0, taludH
	local twDiag = math.sqrt(twLen * twLen + twRise * twRise)
	local twPitch = math.atan2(twRise, twLen)
	for _, rx in ipairs({ 36.3, 49.0, 61.7 }) do
		local hand = Instance.new("Part")
		hand.Size = Vector3.new(0.45, 3.4, twDiag)
		hand.CFrame = rootCF * CFrame.new(rx, (yPlazaBot + yRoadTop) * 0.5 + 1.5, 191) * CFrame.Angles(-twPitch, 0, 0)
		BuildingKit.SetCommonProps(hand, "RelTanggaPenghubung_" .. rx, P.WallCream, Enum.Material.Metal, folders.Tangga)
	end

	-- KANOPI PENGHUBUNG TRUSS BAJA HORIZONTAL + PORTAL KISI SILVER + KANOPI MIRING KE TERAS GEDUNG B
	local yCanopyFlat = 29.80 -- world Y = 65.71 (rata dengan Kanopi_TerasLobbyMaju Gedung A!)
	local yCanopyLow = 16.80 -- menempel Kanopi_TerasTerbukaB di Z = 176
	BuildingKit.MakeBoxLocal(rootCF, 34, 64, yCanopyFlat, yCanopyFlat + 0.7, 198, 240, "KanopiPenghubung_Horizontal", P.RoofMetal, Enum.Material.Metal, ff)
	for _, sideX in ipairs({ 34.4, 63.6 }) do
		BuildingKit.MakeBoxLocal(rootCF, sideX - 0.25, sideX + 0.25, yCanopyFlat - 2.4, yCanopyFlat - 1.9, 198, 240, "TrussBawahKanopi_" .. sideX, P.WallCream, Enum.Material.Metal, ff)
		for tz = 200, 238, 6 do
			BuildingKit.MakeBoxLocal(rootCF, sideX - 0.2, sideX + 0.2, yCanopyFlat - 2.0, yCanopyFlat, tz - 0.2, tz + 0.2, "TrussTiangKanopi_" .. sideX .. "_" .. tz, P.WallCream, Enum.Material.Metal, ff)
		end
	end
	for _, pz in ipairs({ 200, 228 }) do
		BuildingKit.AddColumnGrid(rootCF, { 34.5, 63.5 }, { pz }, yRoadTop, yCanopyFlat - 2.2, 0.85, P.Stainless, Enum.Material.Metal, ff, "TiangKanopiJalan_" .. pz)
	end
	for lz = 206, 234, 12 do
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(49, yCanopyFlat - 0.2, lz), 1.0, 28, Color3.fromRGB(255, 244, 214), ff)
	end

	-- Portal Kotak Kisi Aluminium di atas mulut atas tangga (Z = 195..201, Y = 23.0..30.5 -> clearance > 10.8 studs!)
	BuildingKit.MakeBoxLocal(rootCF, 34, 64, 29.8, 30.8, 195, 201, "PortalKisi_Atap", P.SlabTrim, Enum.Material.Metal, ff)
	for row = 0, 5 do
		local ly = 23.2 + row * 1.1
		BuildingKit.MakeBoxLocal(rootCF, 33.8, 34.5, ly, ly + 0.35, 195, 201, "PortalKisiL_" .. row, P.Stainless, Enum.Material.Metal, ff, 0, false)
		BuildingKit.MakeBoxLocal(rootCF, 63.5, 64.2, ly, ly + 0.35, 195, 201, "PortalKisiR_" .. row, P.Stainless, Enum.Material.Metal, ff, 0, false)
		BuildingKit.MakeBoxLocal(rootCF, 34.5, 63.5, ly + 2.8, ly + 3.15, 200.6, 201.0, "PortalKisiDepan_" .. row, P.Stainless, Enum.Material.Metal, ff, 0, false)
	end

	-- Segmen Kanopi Miring Ber-Kisi Aluminium turun dari Portal (Z=198, Y=29.8) ke Teras B (Z=176, Y=16.8)
	local cRunZ = 22.0
	local cDropY = yCanopyFlat - yCanopyLow -- 13.0
	local cDiag = math.sqrt(cRunZ * cRunZ + cDropY * cDropY)
	local cPitch = math.atan2(cDropY, cRunZ)
	local canopySlope = Instance.new("Part")
	canopySlope.Size = Vector3.new(30.4, 0.7, cDiag + 0.6)
	canopySlope.CFrame = rootCF * CFrame.new(49, (yCanopyFlat + yCanopyLow) * 0.5 + 0.3, (176 + 198) * 0.5) * CFrame.Angles(-cPitch, 0, 0)
	BuildingKit.SetCommonProps(canopySlope, "AtapKanopiMiring_Penghubung", P.RoofMetal, Enum.Material.Metal, ff)
	for _, sideX in ipairs({ 34.2, 63.8 }) do
		for row = 0, 4 do
			local panel = Instance.new("Part")
			panel.Size = Vector3.new(0.28, 0.35, cDiag)
			panel.CFrame = rootCF * CFrame.new(sideX, (yCanopyFlat + yCanopyLow) * 0.5 - 1.0 - row * 0.85, (176 + 198) * 0.5) * CFrame.Angles(-cPitch, 0, 0)
			BuildingKit.SetCommonProps(panel, string.format("KisiMiring_%s_%d", tostring(sideX), row), P.Stainless, Enum.Material.Metal, ff, 0, false)
		end
	end
	BuildingKit.AddColumnGrid(rootCF, { 34.5, 63.5 }, { 176.5 }, yPlazaBot, yCanopyLow, 0.85, P.Stainless, Enum.Material.Metal, ff, "TiangKanopiBawah")

	-- Jalan Turunan Aspal Samping Taman (-42..-18) menghubungkan Jalan Kampus Atas (Y=+12.10) -> Taman (-2.40) -> Parkiran Bawah (-15.0)
	local r1Len, r1Rise = 90.0, yRoadTop - yPlazaBot
	local r1Diag = math.sqrt(r1Len * r1Len + r1Rise * r1Rise)
	local r1Pitch = math.atan2(r1Rise, r1Len)
	local rampRoad1 = Instance.new("Part")
	rampRoad1.Size = Vector3.new(24.0, 0.8, r1Diag + 0.8)
	rampRoad1.CFrame = rootCF * CFrame.new(-30, (yPlazaBot + yRoadTop) * 0.5 - 0.4, 155) * CFrame.Angles(-r1Pitch, 0, 0)
	BuildingKit.SetCommonProps(rampRoad1, "JalanTurunan_TamanAtas", P.AcpCharcoal, Enum.Material.Asphalt, ff)
	BuildingKit.MakeBoxLocal(rootCF, -42, -18, yPlazaBot - 0.8, yPlazaBot, 46, 110, "JalanTaman_DatarTengah", P.AcpCharcoal, Enum.Material.Asphalt, ff)
	local r2Len, r2Rise = 88.0, yPlazaBot - CONFIG.BasementFloorY
	local r2Diag = math.sqrt(r2Len * r2Len + r2Rise * r2Rise)
	local r2Pitch = math.atan2(r2Rise, r2Len)
	local rampRoad2 = Instance.new("Part")
	rampRoad2.Size = Vector3.new(24.0, 0.8, r2Diag + 0.8)
	rampRoad2.CFrame = rootCF * CFrame.new(-30, (CONFIG.BasementFloorY + yPlazaBot) * 0.5 - 0.4, 2) * CFrame.Angles(-r2Pitch, 0, 0)
	BuildingKit.SetCommonProps(rampRoad2, "JalanTurunan_KeParkiranBawah", P.AcpCharcoal, Enum.Material.Asphalt, ff)

	-- 6. Taman Air Mancur Bundar & Rumput Hijau di pelataran bawah Timur (Y = -2.40)
	BuildingKit.MakeBoxLocal(rootCF, -18, 2, yPlazaBot - 0.5, yPlazaBot - 0.05, 46, 176, "Rumput_TamanAirMancur", Color3.fromRGB(76, 118, 62), Enum.Material.Grass, ff)
	BuildingKit.MakeBoxLocal(rootCF, -18, -2, yPlazaBot - 0.05, yPlazaBot + 0.05, 86, 130, "Pelataran_KerikilTaman", P.SlabTrim, Enum.Material.Pebble, ff)
	local basin = Instance.new("Part")
	basin.Shape = Enum.PartType.Cylinder
	basin.Size = Vector3.new(1.8, 16.0, 16.0)
	basin.CFrame = rootCF * CFrame.new(-9, yPlazaBot + 0.8, 108) * CFrame.Angles(0, 0, math.pi / 2)
	BuildingKit.SetCommonProps(basin, "BakBundar_AirMancur", P.ConcreteCol, Enum.Material.Concrete, ff)
	local waterDisc = Instance.new("Part")
	waterDisc.Shape = Enum.PartType.Cylinder
	waterDisc.Size = Vector3.new(1.2, 13.4, 13.4)
	waterDisc.CFrame = rootCF * CFrame.new(-9, yPlazaBot + 0.9, 108) * CFrame.Angles(0, 0, math.pi / 2)
	BuildingKit.SetCommonProps(waterDisc, "AirBundar_Taman", Color3.fromRGB(58, 106, 128), Enum.Material.Glass, ff, 0.35)
	local spout = Instance.new("Part")
	spout.Shape = Enum.PartType.Cylinder
	spout.Size = Vector3.new(4.0, 3.6, 3.6)
	spout.CFrame = rootCF * CFrame.new(-9, yPlazaBot + 2.0, 108) * CFrame.Angles(0, 0, math.pi / 2)
	BuildingKit.SetCommonProps(spout, "PilarBundar_AirMancur", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, -15, -3, yPlazaBot + 0.05, yPlazaBot + 1.5, 88, 91.5, "BangkuTaman_U1", P.ConcreteCol, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, -15, -3, yPlazaBot + 0.05, yPlazaBot + 1.5, 124.5, 128, "BangkuTaman_S1", P.ConcreteCol, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, -4, -3.6, yPlazaBot + 0.05, yPlazaBot + 6.8, 162, 162.4, "Tiang_TitikKumpul", P.BlackMetal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, -4.8, -2.8, yPlazaBot + 6.8, yPlazaBot + 9.8, 162.0, 162.4, "Plang_TitikKumpul", Color3.fromRGB(28, 138, 68), Enum.Material.SmoothPlastic, ff)
end

-- ============================================================================
-- MODUL 3 & 4: SEKAT RUANGAN SESUAI DENAH B, WC GANDA LT.1-3, LOUNGE TERBUKA, TANGGA BELAKANG & TRIGGERS
-- ============================================================================
local function buildRoomPartitionsForFloor(
	floorNum: number,
	floorFolder: Folder,
	interiorFolder: Folder,
	rootCF: CFrame
)
	local yBot = (floorNum - 1) * CONFIG.FloorStep
	local yTop = yBot + CONFIG.FloorHeight

	local m = Instance.new("Model")
	m.Name = "SekatRuangan_Lt" .. floorNum
	m.Parent = floorFolder

	-- A. Sayap Jalan / Depan (Z = 130..170, Koridor Depan Z = 114..130)
	local frontRooms = if floorNum == 1
		then {
			{ x1 = 76, x2 = 116, name = "B.101" },
			{ x1 = 116, x2 = 148, name = "B.102 LAB KOMP" },
			{ x1 = 148, x2 = 178, name = "B.103 STUDIO" },
			{ x1 = 178, x2 = 204, name = "B.104" },
			{ x1 = 204, x2 = 230, name = "B.105" },
		}
		else {
			{ x1 = 76, x2 = 120, name = "B." .. floorNum .. "01" },
			{ x1 = 120, x2 = 160, name = "B." .. floorNum .. "02" },
			{ x1 = 160, x2 = 196, name = "B." .. floorNum .. "03" },
			{ x1 = 196, x2 = 230, name = "B." .. floorNum .. "04" },
		}

	for idx, rm in ipairs(frontRooms) do
		BuildingKit.MakeBoxLocal(rootCF, rm.x1 - 0.5, rm.x1 + 0.5, yBot, yTop, 130, 170, "SekatBJ_" .. floorNum .. "_" .. idx, P.WallInterior, Enum.Material.Concrete, m)
		local doorC = (rm.x1 + rm.x2) * 0.5
		BuildingKit.BuildWallWithOpeningsX(
			rootCF,
			rm.x1,
			rm.x2,
			yBot,
			yTop,
			130.0,
			CONFIG.IntWallT,
			{
				{ a1 = rm.x1 + 2.5, a2 = doorC - 3.4, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
				{ a1 = doorC - 2.3, a2 = doorC + 2.3, y1 = 0, y2 = 8.8, kind = "Door", openPositive = true },
				{ a1 = doorC + 3.4, a2 = rm.x2 - 2.5, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
			},
			P.WallInterior,
			Enum.Material.Concrete,
			m,
			"KoridorWallBJ_" .. floorNum .. "_" .. idx
		)
		BuildingKit.AddRoomSign(rootCF, Vector3.new(doorC, yBot + 10.6, 128.4), 90, rm.name, interiorFolder)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(doorC - 6.5, yBot, 127.8), true, string.format("BangkuBJ_%d_%d", floorNum, idx), interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(doorC, yTop - 0.3, 150), 0.9, 28, Color3.fromRGB(228, 234, 240), interiorFolder)
	end
	-- Dual WC Barat-Jalan (WC Pria & WC Wanita di X = 230..252, Z = 130..170)
	BuildingKit.MakeBoxLocal(rootCF, 229.5, 230.5, yBot, yTop, 130, 170, "SekatBJ_WCBatas_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)
	BuildingKit.BuildDualToiletBlock(rootCF, 230, 252, yBot, yTop, 130, 170, true, "B" .. floorNum .. "D", m, interiorFolder)
	BuildingKit.MakeBoxLocal(rootCF, 251.5, 252.5, yBot, yTop, 130, 170, "SekatBJ_WCTutup_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)

	-- B. Sayap Belakang / Parkiran (Z = 6..46, Koridor Belakang Z = 46..62)
	-- Dual WC Timur-Belakang di SEMUA lantai (Lt.1..3, X = 76..98, sesuai Denah lantai 1 gedung b.jpeg!)
	BuildingKit.MakeBoxLocal(rootCF, 75.5, 76.5, yBot, yTop, 6, 46, "SekatBR_WCTimurE_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)
	BuildingKit.BuildDualToiletBlock(rootCF, 76, 98, yBot, yTop, 6, 46, false, "B" .. floorNum .. "B", m, interiorFolder)

	local rearRooms = if floorNum == 1
		then {
			{ x1 = 98, x2 = 138, name = "B.106 R. DOSEN" },
			{ x1 = 138, x2 = 168, name = "B.107" },
			{ x1 = 168, x2 = 196, name = "B.108" },
			{ x1 = 196, x2 = 224, name = "B.109" },
			{ x1 = 224, x2 = 252, name = "B.110" },
		}
		else {
			{ x1 = 98, x2 = 142, name = "B." .. floorNum .. "05" },
			{ x1 = 142, x2 = 182, name = "B." .. floorNum .. "06" },
			{ x1 = 182, x2 = 217, name = "B." .. floorNum .. "07" },
			{ x1 = 217, x2 = 252, name = "B." .. floorNum .. "08" },
		}

	for idx, rm in ipairs(rearRooms) do
		BuildingKit.MakeBoxLocal(rootCF, rm.x1 - 0.5, rm.x1 + 0.5, yBot, yTop, 6, 46, "SekatBR_" .. floorNum .. "_" .. idx, P.WallInterior, Enum.Material.Concrete, m)
		local doorC = (rm.x1 + rm.x2) * 0.5
		BuildingKit.BuildWallWithOpeningsX(
			rootCF,
			rm.x1,
			rm.x2,
			yBot,
			yTop,
			46.0,
			CONFIG.IntWallT,
			{
				{ a1 = rm.x1 + 2.2, a2 = doorC - 3.2, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
				{ a1 = doorC - 2.2, a2 = doorC + 2.2, y1 = 0, y2 = 8.8, kind = "Door", openPositive = false },
				{ a1 = doorC + 3.2, a2 = rm.x2 - 2.2, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
			},
			P.WallInterior,
			Enum.Material.Concrete,
			m,
			"KoridorWallBR_" .. floorNum .. "_" .. idx
		)
		BuildingKit.AddRoomSign(rootCF, Vector3.new(doorC, yBot + 10.6, 47.6), 90, rm.name, interiorFolder)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(doorC - 6.0, yBot, 48.2), true, string.format("BangkuBR_%d_%d", floorNum, idx), interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(doorC, yTop - 0.3, 26), 0.9, 28, Color3.fromRGB(228, 234, 240), interiorFolder)
	end
	-- Di Lt.1, dinding B.110 berakhir di Z=26..46 dibiarkan terbuka menuju Pintu Belakang B & Tangga Belakang Luar (Z=26..46); Lt.2-3 tertutup penuh
	local endZ = if floorNum == 1 then 26 else 46
	BuildingKit.MakeBoxLocal(rootCF, 251.5, 252.5, yBot, yTop, 6, endZ, "SekatBR_UjungBarat_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)

	-- C. Area Student Co-Working Lounge & Diskusi TERBUKA di Lantai 2 & 3 (TANPA Sekat/Ruang Aula!)
	if floorNum == 2 then
		BuildingKit.MakeBoxLocal(rootCF, 10, 50, yBot, yBot + 0.08, 62, 166, "ParketKayu_LoungeLt2", Color3.fromRGB(178, 132, 88), Enum.Material.WoodPlanks, interiorFolder, 0, false)
		BuildingKit.MakeBoxLocal(rootCF, 10, 14.5, yBot, yTop, 132, 136.5, "PilarRumputHijau_LoungeLt2", Color3.fromRGB(68, 128, 64), Enum.Material.Grass, interiorFolder)
		for sz = 68, 96, 2.2 do
			BuildingKit.MakeBoxLocal(rootCF, 47.6, 48.4, yBot, yTop, sz - 0.25, sz + 0.25, "KisiKayuLounge_" .. sz, P.WoodDark, Enum.Material.Wood, interiorFolder)
		end
		BuildingKit.AddPlanterCabinet(rootCF, 16, 44, yBot, 165.5, 168.5, "PlanterLounge_Depan", interiorFolder)
		BuildingKit.AddPlanterCabinet(rootCF, 50, 68, yBot, 62.0, 65.0, "PlanterLounge_Koridor", interiorFolder)
		BuildingKit.MakeBoxLocal(rootCF, 10, 12.6, yBot + 3.2, yBot + 3.5, 106, 128, "MejaBarJendela_LoungeLt2", P.WallCream, Enum.Material.SmoothPlastic, interiorFolder)
		for bz = 109, 126, 4.5 do
			BuildingKit.MakeBoxLocal(rootCF, 13.0, 14.5, yBot, yBot + 2.4, bz - 0.8, bz + 0.8, "BarStool_Lounge_" .. bz, P.BlackMetal, Enum.Material.Metal, interiorFolder)
		end
		BuildingKit.AddClusterStudyTable(rootCF, Vector3.new(26, yBot, 90), yBot, "ClusterLoungeLt2_1", interiorFolder)
		BuildingKit.AddClusterStudyTable(rootCF, Vector3.new(38, yBot, 118), yBot, "ClusterLoungeLt2_2", interiorFolder)
		BuildingKit.AddClusterStudyTable(rootCF, Vector3.new(24, yBot, 146), yBot, "ClusterLoungeLt2_3", interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(30, yTop - 0.3, 114), 1.2, 36, Color3.fromRGB(244, 246, 250), interiorFolder)
	elseif floorNum == 3 then
		for by = 3.0, 13.5, 1.3 do
			BuildingKit.MakeBoxLocal(rootCF, 8.9, 9.2, yBot + by, yBot + by + 0.3, 104, 166, "KrepJendelaLt3_" .. by, P.WallCream, Enum.Material.SmoothPlastic, interiorFolder, 0, false)
		end
		BuildingKit.AddClusterStudyTable(rootCF, Vector3.new(26, yBot, 90), yBot, "ClusterDiskusiLt3_1", interiorFolder)
		BuildingKit.AddClusterStudyTable(rootCF, Vector3.new(36, yBot, 120), yBot, "ClusterDiskusiLt3_2", interiorFolder)
		BuildingKit.AddClusterStudyTable(rootCF, Vector3.new(24, yBot, 146), yBot, "ClusterDiskusiLt3_3", interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(30, yTop - 0.3, 114), 1.2, 36, Color3.fromRGB(244, 246, 250), interiorFolder)
	end

	-- D. Detail Koridor (APAR, Tanaman Pot, Hydrant merah dekat WC, Dispenser & Rak Leaflet Lt.1)
	BuildingKit.AddAparColumnProp(rootCF, Vector3.new(196, yBot + 2.6, 128.8), 180, interiorFolder)
	BuildingKit.AddAparColumnProp(rootCF, Vector3.new(138, yBot + 2.6, 47.2), 0, interiorFolder)
	BuildingKit.AddPottedPlant(rootCF, Vector3.new(74, yBot, 58), "PotKoridorB_Lt" .. floorNum, interiorFolder)
	BuildingKit.MakeBoxLocal(rootCF, 76.2, 77.6, yBot + 0.4, yBot + 4.8, 56, 60, "BoxHidranB_Lt" .. floorNum, Color3.fromRGB(190, 32, 32), Enum.Material.Metal, interiorFolder)
	if floorNum == 1 then
		BuildingKit.MakeBoxLocal(rootCF, 248, 250, 0, 3.2, 50, 52, "TongSampahHijau_B", Color3.fromRGB(36, 128, 62), Enum.Material.SmoothPlastic, interiorFolder)
		BuildingKit.MakeBoxLocal(rootCF, 244, 246, 0, 5.2, 47.5, 49.0, "RakLeaflet_B", P.WoodDoor, Enum.Material.Wood, interiorFolder)
		-- Standee Banner Kampus di area kumpul Lt.1 (Lantai 1(2).jpg)
		BuildingKit.MakeBoxLocal(rootCF, 88, 91, 0, 6.2, 122, 122.4, "BannerKampus_B", P.SignBg, Enum.Material.SmoothPlastic, interiorFolder)
		for kx = 88, 228, 28 do
			BuildingKit.MakeBoxLocal(rootCF, kx, kx + 10, -1.2, 1.2, 74, 82, "MejaAtriumB_U_" .. kx, P.WoodDoor, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 71, 73.5, "BangkuBU1_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 82.5, 85, "BangkuBU2_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)

			BuildingKit.MakeBoxLocal(rootCF, kx, kx + 10, -1.2, 1.2, 96, 104, "MejaAtriumB_S_" .. kx, P.WoodDoor, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 93, 95.5, "BangkuBS1_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 104.5, 107, "BangkuBS2_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)
		end
	end

	for lx = 88, 236, 46 do
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(lx, yTop - 0.3, 54), 0.7, 30, Color3.fromRGB(228, 234, 244), interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(lx, yTop - 0.3, 122), 0.7, 30, Color3.fromRGB(228, 234, 244), interiorFolder)
	end
end

local function buildStaircases(tanggaFolder: Folder, rootCF: CFrame)
	for f = 1, 2 do
		local yStart = (f - 1) * CONFIG.FloorStep
		local yEnd = f * CONFIG.FloorStep
		-- TanggaTimur LEBAR 25x36 membuka ke Timur (X=50) lurus ke Teras Terbuka & Co-Working Lounge!
		BuildingKit.BuildUStaircaseX(rootCF, 50, 75, yStart, yEnd, 131, 167, "TanggaTimur_Lt" .. f, tanggaFolder, false)
		-- TanggaBelakangBarat LEBAR 26.8x25.6 lurus di ujung Barat Koridor Belakang (X=254..280.8, Z=39.2..64.8) membuka ke Timur (X=254)!
		BuildingKit.BuildUStaircaseX(rootCF, 254.0, 280.8, yStart, yEnd, 39.2, 64.8, "TanggaBelakangBarat_Lt" .. f, tanggaFolder, false)
	end
end

local function buildBuildingTriggers(triggersFolder: Folder, rootCF: CFrame)
	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(132, 3.0, 150), Vector3.new(4, 5, 4), 0, "GB_L1_LogB102", {
		TriggerType = "Evidence",
		EvidenceId = "GB_L1_LOG_B102",
		Building = "Gedung B",
		Title = "Catatan Rapat Malam Ruang B.102",
		ActionText = "Periksa Bukti",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(145, CONFIG.BasementFloorY + 3.0, 22), Vector3.new(5, 5, 5), 0, "GB_LB_SekreHimpunan", {
		TriggerType = "Evidence",
		EvidenceId = "GB_LB_HMSI",
		Building = "Gedung B",
		Title = "Log Kunci Malam Sekretariat Himpunan",
		ActionText = "Periksa Sekretariat",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(159, 22.0, 88), Vector3.new(4, 5, 4), 0, "GB_L2_AtriumAnomaly", {
		TriggerType = "AnomalyPoint",
		EvidenceId = "GB_L2_ATRIUM_JANGGAL",
		Building = "Gedung B",
		Title = "Suara Langkah di Jembatan Atrium Lt.2 Gedung B",
		ActionText = "Selidiki Anomali",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(32, 22.0, 114), Vector3.new(5, 5, 5), 0, "GB_L2_AulaEntry", {
		TriggerType = "RoomEntry",
		EvidenceId = "GB_L2_AULA_ENTRY",
		Building = "Gedung B",
		Title = "Area Diskusi & Co-Working Lt.2 Gedung B",
		ActionText = "Periksa Ruangan",
	}, triggersFolder)

	local cctvCF = rootCF * CFrame.lookAt(Vector3.new(34, 13.5, 160), Vector3.new(150, 3.0, 88))
	local cctvPart = Instance.new("Part")
	cctvPart.Size = Vector3.new(1, 1, 1)
	cctvPart.CFrame = cctvCF
	BuildingKit.SetCommonProps(cctvPart, "GB_CCTV_Atrium", P.WallCream, Enum.Material.SmoothPlastic, triggersFolder, 1, false)
	cctvPart:SetAttribute("TriggerType", "CctvMount")
	cctvPart:SetAttribute("EvidenceId", "GB_CCTV_ATRIUM")
	cctvPart:SetAttribute("Building", "Gedung B")
	cctvPart:SetAttribute("Title", "CCTV 7 — Teras & Atrium Gedung B")
	cctvPart:SetAttribute("ActionText", "")
end

-- ============================================================================
-- API PUBLIK
-- ============================================================================
function GedungBBuilder.BuildModule1()
	local root, folders = ensureHierarchy()
	local rootCF = CONFIG.OriginCFrame
	prepareTerrainForGedungB(rootCF)

	buildBasementHimpunanAndParking(folders, rootCF)
	buildFloor1Structure(folders, rootCF)
	buildUpperFloorStructure(2, folders.Lantai2, rootCF)
	buildUpperFloorStructure(3, folders.Lantai3, rootCF)

	local cf, size = root:GetBoundingBox()
	return { model = root, boundingBox = { min = cf.Position - size * 0.5, max = cf.Position + size * 0.5, size = size } }
end

function GedungBBuilder.BuildAll()
	local root, folders = ensureHierarchy()
	local rootCF = CONFIG.OriginCFrame
	prepareTerrainForGedungB(rootCF)

	buildBasementHimpunanAndParking(folders, rootCF)
	buildFloor1Structure(folders, rootCF)
	buildUpperFloorStructure(2, folders.Lantai2, rootCF)
	buildUpperFloorStructure(3, folders.Lantai3, rootCF)

	buildFacadeRoofAndCampusLink(folders, rootCF)
	buildRoomPartitionsForFloor(1, folders.Lantai1, folders.Interior, rootCF)
	buildRoomPartitionsForFloor(2, folders.Lantai2, folders.Interior, rootCF)
	buildRoomPartitionsForFloor(3, folders.Lantai3, folders.Interior, rootCF)
	buildStaircases(folders.Tangga, rootCF)
	buildBuildingTriggers(folders.Triggers, rootCF)

	local totalParts = 0
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("BasePart") then
			totalParts += 1
		end
	end

	local cf, size = root:GetBoundingBox()
	local minB = cf.Position - size * 0.5
	local maxB = cf.Position + size * 0.5
	print(string.format("[GedungBBuilder] GedungB Penuh selesai (%d Parts). BBox Min=(%.1f, %.1f, %.1f) Max=(%.1f, %.1f, %.1f) Size=(%.1f, %.1f, %.1f)",
		totalParts, minB.X, minB.Y, minB.Z, maxB.X, maxB.Y, maxB.Z, size.X, size.Y, size.Z))

	return {
		model = root,
		partCount = totalParts,
		boundingBox = { min = minB, max = maxB, size = size },
	}
end

return GedungBBuilder
