--!strict
-- CameraController.luau
-- Controller Client yang menangani kamera pemain:
-- 1. Mode tampilan Kamera CCTV (CCTV 1 - 4) beserta goyangan (sway) kamera
-- 2. Menyembunyikan bodi model Camera 3D secara lokal agar pandangan CCTV tidak terhalang
-- 3. Cutscene 3D Serangan Anomali Agresif (Kamera mengunci wajah anomali saat menerkam/menggigit pemain + FOV zoom + guncangan)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CameraController = {}

local CCTV_NAMES = {
	"CCTV 1 — Gerbang Utama",
	"CCTV 2 — Jalan Masuk Kampus",
	"CCTV 3 — Ruang Depan Pos",
	"CCTV 4 — Ruang Belakang Pos",
	"CCTV 5 — Area Belakang Pos",
}

local cctvOpen = false
local currentCctvIndex = 1
local cctvConn: RBXScriptConnection? = nil
local attackCutsceneConn: RBXScriptConnection? = nil

local freeCursorEnabled = true
local cursorPanelForcedFree = false
local freeCursorModal: TextButton? = nil
local cursorRenderBound = false

local function syncCursorState()
	local shouldBeFree = (attackCutsceneConn == nil) and (freeCursorEnabled or cursorPanelForcedFree)
	if freeCursorModal then
		freeCursorModal.Visible = shouldBeFree
	end
	if shouldBeFree then
		UserInputService.MouseIconEnabled = true
		if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		end
	end
end

function CameraController.BindFreeCursorModal(modalBtn: TextButton)
	freeCursorModal = modalBtn
	syncCursorState()
end

function CameraController.SetCursorPanelForcedFree(forcedFree: boolean)
	cursorPanelForcedFree = forcedFree
	syncCursorState()
end

function CameraController.SetFreeCursorEnabled(enabled: boolean)
	freeCursorEnabled = enabled
	syncCursorState()
end

function CameraController.ToggleFreeCursor(): boolean
	freeCursorEnabled = not freeCursorEnabled
	syncCursorState()
	return freeCursorEnabled
end

function CameraController.IsFreeCursorEnabled(): boolean
	return freeCursorEnabled
end

local function getTotalCctvCount(): number
	local cctvFolder = ReplicatedStorage:FindFirstChild("CCTVNodes")
	if cctvFolder then
		local count = #cctvFolder:GetChildren()
		if count > 0 then
			return count
		end
	end
	return 5
end

local function setCctvModelsLocalTransparency(transparency: number)
	for _, obj in ipairs(Workspace:GetDescendants()) do
		if obj:IsA("Model") and string.find(obj.Name, "^Camera") ~= nil then
			for _, part in ipairs(obj:GetDescendants()) do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = transparency
				end
			end
		end
	end
end

function CameraController.Init()
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
	end
	if not cursorRenderBound then
		cursorRenderBound = true
		RunService:BindToRenderStep("ITK_FreeCursorSync", Enum.RenderPriority.Camera.Value + 1, syncCursorState)
	end
	syncCursorState()
end

function CameraController.IsCctvOpen(): boolean
	return cctvOpen
end

function CameraController.GetCurrentCctvIndex(): number
	return currentCctvIndex
end

function CameraController.GetCurrentCctvName(): string
	local cctvFolder = ReplicatedStorage:FindFirstChild("CCTVNodes")
	if cctvFolder then
		local node = cctvFolder:FindFirstChild("Camera_" .. tostring(currentCctvIndex))
		if node then
			local dispName = node:GetAttribute("DisplayName")
			if type(dispName) == "string" and dispName ~= "" then
				return dispName
			end
		end
	end
	return CCTV_NAMES[currentCctvIndex] or ("CCTV " .. tostring(currentCctvIndex))
end

function CameraController.StopAttackCutscene()
	if attackCutsceneConn then
		attackCutsceneConn:Disconnect()
		attackCutsceneConn = nil
	end
	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = 70
		if not cctvOpen then
			cam.CameraType = Enum.CameraType.Custom
			local localPlr = Players.LocalPlayer
			local char = if localPlr then localPlr.Character else nil
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if hum then
				cam.CameraSubject = hum
			end
		end
	end
end

function CameraController.StopCctv()
	cctvOpen = false
	if cctvConn then
		cctvConn:Disconnect()
		cctvConn = nil
	end
	setCctvModelsLocalTransparency(0)
	local cam = Workspace.CurrentCamera
	if cam and not attackCutsceneConn then
		cam.CameraType = Enum.CameraType.Custom
		cam.FieldOfView = 70
		local localPlr = Players.LocalPlayer
		local char = if localPlr then localPlr.Character else nil
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if hum then
			cam.CameraSubject = hum
		end
	end
