--!strict
-- InteractionController.luau
-- Controller Client yang menangani input pemain:
-- 1. Tombol Escape untuk menutup panel aktif
-- 2. Tombol Panah Kiri/Kanan untuk mengganti kamera CCTV
-- 3. Tombol Angka 1 - 6 untuk memegang / menyimpan item dari Hotbar Inventory (6 slot non-stacking)
-- 4. Klik Kiri Mouse / Tombol F untuk menggunakan atau mengayunkan item yang sedang dipegang
-- 5. Menjembatani pengiriman aksi Client ke Server melalui RemoteEvent.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local CameraController = require(script.Parent:WaitForChild("CameraController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local InteractionController = {}

local actionEvent: RemoteEvent? = nil

local HOTBAR_KEYCODES: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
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
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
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
end

return InteractionController
