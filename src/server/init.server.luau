--!strict
-- init.server.luau (Main.server.luau)
-- Entry point utama Server ITK Anomalies.
-- 1. Membersihkan script Free Model berbahaya (ProximityPromptService / Runtime / ScreenBuilder) di tick paling awal.
-- 2. Seluruh pengaturan Lighting & Atmosphere dibiarkan 100% sesuai pengaturan asli di Roblox Studio.
-- 3. Menginisialisasi seluruh Server Services melalui ShiftService.

local ProximityPromptService = game:GetService("ProximityPromptService")
local Workspace = game:GetService("Workspace")

-- Bersihkan script bawaan free model sebelum ada yield apa pun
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
	end
end

local Services = script:WaitForChild("Services")
local ShiftService = require(Services:WaitForChild("ShiftService"))

print("[ITK Anomalies] Memulai arsitektur Server Services Pos Satpam Malam ITK...")
ShiftService.Init()
print("[ITK Anomalies] Seluruh Server Services berhasil dijalankan.")
