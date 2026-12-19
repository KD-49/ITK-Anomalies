--!strict
-- InteractionController.luau
-- Controller Client yang menangani input pemain:
-- 1. Tombol Escape untuk menutup panel aktif
-- 2. Tombol Panah Kiri/Kanan untuk mengganti kamera CCTV
-- 3. Tombol Angka 1 - 6 untuk memegang / menyimpan item dari Hotbar Inventory (6 slot non-stacking)
-- 4. Klik Kiri Mouse / Tombol F untuk menggunakan atau mengayunkan item yang sedang dipegang
-- 5. Menjembatani pengiriman aksi Client ke Server melalui RemoteEvent.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local CameraController = require(script.Parent:WaitForChild("CameraController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local InteractionController = {}

local actionEvent: RemoteEvent? = nil
local isSprinting = false

local function applyPlayerSprintSpeed(sprinting: boolean)
	isSprinting = sprinting
	local plr = Players.LocalPlayer
	local char = if plr then plr.Character else nil
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum and hum.WalkSpeed > 0 then
		local walkSpd = (GameConfig.SHIFT5_OWO and GameConfig.SHIFT5_OWO.PLAYER_WALK_SPEED) or 16
		local sprintSpd = (GameConfig.SHIFT5_OWO and GameConfig.SHIFT5_OWO.PLAYER_SPRINT_SPEED) or 23.5
		hum.WalkSpeed = if sprinting then sprintSpd else walkSpd
	end
end

local HOTBAR_KEYCODES: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
}

local DIGIT_KEYCODES: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Zero] = "0",
	[Enum.KeyCode.One] = "1",
	[Enum.KeyCode.Two] = "2",
	[Enum.KeyCode.Three] = "3",
	[Enum.KeyCode.Four] = "4",
	[Enum.KeyCode.Five] = "5",
	[Enum.KeyCode.Six] = "6",
	[Enum.KeyCode.Seven] = "7",
	[Enum.KeyCode.Eight] = "8",
	[Enum.KeyCode.Nine] = "9",
	[Enum.KeyCode.KeypadZero] = "0",
	[Enum.KeyCode.KeypadOne] = "1",
	[Enum.KeyCode.KeypadTwo] = "2",
	[Enum.KeyCode.KeypadThree] = "3",
	[Enum.KeyCode.KeypadFour] = "4",
	[Enum.KeyCode.KeypadFive] = "5",
	[Enum.KeyCode.KeypadSix] = "6",
	[Enum.KeyCode.KeypadSeven] = "7",
	[Enum.KeyCode.KeypadEight] = "8",
	[Enum.KeyCode.KeypadNine] = "9",
}

function InteractionController.SendActionToServer(actionType: string, payload: any)
	if actionEvent then
		actionEvent:FireServer(actionType, payload)
	end
end

function InteractionController.Init(remotesFolder: Folder)
	local stateSyncEvent = remotesFolder:WaitForChild(RemoteNames.EVENTS.STATE_SYNC) :: RemoteEvent
	local openPanelEvent = remotesFolder:WaitForChild(RemoteNames.EVENTS.OPEN_PANEL) :: RemoteEvent
	local jumpscareEvent = remotesFolder:WaitForChild(RemoteNames.EVENTS.JUMPSCARE) :: RemoteEvent
	local cutsceneEvent = remotesFolder:WaitForChild(RemoteNames.EVENTS.CUTSCENE) :: RemoteEvent
	actionEvent = remotesFolder:WaitForChild(RemoteNames.EVENTS.CLIENT_ACTION) :: RemoteEvent

	UIController.Init(function(actionType: string, payload: any)
		InteractionController.SendActionToServer(actionType, payload)
	end)

	stateSyncEvent.OnClientEvent:Connect(function(newState: any)
		UIController.OnStateSync(newState)
	end)

	openPanelEvent.OnClientEvent:Connect(function(panelName: string, payload: any)
		UIController.OpenPanel(panelName, payload)
	end)

	jumpscareEvent.OnClientEvent:Connect(function(data: any)
		UIController.TriggerJumpscare(data)
	end)

	cutsceneEvent.OnClientEvent:Connect(function(cutsceneType: string, payload: any)
		UIController.OnCutsceneEvent(cutsceneType, payload)
	end)

	GuiService.MenuOpened:Connect(function()
		UIController.CloseAllPanels()
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.Escape then
			UIController.CloseAllPanels()
			return
		end
		if processed then
			return
		end

		-- Saat Interkom Asrama terbuka: tombol angka 0-9 (keyboard/numpad) langsung input ke interkom (maks 3 angka)!
		if UIController.IsPhoneOpen() then
			local digit = DIGIT_KEYCODES[input.KeyCode]
			if digit then
				UIController.InputInterkomDigit(digit)
				return
			elseif input.KeyCode == Enum.KeyCode.Backspace then
				UIController.DeleteInterkomDigit()
				return
			elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
				UIController.TriggerInterkomCall()
				return
			elseif input.KeyCode == Enum.KeyCode.Q then
				UIController.CloseAllPanels()
				return
			end
		end

		if input.KeyCode == Enum.KeyCode.LeftShift then
			applyPlayerSprintSpeed(true)
		elseif input.KeyCode == Enum.KeyCode.RightShift or input.KeyCode == Enum.KeyCode.LeftAlt then
			CameraController.ToggleFreeCursor()
		elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.Backspace then
			UIController.CloseAllPanels()
		elseif CameraController.IsCctvOpen() and input.KeyCode == Enum.KeyCode.Left then
			CameraController.StepCctv(-1)
			UIController.Refresh()
		elseif CameraController.IsCctvOpen() and input.KeyCode == Enum.KeyCode.Right then
			CameraController.StepCctv(1)
			UIController.Refresh()
		elseif input.KeyCode == Enum.KeyCode.F then
			UIController.UseEquippedItem()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if UIController.CanTriggerHeldItemFromWorldClick() then
				UIController.UseEquippedItem()
			end
		else
			local slotIdx = HOTBAR_KEYCODES[input.KeyCode]
			if slotIdx then
				UIController.ToggleEquipSlot(slotIdx)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift and isSprinting then
			applyPlayerSprintSpeed(false)
		end
	end)
end

return InteractionController
