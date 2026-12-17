--!strict
-- MapWaypoints.luau
-- Menyimpan koordinat 3D penting di Workspace (Gerbang, Jalur Jalan NPC, Loket, Telepon, Mesin Kopi, Saklar, PC, dan CCTV).

local MapWaypoints = {
	-- Jalur jalan raya utama berada di Z = 16.5
	GATE_PROMPT_POS = Vector3.new(-45.25, 71.2, 16.5),
	SPAWN_OUTSIDE_GATE = Vector3.new(-33.0, 72.0, 16.5),
	ROAD_TURN_POINT = Vector3.new(-111.9, 72.0, 16.5),
	LOKET_STAND = Vector3.new(-111.9, 71.0, -4.5),
	LOKET_LOOK_AT = Vector3.new(-111.9, 71.0, -11.0),
	ACCEPT_CAMPUS_DEST = Vector3.new(-165.0, 72.0, 16.5),
	REJECT_OUTSIDE_DEST = Vector3.new(-30.0, 72.0, 16.5),

	-- Posisi prompt interaksi di dalam Pos Satpam (beserta fallback koordinat objek di Workspace)
	LOKET_PROMPT_POS = Vector3.new(-111.9, 71.3, -9.2),
	PC_BELAKANG_PROMPT_POS = Vector3.new(-117.6, 71.0, -33.2),
	FALLBACK_LAPTOP_POS = Vector3.new(-107.0, 71.1, -9.2),
	FALLBACK_PHONE_POS = Vector3.new(-117.8, 71.2, -9.1),
	FALLBACK_COFFEE_POS = Vector3.new(-97.86, 71.2, -26.0),
	FALLBACK_WATER_DISPENSER_POS = Vector3.new(-118.25, 71.4, -20.16),
	FALLBACK_PENTUNGAN_ROBUX_POS = Vector3.new(-108.0, 72.1, -34.2),
	FALLBACK_SWITCH_POS = Vector3.new(-98.0, 73.2, -9.2),
	FALLBACK_TRAFO_POS = Vector3.new(-183.0, 71.5, 42.9),

	-- Engsel daun gerbang kiri & kanan supaya gerbang membuka dari tengah
	GATE_CENTER_Z = 16.49,
	RIGHT_GATE_HINGE = CFrame.new(-45.25, 72.0, 1.75),
	LEFT_GATE_HINGE = CFrame.new(-45.25, 72.0, 31.23),

	-- Fallback arah kamera CCTV (1-5) jika model Camera 3D tidak ditemukan
	DEFAULT_CCTV_CFRAMES = {
		[1] = CFrame.lookAt(Vector3.new(-87.3, 78.0, -4.8), Vector3.new(-45.2, 70.5, 16.5)),
		[2] = CFrame.lookAt(Vector3.new(-122.8, 78.2, -5.3), Vector3.new(-160.0, 71.0, 7.0)),
		[3] = CFrame.lookAt(Vector3.new(-118.7, 76.8, -33.2), Vector3.new(-100.0, 70.0, -18.0)),
		[4] = CFrame.lookAt(Vector3.new(-119.2, 76.9, -39.3), Vector3.new(-105.0, 68.0, -70.0)),
		[5] = CFrame.lookAt(Vector3.new(-165.0, 77.5, 32.0), Vector3.new(-183.0, 71.5, 42.9)),
	},

	-- Koordinat pintu masuk & teras utama asli Gedung A dan Gedung B di Workspace
	MOTOR_PATROLI_POS_FALLBACK = Vector3.new(-141.53, 69.5, -13.89),
	GEDUNG_A_ENTRANCE = Vector3.new(-942.5, 54.0, 74.0),
	GEDUNG_A_MOTOR_PARK = Vector3.new(-933.5, 54.0, 62.0),
	GEDUNG_B_ENTRANCE = Vector3.new(-942.0, 38.0, -96.0),
	GEDUNG_B_MOTOR_PARK = Vector3.new(-931.5, 38.0, -82.0),
	BUILDING_CCTV_FALLBACKS = {
		{
			building = "Gedung A",
			displayName = "CCTV 6 — Teras & Lobby Gedung A",
			cframe = CFrame.lookAt(Vector3.new(-940.35, 67.41, 59.42), Vector3.new(-945.18, 55.0, 143.32)),
		},
		{
			building = "Gedung B",
			displayName = "CCTV 7 — Teras & Atrium Gedung B",
			cframe = CFrame.lookAt(Vector3.new(-933.74, 51.41, -64.81), Vector3.new(-1027.0, 40.0, -125.0)),
		},
	},
}

return MapWaypoints
