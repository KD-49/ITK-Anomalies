--!strict
-- InvestigationService.luau
-- Service Server untuk menangani aktivitas investigasi di Gedung A dan Gedung B.
-- Mengelola registrasi marker 3D, validasi jarak server-authoritative, pengumpulan bukti anti-duplikat,
-- pencatatan temuan, serta ringkasan progres untuk StateSync ke client.

local InvestigationService = {}

export type BuildingName = "Gedung A" | "Gedung B" | "Pos Satpam"
export type TriggerTypeName = "Evidence" | "AnomalyPoint" | "RoomEntry" | "CctvMount"

export type EvidenceRecord = {
	id: string,
	building: BuildingName,
	title: string,
	collected: boolean,
}

export type FindingEntry = {
	id: string,
	building: BuildingName,
	title: string,
	note: string,
	triggerType: string,
}

export type MarkerRegistration = {
	id: string,
	building: string,
	title: string,
	triggerType: string,
	part: BasePart?,
	prompt: ProximityPrompt?,
	maxDistance: number?,
}

export type InvestigationProgressSummary = {
	collectedCount: number,
	totalRegisteredCount: number,
	collectedEvidence: { EvidenceRecord },
	findings: { FindingEntry },
	lastNotification: string,
	notificationSeq: number,
}

type RegisteredMarkerState = {
	id: string,
	building: BuildingName,
	title: string,
	triggerType: TriggerTypeName,
	part: BasePart?,
	prompt: ProximityPrompt?,
	maxDistance: number,
}

local MAX_FINDINGS = 30

local registeredEvidence: { [string]: EvidenceRecord } = {}
local registeredOrder: { string } = {}
local registeredMarkers: { [string]: RegisteredMarkerState } = {}
local collectedEvidence: { [string]: boolean } = {}
local collectedOrder: { string } = {}
local triggeredNonEvidence: { [string]: boolean } = {}
local findings: { FindingEntry } = {}

local totalCollectedCount = 0
local lastNotification = ""
local notificationSeq = 0

local function normalizeBuilding(raw: string?): BuildingName
	if raw == "Gedung A" then
		return "Gedung A"
	elseif raw == "Gedung B" then
		return "Gedung B"
	end
	return "Pos Satpam"
end

local function normalizeTriggerType(raw: string?): TriggerTypeName
	if raw == "AnomalyPoint" then
		return "AnomalyPoint"
	elseif raw == "RoomEntry" then
		return "RoomEntry"
	elseif raw == "CctvMount" then
		return "CctvMount"
	end
	return "Evidence"
end

local function sanitizeText(raw: string?, maxLen: number, fallback: string): string
	if type(raw) ~= "string" then
		return fallback
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return fallback
	end
	if #trimmed > maxLen then
		return string.sub(trimmed, 1, maxLen)
	end
	return trimmed
end

local function isPlayerWithinRange(player: Player?, part: BasePart?, maxDist: number): boolean
	if not player then
		return true
	end
	if not part or not part.Parent then
		return false
	end
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not hrp or not hrp:IsA("BasePart") then
		return false
	end
	return (hrp.Position - part.Position).Magnitude <= (maxDist + 4.0)
end

local function appendFindingEntry(entry: FindingEntry): boolean
	for _, existing in ipairs(findings) do
		if entry.id ~= "" and existing.id == entry.id then
			return false
		end
		if existing.building == entry.building and existing.title == entry.title and existing.note == entry.note then
			return false
		end
	end
	if #findings >= MAX_FINDINGS then
		table.remove(findings, 1)
	end
	table.insert(findings, entry)
	return true
end

function InvestigationService.Init()
	InvestigationService.ResetForShift(true)
end

function InvestigationService.RegisterMarker(reg: MarkerRegistration)
	if type(reg.id) ~= "string" or reg.id == "" or #reg.id > 64 then
		return
	end

	local id = reg.id
	local building = normalizeBuilding(reg.building)
	local triggerType = normalizeTriggerType(reg.triggerType)
	local title = sanitizeText(reg.title, 96, id)
	local maxDistance = if type(reg.maxDistance) == "number" and reg.maxDistance > 0 then reg.maxDistance else 10

	registeredMarkers[id] = {
		id = id,
		building = building,
		title = title,
		triggerType = triggerType,
		part = reg.part,
		prompt = reg.prompt,
		maxDistance = maxDistance,
	}

	if triggerType == "Evidence" then
		local isCollected = collectedEvidence[id] == true
		local existing = registeredEvidence[id]
		if existing then
			existing.building = building
			existing.title = title
			existing.collected = isCollected
		else
			registeredEvidence[id] = {
				id = id,
				building = building,
				title = title,
				collected = isCollected,
			}
			table.insert(registeredOrder, id)
		end

		if reg.prompt and reg.prompt.Parent then
			reg.prompt.Enabled = not isCollected
		end
	elseif triggerType == "AnomalyPoint" then
		local alreadyTriggered = triggeredNonEvidence[id] == true
		if reg.prompt and reg.prompt.Parent then
			reg.prompt.Enabled = not alreadyTriggered
		end
	end
end

function InvestigationService.ResetForShift(isNewGame: boolean?)
	if isNewGame then
		collectedEvidence = {}
		collectedOrder = {}
		triggeredNonEvidence = {}
		findings = {}
		totalCollectedCount = 0
		lastNotification = ""
		notificationSeq = 0

		for _, rec in pairs(registeredEvidence) do
			rec.collected = false
		end
		for _, marker in pairs(registeredMarkers) do
			if marker.prompt and marker.prompt.Parent then
				marker.prompt.Enabled = true
			end
		end
	end
end

