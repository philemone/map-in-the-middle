-- Minimap in the Middle
--
-- Gathering blips are only ever drawn on the one Minimap frame, so the HUD just borrows it:
-- the Minimap moves to the screen center, its terrain goes transparent and non-gathering
-- tracking is switched off. Whatever was attached to the Minimap gets re-anchored to a
-- stand-in frame left in the corner.

local addonName, ns = ...

local Minimap = Minimap
-- raw widget methods, other addons like to hook the Minimap ones
local MinimapMT = getmetatable(Minimap).__index

local DEFAULTS = {
	size = 0.4, -- fraction of the shorter screen edge
	offsetX = 0,
	offsetY = 0,
	mapAlpha = 0.1, -- terrain only, blips stay opaque
	zoom = 0, -- 0 is the widest view
	rotate = true,
	hideOtherTracking = true,
	hideInCombat = false,
	hoverNames = true,
	edge = true,
	edgeThickness = 3,
	edgeAlpha = 0.15,
	edgeDashed = true,
	edgeDash = 2,
	edgeGap = 40,
	showButton = true,
	buttonAngle = 200,
}

local HERB_TRACKING_SPELL = 2383
local BUTTON_ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"

local active = false
local minimapState = {}
local movedObjects = {}
local disabledTracking = {}
local savedRotation
local hbdPins
local db
local hiddenObjects = {}
local sweepTicker

local function Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Minimap in the Middle:|r " .. msg)
end

local function Readable(value)
	if issecretvalue and issecretvalue(value) then return false end
	if canaccessvalue and not canaccessvalue(value) then return false end
	return true
end

local function ReadableNumber(value)
	if Readable(value) and type(value) == "number" and value == value then return value end
end

---------------------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------------------

local hud = CreateFrame("Frame", "MinimapInTheMiddleHUD", UIParent)
hud:SetPoint("CENTER")
hud:SetFrameStrata("BACKGROUND")
hud:EnableMouse(false)
hud:Hide()

-- never shown, HereBeDragons pins get parked here while the HUD is up
local pinSink = CreateFrame("Frame", nil, UIParent)
pinSink:SetSize(140, 140)
pinSink:SetPoint("CENTER")
pinSink:Hide()

-- sits where the Minimap used to be
local standIn = CreateFrame("Button", "MinimapInTheMiddleStandIn", UIParent)
standIn:Hide()
standIn:RegisterForClicks("LeftButtonUp")

do
	local mask = standIn:CreateMaskTexture()
	mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints()

	local bg = standIn:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.02, 0.05, 0.03, 0.85)
	bg:AddMaskTexture(mask)

	local title = standIn:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	title:SetPoint("BOTTOM", standIn, "CENTER", 0, 18)
	title:SetWidth(110)
	title:SetJustifyH("CENTER")
	title:SetText("Map's in\nthe middle, bro")
	title:SetTextColor(0.4, 1, 0.6)

	local arrow = standIn:CreateTexture(nil, "ARTWORK")
	arrow:SetTexture("Interface\\Minimap\\MinimapArrow")
	arrow:SetSize(32, 32)
	arrow:SetPoint("CENTER")
	standIn.arrow = arrow

	local coords = standIn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	coords:SetPoint("CENTER", 0, -24)
	standIn.coords = coords
end

local elapsedSinceUpdate = 0
standIn:SetScript("OnUpdate", function(self, elapsed)
	elapsedSinceUpdate = elapsedSinceUpdate + elapsed
	if elapsedSinceUpdate < 0.05 then return end
	elapsedSinceUpdate = 0

	local facing = ReadableNumber(GetPlayerFacing and GetPlayerFacing())
	if facing then
		self.arrow:SetRotation(facing)
		self.arrow:Show()
	else
		self.arrow:Hide()
	end

	local text = ""
	local mapID = C_Map.GetBestMapForUnit("player")
	if Readable(mapID) and mapID then
		local position = C_Map.GetPlayerMapPosition(mapID, "player")
		if position then
			local x, y = position:GetXY()
			x, y = ReadableNumber(x), ReadableNumber(y)
			if x and y and (x > 0 or y > 0) then
				text = string.format("%.1f, %.1f", x * 100, y * 100)
			end
		end
	end
	self.coords:SetText(text)
end)

