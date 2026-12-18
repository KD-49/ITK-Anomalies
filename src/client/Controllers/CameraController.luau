--!strict
-- CameraController.luau
-- Controller Client yang menangani kamera pemain:
-- 1. Kamera sinematik Lobby Game (menyorot Pos Satpam ITK & gerbang malam hari)
-- 2. Mode tampilan Kamera CCTV beserta goyangan (sway) kamera
-- 3. Menyembunyikan bodi model Camera 3D secara lokal agar pandangan CCTV tidak terhalang
-- 4. Cutscene 3D Serangan Anomali Agresif & Anomali OwO Shift 5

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
local lobbyCameraActive = false
local currentCctvIndex = 1
local cctvConn: RBXScriptConnection? = nil
local lobbyCamConn: RBXScriptConnection? = nil
local attackCutsceneConn: RBXScriptConnection? = nil

local freeCursorEnabled = true
local cursorPanelForcedFree = false
local freeCursorModal: TextButton? = nil
local cursorRenderBound = false

local function syncCursorState()
	local shouldBeFree = (attackCutsceneConn == nil)
		and (lobbyCameraActive or freeCursorEnabled or cursorPanelForcedFree)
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

local function restoreDefaultPlayerCamera()
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	if cctvOpen or lobbyCameraActive or attackCutsceneConn ~= nil then
		return
	end
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
	local localPlr = Players.LocalPlayer
	local char = if localPlr then localPlr.Character else nil
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		cam.CameraSubject = hum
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

function CameraController.IsLobbyCameraActive(): boolean
	return lobbyCameraActive
end

function CameraController.StartLobbyCamera()
	CameraController.StopCctv()
	CameraController.StopAttackCutscene()
	if lobbyCameraActive then
		syncCursorState()
		return
	end
	lobbyCameraActive = true
	if lobbyCamConn then
		lobbyCamConn:Disconnect()
		lobbyCamConn = nil
	end

	-- Sudut sinematik malam hari menyorot area Gerbang Utama & Pos Satpam ITK
	local baseCamPos = Vector3.new(-62.0, 81.5, 29.0)
	local baseLookAt = Vector3.new(-108.0, 72.5, -10.0)

	lobbyCamConn = RunService.RenderStepped:Connect(function()
		if not lobbyCameraActive then
			return
		end
		local cam = Workspace.CurrentCamera
		if cam then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.FieldOfView = 62
			local t = os.clock()
			local driftX = math.sin(t * 0.22) * 5.0
			local driftY = math.cos(t * 0.18) * 1.1
			local driftZ = math.cos(t * 0.16) * 3.5
			local eye = baseCamPos + Vector3.new(driftX, driftY, driftZ)
			local look = baseLookAt + Vector3.new(math.sin(t * 0.14) * 2.5, 0, 0)
			cam.CFrame = CFrame.lookAt(eye, look)
		end
	end)
	syncCursorState()
end

function CameraController.StopLobbyCamera()
	if not lobbyCameraActive and not lobbyCamConn then
		return
	end
	lobbyCameraActive = false
	if lobbyCamConn then
		lobbyCamConn:Disconnect()
		lobbyCamConn = nil
	end
	restoreDefaultPlayerCamera()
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
	restoreDefaultPlayerCamera()
	syncCursorState()
end

function CameraController.StopCctv()
	cctvOpen = false
	if cctvConn then
		cctvConn:Disconnect()
		cctvConn = nil
	end
	setCctvModelsLocalTransparency(0)
	restoreDefaultPlayerCamera()
end

function CameraController.StartCctv(index: number)
	CameraController.StopLobbyCamera()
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

-- Cutscene 3D saat anomali agresif / OwO menangkap pemain
function CameraController.PlayAttackCutscene(npcModel: Model?, durationSec: number)
	CameraController.StopLobbyCamera()
	CameraController.StopCctv()
	CameraController.StopAttackCutscene()

	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end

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

		local headInst = if targetModel and targetModel.Parent then targetModel:FindFirstChild("Head") else nil
		local head: BasePart? = if headInst and headInst:IsA("BasePart")
			then headInst
			elseif targetModel and targetModel.Parent then (targetModel.PrimaryPart or targetModel:FindFirstChildWhichIsA("BasePart"))
			else nil
		local torso = if targetModel and targetModel.Parent then targetModel:FindFirstChild("Torso") else nil
		local neckInst = if torso then torso:FindFirstChild("Neck") else nil
		local neck = if neckInst and neckInst:IsA("Motor6D") then neckInst else nil

		if head then
			cam.CameraType = Enum.CameraType.Scriptable
			local bitePulse = math.abs(math.sin(elapsed * 16))
			local distFromFace = 2.6 - (bitePulse * 1.1)
			local headCf = head.CFrame
			local camPos = headCf.Position + (headCf.LookVector * distFromFace) + Vector3.new(0, 0.08, 0)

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
			cam.CameraType = Enum.CameraType.Scriptable
			local localPlayer = Players.LocalPlayer
			local char = if localPlayer then localPlayer.Character else nil
			local hrpInst = if char then char:FindFirstChild("HumanoidRootPart") else nil
			local hrp = if hrpInst and hrpInst:IsA("BasePart") then hrpInst else nil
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