end

function CameraController.StartCctv(index: number)
	CameraController.StopAttackCutscene()
	local totalCams = getTotalCctvCount()
	currentCctvIndex = ((index - 1) % totalCams) + 1
	cctvOpen = true
	setCctvModelsLocalTransparency(1)

	if cctvConn then
		cctvConn:Disconnect()
	end

	cctvConn = RunService.RenderStepped:Connect(function()
		if not cctvOpen then
			return
		end
		local cam = Workspace.CurrentCamera
		local cctvFolder = ReplicatedStorage:FindFirstChild("CCTVNodes")
		if cam and cctvFolder then
			local node = cctvFolder:FindFirstChild("Camera_" .. tostring(currentCctvIndex))
			if node and node:IsA("CFrameValue") then
				cam.CameraType = Enum.CameraType.Scriptable
				local sway = math.sin(os.clock() * 0.4) * math.rad(2.5)
				cam.CFrame = node.Value * CFrame.Angles(0, sway, 0)
			end
		end
	end)
end

function CameraController.StepCctv(delta: number)
	CameraController.StartCctv(currentCctvIndex + delta)
end

-- Cutscene 3D saat anomali agresif menerkam/menggigit pemain (tanpa layar bertuliskan teks "Jumpscare")
function CameraController.PlayAttackCutscene(npcModel: Model?, durationSec: number)
	CameraController.StopCctv()
	CameraController.StopAttackCutscene()

	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end

	-- Cari model NPC di ActiveVisitors jika referensi belum ter-replicate penuh
	local targetModel = npcModel
	if not targetModel or not targetModel.Parent then
		local visFolder = Workspace:FindFirstChild("ActiveVisitors")
		if visFolder then
			targetModel = visFolder:FindFirstChildOfClass("Model")
		end
	end

	local startTime = os.clock()
	local origCamCf = cam.CFrame

	attackCutsceneConn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - startTime
		if elapsed >= durationSec then
			CameraController.StopAttackCutscene()
			return
		end

		local head = if targetModel and targetModel.Parent then targetModel:FindFirstChild("Head") :: BasePart? else nil
		local torso = if targetModel and targetModel.Parent then targetModel:FindFirstChild("Torso") :: BasePart? else nil
		local neck = if torso then torso:FindFirstChild("Neck") :: Motor6D? else nil

		if head then
			cam.CameraType = Enum.CameraType.Scriptable
			-- Gerakan menerkam/menggigit berulang ke arah kamera pemain
			local bitePulse = math.abs(math.sin(elapsed * 16))
			local distFromFace = 2.5 - (bitePulse * 1.15)
			local headCf = head.CFrame
			local camPos = headCf.Position + (headCf.LookVector * distFromFace) + Vector3.new(0, 0.08, 0)

			-- Guncangan hebat saat digigit/diterkam
			local shakeX = (math.random() - 0.5) * 0.28
			local shakeY = (math.random() - 0.5) * 0.28
			local shakeRoll = (math.random() - 0.5) * 0.22

			cam.FieldOfView = 56 - (bitePulse * 14)
			cam.CFrame = CFrame.lookAt(camPos + Vector3.new(shakeX, shakeY, 0), headCf.Position)
				* CFrame.Angles(0, 0, shakeRoll)

			if neck then
				local biteAngle = math.sin(elapsed * 22) * math.rad(24)
				neck.Transform = CFrame.Angles(biteAngle, 0, math.sin(elapsed * 18) * math.rad(15))
			end
		else
			-- Fallback jika tidak ada model 3D (misal kematian karena Sanity habis / Waktu Gardu habis)
			cam.CameraType = Enum.CameraType.Scriptable
			local localPlayer = Players.LocalPlayer
			local char = if localPlayer then localPlayer.Character else nil
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			local baseCf = if hrp then (hrp.CFrame * CFrame.new(0, 1.5, 0)) else origCamCf
			local rx = (math.random() - 0.5) * 0.32
			local ry = (math.random() - 0.5) * 0.32
			local rz = (math.random() - 0.5) * 0.25
			cam.FieldOfView = 52 + math.sin(elapsed * 20) * 8
			cam.CFrame = baseCf * CFrame.Angles(rx, ry, rz)
		end
	end)
end

function CameraController.ApplyRandomShakeOffset(origCf: CFrame)
	local cam = Workspace.CurrentCamera
	if cam then
		local rx = (math.random() - 0.5) * 0.25
		local ry = (math.random() - 0.5) * 0.25
		cam.CFrame = origCf * CFrame.Angles(rx, ry, 0)
	end
end

return CameraController