standIn:SetScript("OnClick", function() MinimapInTheMiddle_Toggle() end)
standIn:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:AddLine("Minimap in the Middle")
	GameTooltip:AddLine("The minimap is on the HUD. Click to bring it back.", 1, 1, 1, true)
	GameTooltip:Show()
end)
standIn:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------------------

local button = CreateFrame("Button", "MinimapInTheMiddleButton", Minimap)
button:SetSize(31, 31)
button:SetFrameStrata("MEDIUM")
button:SetFrameLevel(8)
button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
button:RegisterForDrag("LeftButton")
button:SetHighlightTexture(136477) -- Interface\Minimap\UI-Minimap-ZoomButton-Highlight
button:Hide()

do
	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetSize(20, 20)
	background:SetPoint("TOPLEFT", 7, -5)
	background:SetTexture(136467) -- Interface\Minimap\UI-Minimap-Background

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(17, 17)
	icon:SetPoint("TOPLEFT", 7, -6)
	icon:SetTexture(BUTTON_ICON)
	icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	button.icon = icon

	-- vertex color can't go above 1, so brighten with an additive copy
	local glow = button:CreateTexture(nil, "ARTWORK", nil, 1)
	glow:SetAllPoints(icon)
	glow:SetTexture(BUTTON_ICON)
	glow:SetTexCoord(0.05, 0.95, 0.05, 0.95)
	glow:SetBlendMode("ADD")
	glow:SetAlpha(0.3)
	glow:Hide()
	button.glow = glow

	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	border:SetTexture(136430) -- Interface\Minimap\MiniMap-TrackingBorder
end

local function ButtonHost()
	return active and standIn or Minimap
end

