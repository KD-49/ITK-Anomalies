--!strict
-- init.client.luau (Main.client.luau)
-- Entry point utama Client ITK Anomalies.
-- Menginisialisasi seluruh Client Controllers (AudioController, CameraController, UIController, InteractionController, Shift5CutsceneController).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteNames = require(Shared:WaitForChild("Constants"):WaitForChild("RemoteNames"))

local Controllers = script:WaitForChild("Controllers")
local AudioController = require(Controllers:WaitForChild("AudioController"))
local CameraController = require(Controllers:WaitForChild("CameraController"))
local InteractionController = require(Controllers:WaitForChild("InteractionController"))
local Shift5CutsceneController = require(Controllers:WaitForChild("Shift5CutsceneController"))

AudioController.Init()
CameraController.Init()

local remotes = ReplicatedStorage:WaitForChild(RemoteNames.FOLDER_NAME, 15) :: Folder?
if remotes then
	InteractionController.Init(remotes)
	Shift5CutsceneController.Init(remotes)
end