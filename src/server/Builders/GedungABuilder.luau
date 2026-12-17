--!strict
-- GedungABuilder.luau
-- Builder modular presisi untuk Gedung A ITK (100% grid ortogonal bebas tabrakan dinding):
-- - Sejajar menghadap jalan kampus (berseberangan dengan Gedung B di turunan), skala setara Gedung E:
--   Lt.1 = 50.91, Lt.2 = 69.91, Lt.3 = 88.91, Semi-Basement LantaiBawah = 36.91 (Y_local = -14.0).
-- - Ciri utama sesuai foto referensi & denah (v5):
--   1. Gap atrium tengah LUAS (52 studs void bersih, 84 studs jarak antarkelas) + sunken hall Lt.1 & atap truss baja + skylight.
--   2. Jalan Belakang & Jalan Samping Barat rata dengan Jalan Kampus Atas (Y_local = -2.9 -> world Y = 48.01).
--   3. Zona Belakang Timur sesuai foto samping gedung a.jpg: Dual WC 3 lantai (X=185..199) + Tempat Wudhu (Z=4..14),
--      Menara Kaca Tangga Timur (X=199..216, Z=0..46), dan PINTU BELAKANG A tepat di samping tangga & blok Tosca (X=216..232, Z=18).
--   4. Parkiran Motor Bawah beratap (X=242..308, Z=-34..0, Y=-14.0) + Talud Batu Kali + Tangga naik + Plang P & Titik Kumpul.
--   5. Sayap Kelas dilengkapi kisi peneduh horizontal & tiang miring V-strut, Sayap Barat ACP Trapesium + Tangga Barat + Teras Dokumen Kaca.

local Workspace = game:GetService("Workspace")
local BuildingKit = require(script.Parent:WaitForChild("BuildingKit"))

local GedungABuilder = {}

local P = BuildingKit.Palette

local CONFIG = {
	ModelName = "GedungA",
	-- local (x, y, z) -> world (-712 + z, 50.91 + y, 424 - x)
	-- X_local = -34..308 -> world Z = 116..458 (bebas dari Pos Satpam ITK Z <= 50.8)
	-- Z_local = -34..210 -> world X = -746..-502 (bebas dari GedungITK X <= -761.9)
	OriginCFrame = CFrame.new(-712, 50.91, 424) * CFrame.Angles(0, math.pi / 2, 0),
	FloorHeight = 17.0,
	SlabThicknessLt1 = 1.5,
	SlabThicknessUpper = 2.0,
	FloorStep = 19.0,
	BasementFloorY = -14.0,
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

local function prepareTerrainForGedungA(rootCF: CFrame)
	-- Pahat bukit terrain di atas jalan & tapak bangunan (tidak menyentuh Pos Satpam atau Gedung E)
	local airMainCF = rootCF * CFrame.new(142, 38.0, 92)
	BuildingKit.PrepareSiteTerrain(airMainCF, Vector3.new(368, 94, 260), nil, nil)
	-- Pahat cekungan dalam khusus Lantai Bawah Gudang & selasarnya
	local airBasementCF = rootCF * CFrame.new(105, -9.5, 20)
	BuildingKit.PrepareSiteTerrain(airBasementCF, Vector3.new(190, 16, 64), nil, nil)
	-- Pahat cekungan dalam khusus Parkiran Motor Bawah Timur-Belakang
	local airMotorCF = rootCF * CFrame.new(274, -9.5, -18)
	BuildingKit.PrepareSiteTerrain(airMotorCF, Vector3.new(84, 18, 48), nil, nil)
end

-- ============================================================================
-- MODUL 1: LANTAI BAWAH (GUDANG), PARKIRAN MOTOR BAWAH & JALAN KELILING (Y = -2.9)
-- ============================================================================
local function buildBackRoadAndBasement(folders: { [string]: Folder }, rootCF: CFrame)
	local ff = folders.Fasad
	local sb = Instance.new("Model")
	sb.Name = "Struktur_LantaiBawah_Gudang"
	sb.Parent = folders.LantaiBawah

	local yRoadTop = -2.9 -- world Y = 48.01 (rata 100% dengan Jalan Kampus Atas)
	local yRoadBot = -3.7
	local yRearLotTop = -1.8

	-- A. Jalan Belakang & Samping Barat Gedung A (aspal datar terhubung mulus ke Jalan Kampus Atas)
	BuildingKit.MakeBoxLocal(rootCF, -34, 240, yRoadBot, yRoadTop, -34, -8, "JalanBelakang_Aspal", P.AcpCharcoal, Enum.Material.Asphalt, ff)
	BuildingKit.MakeBoxLocal(rootCF, -34, -4, yRoadBot, yRoadTop, -8, 238, "JalanBarat_PenghubungAspal", P.AcpCharcoal, Enum.Material.Asphalt, ff)
	-- Pelataran Jalan Depan Gedung A (tepi Selatan gedung ke Jalan Kampus Atas) + Selokan grill hitam
	BuildingKit.MakeBoxLocal(rootCF, -4, 308, yRoadBot, yRoadTop, 198, 210, "Pelataran_DepanGedungA", P.ConcretePlinth, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, -4, 308, yRoadTop - 0.04, yRoadTop + 0.04, 209.2, 210.0, "SelokanDepan_A", P.BlackMetal, Enum.Material.Metal, ff, 0, false)
	-- Akses Barat menuju tangga Gudang & Trotoar Belakang
	BuildingKit.MakeBoxLocal(rootCF, -4, 14, yRoadBot, yRoadTop, -8, 74, "TrotoarBarat_A", P.ConcretePlinth, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 185, 240, -2.5, yRearLotTop, -8, 18, "Pelataran_ParkirBelakangA", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 232, 308, -2.5, yRearLotTop, 0, 46, "Pelataran_ParkirAtasTimurA", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.BuildStraightStaircase(rootCF, 185, 191, yRoadTop, yRearLotTop, -8, 6, true, true, 3, "StepNaik_ParkirBelakangA", sb)

	for ax = -20, 224, 24 do
		BuildingKit.MakeBoxLocal(rootCF, ax, ax + 10, yRoadTop, yRoadTop + 0.06, -21.3, -20.7, "MarkaBelakang_" .. ax, P.WallCream, Enum.Material.SmoothPlastic, ff, 0, false)
	end
	for lz = 12, 220, 24 do
		BuildingKit.MakeBoxLocal(rootCF, -19.3, -18.7, yRoadTop, yRoadTop + 0.06, lz, lz + 10, "MarkaBarat_" .. lz, P.WallCream, Enum.Material.SmoothPlastic, ff, 0, false)
	end
	-- Portal palang pos kecil di jalan belakang + Monumen batu kali ITK di sudut Barat-Selatan (Halaman samping.png)
	BuildingKit.MakeBoxLocal(rootCF, -4, -2.5, yRoadTop, yRoadTop + 5.3, -24, -22.5, "TiangPortalBelakang", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, -3.5, -2.8, yRoadTop + 4.0, yRoadTop + 4.6, -22.5, -8.0, "PalangPortalBelakang", Color3.fromRGB(220, 178, 38), Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 8, 96, yRoadTop, 1.6, 182, 185, "TaludMonumen_ITK", Color3.fromRGB(98, 94, 86), Enum.Material.Cobblestone, ff)
	BuildingKit.AddFacadeSign(rootCF, Vector3.new(52, -0.3, 185.3), Vector3.new(76, 3.6, 0.4), 0, "INSTITUT TEKNOLOGI KALIMANTAN", "GEDUNG A — BALIKPAPAN", Color3.fromRGB(88, 86, 80), P.WallCream, ff)
	BuildingKit.AddRoadBollards(rootCF, 36, 180, -7.6, yRoadTop, 16, "BollardBelakangA", ff)

	-- B. Semi-Basement LantaiBawah (4 ruang gudang di X = 34..184, Z = 6..46, Y = -14.0)
	local yFloor = CONFIG.BasementFloorY
	local yBot = yFloor - 1.5
	local yCeil = -1.6

	-- Selasar Gudang Terbuka Z = -6..6 (12 studs lebar depan pintu gudang, tidak tertutup tangga!)
	BuildingKit.MakeBoxLocal(rootCF, 32, 185, yBot, yFloor, -6, 46, "Pelat_GudangDanSelasarA", P.ConcretePlinth, Enum.Material.Concrete, sb)
	BuildingKit.MakeBoxLocal(rootCF, 32, 185, yFloor, yRoadTop, -8, -6, "TaludSelasarGudang_U", P.ConcretePlinth, Enum.Material.Concrete, sb)
	BuildingKit.BuildRailingLine(rootCF, 14, -7.6, 184, -7.6, yRoadTop, 3.2, "RailJalanBelakang_AtasGudang", folders.Tangga)

	BuildingKit.MakeBoxLocal(rootCF, 34, 185, yFloor, yCeil, 44.6, 46.0, "DindingAtrium_GudangA", P.ConcreteCol, Enum.Material.Concrete, sb)
	BuildingKit.MakeBoxLocal(rootCF, 183.6, 185.0, yFloor, yCeil, -6, 46, "DindingTimur_GudangA", P.ConcreteCol, Enum.Material.Concrete, sb)
	BuildingKit.MakeBoxLocal(rootCF, 33.4, 34.4, yFloor, yCeil, 6, 46, "DindingBarat_GudangA", P.ConcreteCol, Enum.Material.Concrete, sb)

	local rooms = {
		{ x1 = 34, x2 = 72, label = "GUDANG BARANG A1" },
		{ x1 = 72, x2 = 110, label = "GUDANG ARSIP A2" },
		{ x1 = 110, x2 = 147, label = "R. SARPRAS & ALAT" },
		{ x1 = 147, x2 = 184, label = "R. PANEL & TRAFO" },
	}
	for i, rm in ipairs(rooms) do
		if i > 1 then
			BuildingKit.MakeBoxLocal(rootCF, rm.x1 - 0.5, rm.x1 + 0.5, yFloor, yCeil, 6, 44.6, "SekatGudang_" .. i, P.WallInterior, Enum.Material.Concrete, sb)
		end
		local doorC = rm.x1 + 8.0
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
				{ a1 = rm.x1 + 13.5, a2 = rm.x2 - 4.0, y1 = 3.2, y2 = 9.4, kind = "Window", style = "Exterior" },
			},
			P.WallCream,
			Enum.Material.Concrete,
			sb,
			"WallGudang_" .. i
		)
		BuildingKit.AddRoomSign(rootCF, Vector3.new(doorC, yFloor + 9.8, 4.4), 0, rm.label, folders.Interior)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new((rm.x1 + rm.x2) * 0.5, yCeil - 0.3, 24), 0.85, 24, Color3.fromRGB(235, 215, 175), folders.Interior)
		BuildingKit.MakeBoxLocal(rootCF, rm.x1 + 10, rm.x1 + 14, yFloor, yFloor + 6.5, 16, 36, "RakGudang_" .. i, P.WoodDark, Enum.Material.Metal, folders.Interior)
	end

	-- Tangga Beton Gudang A bebas hambatan: turun dari X=14 (yRoadTop=-2.9) ke Timur X=34 (yFloor=-14.0), mendarat langsung ke Selasar_GudangA!
	BuildingKit.MakeBoxLocal(rootCF, 12, 34, yBot, yFloor, -6, 6, "Alas_TanggaGudangA", P.ConcretePlinth, Enum.Material.Concrete, sb)
	BuildingKit.BuildStraightStaircase(rootCF, 14, 34, yRoadTop, yFloor, -6, 6, true, false, 12, "Tangga_TurunGudangA", folders.Tangga)
	BuildingKit.BuildRailingLine(rootCF, 14, 5.8, 34, 5.8, yFloor + 2.5, 3.2, "RailTanggaGudangS", folders.Tangga)

	-- C. Parkiran Motor Bawah Timur-Belakang (Parkiran bawah.jpg: X=242..308, Z=-34..0, Y=-14.0)
	BuildingKit.MakeBoxLocal(rootCF, 242, 308, yBot, yFloor, -34, 0, "Lantai_ParkiranMotorBawahA", Color3.fromRGB(64, 67, 72), Enum.Material.Concrete, sb)
	BuildingKit.MakeBoxLocal(rootCF, 240, 242, yFloor, yRearLotTop, -34, 0, "TaludMotor_Barat", Color3.fromRGB(98, 94, 86), Enum.Material.Cobblestone, sb)
	BuildingKit.MakeBoxLocal(rootCF, 242, 308, yFloor, yRearLotTop, -2, 0, "TaludMotor_Selatan", Color3.fromRGB(98, 94, 86), Enum.Material.Cobblestone, sb)
	BuildingKit.MakeBoxLocal(rootCF, 254, 308, yRearLotTop, yRearLotTop + 3.0, -2.2, -1.0, "ParapetAtas_MotorBawah", P.WallCream, Enum.Material.Concrete, ff)
	for mx = 258, 302, 11 do
		BuildingKit.MakeBoxLocal(rootCF, mx - 0.25, mx + 0.25, yFloor, yFloor + 0.08, -30, -6, "MarkaMotor_" .. mx, P.WallCream, Enum.Material.SmoothPlastic, sb, 0, false)
	end
	-- Kanopi atap pelindung Parkiran Motor Bawah
	BuildingKit.AddColumnGrid(rootCF, { 260, 282, 304 }, { -28, -6 }, yFloor, -5.5, 0.8, Color3.fromRGB(48, 98, 168), Enum.Material.Metal, sb, "TiangParkirMotorA")
	BuildingKit.MakeBoxLocal(rootCF, 256, 308, -5.5, -4.8, -32, -2, "Atap_ParkiranMotorBawahA", P.RoofMetal, Enum.Material.Metal, sb)
	BuildingKit.AddCeilingLight(rootCF, Vector3.new(282, -5.7, -16), 0.9, 30, Color3.fromRGB(240, 232, 200), sb)
	-- Tangga Beton Naik dari Parkiran Motor Bawah (Y=-14.0) ke Pelataran Atas Belakang (Y=-1.8) di X=242..254, Z=-12..0
	BuildingKit.BuildStraightStaircase(rootCF, 242, 254, yFloor, yRearLotTop, -12, 0, false, true, 12, "Tangga_ParkiranMotorBawahA", folders.Tangga)
	BuildingKit.BuildRailingLine(rootCF, 242.3, -12, 242.3, 0, yFloor + 2.0, 3.0, "RailMotorNaik_B", folders.Tangga)
	BuildingKit.BuildRailingLine(rootCF, 253.7, -12, 253.7, 0, yFloor + 2.0, 3.0, "RailMotorNaik_T", folders.Tangga)
	BuildingKit.BuildRailingLine(rootCF, 242, -33.6, 307.6, -33.6, yFloor, 3.2, "RailBiruParkirU", sb)
	BuildingKit.BuildRailingLine(rootCF, 307.6, -33.6, 307.6, -2, yFloor, 3.2, "RailBiruParkirT", sb)
	-- Plang biru P & plang hijau Titik Kumpul (MP) di tangga parkiran bawah
	BuildingKit.MakeBoxLocal(rootCF, 255, 255.4, yFloor, yFloor + 8.0, -4.4, -4.0, "TiangSignP_Bawah", P.BlackMetal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 253.8, 256.6, yFloor + 6.0, yFloor + 8.8, -4.6, -4.2, "SignParkirBiru_P", Color3.fromRGB(32, 92, 178), Enum.Material.SmoothPlastic, ff)
	BuildingKit.MakeBoxLocal(rootCF, 238, 238.4, yRearLotTop, yRearLotTop + 6.5, -2.0, -1.6, "TiangSignMP_Belakang", P.BlackMetal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 236.8, 239.6, yRearLotTop + 4.5, yRearLotTop + 7.2, -2.2, -1.8, "SignMusterPoint_MP", Color3.fromRGB(28, 138, 68), Enum.Material.SmoothPlastic, ff)