function InvestigationService.ResetEvidenceIds(evidenceIds: { string })
	local idSet: { [string]: boolean } = {}
	for _, evId in ipairs(evidenceIds) do
		idSet[evId] = true
		if collectedEvidence[evId] then
			collectedEvidence[evId] = nil
			totalCollectedCount = math.max(0, totalCollectedCount - 1)
		end
		local rec = registeredEvidence[evId]
		if rec then
			rec.collected = false
		end
		local marker = registeredMarkers[evId]
		if marker and marker.prompt and marker.prompt.Parent then
			marker.prompt.Enabled = true
		end
	end

	for i = #collectedOrder, 1, -1 do
		if idSet[collectedOrder[i]] then
			table.remove(collectedOrder, i)
		end
	end
	for i = #findings, 1, -1 do
		if idSet[findings[i].id] then
			table.remove(findings, i)
		end
	end
end

function InvestigationService.CollectEvidence(evidenceId: string, player: Player?): boolean
	if type(evidenceId) ~= "string" or evidenceId == "" or #evidenceId > 64 then
		return false
	end
	if collectedEvidence[evidenceId] then
		return false
	end

	local marker = registeredMarkers[evidenceId]
	local rec = registeredEvidence[evidenceId]

	if player ~= nil then
		if not rec or not marker then
			return false
		end
		if not isPlayerWithinRange(player, marker.part, marker.maxDistance) then
			return false
		end
	elseif not rec then
		rec = {
			id = evidenceId,
			building = "Pos Satpam",
			title = evidenceId,
			collected = false,
		}
		registeredEvidence[evidenceId] = rec
		table.insert(registeredOrder, evidenceId)
	end

	assert(rec ~= nil, "EvidenceRecord must exist")
	collectedEvidence[evidenceId] = true
	rec.collected = true
	totalCollectedCount += 1
	table.insert(collectedOrder, evidenceId)

	if marker and marker.prompt and marker.prompt.Parent then
		marker.prompt.Enabled = false
	end

	appendFindingEntry({
		id = evidenceId,
		building = rec.building,
		title = rec.title,
		note = "Bukti terkumpul.",
		triggerType = "Evidence",
	})

	notificationSeq += 1
	lastNotification = string.format("🔍 Bukti Ditemukan [%s]: %s", rec.building, rec.title)
	return true
end

function InvestigationService.HandleTriggerInteraction(player: Player, triggerId: string): boolean
	if type(triggerId) ~= "string" or triggerId == "" or #triggerId > 64 then
		return false
	end

	local marker = registeredMarkers[triggerId]
	if not marker then
		return false
	end

	if marker.triggerType == "Evidence" then
		return InvestigationService.CollectEvidence(triggerId, player)
	end

	if not isPlayerWithinRange(player, marker.part, marker.maxDistance) then
		return false
	end

	if marker.triggerType == "AnomalyPoint" then
		if triggeredNonEvidence[triggerId] then
			return false
		end
		triggeredNonEvidence[triggerId] = true
		if marker.prompt and marker.prompt.Parent then
			marker.prompt.Enabled = false
		end
		appendFindingEntry({
			id = triggerId,
			building = marker.building,
			title = marker.title,
			note = "Anomali terdeteksi di lokasi.",
			triggerType = "AnomalyPoint",
		})
		notificationSeq += 1
		lastNotification = string.format("⚠️ Anomali Terdeteksi [%s]: %s", marker.building, marker.title)
		return true
	elseif marker.triggerType == "RoomEntry" then
		if triggeredNonEvidence[triggerId] then
			return false
		end
		triggeredNonEvidence[triggerId] = true
		appendFindingEntry({
			id = triggerId,
			building = marker.building,
			title = marker.title,
			note = "Area telah diperiksa.",
			triggerType = "RoomEntry",
		})
		notificationSeq += 1
		lastNotification = string.format("📍 Lokasi Diperiksa [%s]: %s", marker.building, marker.title)
		return true
	end

	return false
end

function InvestigationService.RecordFinding(_player: Player?, building: string, title: string, note: string): boolean
	local normBuilding = normalizeBuilding(building)
	local cleanTitle = sanitizeText(title, 96, "")
	local cleanNote = sanitizeText(note, 160, "")
	if cleanTitle == "" and cleanNote == "" then
		return false
	end
	if cleanTitle == "" then
		cleanTitle = "Temuan Lapangan"
	end

	local added = appendFindingEntry({
		id = "",
		building = normBuilding,
		title = cleanTitle,
		note = cleanNote,
		triggerType = "Manual",
	})
	if not added then
		return false
	end

	notificationSeq += 1
	lastNotification = string.format("📝 Temuan Dicatat [%s]: %s", normBuilding, cleanTitle)
	return true
end

function InvestigationService.GetProgressSummary(): InvestigationProgressSummary
	local collectedList: { EvidenceRecord } = {}
	for _, evId in ipairs(collectedOrder) do
		local rec = registeredEvidence[evId]
		if rec then
			table.insert(collectedList, {
				id = rec.id,
				building = rec.building,
				title = rec.title,
				collected = rec.collected,
			})
		end
	end

	local findingsCopy: { FindingEntry } = {}
	for _, f in ipairs(findings) do
		table.insert(findingsCopy, {
			id = f.id,
			building = f.building,
			title = f.title,
			note = f.note,
			triggerType = f.triggerType,
		})
	end

	return {
		collectedCount = totalCollectedCount,
		totalRegisteredCount = #registeredOrder,
		collectedEvidence = collectedList,
		findings = findingsCopy,
		lastNotification = lastNotification,
		notificationSeq = notificationSeq,
	}
end

return InvestigationService
