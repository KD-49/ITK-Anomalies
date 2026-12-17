--!strict
-- CampusBuilder.luau
-- Builder utama untuk memunculkan GedungA dan GedungB lengkap (Modul 1-4) di Workspace.
-- Meng-clone folder Builders sebelum require() agar Command Bar Roblox Studio selalu memuat kode terbaru tanpa cache.
-- Jalankan di Roblox Studio Command Bar (1 baris):
--   local c=game.ServerScriptService.Server.Builders:Clone(); require(c.CampusBuilder).BuildAll(); c:Destroy()

local CampusBuilder = {}

function CampusBuilder.BuildAll()
	-- Clone seluruh folder Builders agar Roblox Studio Edit Mode tidak memakai cache require() lama
	local freshFolder = script.Parent:Clone()
	local buildingKit = require(freshFolder:WaitForChild("BuildingKit")) :: any
	local gedungABuilder = require(freshFolder:WaitForChild("GedungABuilder")) :: any
	local gedungBBuilder = require(freshFolder:WaitForChild("GedungBBuilder")) :: any

	buildingKit.CleanupStraySiteObjects()
	local resA = gedungABuilder.BuildAll()
	local resB = gedungBBuilder.BuildAll()

	freshFolder:Destroy()
	print(string.format("[CampusBuilder] Selesai (Fresh Load)! GedungA=%d parts, GedungB=%d parts.", resA.partCount, resB.partCount))
	return {
		gedungA = resA,
		gedungB = resB,
	}
end

return CampusBuilder