end

local function buildFloor1Structure(folders: { [string]: Folder }, rootCF: CFrame)
	local s1 = Instance.new("Model")
	s1.Name = "Struktur_Lt1"
	s1.Parent = folders.Lantai1

	local ySlabBot = -CONFIG.SlabThicknessLt1
	local ySlabTop = 0.0
	local yPlinthBot = -3.0

	-- Plinth keliling Lt.1
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, yPlinthBot, ySlabBot, 6, 174, "Plinth_Utama", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 6, 34, yPlinthBot, ySlabBot, 38, 174, "Plinth_Barat", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 199, 232, yPlinthBot, ySlabBot, 18, 174, "Plinth_Lobby", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 199, 216, yPlinthBot, ySlabBot, 0, 18, "Plinth_MenaraKaca", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 194, 244, yPlinthBot, ySlabBot, 174, 198, "Plinth_TerasLobbyMaju", P.ConcretePlinth, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 232, 308, yPlinthBot, ySlabBot, 46, 174, "Plinth_BlokTimur", P.ConcretePlinth, Enum.Material.Concrete, s1)

	-- Pelat Lantai 1 Ortogonal Penuh (Atrium Tengah diturunkan -1.2 stud -> Tempat Ngumpul & Kantin Luas!)
	BuildingKit.MakeBoxLocal(rootCF, 34, 184, ySlabBot, ySlabTop, 6, 46, "Pelat_SayapUtara_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, ySlabBot, ySlabTop, 46, 62, "Pelat_KoridorUtara_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 184, 199, ySlabBot, ySlabTop, 14, 46, "Pelat_WCU_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 6, 34, ySlabBot, ySlabTop, 38, 170, "Pelat_SayapBarat_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, ySlabBot, ySlabTop, 114, 130, "Pelat_KoridorSelatan_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, ySlabBot, ySlabTop, 130, 170, "Pelat_SayapSelatan_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 6, 194, ySlabBot, ySlabTop, 170, 176, "Pelat_TerasSelatan_Lt1", P.SlabTrim, Enum.Material.SmoothPlastic, s1)

	-- Ceruk Tempat Wudhu Lt.1 tepat di samping kiri Menara Tangga Kaca (samping tangga lantai 1.jpg)
	BuildingKit.MakeBoxLocal(rootCF, 185, 199, -1.8, -0.3, 4, 14, "Pelat_TempatWudhu_Lt1", P.SlabTrim, Enum.Material.Concrete, s1)
	BuildingKit.BuildStraightStaircase(rootCF, 186, 198, -1.8, -0.3, 2, 4, false, true, 2, "Step_TempatWudhu", s1)

	-- Hall Tengah Luas Sunken Plaza (Z = 64..112, Y = -1.2) + 2 anak tangga sepanjang sisi utara & selatan
	BuildingKit.MakeBoxLocal(rootCF, 40, 199, -2.5, -1.2, 64, 112, "Pelat_PlazaNgumpul_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 34, 40, ySlabBot, ySlabTop, 62, 114, "Pelat_LandingBarat_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 40, 199, -2.0, -0.6, 62, 64, "StepAtrium_Utara", P.SlabTrim, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 40, 199, -2.0, -0.6, 112, 114, "StepAtrium_Selatan", P.SlabTrim, Enum.Material.Concrete, s1)
	BuildingKit.MakeBoxLocal(rootCF, 44, 192, -1.2, -1.12, 70, 72, "GarisUbin_U", P.AcpCharcoal, Enum.Material.SmoothPlastic, s1, 0, false)
	BuildingKit.MakeBoxLocal(rootCF, 44, 192, -1.2, -1.12, 104, 106, "GarisUbin_S", P.AcpCharcoal, Enum.Material.SmoothPlastic, s1, 0, false)

	-- Lobby Foyer + Menara Kaca Belakang (X=199..216, Z=0..46) + Portal Pintu Belakang A (X=216..232, Z=18..46)
	BuildingKit.MakeBoxLocal(rootCF, 199, 216, ySlabBot, ySlabTop, 0, 46, "Pelat_MenaraTanggaTimur_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 216, 232, ySlabBot, ySlabTop, 18, 46, "Pelat_PintuBelakang_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 199, 232, ySlabBot, ySlabTop, 46, 170, "Pelat_LobbyFoyer_Lt1", P.Slab, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 194, 244, ySlabBot, ySlabTop, 170, 198, "Pelat_TerasLobbyMaju_Lt1", P.SlabTrim, Enum.Material.SmoothPlastic, s1)
	BuildingKit.MakeBoxLocal(rootCF, 232, 308, ySlabBot, ySlabTop, 46, 174, "Pelat_TerasDokumen_Lt1", P.SlabTrim, Enum.Material.SmoothPlastic, s1)

	-- Tangga Pintu Belakang A (X=216..232, Z=11..18, Y=-1.8 -> 0.0), Tangga Samping Barat & Tangga Teras Lobby Depan (Y=-2.9 -> 0.0)
	BuildingKit.BuildStraightStaircase(rootCF, 216, 232, -1.8, 0.0, 11, 18, false, true, 4, "Tangga_PintuBelakangA", s1)
	BuildingKit.BuildStraightStaircase(rootCF, -4, 6, -2.9, 0.0, 74, 104, true, true, 5, "Tangga_SampingBaratA", s1)
	BuildingKit.BuildStraightStaircase(rootCF, 196, 242, -2.9, 0.0, 198, 206, false, false, 5, "Tangga_TerasLobbyDepan", s1)
	BuildingKit.BuildStraightStaircase(rootCF, 244, 250, -2.9, 0.0, 174, 198, true, false, 5, "Tangga_TerasLobbyTimur", s1)
	local rampCF = rootCF * CFrame.new(184, -1.45, 186) * CFrame.Angles(0, 0, math.rad(8.3))
	local ramp = Instance.new("Part")
	ramp.Size = Vector3.new(20.0, 1.0, 7.0)
	ramp.CFrame = rampCF
	BuildingKit.SetCommonProps(ramp, "Ramp_DisabilitasLobby", P.SlabTrim, Enum.Material.Concrete, s1)
	BuildingKit.BuildRailingLine(rootCF, 174, 182.6, 194, 182.6, 0, 3.0, "RailRampU", s1)
	BuildingKit.BuildRailingLine(rootCF, 174, 189.4, 194, 189.4, 0, 3.0, "RailRampS", s1)

	-- Grid Kolom & Balok Lantai 1 (bebas kolom di mulut TanggaBarat X=34 Z=38..64, TanggaTengah Z=130..168, MenaraTimur X=199..216 Z=36..46, & PintuBelakang X=216..232 Z=18)
	local yBeamBot = CONFIG.FloorHeight
	local yBeamTop = CONFIG.FloorStep
	BuildingKit.AddColumnGrid(rootCF, { 34, 66, 98, 134, 168, 199 }, { 114, 130, 170 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColS_Lt1")
	BuildingKit.AddColumnGrid(rootCF, { 72, 110, 147, 184, 199 }, { 6, 46, 62 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColU_Lt1")
	BuildingKit.AddColumnGrid(rootCF, { 34 }, { 6, 38 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColUW_Lt1")
	BuildingKit.AddColumnGrid(rootCF, { 216, 232 }, { 18, 46, 62, 114, 170 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColL_Lt1")
	BuildingKit.AddColumnGrid(rootCF, { 199 }, { 18 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColL_WC18")
	BuildingKit.AddColumnGrid(rootCF, { 199, 214, 229, 242 }, { 195 }, 0, 14.8, 2.4, P.WallCream, Enum.Material.Concrete, s1, "PilarTerasLobby")
	BuildingKit.AddColumnGrid(rootCF, { 246, 276, 305 }, { 48, 108, 170 }, 0, yBeamBot, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "ColT_Lt1")

	BuildingKit.AddBeamGrid(rootCF, { 34, 199 }, { 114, 130, 170 }, yBeamBot, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "BeamS_Lt1")
	BuildingKit.AddBeamGrid(rootCF, { 34, 199 }, { 6, 46, 62 }, yBeamBot, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "BeamU_Lt1")
	BuildingKit.AddBeamGrid(rootCF, { 232, 308 }, { 48, 108, 170 }, yBeamBot, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, s1, "BeamT_Lt1")
end

local function buildUpperFloorStructure(floorNum: number, folder: Folder, rootCF: CFrame)
	local sm = Instance.new("Model")
	sm.Name = "Struktur_Lt" .. floorNum
	sm.Parent = folder

	local yFloorTop = (floorNum - 1) * CONFIG.FloorStep
	local ySlabBot = yFloorTop - CONFIG.SlabThicknessUpper
	local yColTop = yFloorTop + CONFIG.FloorHeight
	local yBeamTop = yFloorTop + CONFIG.FloorStep

	-- Sayap Selatan & Koridor Selatan (lubang TanggaTengah X=168..199, Z=130..168 terbuka!)
	BuildingKit.MakeBoxLocal(rootCF, 6, 168, ySlabBot, yFloorTop, 130, 170, "Pelat_SayapSelatan_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 168, 199, ySlabBot, yFloorTop, 168, 170, "Pelat_BibirTanggaTengah_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 6, 199, ySlabBot, yFloorTop, 114, 130, "Pelat_KoridorSelatan_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, ySlabBot, yFloorTop, 170, 176, "Pelat_BalkonDepan_Lt" .. floorNum, P.SlabTrim, Enum.Material.SmoothPlastic, sm)

	-- Sayap Utara & Koridor Utara (lubang TanggaBarat X=6..34, Z=38..64 terbuka, landing penuh di X=34..40!)
	BuildingKit.MakeBoxLocal(rootCF, 34, 184, ySlabBot, yFloorTop, 6, 46, "Pelat_SayapUtara_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, ySlabBot, yFloorTop, 46, 62, "Pelat_KoridorUtara_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 34, 40, ySlabBot, yFloorTop, 62, 66, "Pelat_LandingTanggaBarat_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 34, 184, ySlabBot, yFloorTop, 0, 6, "Pelat_BalkonBelakang_Lt" .. floorNum, P.SlabTrim, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 184, 199, ySlabBot, yFloorTop, 14, 46, "Pelat_WCU_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)

	-- Selasar Courtyard Barat terbuka (X=14..40, Z=64..114) & Jembatan Tengah Atrium (X=108..122, Z=62..114)
	BuildingKit.MakeBoxLocal(rootCF, 14, 40, ySlabBot, yFloorTop, 64, 114, "Pelat_CourtyardBarat_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 108, 122, ySlabBot, yFloorTop, 62, 114, "Pelat_JembatanTengah_Lt" .. floorNum, P.SlabTrim, Enum.Material.SmoothPlastic, sm)

	-- Lobby Foyer + Landing Menara Tangga Timur (Z=36..46, lubang tangga Z=0..36 terbuka) + Galeri Kisi Belakang (X=216..232, Z=18..46)
	BuildingKit.MakeBoxLocal(rootCF, 199, 216, ySlabBot, yFloorTop, 36, 46, "Pelat_BordesMenaraTimur_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 216, 232, ySlabBot, yFloorTop, 18, 46, "Pelat_GaleriKisiBelakang_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 199, 232, ySlabBot, yFloorTop, 46, 180, "Pelat_LobbyFoyer_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)
	BuildingKit.MakeBoxLocal(rootCF, 232, 308, ySlabBot, yFloorTop, 46, 172, "Pelat_BlokTimur_Lt" .. floorNum, P.Slab, Enum.Material.SmoothPlastic, sm)

	-- Railing Stainless + Curb Beton Putih Keliling 2 Void Atrium
	BuildingKit.BuildRailingLine(rootCF, 40, 62, 108, 62, yFloorTop, 3.6, "RailV1U_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 40, 114, 108, 114, yFloorTop, 3.6, "RailV1S_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 40, 64, 40, 114, yFloorTop, 3.6, "RailV1B_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 108, 62, 108, 114, yFloorTop, 3.6, "RailV1T_Lt" .. floorNum, sm)

	BuildingKit.BuildRailingLine(rootCF, 122, 62, 199, 62, yFloorTop, 3.6, "RailV2U_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 122, 114, 199, 114, yFloorTop, 3.6, "RailV2S_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 122, 62, 122, 114, yFloorTop, 3.6, "RailV2B_Lt" .. floorNum, sm)

	-- Pilar Hidran Tengah Lobby menghadap Atrium (X=199, Z=82..94) + Box Hidran Merah + 3 Tempat Sampah + Railing Kanan-Kiri
	BuildingKit.BuildRailingLine(rootCF, 199.2, 62, 199.2, 82, yFloorTop, 3.6, "RailLobbyAtriumU_Lt" .. floorNum, sm)
	BuildingKit.BuildRailingLine(rootCF, 199.2, 94, 199.2, 114, yFloorTop, 3.6, "RailLobbyAtriumS_Lt" .. floorNum, sm)
	BuildingKit.MakeBoxLocal(rootCF, 197.6, 200.2, yFloorTop, yColTop, 82, 94, "PilarACP_LobbyHidran_Lt" .. floorNum, P.AcpCharcoal, Enum.Material.Metal, sm)
	BuildingKit.MakeBoxLocal(rootCF, 200.2, 201.4, yFloorTop + 0.4, yFloorTop + 5.0, 84.5, 89.0, "BoxHidran_Lt" .. floorNum, Color3.fromRGB(190, 32, 32), Enum.Material.Metal, sm)
	BuildingKit.MakeBoxLocal(rootCF, 200.2, 200.7, yFloorTop + 5.0, yColTop, 83.2, 83.8, "PipaHidran_Lt" .. floorNum, Color3.fromRGB(185, 28, 28), Enum.Material.Metal, sm)
	local binColors = { Color3.fromRGB(36, 128, 62), Color3.fromRGB(218, 178, 36), Color3.fromRGB(72, 78, 84) }
	for bi, col in ipairs(binColors) do
		local bz = 89.6 + (bi - 1) * 2.0
		BuildingKit.MakeBoxLocal(rootCF, 200.3, 201.9, yFloorTop, yFloorTop + 2.9, bz, bz + 1.6, "TempatSampah_" .. bi .. "_Lt" .. floorNum, col, Enum.Material.SmoothPlastic, sm)
	end

	-- Kolom Lantai Atas (persis satu grid dengan Lt.1, bebas kolom di depan tangga)
	BuildingKit.AddColumnGrid(rootCF, { 34, 66, 98, 134, 168, 199 }, { 114, 130, 170 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColS_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 72, 110, 147, 184, 199 }, { 6, 46, 62 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColU_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 34 }, { 6, 38 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColUW_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 216, 232 }, { 18, 46, 62, 114, 170 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColL_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 199 }, { 18 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColL_WC18_Lt" .. floorNum)
	BuildingKit.AddColumnGrid(rootCF, { 232, 270, 306 }, { 46, 108, 170 }, yFloorTop, yColTop, CONFIG.ColumnWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "ColT_Lt" .. floorNum)

	if floorNum == 2 then
		BuildingKit.AddBeamGrid(rootCF, { 34, 199 }, { 114, 130, 170 }, yColTop, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "BeamS_Lt2")
		BuildingKit.AddBeamGrid(rootCF, { 34, 199 }, { 6, 46, 62 }, yColTop, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "BeamU_Lt2")
		BuildingKit.AddBeamGrid(rootCF, { 232, 308 }, { 46, 108, 170 }, yColTop, yBeamTop, CONFIG.ColumnWidth, CONFIG.BeamWidth, P.ConcreteCol, Enum.Material.Concrete, sm, "BeamT_Lt2")
	end
end

-- ============================================================================
-- MODUL 2: FASAD LUAR, ATAP TRUSS, LOUVER & STRUTS, MENARA KACA & PINTU BELAKANG A
-- ============================================================================
local function buildFacadeAndRoof(folders: { [string]: Folder }, rootCF: CFrame)
	local ff = folders.Fasad
	local yRoof = 3 * CONFIG.FloorStep -- 57.0

	-- 1. Kanopi Teras Lobby Maju Lt.1 (X=192..244, Z=170..198, Y=14.8..16.8) + Downlight
	BuildingKit.MakeBoxLocal(rootCF, 192, 244, 14.8, 16.8, 170, 198, "Kanopi_TerasLobbyMaju", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 192, 244, 14.8, 17.0, 197.4, 198.6, "LisKanopiLobby_Depan", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 191.4, 192.6, 14.8, 17.0, 170, 198, "LisKanopiLobby_Barat", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 243.4, 244.6, 14.8, 17.0, 170, 198, "LisKanopiLobby_Timur", P.AcpCharcoal, Enum.Material.Metal, ff)
	for lx = 200, 236, 12 do
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(lx, 14.5, 190), 1.4, 34, Color3.fromRGB(255, 244, 214), ff)
	end

	-- Kanopi Selatan panjang & Atap Sayap Selatan (Z = 114..182) + Kisi peneduh & Strut miring
	BuildingKit.MakeBoxLocal(rootCF, 32, 192, 13.8, 14.6, 170, 180, "Kanopi_SelatanLt1", P.SlabTrim, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 6, 199, yRoof, yRoof + 2.2, 114, 182, "Atap_SayapSelatan", P.RoofMetal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 6, 199, yRoof - 0.5, yRoof + 2.6, 181.2, 183.0, "LisAtap_SayapSelatan", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.AddExteriorWingLouversAndStruts(rootCF, 34, 194, 170.0, 182.0, yRoof, 32, "FasadSelatan", ff)

	-- Atap Sayap Utara (Z = -4..62) + Kisi peneduh & Strut miring
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, yRoof, yRoof + 2.2, -4, 62, "Atap_SayapUtara", P.RoofMetal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 34, 199, yRoof - 0.5, yRoof + 2.6, -5.0, -3.2, "LisAtap_SayapUtara", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.AddExteriorWingLouversAndStruts(rootCF, 34, 184, 6.0, -4.0, yRoof, 30, "FasadUtara", ff)

	-- Rangka Atap Baja Putih & Skylight Atrium Tengah (gap 52 studs terang)
	BuildingKit.BuildAtriumTrussRoof(rootCF, 34, 199, 60, 116, yRoof, 5.5, 20, ff)

	-- 2. Fasad Lantai 1-3 Sayap Selatan (Z = 170) & Sayap Utara Belakang (Z = 6) dengan Jendela Grid Charcoal Penuh
	for f = 1, 3 do
		local yBot = (f - 1) * CONFIG.FloorStep
		local yTop = yBot + CONFIG.FloorHeight
		local winsS: { BuildingKit.WallOpening } = {}
		local winsU: { BuildingKit.WallOpening } = {}
		for wx = 38, 172, 22 do
			table.insert(winsS, { a1 = wx, a2 = wx + 16, y1 = 3.2, y2 = 12.6, kind = "Window", style = "Exterior" })
		end
		for wx = 38, 166, 22 do
			table.insert(winsU, { a1 = wx, a2 = wx + 16, y1 = 3.2, y2 = 12.6, kind = "Window", style = "Exterior" })
		end

		BuildingKit.BuildWallWithOpeningsX(rootCF, 8, 199, yBot, yTop, 170.0, CONFIG.ExtWallT, winsS, P.WallCream, Enum.Material.Concrete, ff, "FasadSelatan_Lt" .. f)
		BuildingKit.BuildWallWithOpeningsX(rootCF, 34, 184, yBot, yTop, 6.0, CONFIG.ExtWallT, winsU, P.WallCream, Enum.Material.Concrete, ff, "FasadBelakang_Lt" .. f)

		if f >= 2 then
			BuildingKit.MakeBoxLocal(rootCF, 34, 194, yBot, yBot + 3.4, 175.2, 176.0, "ParapetBalkonS_Lt" .. f, P.SlabTrim, Enum.Material.SmoothPlastic, ff, 0.25)
			BuildingKit.MakeBoxLocal(rootCF, 34, 184, yBot, yBot + 3.4, 0.2, 1.0, "ParapetBalkonBelakang_Lt" .. f, P.WallCream, Enum.Material.Concrete, ff)
		end
	end

	-- 3. Curtain Wall Kaca Gelap Foyer Lobby Depan (Lt.2 & Lt.3 SAJA, X = 199..232, Z = 170..182; Lt.1 tetap TERBUKA!)
	BuildingKit.MakeBoxLocal(rootCF, 199, 232, 16.8, yRoof + 1.5, 181.2, 182.0, "CurtainWall_FoyerDepan", P.GlassDark, Enum.Material.Glass, ff, 0.36)
	BuildingKit.MakeBoxLocal(rootCF, 198.8, 199.6, 16.8, yRoof + 1.5, 170, 182, "CurtainWall_FoyerBarat", P.GlassDark, Enum.Material.Glass, ff, 0.36)
	for mx = 201, 230, 6 do
		BuildingKit.MakeBoxLocal(rootCF, mx - 0.18, mx + 0.18, 16.8, yRoof + 1.6, 181.7, 182.3, "MullionFoyerV_" .. mx, P.AcpCharcoal, Enum.Material.Metal, ff)
	end
	for my = 20, 56, 6 do
		BuildingKit.MakeBoxLocal(rootCF, 199, 232, my - 0.18, my + 0.18, 181.7, 182.3, "MullionFoyerH_" .. my, P.AcpCharcoal, Enum.Material.Metal, ff)
	end
	BuildingKit.MakeBoxLocal(rootCF, 198, 234, yRoof + 1.5, yRoof + 3.5, 46, 184, "Atap_Foyer", P.RoofDark, Enum.Material.Metal, ff)

	-- 4. ZONA BELAKANG TIMUR SESUAI FOTO samping gedung a.jpg:
	-- (A) Dual WC 3 lantai (X=185..199, Z=14..46) + ceruk Wudhu Lt.1 (X=185..199, Z=4..14)
	BuildingKit.MakeBoxLocal(rootCF, 184.5, 185.3, 0, 4.5, 4, 14, "DindingWudhu_Barat", P.WallCream, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 186, 198, -0.3, -0.18, 5.2, 12.0, "KesetKaret_Wudhu", P.BlackMetal, Enum.Material.Fabric, folders.Interior)
	BuildingKit.MakeBoxLocal(rootCF, 186, 198, 1.8, 2.0, 13.0, 13.4, "PipaKran_Wudhu", P.Stainless, Enum.Material.Metal, folders.Interior)
	for kx = 188, 196, 2.6 do
		BuildingKit.MakeBoxLocal(rootCF, kx - 0.12, kx + 0.12, 1.5, 1.8, 12.6, 13.1, "KranWudhu_" .. kx, P.Stainless, Enum.Material.Metal, folders.Interior)
	end
	for wf = 1, 3 do
		local wy = (wf - 1) * CONFIG.FloorStep
		BuildingKit.BuildWallWithOpeningsX(
			rootCF,
			185,
			199,
			wy,
			wy + CONFIG.FloorHeight,
			14.0,
			CONFIG.ExtWallT,
			{ { a1 = 187.5, a2 = 196.5, y1 = 10.5, y2 = 13.5, kind = "Window", style = "Exterior" } },
			P.WallCream,
			Enum.Material.Concrete,
			ff,
			"FasadWCTimur_Lt" .. wf
		)
	end
	BuildingKit.MakeBoxLocal(rootCF, 184, 200, yRoof + 1.5, yRoof + 3.2, 12, 48, "Atap_WCTimur", P.RoofDark, Enum.Material.Metal, ff)

	-- (B) Menara Kaca Tangga Belakang menonjol ke Utara (X=199..216, Z=0..46) + Tangki Biru di atapnya!
	BuildingKit.MakeBoxLocal(rootCF, 199, 216, 0, yRoof + 1.5, -0.2, 0.5, "KacaMenaraTimur_Utara", P.GlassDark, Enum.Material.Glass, ff, 0.35)
	BuildingKit.MakeBoxLocal(rootCF, 199.0, 199.6, 0, yRoof + 1.5, 0, 14, "KacaMenaraTimur_Barat", P.GlassDark, Enum.Material.Glass, ff, 0.35)
	BuildingKit.MakeBoxLocal(rootCF, 215.4, 216.0, 0, yRoof + 1.5, 0, 18, "KacaMenaraTimur_Timur", P.GlassDark, Enum.Material.Glass, ff, 0.35)
	BuildingKit.MakeBoxLocal(rootCF, 215.4, 216.0, 17.0, yRoof + 1.5, 18, 36, "KacaMenaraTimur_TimurAtas", P.GlassDark, Enum.Material.Glass, ff, 0.38)
	for my = 5, 56, 5 do
		BuildingKit.MakeBoxLocal(rootCF, 199, 216.2, my - 0.16, my + 0.16, -0.4, 0.6, "MullionMT_UH_" .. my, P.SlabTrim, Enum.Material.Metal, ff)
		BuildingKit.MakeBoxLocal(rootCF, 198.9, 199.7, my - 0.16, my + 0.16, 0, 14, "MullionMT_BH_" .. my, P.SlabTrim, Enum.Material.Metal, ff)
		BuildingKit.MakeBoxLocal(rootCF, 215.3, 216.1, my - 0.16, my + 0.16, 0, 18, "MullionMT_TH_" .. my, P.SlabTrim, Enum.Material.Metal, ff)
	end
	for mx = 203, 213, 4.5 do
		BuildingKit.MakeBoxLocal(rootCF, mx - 0.16, mx + 0.16, 0, yRoof + 1.5, -0.4, 0.6, "MullionMT_UV_" .. mx, P.SlabTrim, Enum.Material.Metal, ff)
	end
	BuildingKit.MakeBoxLocal(rootCF, 198, 217, yRoof + 1.5, yRoof + 3.2, -1, 48, "Atap_MenaraKacaTimur", P.RoofDark, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 203, 212, yRoof + 3.2, yRoof + 8.5, 7, 16, "TangkiBiru_MenaraTimur", Color3.fromRGB(38, 108, 178), Enum.Material.SmoothPlastic, ff)

	-- (C) PINTU BELAKANG A tepat di samping Menara Tangga Kaca & menempel dinding Tosca (X=216..232, Z=18)
	BuildingKit.MakeBoxLocal(rootCF, 215.5, 232.0, 11.8, 12.5, 10, 18.5, "Kanopi_PintuBelakangA", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 216.0, 216.5, 0, yRoof + 1.5, 17.4, 17.9, "PipaTalang_PintuBelakangA", P.WallCream, Enum.Material.Metal, ff)
	BuildingKit.AddCeilingLight(rootCF, Vector3.new(224, 11.4, 15.0), 1.1, 30, Color3.fromRGB(255, 240, 208), ff)
	BuildingKit.AddRoomSign(rootCF, Vector3.new(224, 10.6, 17.6), 0, "PINTU BELAKANG A", folders.Interior)
	for _, kf in ipairs({ 2, 3 }) do
		local ky = (kf - 1) * CONFIG.FloorStep
		BuildingKit.MakeBoxLocal(rootCF, 216, 232, ky, ky + 17.0, 17.4, 18.6, "DindingGaleriBelakang_Lt" .. kf, P.WallWarm, Enum.Material.Concrete, ff)
		for lr = 1, 7 do
			local ly = ky + 2.2 + (lr - 1) * 1.8
			BuildingKit.MakeBoxLocal(rootCF, 217.0, 231.0, ly, ly + 0.6, 16.9, 17.5, string.format("KisiPintuBelakang_%d_%d", kf, lr), P.WoodDoor, Enum.Material.Wood, ff)
		end
	end
	BuildingKit.MakeBoxLocal(rootCF, 216, 233, yRoof + 1.5, yRoof + 3.2, 16, 48, "Atap_GaleriBelakang", P.RoofDark, Enum.Material.Metal, ff)

	-- 5. Blok Timur Auditorium Tosca (309 Lt.3 & 209 Lt.2: X = 232..308, Z = 46..172; Lt.1 Teras Kaca Dokumen!)
	BuildingKit.MakeBoxLocal(rootCF, 232, 308, 17.0, 66.0, 170.6, 172.4, "FasadTosca_Depan", P.AcpTosca, Enum.Material.SmoothPlastic, ff)
	BuildingKit.MakeBoxLocal(rootCF, 306.6, 308.4, 17.0, 66.0, 46, 172, "FasadTosca_Timur", P.AcpTosca, Enum.Material.SmoothPlastic, ff)
	BuildingKit.MakeBoxLocal(rootCF, 232, 308, 17.0, 66.0, 45.6, 47.4, "DindingBelakang_Audi", P.WallCream, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 232, 276, 44.0, 66.0, 171.2, 172.8, "CladdingRibAtas_Audi", P.RoofMetal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 232, 310, 66.0, 68.4, 44, 174, "Atap_Auditorium309", P.RoofDark, Enum.Material.Metal, ff)
	-- Parapet rendah & konsol AC di teras dokumen Timur (samping gedung a(1).jpg)
	BuildingKit.MakeBoxLocal(rootCF, 246, 307, 0, 3.2, 46.2, 47.0, "ParapetTerasDokumen_U", P.SlabTrim, Enum.Material.Concrete, ff)
	BuildingKit.MakeBoxLocal(rootCF, 306.8, 307.6, 0, 3.2, 46, 170, "ParapetTerasDokumen_T", P.SlabTrim, Enum.Material.Concrete, ff)
	for _, ax in ipairs({ 256, 278 }) do
		BuildingKit.MakeBoxLocal(rootCF, ax, ax + 3.6, 11.5, 14.2, 47.2, 49.0, "OutdoorAC_Audi_" .. ax, P.WallCream, Enum.Material.Metal, ff)
	end
	BuildingKit.AddFacadeSign(rootCF, Vector3.new(219, 18.4, 198.6), Vector3.new(18, 4.2, 0.5), 180, "GEDUNG A", "INSTITUT TEKNOLOGI KALIMANTAN", P.AcpCharcoal, P.WallCream, ff)

	-- 6. Sayap Trapesium ACP Charcoal (Barat & Timur-Utara) + Menara Kaca Tangga Barat (X=6..34, Z=38..64) + Courtyard Barat
	BuildingKit.BuildFlaredWingWall(rootCF, 33.2, 1.6, -3.0, yRoof + 2.5, 38, 6, -5, "SayapBaratACP_Utara", ff)
	BuildingKit.BuildFlaredWingWall(rootCF, 184.8, 1.6, -3.0, yRoof + 2.5, 46, 6, -5, "SayapTimurACP_Utara", ff)
	BuildingKit.BuildFlaredWingWall(rootCF, 7.2, 1.8, -3.0, yRoof + 2.5, 130, 170, 181, "SayapBaratACP_Selatan", ff)

	BuildingKit.MakeBoxLocal(rootCF, 6.2, 7.0, 0, yRoof + 1.5, 38, 64, "MenaraKaca_TanggaBarat", P.GlassDark, Enum.Material.Glass, ff, 0.36)
	BuildingKit.MakeBoxLocal(rootCF, 7.0, 34.0, 0, yRoof + 1.5, 37.4, 38.4, "SisiUtara_MenaraBarat", P.AcpCharcoal, Enum.Material.Metal, ff)
	BuildingKit.MakeBoxLocal(rootCF, 7.0, 34.0, 0, yRoof + 1.5, 63.2, 64.0, "KacaSelatan_MenaraBarat", P.GlassDark, Enum.Material.Glass, ff, 0.38)
	for my = 5, 55, 5 do
		BuildingKit.MakeBoxLocal(rootCF, 5.9, 7.1, my - 0.16, my + 0.16, 38, 64, "MullionBarat_" .. my, P.WallCream, Enum.Material.Metal, ff)
	end
	BuildingKit.MakeBoxLocal(rootCF, 5.5, 35, yRoof + 1.5, yRoof + 3.2, 36, 66, "Atap_MenaraBarat", P.RoofDark, Enum.Material.Metal, ff)
	-- Bangku tunggu courtyard dekat Menara Barat
	BuildingKit.AddWaitingBench(rootCF, Vector3.new(37, 19.0, 74), false, "BangkuCourtyard_Lt2", ff)
	BuildingKit.AddWaitingBench(rootCF, Vector3.new(37, 38.0, 74), false, "BangkuCourtyard_Lt3", ff)
	for f = 2, 3 do
		local by = (f - 1) * CONFIG.FloorStep
		BuildingKit.MakeBoxLocal(rootCF, 14.0, 15.2, by, by + 3.6, 64, 130, "ParapetCourtyardBarat_Lt" .. f, P.WallCream, Enum.Material.Concrete, ff)
	end
	-- Menara Tangki Atap Barat
	for _, tx in ipairs({ 14, 26 }) do
		for _, tz in ipairs({ 46, 58 }) do
			BuildingKit.MakeBoxLocal(rootCF, tx - 0.4, tx + 0.4, yRoof + 3.2, yRoof + 13.0, tz - 0.4, tz + 0.4, "TiangTangki_" .. tx .. "_" .. tz, P.Stainless, Enum.Material.Metal, ff)
		end
	end
	BuildingKit.MakeBoxLocal(rootCF, 13, 27, yRoof + 8.5, yRoof + 13.5, 45, 59, "BoxTangkiAtap_Barat", P.RoofMetal, Enum.Material.Metal, ff)
end

-- ============================================================================
-- MODUL 3 & 4: SEKAT RUANGAN SESUAI DENAH, PERPUSTAKAAN, KACA DOKUMEN, WC GANDA, TANGGA & TRIGGERS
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

	-- 1. Sayap Selatan (Z = 130..170, Koridor Selatan Z = 114..130)
	BuildingKit.BuildDualToiletBlock(rootCF, 8, 34, yBot, yTop, 130, 170, true, "Lt" .. floorNum .. "S", m, interiorFolder)
	BuildingKit.MakeBoxLocal(rootCF, 33.5, 34.5, yBot, yTop, 130, 170, "SekatS_WCBarat_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)

	local southRooms = if floorNum == 1
		then {
			{ x1 = 34, x2 = 66, name = "104", isLib = false },
			{ x1 = 66, x2 = 98, name = "PERPUSTAKAAN PUSAT", isLib = true },
			{ x1 = 98, x2 = 134, name = "LAB BAHASA", isLib = false },
			{ x1 = 134, x2 = 168, name = "101 / R. SERVER", isLib = false },
		}
		else {
			{ x1 = 34, x2 = 66, name = floorNum .. "04", isLib = false },
			{ x1 = 66, x2 = 98, name = floorNum .. "03", isLib = false },
			{ x1 = 98, x2 = 134, name = floorNum .. "02", isLib = false },
			{ x1 = 134, x2 = 168, name = floorNum .. "01", isLib = false },
		}

	for idx, rm in ipairs(southRooms) do
		if idx > 1 then
			BuildingKit.MakeBoxLocal(rootCF, rm.x1 - 0.5, rm.x1 + 0.5, yBot, yTop, 130, 170, "SekatS_" .. floorNum .. "_" .. idx, P.WallInterior, Enum.Material.Concrete, m)
		end
		local doorCenter = (rm.x1 + rm.x2) * 0.5
		local wallCol = if rm.isLib then Color3.fromRGB(224, 138, 68) else P.WallInterior
		BuildingKit.BuildWallWithOpeningsX(
			rootCF,
			rm.x1,
			rm.x2,
			yBot,
			yTop,
			130.0,
			CONFIG.IntWallT,
			{
				{ a1 = rm.x1 + 2.5, a2 = doorCenter - 3.6, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
				{ a1 = doorCenter - 2.3, a2 = doorCenter + 2.3, y1 = 0, y2 = 8.8, kind = "Door", openPositive = true },
				{ a1 = doorCenter + 3.6, a2 = rm.x2 - 2.5, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
			},
			wallCol,
			Enum.Material.Concrete,
			m,
			"KoridorWallS_" .. floorNum .. "_" .. idx
		)
		BuildingKit.AddRoomSign(rootCF, Vector3.new(doorCenter, yBot + 10.6, 128.4), 90, rm.name, interiorFolder)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(doorCenter - 7.5, yBot, 127.8), true, string.format("BangkuS_%d_%d", floorNum, idx), interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(doorCenter, yTop - 0.3, 150), 0.9, 28, Color3.fromRGB(235, 240, 225), interiorFolder)
	end
	-- Dinding pemisah TanggaTengah (X=168) lengkap dengan cladding gelap ACP Charcoal
	BuildingKit.MakeBoxLocal(rootCF, 167.5, 168.5, yBot, yTop, 130, 170, "SekatS_TanggaTengah_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)
	BuildingKit.MakeBoxLocal(rootCF, 168.5, 169.0, yBot, yTop, 130, 170, "CladdingTanggaTengah_" .. floorNum, P.AcpCharcoal, Enum.Material.Metal, m)

	-- 2. Sayap Utara (X = 34..184, Z = 6..46, Koridor Utara Z = 46..62)
	-- SekatU_BatasBarat hanya Z = 6..38 sehingga jalur keluar TanggaBarat (X=34, Z=38..64) 100% BEBAS!
	BuildingKit.MakeBoxLocal(rootCF, 33.5, 34.5, yBot, yTop, 6, 38, "SekatU_BatasBarat_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)
	local northRooms = {
		{ x1 = 34, x2 = 72, name = floorNum .. "05" },
		{ x1 = 72, x2 = 110, name = floorNum .. "06" },
		{ x1 = 110, x2 = 147, name = floorNum .. "07" },
		{ x1 = 147, x2 = 184, name = floorNum .. "08" },
	}
	for idx, rm in ipairs(northRooms) do
		if idx > 1 then
			BuildingKit.MakeBoxLocal(rootCF, rm.x1 - 0.5, rm.x1 + 0.5, yBot, yTop, 6, 46, "SekatU_" .. floorNum .. "_" .. idx, P.WallInterior, Enum.Material.Concrete, m)
		end
		local doorCenter = (rm.x1 + rm.x2) * 0.5
		BuildingKit.BuildWallWithOpeningsX(
			rootCF,
			rm.x1,
			rm.x2,
			yBot,
			yTop,
			46.0,
			CONFIG.IntWallT,
			{
				{ a1 = rm.x1 + 2.5, a2 = doorCenter - 3.6, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
				{ a1 = doorCenter - 2.3, a2 = doorCenter + 2.3, y1 = 0, y2 = 8.8, kind = "Door", openPositive = false },
				{ a1 = doorCenter + 3.6, a2 = rm.x2 - 2.5, y1 = 3.4, y2 = 12.8, kind = "Window", style = "Corridor" },
			},
			P.WallInterior,
			Enum.Material.Concrete,
			m,
			"KoridorWallU_" .. floorNum .. "_" .. idx
		)
		BuildingKit.AddRoomSign(rootCF, Vector3.new(doorCenter, yBot + 10.6, 47.6), 90, rm.name, interiorFolder)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(doorCenter - 7.5, yBot, 48.2), true, string.format("BangkuU_%d_%d", floorNum, idx), interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(doorCenter, yTop - 0.3, 26), 0.9, 28, Color3.fromRGB(235, 240, 225), interiorFolder)
	end

	-- Dual WC Timur Utara (110, 210, 310) di SEMUA lantai di X = 185..199, Z = 14..46 (bersebelahan langsung dengan Menara Tangga Kaca X=199..216!)
	BuildingKit.MakeBoxLocal(rootCF, 184.6, 185.5, yBot, yTop, 14, 46, "SekatWCTimur_Kiri_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)
	BuildingKit.MakeBoxLocal(rootCF, 198.8, 199.6, yBot, yTop, 14, 46, "SekatWCTimur_Kanan_" .. floorNum, P.WallInterior, Enum.Material.Concrete, m)
	BuildingKit.BuildDualToiletBlock(rootCF, 185.5, 199.0, yBot, yTop, 14, 46, false, floorNum .. "10", m, interiorFolder)

	-- 3. Blok Timur (Lt.1 = Teras & Ruangan Kaca Pengurusan Dokumen; Lt.2 = 209 Ruang Rapat; Lt.3 = 309 Auditorium)
	if floorNum == 1 then
		BuildingKit.MakeBoxLocal(rootCF, 244, 296, 0, 15.0, 64.0, 64.8, "KacaDokumen_Utara", P.GlassDark, Enum.Material.Glass, m, 0.45)
		BuildingKit.MakeBoxLocal(rootCF, 244, 296, 0, 15.0, 143.2, 144.0, "KacaDokumen_Selatan", P.GlassDark, Enum.Material.Glass, m, 0.45)
		BuildingKit.MakeBoxLocal(rootCF, 295.2, 296.0, 0, 15.0, 64, 144, "KacaDokumen_Timur", P.GlassDark, Enum.Material.Glass, m, 0.45)
		BuildingKit.BuildWallWithOpeningsZ(
			rootCF,
			64,
			144,
			0,
			15.0,
			244.5,
			0.8,
			{ { a1 = 94, a2 = 114, y1 = 0, y2 = 9.2, kind = "Open" } },
			P.GlassDark,
			Enum.Material.Glass,
			m,
			"KacaDokumen_Barat"
		)
		BuildingKit.MakeBoxLocal(rootCF, 244.1, 296.1, 3.2, 5.6, 143.8, 144.1, "StripBuram_Selatan", P.SlabTrim, Enum.Material.SmoothPlastic, interiorFolder, 0.35, false)
		BuildingKit.MakeBoxLocal(rootCF, 244.1, 296.1, 3.2, 5.6, 63.9, 64.2, "StripBuram_Utara", P.SlabTrim, Enum.Material.SmoothPlastic, interiorFolder, 0.35, false)
		BuildingKit.MakeBoxLocal(rootCF, 270, 274, 0, 3.4, 76, 132, "MejaLoket_Dokumen", P.WallCream, Enum.Material.SmoothPlastic, interiorFolder)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(258, 0, 88), false, "KursiTungguDok_1", interiorFolder)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(258, 0, 120), false, "KursiTungguDok_2", interiorFolder)
		BuildingKit.AddRoomSign(rootCF, Vector3.new(242.5, 10.6, 104), 0, "LAYANAN DOKUMEN", interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(270, 16.5, 104), 1.4, 34, Color3.fromRGB(245, 248, 240), interiorFolder)
		BuildingKit.MakeBoxLocal(rootCF, 256, 274, 0, 2.4, 150, 160, "MejaTerasStatistik", P.WoodDoor, Enum.Material.Wood, interiorFolder)
	else
		BuildingKit.BuildWallWithOpeningsZ(
			rootCF,
			46,
			170,
			yBot,
			yTop,
			232.0,
			CONFIG.IntWallT,
			{
				{ a1 = 52, a2 = 90, y1 = 2.6, y2 = 13.4, kind = "Window", style = "Corridor" },
				{ a1 = 94, a2 = 114, y1 = 0, y2 = 9.2, kind = "Door", openPositive = true },
				{ a1 = 118, a2 = 164, y1 = 2.6, y2 = 13.4, kind = "Window", style = "Corridor" },
			},
			P.WallInterior,
			Enum.Material.Concrete,
			m,
			"WallTimur_Lt" .. floorNum
		)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(225, yBot, 76), false, "BangkuFoyerAudi_" .. floorNum .. "_1", interiorFolder)
		BuildingKit.AddWaitingBench(rootCF, Vector3.new(225, yBot, 134), false, "BangkuFoyerAudi_" .. floorNum .. "_2", interiorFolder)
		local roomLabel = if floorNum == 2 then "209 R. RAPAT" else "309 AUDITORIUM"
		BuildingKit.AddRoomSign(rootCF, Vector3.new(230.4, yBot + 10.8, 104), 0, roomLabel, interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(268, yTop - 0.3, 106), 1.2, 34, Color3.fromRGB(245, 238, 220), interiorFolder)

		if floorNum == 2 then
			BuildingKit.MakeBoxLocal(rootCF, 250, 294, yBot, yBot + 2.8, 96, 114, "MejaRapat209", P.WoodDark, Enum.Material.Wood, interiorFolder)
		else
			BuildingKit.MakeBoxLocal(rootCF, 234, 306, yBot, yBot + 6.5, 47.4, 48.2, "PanelKayuAudi_U", P.WoodDark, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 234, 306, yBot, yBot + 6.5, 168.8, 169.6, "PanelKayuAudi_S", P.WoodDark, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 304.8, 306.0, yBot, yBot + 9.0, 52, 164, "BackdropKayu_Audi309", P.WoodDoor, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 304.2, 304.8, yBot + 3.2, yBot + 10.5, 84, 132, "LayarTengahStage_Audi309", P.WallCream, Enum.Material.SmoothPlastic, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 286, 305, yBot, yBot + 2.6, 56, 160, "PanggungAudi309", P.WoodDark, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 286, 304, yBot + 2.6, yBot + 2.85, 58, 158, "KarpetPanggung309", P.RedCarpet, Enum.Material.Fabric, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 288, 291, yBot + 2.85, yBot + 6.8, 86, 92, "PodiumPembicara309", P.WoodDoor, Enum.Material.Wood, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 280, 292, yBot + 5.5, yBot + 12.5, 48.2, 48.8, "LayarProyektor_U", P.WallCream, Enum.Material.SmoothPlastic, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 280, 292, yBot + 5.5, yBot + 12.5, 167.8, 168.4, "LayarProyektor_S", P.WallCream, Enum.Material.SmoothPlastic, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 295, 297, yBot + 8.0, yBot + 12.5, 50, 53, "SpeakerPA_U", P.BlackMetal, Enum.Material.Metal, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 295, 297, yBot + 8.0, yBot + 12.5, 163, 166, "SpeakerPA_S", P.BlackMetal, Enum.Material.Metal, interiorFolder)
			for r = 1, 4 do
				local rx1 = 278 - (r - 1) * 10
				local rx2 = rx1 + 10
				local rTop = yBot + (r - 1) * 0.65
				if r > 1 then
					BuildingKit.MakeBoxLocal(rootCF, rx1, rx2, yBot, rTop, 54, 162, "RiserAudi_" .. r, P.Slab, Enum.Material.SmoothPlastic, interiorFolder)
				end
				BuildingKit.MakeBoxLocal(rootCF, rx1 + 2.5, rx1 + 6.0, rTop, rTop + 2.2, 58, 96, "KursiAudiL_" .. r, P.BlueSeat, Enum.Material.Fabric, interiorFolder)
				BuildingKit.MakeBoxLocal(rootCF, rx1 + 2.5, rx1 + 6.0, rTop, rTop + 2.2, 118, 156, "KursiAudiR_" .. r, P.BlueSeat, Enum.Material.Fabric, interiorFolder)
			end
			BuildingKit.MakeBoxLocal(rootCF, 250, 260, yBot, yBot + 3.4, 99, 100, "FOH_DindingU", P.WallCream, Enum.Material.Concrete, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 250, 260, yBot, yBot + 3.4, 115, 116, "FOH_DindingS", P.WallCream, Enum.Material.Concrete, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 259, 260, yBot, yBot + 3.4, 99, 116, "FOH_DindingDepan", P.WallCream, Enum.Material.Concrete, interiorFolder)
			BuildingKit.MakeBoxLocal(rootCF, 253, 257, yBot, yBot + 2.6, 101, 113, "MejaMixerFOH", P.BlackMetal, Enum.Material.Metal, interiorFolder)
		end
	end

	-- APAR, Plang Evakuasi & Tanaman sudut
	BuildingKit.AddAparColumnProp(rootCF, Vector3.new(98, yBot + 2.6, 128.8), 180, interiorFolder)
	BuildingKit.AddAparColumnProp(rootCF, Vector3.new(110, yBot + 2.6, 47.2), 0, interiorFolder)
	BuildingKit.AddPottedPlant(rootCF, Vector3.new(196, yBot, 50), "PotKoridorU_Lt" .. floorNum, interiorFolder)

	for lx = 50, 176, 44 do
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(lx, yTop - 0.3, 54), 0.7, 30, Color3.fromRGB(235, 240, 232), interiorFolder)
		BuildingKit.AddCeilingLight(rootCF, Vector3.new(lx, yTop - 0.3, 122), 0.7, 30, Color3.fromRGB(235, 240, 232), interiorFolder)
	end
end

local function buildLt1SpecialFurniture(interiorFolder: Folder, rootCF: CFrame)
	-- Perpustakaan Pusat ITK (X = 66..98, Z = 130..168)
	BuildingKit.MakeBoxLocal(rootCF, 82, 94, 0, 3.2, 134, 137, "MejaSirkulasiPerpus", P.WoodDoor, Enum.Material.Wood, interiorFolder)
	BuildingKit.MakeBoxLocal(rootCF, 82, 94, 0, 1.4, 133.7, 134.1, "LisToscaPerpus", P.AcpTosca, Enum.Material.SmoothPlastic, interiorFolder)
	BuildingKit.MakeBoxLocal(rootCF, 94, 97, 0, 6.2, 140, 150, "LokerBarangPerpus", P.BlueSeat, Enum.Material.Metal, interiorFolder)
	for rx = 69, 79, 5 do
		BuildingKit.MakeBoxLocal(rootCF, rx, rx + 1.8, 0, 7.2, 136, 154, "RakBukuPerpus_" .. rx, P.WallCream, Enum.Material.Wood, interiorFolder)
	end
	BuildingKit.MakeBoxLocal(rootCF, 68, 80, 0, 2.6, 165, 168, "MejaBacaJendelaPerpus", P.WoodDoor, Enum.Material.Wood, interiorFolder)
	BuildingKit.MakeBoxLocal(rootCF, 82, 96, 0, 1.0, 156, 167, "DekLesehanPerpus", P.WoodDoor, Enum.Material.WoodPlanks, interiorFolder)
	BuildingKit.MakeBoxLocal(rootCF, 82, 92, 1.0, 2.0, 161, 167, "TanggaMiniteaterPerpus", P.WoodDark, Enum.Material.Wood, interiorFolder)

	-- Lab Bahasa (X = 98..134)
	for mx = 104, 126, 12 do
		BuildingKit.MakeBoxLocal(rootCF, mx, mx + 6, 0, 2.5, 140, 154, "MejaLabBhs_" .. mx, P.WallWarm, Enum.Material.SmoothPlastic, interiorFolder)
	end

	-- Ruang Server Lt.1 (X = 134..168)
	for sx = 140, 162, 7 do
		BuildingKit.MakeBoxLocal(rootCF, sx, sx + 3.0, 0, 8.2, 146, 156, "RackServer_" .. sx, P.BlackMetal, Enum.Material.Metal, interiorFolder)
	end

	-- Area Kumpul & Kantin Luas Lt.1 di Plaza Atrium Sunken (Y = -1.2)
	for kx = 48, 152, 26 do
		BuildingKit.MakeBoxLocal(rootCF, kx, kx + 10, -1.2, 1.2, 74, 82, "MejaKantinAU_" .. kx, P.WoodDoor, Enum.Material.Wood, interiorFolder)
		BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 71, 73.5, "BangkuKAU1_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)
		BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 82.5, 85, "BangkuKAU2_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)

		BuildingKit.MakeBoxLocal(rootCF, kx, kx + 10, -1.2, 1.2, 94, 102, "MejaKantinAS_" .. kx, P.WoodDoor, Enum.Material.Wood, interiorFolder)
		BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 91, 93.5, "BangkuKAS1_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)
		BuildingKit.MakeBoxLocal(rootCF, kx + 1, kx + 9, -1.2, 0.2, 102.5, 105, "BangkuKAS2_" .. kx, P.WoodDark, Enum.Material.Wood, interiorFolder)
	end
	BuildingKit.MakeBoxLocal(rootCF, 170, 176, -1.2, 3.8, 76, 100, "EtalaseKantinA", P.GlassDark, Enum.Material.Glass, interiorFolder, 0.4)
end

local function buildStaircases(tanggaFolder: Folder, rootCF: CFrame)
	for f = 1, 2 do
		local yStart = (f - 1) * CONFIG.FloorStep
		local yEnd = f * CONFIG.FloorStep
		-- TanggaTengah LEBAR 30x36 membuka bebas ke Timur (X=199) lurus depan 209 & 309!
		BuildingKit.BuildUStaircaseX(rootCF, 169, 199, yStart, yEnd, 131, 167, "TanggaTengah_Lt" .. f, tanggaFolder, true)
		-- TanggaBarat LEBAR 26x24 membuka bebas ke Timur (X=34) masuk Koridor Utara!
		BuildingKit.BuildUStaircaseX(rootCF, 7.2, 33.6, yStart, yEnd, 39.2, 62.8, "TanggaBarat_Lt" .. f, tanggaFolder, true)
		-- TanggaMenaraTimur membuka bebas ke Selatan (Z=36) ke bordes Z=36..46 sebelah Pintu Belakang A!
		BuildingKit.BuildUStaircase(rootCF, 199.8, 215.2, yStart, yEnd, 1.2, 36.0, "TanggaMenaraTimur_Lt" .. f, tanggaFolder, true)
	end
end

local function buildBuildingTriggers(triggersFolder: Folder, rootCF: CFrame)
	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(82, 3.0, 142), Vector3.new(4, 5, 4), 0, "GA_L1_Absensi", {
		TriggerType = "Evidence",
		EvidenceId = "GA_L1_ABSENSI",
		Building = "Gedung A",
		Title = "Buku Absensi Malam Perpustakaan Gedung A",
		ActionText = "Periksa Bukti",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(152, 3.0, 144), Vector3.new(4, 5, 4), 0, "GA_L1_ServerAnomaly", {
		TriggerType = "AnomalyPoint",
		EvidenceId = "GA_L1_SERVER_JANGGAL",
		Building = "Gedung A",
		Title = "Jejak Kaki Basah di Ruang Server Lt.1",
		ActionText = "Selidiki Anomali",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(264, 3.0, 104), Vector3.new(5, 5, 5), 0, "GA_L1_LayananDokumen", {
		TriggerType = "Evidence",
		EvidenceId = "GA_L1_DOKUMEN",
		Building = "Gedung A",
		Title = "Berkas Izin Malam di Ruangan Kaca Dokumen",
		ActionText = "Periksa Berkas",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(90, CONFIG.BasementFloorY + 3.0, 24), Vector3.new(5, 5, 5), 0, "GA_LB_GudangBarang", {
		TriggerType = "AnomalyPoint",
		EvidenceId = "GA_LB_GUDANG",
		Building = "Gedung A",
		Title = "Suara Gesekan di Gudang Barang Lantai Bawah",
		ActionText = "Selidiki Gudang",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(252, 22.0, 104), Vector3.new(5, 5, 5), 0, "GA_L2_Rapat209", {
		TriggerType = "RoomEntry",
		EvidenceId = "GA_L2_RAPAT_209",
		Building = "Gedung A",
		Title = "Ruang Rapat 209 Gedung A",
		ActionText = "Periksa Ruangan",
	}, triggersFolder)

	BuildingKit.AddTriggerMarker(rootCF, Vector3.new(252, 41.0, 104), Vector3.new(5, 5, 5), 0, "GA_L3_Auditorium309", {
		TriggerType = "RoomEntry",
		EvidenceId = "GA_L3_AUDITORIUM_309",
		Building = "Gedung A",
		Title = "Auditorium 309 Gedung A",
		ActionText = "Periksa Ruangan",
	}, triggersFolder)

	local cctvCF = rootCF * CFrame.lookAt(Vector3.new(218, 13.5, 192), Vector3.new(172, 3.0, 122))
	local cctvPart = Instance.new("Part")
	cctvPart.Size = Vector3.new(1, 1, 1)
	cctvPart.CFrame = cctvCF
	BuildingKit.SetCommonProps(cctvPart, "GA_CCTV_Lobby", P.WallCream, Enum.Material.SmoothPlastic, triggersFolder, 1, false)
	cctvPart:SetAttribute("TriggerType", "CctvMount")
	cctvPart:SetAttribute("EvidenceId", "GA_CCTV_LOBBY")
	cctvPart:SetAttribute("Building", "Gedung A")
	cctvPart:SetAttribute("Title", "CCTV 6 — Teras & Lobby Gedung A")
	cctvPart:SetAttribute("ActionText", "")
end

-- ============================================================================
-- API PUBLIK
-- ============================================================================
function GedungABuilder.BuildModule1()
	local root, folders = ensureHierarchy()
	local rootCF = CONFIG.OriginCFrame
	prepareTerrainForGedungA(rootCF)

	buildBackRoadAndBasement(folders, rootCF)
	buildFloor1Structure(folders, rootCF)
	buildUpperFloorStructure(2, folders.Lantai2, rootCF)
	buildUpperFloorStructure(3, folders.Lantai3, rootCF)

	local cf, size = root:GetBoundingBox()
	return { model = root, boundingBox = { min = cf.Position - size * 0.5, max = cf.Position + size * 0.5, size = size } }
end

function GedungABuilder.BuildAll()
	local root, folders = ensureHierarchy()
	local rootCF = CONFIG.OriginCFrame
	prepareTerrainForGedungA(rootCF)

	buildBackRoadAndBasement(folders, rootCF)
	buildFloor1Structure(folders, rootCF)
	buildUpperFloorStructure(2, folders.Lantai2, rootCF)
	buildUpperFloorStructure(3, folders.Lantai3, rootCF)

	buildFacadeAndRoof(folders, rootCF)
	buildRoomPartitionsForFloor(1, folders.Lantai1, folders.Interior, rootCF)
	buildRoomPartitionsForFloor(2, folders.Lantai2, folders.Interior, rootCF)
	buildRoomPartitionsForFloor(3, folders.Lantai3, folders.Interior, rootCF)
	buildLt1SpecialFurniture(folders.Interior, rootCF)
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
	print(string.format("[GedungABuilder] GedungA Penuh selesai (%d Parts). BBox Min=(%.1f, %.1f, %.1f) Max=(%.1f, %.1f, %.1f) Size=(%.1f, %.1f, %.1f)",
		totalParts, minB.X, minB.Y, minB.Z, maxB.X, maxB.Y, maxB.Z, size.X, size.Y, size.Z))

	return {
		model = root,
		partCount = totalParts,
		boundingBox = { min = minB, max = maxB, size = size },
	}
end

return GedungABuilder