local function PositionButton()
	local host = ButtonHost()
	local angle = math.rad(db.buttonAngle)
	local radius = host:GetWidth() / 2 + 5
	button:ClearAllPoints()
	button:SetPoint("CENTER", host, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
end

function ns.UpdateButton()
	if not db then return end
	if button:GetParent() ~= ButtonHost() then button:SetParent(ButtonHost()) end
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	PositionButton()
	button.glow:SetShown(active)
	button:SetShown(db.showButton)
	if ns.RefreshOptions then ns.RefreshOptions() end
end

local function FollowCursor()
	local host = ButtonHost()
	local cx, cy = host:GetCenter()
	if not cx then return end
	local scale = host:GetEffectiveScale()
	local x, y = GetCursorPosition()
	db.buttonAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
	PositionButton()
end

button:SetScript("OnDragStart", function(self)
	GameTooltip:Hide()
	self:SetScript("OnUpdate", FollowCursor)
end)
button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
button:SetScript("OnClick", function(_, mouseButton)
	if mouseButton == "RightButton" then
		ns.OpenOptions()
	else
		MinimapInTheMiddle_Toggle()
	end
end)
button:SetScript("OnEnter", function(self)
	if self:GetScript("OnUpdate") then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:AddLine("Minimap in the Middle")
	GameTooltip:AddLine(active and "HUD is on" or "HUD is off", 1, 1, 1)
	GameTooltip:AddLine("Left click: toggle HUD", 0.7, 0.7, 0.7)
	GameTooltip:AddLine("Right click: options", 0.7, 0.7, 0.7)
	GameTooltip:AddLine("Drag: move", 0.7, 0.7, 0.7)
	GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)

---------------------------------------------------------------------------------------
-- Moving Minimap attachments to the stand-in
---------------------------------------------------------------------------------------

local function GetPoints(obj)
	local points = {}
	for i = 1, obj:GetNumPoints() do
		points[i] = { obj:GetPoint(i) }
	end
	return points
end

local function SetPoints(obj, points, from, to)
	obj:ClearAllPoints()
	for _, p in ipairs(points) do
		local rel = p[2]
		if from and rel == from then rel = to end
		obj:SetPoint(p[1], rel, p[3], p[4], p[5])
	end
end

local function AnchoredTo(points, frame)
	for _, p in ipairs(points) do
		if p[2] == frame then return true end
	end
	return false
end

-- GatherMate node pins belong on the HUD, not in the corner
local function IsMapPin(obj)
	local name = obj.GetName and obj:GetName()
	return type(name) == "string" and name:find("^GatherMatePin") ~= nil
end

local function Relocate(obj)
	if movedObjects[obj] or obj == hud or obj == standIn or obj == Minimap or obj == pinSink or obj == button then return end
	if IsMapPin(obj) then return end
	if obj.IsForbidden and obj:IsForbidden() then return end
	if InCombatLockdown() and obj.IsProtected and obj:IsProtected() then return end

	local isChild = obj:GetParent() == Minimap
	local points = GetPoints(obj)
	local anchored = AnchoredTo(points, Minimap)
	if not isChild and not anchored then return end

	if isChild then obj:SetParent(standIn) end
	if anchored then SetPoints(obj, points, Minimap, standIn) end
	movedObjects[obj] = { isChild = isChild, anchored = anchored, points = points }
end

local function TryRelocate(obj)
	local ok, err = pcall(Relocate, obj)
	if not ok and ns.debug then Print("relocate failed: " .. tostring(err)) end
end

local function RelocateAll()
	TryRelocate(MinimapBackdrop)
	for _, child in ipairs({ Minimap:GetChildren() }) do TryRelocate(child) end
	for _, region in ipairs({ Minimap:GetRegions() }) do TryRelocate(region) end
	-- border, zone text, clock, addon frames...
	local scanned = {}
	for _, parent in ipairs({ Minimap:GetParent(), MinimapCluster, MinimapBackdrop, UIParent }) do
		if parent and not scanned[parent] then
			scanned[parent] = true
			for _, child in ipairs({ parent:GetChildren() }) do TryRelocate(child) end
			for _, region in ipairs({ parent:GetRegions() }) do TryRelocate(region) end
		end
	end
end

local function RestoreAll()
	for obj, record in pairs(movedObjects) do
		pcall(function()
			if record.isChild and obj:GetParent() == standIn then obj:SetParent(Minimap) end
			-- skip if somebody re-anchored it in the meantime
			if record.anchored and AnchoredTo(GetPoints(obj), standIn) then SetPoints(obj, record.points) end
		end)
	end
	wipe(movedObjects)
end

-- Some addons (LibDBIcon, MrGanksBattleText) re-anchor their buttons to the Minimap when
-- it resizes, so they'd end up orbiting the HUD. Hide anything that does that.
local function HideIfOnMinimap(obj)
	if hiddenObjects[obj] or obj == hud or obj == standIn or obj == Minimap or obj == pinSink or obj == button then return end
	if IsMapPin(obj) then return end
	if obj.IsForbidden and obj:IsForbidden() then return end
	if not AnchoredTo(GetPoints(obj), Minimap) then return end
	local record = { alpha = obj:GetAlpha() }
	if obj.IsMouseEnabled and not (InCombatLockdown() and obj.IsProtected and obj:IsProtected()) then
		record.mouse = obj:IsMouseEnabled()
		obj:EnableMouse(false)
	end
	obj:SetAlpha(0)
	hiddenObjects[obj] = record
end

local function SweepChildren(parent)
	for _, child in ipairs({ parent:GetChildren() }) do pcall(HideIfOnMinimap, child) end
	for _, region in ipairs({ parent:GetRegions() }) do pcall(HideIfOnMinimap, region) end
end

local function Sweep(full)
	SweepChildren(Minimap)
	SweepChildren(standIn)
	if full then
		SweepChildren(MinimapCluster)
		SweepChildren(UIParent)
	end
end

-- Pins sit on the Minimap, so they'd fade along with the terrain. Their own alpha
-- (GatherMate's icon alpha setting) is what should count.
local opaquePins = {}

local function KeepPinsOpaque()
	if not Minimap.SetIgnoreParentAlpha then return end
	for _, child in ipairs({ Minimap:GetChildren() }) do
		if not opaquePins[child] and IsMapPin(child) then
			child:SetIgnoreParentAlpha(true)
			opaquePins[child] = true
		end
	end
end

local function ReleasePins()
	for pin in pairs(opaquePins) do pin:SetIgnoreParentAlpha(false) end
	wipe(opaquePins)
end

local hookedGatherMate = false

local function HookGatherMate()
	if hookedGatherMate then return end
	local gatherMate = LibStub and LibStub("AceAddon-3.0", true)
	gatherMate = gatherMate and gatherMate:GetAddon("GatherMate2", true)
	local display = gatherMate and gatherMate:GetModule("Display", true)
	if not (display and display.UpdateMiniMap) then return end
	-- new pins show up here, catch them before they get drawn faded
	hooksecurefunc(display, "UpdateMiniMap", function()
		if active then KeepPinsOpaque() end
	end)
	hookedGatherMate = true
end

local function UnhideAll()
	for obj, record in pairs(hiddenObjects) do
		pcall(function()
			obj:SetAlpha(record.alpha)
			if record.mouse ~= nil then obj:EnableMouse(record.mouse) end
		end)
	end
	wipe(hiddenObjects)
end

local function SinkPins(sink)
	hbdPins = hbdPins or (LibStub and LibStub("HereBeDragons-Pins-2.0", true))
	if hbdPins and hbdPins.SetMinimapObject then
		pcall(hbdPins.SetMinimapObject, hbdPins, sink and pinSink or nil)
	end
end

---------------------------------------------------------------------------------------
-- Tracking
---------------------------------------------------------------------------------------

local function TrackingEntry(i)
	local name, isActive, kind, spellID
	local info = C_Minimap.GetTrackingInfo(i)
	if type(info) == "table" then
		name, isActive, kind, spellID = info.name, info.active, info.type, info.spellID
	else
		local _, _, act, category = C_Minimap.GetTrackingInfo(i)
		name, isActive, kind = info, act, category
	end
	local filterID
	if C_Minimap.GetTrackingFilter then
		local filter = C_Minimap.GetTrackingFilter(i)
		filterID = type(filter) == "table" and filter.filterID or nil
	end
	if not (Readable(name) and Readable(isActive) and Readable(kind) and Readable(spellID) and Readable(filterID)) then
		return nil
	end
	return name, (isActive == true or isActive == 1), kind, spellID, filterID
end

local function ShouldHide(kind, spellID, filterID)
	if spellID == HERB_TRACKING_SPELL then return false end
	local questFilter = Enum and Enum.MinimapTrackingFilter and Enum.MinimapTrackingFilter.QuestPOIs
	if questFilter and filterID == questFilter then return true end
	if not db.hideOtherTracking then return false end
	-- leave tracking spells alone (Find Herbs, Find Minerals, ...)
	local isSpell = kind == "spell" or (type(spellID) == "number" and spellID > 0)
	return not isSpell
end

local function DisableTracking()
	if not (C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.SetTracking) then return end
	for i = 1, C_Minimap.GetNumTrackingTypes() do
		local ok, name, isActive, kind, spellID, filterID = pcall(TrackingEntry, i)
		if ok and name and isActive and ShouldHide(kind, spellID, filterID) then
			if pcall(C_Minimap.SetTracking, i, false) then
				disabledTracking[#disabledTracking + 1] = { index = i, name = name }
			end
		end
	end
end

local function RestoreTracking()
	if not (C_Minimap and C_Minimap.SetTracking) then return end
	for _, entry in ipairs(disabledTracking) do
		local index = entry.index
		-- indexes can shift (new spell learned etc.), so match by name
		for i = 1, C_Minimap.GetNumTrackingTypes() do
			local ok, name = pcall(TrackingEntry, i)
			if ok and name == entry.name then index = i break end
		end
		pcall(C_Minimap.SetTracking, index, true)
	end
	wipe(disabledTracking)
end

---------------------------------------------------------------------------------------
-- Rotation
---------------------------------------------------------------------------------------

local function SetRotation(rotate)
	local value = rotate and "1" or "0"
	if GetCVar("rotateMinimap") ~= value then
		SetCVar("rotateMinimap", value)
		if Minimap_UpdateRotationSetting then Minimap_UpdateRotationSetting() end
	end
end

---------------------------------------------------------------------------------------
-- HUD
---------------------------------------------------------------------------------------

-- the ring is made of straight lines, each covering at most this many px of arc
local EDGE_MAX_PIECE = 16
local edge = CreateFrame("Frame", nil, hud)
edge:SetAllPoints(hud)
local edgeLines = {}

local function UpdateEdge()
	if not db.edge or db.edgeAlpha <= 0 then
		edge:Hide()
		return
	end
	edge:SetFrameLevel(Minimap:GetFrameLevel() + 5)
	local thickness = db.edgeThickness
	local radius = hud:GetWidth() / 2 - thickness / 2
	if radius <= 0 then
		edge:Hide()
		return
	end

	-- solid ring = one dash over the whole circle. Dashed pattern is stretched a bit
	-- so it closes without a cut-off dash.
	local periods, dashFraction = 1, 1
	if db.edgeDashed then
		local period = db.edgeDash + db.edgeGap
		periods = math.max(1, math.floor(2 * math.pi * radius / period + 0.5))
		dashFraction = db.edgeDash / period
	end
	local periodAngle = 2 * math.pi / periods
	local dashAngle = periodAngle * dashFraction
	local pieces = math.max(1, math.ceil(dashAngle * radius / EDGE_MAX_PIECE))
	local pieceAngle = dashAngle / pieces

	local used = 0
	for period = 0, periods - 1 do
		local dashStart = math.pi / 2 + period * periodAngle - dashAngle / 2
		for piece = 0, pieces - 1 do
			used = used + 1
			local line = edgeLines[used]
			if not line then
				line = edge:CreateLine(nil, "OVERLAY")
				edgeLines[used] = line
			end
			local a1 = dashStart + piece * pieceAngle
			local a2 = a1 + pieceAngle
			line:SetStartPoint("CENTER", edge, radius * math.cos(a1), radius * math.sin(a1))
			line:SetEndPoint("CENTER", edge, radius * math.cos(a2), radius * math.sin(a2))
			line:SetThickness(thickness)
			line:SetColorTexture(0.85, 0.85, 0.85, db.edgeAlpha)
			line:Show()
		end
	end
	for i = used + 1, #edgeLines do edgeLines[i]:Hide() end
	edge:Show()
end

local function ApplyLayout()
	local width, height = UIParent:GetSize()
	local size = math.floor(math.min(width, height) * db.size + 0.5)
	hud:SetSize(size, size)
	hud:ClearAllPoints()
	hud:SetPoint("CENTER", UIParent, "CENTER", db.offsetX, db.offsetY)
	MinimapMT.SetScale(Minimap, 1)
	MinimapMT.SetSize(Minimap, size, size)
	MinimapMT.SetAlpha(Minimap, db.mapAlpha)
	-- the check keeps MINIMAP_UPDATE_ZOOM from looping
	local zoom = math.min(db.zoom, Minimap:GetZoomLevels() - 1)
	if Minimap:GetZoom() ~= zoom then MinimapMT.SetZoom(Minimap, zoom) end
	UpdateEdge()
	C_Timer.After(0, function() if active then Sweep(false) end end)
end

local function OnMouseWheel(_, delta)
	local zoom = math.max(0, math.min(db.zoom + delta, Minimap:GetZoomLevels() - 1))
	if zoom == db.zoom then return end
	db.zoom = zoom
	MinimapMT.SetZoom(Minimap, zoom)
end

-- Alt held: take mouse motion for blip tooltips and the wheel for zoom, clicks still go
-- through to the world. Otherwise ignore the mouse completely, motion alone already
-- blocks world mouseover and the wheel would steal camera zoom.
local function UpdateHover()
	if not active then return end
	local alt = IsAltKeyDown()
	MinimapMT.EnableMouseWheel(Minimap, alt)
	if alt and db.hoverNames then
		MinimapMT.EnableMouse(Minimap, true)
		if Minimap.SetMouseClickEnabled then MinimapMT.SetMouseClickEnabled(Minimap, false) end
	else
		MinimapMT.EnableMouse(Minimap, false)
		if GameTooltip:GetOwner() == Minimap then GameTooltip:Hide() end
	end
end

local function Enable()
	if active then return end
	if FarmHud and FarmHud:IsShown() then
		Print("FarmHud is active. Close it first.")
		return
	end
	active = true

	local m = minimapState
	m.parent = Minimap:GetParent()
	m.points = GetPoints(Minimap)
	m.scale = Minimap:GetScale()
	m.width, m.height = Minimap:GetSize()
	m.strata = Minimap:GetFrameStrata()
	m.level = Minimap:GetFrameLevel()
	m.alpha = Minimap:GetAlpha()
	m.zoom = Minimap:GetZoom()
	m.mouse = Minimap:IsMouseEnabled()
	m.wheel = Minimap:IsMouseWheelEnabled()
	m.wheelScript = Minimap:GetScript("OnMouseWheel")

	standIn:SetParent(m.parent)
	standIn:SetScale(m.scale)
	standIn:SetSize(m.width, m.height)
	standIn:SetFrameStrata(m.strata)
	standIn:SetFrameLevel(m.level)
	SetPoints(standIn, m.points)
	standIn:Show()

	SinkPins(true)
	ns.UpdateButton()
	RelocateAll()

	MinimapMT.Hide(Minimap)
	MinimapMT.SetParent(Minimap, hud)
	MinimapMT.ClearAllPoints(Minimap)
	MinimapMT.SetPoint(Minimap, "CENTER", hud, "CENTER")
	MinimapMT.SetFrameStrata(Minimap, "BACKGROUND")
	MinimapMT.SetFrameLevel(Minimap, 1)
	MinimapMT.EnableMouse(Minimap, false)
	MinimapMT.EnableMouseWheel(Minimap, false)
	MinimapMT.SetScript(Minimap, "OnMouseWheel", OnMouseWheel)
	hud:Show()
	ApplyLayout()
	MinimapMT.Show(Minimap)

	savedRotation = GetCVar("rotateMinimap")
	SetRotation(db.rotate)
	DisableTracking()

	UpdateHover()
	HookGatherMate()
	KeepPinsOpaque()
	Sweep(true)
	sweepTicker = C_Timer.NewTicker(1, function()
		Sweep(false)
		KeepPinsOpaque()
	end)
end

local function Disable()
	if not active then return end
	active = false

	local m = minimapState
	MinimapMT.Hide(Minimap)
	MinimapMT.SetParent(Minimap, m.parent)
	MinimapMT.SetScale(Minimap, m.scale)
	MinimapMT.SetSize(Minimap, m.width, m.height)
	MinimapMT.SetFrameStrata(Minimap, m.strata)
	MinimapMT.SetFrameLevel(Minimap, m.level)
	MinimapMT.SetAlpha(Minimap, m.alpha)
	MinimapMT.EnableMouse(Minimap, m.mouse)
	if Minimap.SetMouseClickEnabled then MinimapMT.SetMouseClickEnabled(Minimap, m.mouse) end
	if GameTooltip:GetOwner() == Minimap then GameTooltip:Hide() end
	MinimapMT.EnableMouseWheel(Minimap, m.wheel)
	MinimapMT.SetScript(Minimap, "OnMouseWheel", m.wheelScript)
	MinimapMT.ClearAllPoints(Minimap)
	for _, p in ipairs(m.points) do MinimapMT.SetPoint(Minimap, unpack(p)) end
	MinimapMT.SetZoom(Minimap, math.min(m.zoom, Minimap:GetZoomLevels()))
	MinimapMT.Show(Minimap)
	hud:Hide()

	if sweepTicker then sweepTicker:Cancel() end
	sweepTicker = nil
	UnhideAll()
	ReleasePins()
	RestoreAll()
	SinkPins(false)
	standIn:Hide()
	ns.UpdateButton()

	if savedRotation then SetRotation(savedRotation == "1") end
	savedRotation = nil
	RestoreTracking()
	wipe(m)
end

local resumeAfterCombat = false

function MinimapInTheMiddle_Toggle()
	resumeAfterCombat = false
	if active then Disable() else Enable() end
end

function ns.ApplySettings()
	ns.UpdateButton()
	if not active then return end
	ApplyLayout()
	SetRotation(db.rotate)
	RestoreTracking()
	DisableTracking()
	UpdateHover()
end

ns.Toggle = MinimapInTheMiddle_Toggle
ns.Print = Print
ns.button = button
ns.IsActive = function() return active end
ns.DEFAULTS = DEFAULTS

---------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("MINIMAP_UPDATE_ZOOM")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("DISPLAY_SIZE_CHANGED")
events:RegisterEvent("UI_SCALE_CHANGED")
events:RegisterEvent("PLAYER_LOGOUT")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("MODIFIER_STATE_CHANGED")
events:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= addonName then return end
		MinimapInTheMiddleDB = MinimapInTheMiddleDB or {}
		for key, value in pairs(DEFAULTS) do
			if MinimapInTheMiddleDB[key] == nil then MinimapInTheMiddleDB[key] = value end
		end
		db = MinimapInTheMiddleDB
		ns.db = db
		if ns.OnLoaded then ns.OnLoaded() end
		ns.UpdateButton()
	elseif event == "PLAYER_REGEN_DISABLED" then
		if active and db.hideInCombat then
			Disable()
			resumeAfterCombat = true
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		if resumeAfterCombat then
			resumeAfterCombat = false
			Enable()
		end
	elseif event == "MODIFIER_STATE_CHANGED" then
		if active then UpdateHover() end
	elseif event == "PLAYER_LOGOUT" then
		-- put rotation and tracking back before they get saved
		Disable()
	elseif active then
		-- zoom resets indoors/after loading screens, UI scale changes the size
		ApplyLayout()
	end
end)

---------------------------------------------------------------------------------------
-- Slash commands and key binding labels
---------------------------------------------------------------------------------------

BINDING_HEADER_MINIMAPINTHEMIDDLE = "Minimap in the Middle"
BINDING_NAME_MINIMAPINTHEMIDDLE_TOGGLE = "Toggle HUD"

SLASH_MINIMAPINTHEMIDDLE1 = "/minimapinthemiddle"
SLASH_MINIMAPINTHEMIDDLE2 = "/mitm"
SlashCmdList.MINIMAPINTHEMIDDLE = function(msg)
	msg = strtrim(msg or ""):lower()
	if msg == "config" or msg == "options" then
		ns.OpenOptions()
	elseif msg == "debug" then
		ns.debug = not ns.debug
		Print("debug " .. (ns.debug and "on" or "off"))
	elseif msg == "welcome" then
		ns.ShowWelcome()
	elseif msg == "" or msg == "toggle" then
		MinimapInTheMiddle_Toggle()
	else
		Print("/mitm - toggle the HUD, /mitm config - options")
	end
end
