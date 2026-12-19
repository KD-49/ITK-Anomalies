--!strict
-- RemoteNames.luau
-- Daftar konstanta nama RemoteEvent, aksi Client-ke-Server, dan nama panel UI.

local RemoteNames = {
	FOLDER_NAME = "Remotes",

	EVENTS = {
		STATE_SYNC = "StateSync",
		OPEN_PANEL = "OpenPanel",
		JUMPSCARE = "Jumpscare",
		CLIENT_ACTION = "ClientAction",
		CUTSCENE = "Cutscene",
	},

	-- Jenis pesan cutscene yang dikirim Server ke Client
	CUTSCENE = {
		CHASE_START = "ChaseStart",
		CHASE_CAUGHT = "ChaseCaught",
		CHASE_DEFENDED = "ChaseDefended",
		END = "CutsceneEnd",
		SHIFT5_HUD_UPDATE = "Shift5HudUpdate",
		SHIFT5_FADE_TELEPORT = "Shift5FadeTeleport",
		SHIFT5_FINAL_ALERT = "Shift5FinalAlert",
		SHIFT5_ENDING = "Shift5Ending",
		SHIFT5_CHASE_START = "Shift5ChaseStart",
		SHIFT5_OWO_SPOTTED = "Shift5OwOSpotted",
		SHIFT5_OWO_CAUGHT = "Shift5OwOCaught",
		SHIFT5_CHASE_STOP = "Shift5ChaseStop",
		SHIFT5_RESPAWN_WAIT = "Shift5RespawnWait",
		SHIFT5_RESPAWNED = "Shift5Respawned",
		SHIFT5_SFX = "Shift5Sfx",
		PLAYER_DOWNED = "PlayerDowned",
		PLAYER_REVIVED = "PlayerRevived",
	},

	ACTIONS = {
		START_GAME = "StartGame",
		CONTINUE_SHIFT = "ContinueShift",
		RETURN_TO_LOBBY = "ReturnToLobby",
		REQUEST_CARD = "RequestCard",
		ASK_REASON = "AskReason",
		ASK_QUIRK = "AskQuirk",
		DECISION = "Decision",
		NEXT_SHIFT = "NextShift",
		RETRY_SHIFT = "RetryShift",
		RESTART_GAME = "RestartGame",
		CONNECT_WIRE = "ConnectWire",
		POWER_REPAIRED = "PowerRepaired",
		CALL_DORM = "CallDorm",
		BUY_ITEM = "BuyItem",
		EQUIP_ITEM = "EquipItem",
		USE_ITEM = "UseItem",
		BREW_COFFEE = "BrewCoffee",
		DRINK_WATER = "DrinkWater",
		BUY_ROBUX_ITEM = "BuyRobuxItem",
		RESET_CCTV = "ResetCctv",
		TOGGLE_CHECKLIST = "ToggleChecklist",
		MARK_CARD_STATUS = "MarkCardStatus",
		RECORD_FINDING = "RecordFinding",
		COLLECT_EVIDENCE = "CollectEvidence",
	},

	PANELS = {
		LOKET = "Loket",
		CLOSE_LOKET = "CloseLoket",
		LAPTOP_DATA = "LaptopData",
		PC_CCTV = "PcCctv",
		WIRING_MINIGAME = "WiringMiniGame",
		PHONE_ASRAMA = "PhoneAsrama",
		SHOP_WARUNG = "ShopWarung",
		ROBUX_CONFIRM = "RobuxConfirm",
	},
}

return RemoteNames
