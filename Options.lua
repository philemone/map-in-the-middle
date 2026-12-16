-- Own movable window instead of the Blizzard panel, which sits on top of the HUD.

local _, ns = ...

local NAME = "Minimap in the Middle"
local COLUMN_WIDTH = 260
local LEFT_X, RIGHT_X = 18, 318

local window = CreateFrame("Frame", "MinimapInTheMiddleOptions", UIParent, "BasicFrameTemplateWithInset")
window:SetSize(600, 640)
window:SetPoint("CENTER")
window:SetFrameStrata("DIALOG")
window:SetToplevel(true)
window:SetClampedToScreen(true)
window:SetMovable(true)
window:EnableMouse(true)
window:RegisterForDrag("LeftButton")
window:Hide()
tinsert(UISpecialFrames, window:GetName())

window:SetScript("OnDragStart", function(self) self:StartMoving() end)
window:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	local point, _, relativePoint, x, y = self:GetPoint(1)
	ns.db.optionsPosition = { point, relativePoint, x, y }
end)

local windowTitle = window:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
windowTitle:SetPoint("TOP", 0, -6)
windowTitle:SetText(NAME)

local controls = {}

local function RefreshAll()
	for _, control in ipairs(controls) do control:Refresh() end
end

local subtitle = window:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
subtitle:SetPoint("TOPLEFT", LEFT_X, -36)
subtitle:SetWidth(600 - 2 * LEFT_X)
subtitle:SetJustifyH("LEFT")
subtitle:SetText("Shows the minimap as a transparent HUD in the middle of the screen with only gathering dots. Toggle with /mitm, the minimap button or a key binding (Key Bindings > AddOns). Drag this window to move it.")

local function Percent(value)
	return math.floor(value * 100 + 0.5) .. "%"
end

local function Pixels(value)
	return value .. " px"
end

local function Header(text, x)
	local header = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	header:SetPoint("TOPLEFT", subtitle, "BOTTOMLEFT", x - LEFT_X, -18)
	header:SetText(text)
	return header
end

local function Hint(text, anchor, x, y)
	local hint = window:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", x, y)
	hint:SetWidth(COLUMN_WIDTH - x)
	hint:SetJustifyH("LEFT")
	hint:SetText(text)
	return hint
end

-- checkboxes get a -2 x offset, their texture has some padding built in
local function Slider(key, label, minValue, maxValue, step, anchor, xOffset, yOffset, format)
	format = format or Percent
	local name = "MinimapInTheMiddleOption_" .. key
	local slider = CreateFrame("Slider", name, window, "OptionsSliderTemplate")
	slider:SetWidth(COLUMN_WIDTH)
	slider:SetHeight(16)
	slider:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", xOffset, yOffset)
	slider:SetMinMaxValues(minValue, maxValue)
	slider:SetValueStep(step)
	slider:SetObeyStepOnDrag(true)
	_G[name .. "Low"]:SetText(format(minValue))
	_G[name .. "High"]:SetText(format(maxValue))
	local text = _G[name .. "Text"]

	local function UpdateLabel(value)
		text:SetText(label .. ": " .. format(value))
	end

	slider:SetScript("OnValueChanged", function(_, value)
		value = math.floor(value / step + 0.5) * step
		UpdateLabel(value)
		if ns.db and ns.db[key] ~= value then
			ns.db[key] = value
			ns.ApplySettings()
		end
	end)
	slider.Refresh = function(self)
		self:SetValue(ns.db[key])
		UpdateLabel(ns.db[key])
		local enabled = not self.dependsOn or ns.db[self.dependsOn]
		self:SetAlpha(enabled and 1 or 0.4)
	end
	controls[#controls + 1] = slider
	return slider
end

local function Check(key, label, anchor, xOffset, yOffset)
	local check = CreateFrame("CheckButton", "MinimapInTheMiddleOption_" .. key, window, "UICheckButtonTemplate")
	check:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", xOffset, yOffset)
	local text = check.Text or check.text or _G[check:GetName() .. "Text"]
	text:SetFontObject("GameFontHighlight")
	text:SetText(label)
	check:SetScript("OnClick", function(self)
		ns.db[key] = self:GetChecked() and true or false
		ns.ApplySettings()
		RefreshAll()
	end)
	check.Refresh = function(self) self:SetChecked(ns.db[key]) end
	controls[#controls + 1] = check
	return check
end

-- left column
local hudHeader = Header("HUD", LEFT_X)
local size = Slider("size", "HUD size", 0.3, 1.0, 0.05, hudHeader, 0, -24)
local alpha = Slider("mapAlpha", "Map opacity", 0.0, 1.0, 0.05, size, 0, -40)
local alphaHint = Hint("0% leaves only the herb dots, 100% shows the full map.", alpha, 0, -16)
local rotate = Check("rotate", "Rotate with the player", alphaHint, -2, -12)
local tracking = Check("hideOtherTracking", "Hide other tracking", rotate, 0, -2)
local trackingHint = Hint("Flight masters, vendors and similar. Quest areas are always hidden. Everything comes back when the HUD closes.", tracking, 30, 2)
local hideInCombat = Check("hideInCombat", "Hide in combat", trackingHint, -30, -10)
local hoverNames = Check("hoverNames", "Hold Alt to see plant names", hideInCombat, 0, -2)
local showButton = Check("showButton", "Show minimap button", hoverNames, 0, -2)
Hint("Alt + mouse wheel over the map zooms in and out.", showButton, 30, 2)

-- right column
local edgeHeader = Header("Map edge", RIGHT_X)
local edge = Check("edge", "Draw a ring around the HUD", edgeHeader, -2, -6)
local edgeThickness = Slider("edgeThickness", "Edge thickness", 1, 10, 1, edge, 2, -24, Pixels)
local edgeAlpha = Slider("edgeAlpha", "Edge opacity", 0.05, 1.0, 0.05, edgeThickness, 0, -40)
local edgeDashed = Check("edgeDashed", "Dashed", edgeAlpha, -2, -24)
local edgeDash = Slider("edgeDash", "Dash length", 2, 40, 1, edgeDashed, 2, -24, Pixels)
edgeDash.dependsOn = "edgeDashed"
local edgeGap = Slider("edgeGap", "Gap between dashes", 2, 40, 1, edgeDash, 0, -40, Pixels)
edgeGap.dependsOn = "edgeDashed"

local positionHeader = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
positionHeader:SetPoint("TOPLEFT", edgeGap, "BOTTOMLEFT", 0, -28)
positionHeader:SetText("Position (offset from screen center)")
local offsetX = Slider("offsetX", "Horizontal", -700, 700, 5, positionHeader, 0, -24, Pixels)
Slider("offsetY", "Vertical", -400, 400, 5, offsetX, 0, -40, Pixels)

local toggle = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
toggle:SetSize(140, 24)
-- room for a two-line tip below
toggle:SetPoint("BOTTOMLEFT", LEFT_X - 2, 72)
toggle:SetScript("OnClick", function(self)
	ns.Toggle()
	self:Refresh()
end)
toggle.Refresh = function(self)
	self:SetText(ns.IsActive() and "Hide HUD" or "Show HUD")
end
controls[#controls + 1] = toggle

local reset = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
reset:SetSize(140, 24)
reset:SetPoint("LEFT", toggle, "RIGHT", 12, 0)
reset:SetText("Defaults")
reset:SetScript("OnClick", function()
	for key, value in pairs(ns.DEFAULTS) do ns.db[key] = value end
	ns.ApplySettings()
	RefreshAll()
end)

local TIPS = {
	"You don't have to cook pasta, but it will be crunchy and sad.",
	"Herbs and ore cannot be gathered while you are dead. Try being alive.",
	"Peacebloom does not run away. There is no need to sneak up on it.",
	"Standing in fire is warm, but generally not recommended.",
	"If you can't find an herb or a vein, it is probably somewhere else.",
	"Walking into a wall for a long time will not move the wall.",
	"Pancakes are not herbs. Gathering pancakes is not supported.",
	"The minimap is in the middle. The middle is where the minimap is.",
	"You can gather herbs and ore faster by gathering them with more speed.",
	"Your mount does not need herbs. It just wants them.",
	"Herbs and ore are free. Your time is also free, apparently.",
	"Earthroot grows in the earth. The name is a hint.",
	"Jumping does not make you mine faster, but it feels like it does.",
	"Murlocs cannot read this tip. Neither can most gnolls.",
	"Taking the long way around is longer. Taking the short way around is shorter.",
	"Ore nodes are not herbs, no matter how hard you look at them.",
	"Swimming is like walking, but wetter.",
	"The world map is bigger than the minimap. That is why it is called the world map.",
	"Night falls every night. This is normal.",
	"A node gathered today is a node you don't have to gather tomorrow.",
	"If someone gathers your node first, it was never your node.",
}

local tipBox = CreateFrame("Frame", nil, window, "BackdropTemplate")
tipBox:SetPoint("BOTTOMLEFT", LEFT_X - 4, 14)
tipBox:SetPoint("BOTTOMRIGHT", -(LEFT_X - 4), 14)
tipBox:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	edgeSize = 12,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
tipBox:SetBackdropColor(0, 0, 0, 0.6)
tipBox:SetBackdropBorderColor(1, 0.82, 0, 1)

local tip = tipBox:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
tip:SetPoint("LEFT", 12, 0)
tip:SetPoint("RIGHT", -12, 0)
tip:SetJustifyH("CENTER")

-- Shuffled deck saved in the db, so tips don't repeat until all of them were shown,
-- reloads included.
local function NewDeck(lastShown)
	local deck = {}
	for i = 1, #TIPS do deck[i] = i end
	for i = #deck, 2, -1 do
		local j = math.random(i)
		deck[i], deck[j] = deck[j], deck[i]
	end
	if deck[1] == lastShown and #deck > 1 then
		deck[1], deck[#deck] = deck[#deck], deck[1]
	end
	return deck
end

local function NextTip()
	local state = ns.db.tips
	-- tips list changed, reshuffle
	if type(state) ~= "table" or type(state.deck) ~= "table" or #state.deck ~= #TIPS then
		state = { deck = NewDeck(), position = 0 }
	end
	if state.position >= #state.deck then
		state.deck = NewDeck(state.deck[state.position])
		state.position = 0
	end
	state.position = state.position + 1
	ns.db.tips = state
	return TIPS[state.deck[state.position]]
end

local function ShowNextTip()
	tip:SetText("|cffffd100Tip:|r " .. NextTip())
	tipBox:SetHeight(math.ceil(tip:GetStringHeight()) + 20)
end

window:SetScript("OnShow", function()
	RefreshAll()
	ShowNextTip()
end)

function ns.RefreshOptions()
	toggle:Refresh()
end

local function RestorePosition()
	local saved = ns.db.optionsPosition
	window:ClearAllPoints()
	if saved then
		window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		window:SetPoint("CENTER")
	end
end

-- Esc > Options > AddOns entry, just opens the window
local stub = CreateFrame("Frame")
stub.name = NAME

do
	local stubTitle = stub:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	stubTitle:SetPoint("TOPLEFT", 16, -16)
	stubTitle:SetText(NAME)

	local stubText = stub:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	stubText:SetPoint("TOPLEFT", stubTitle, "BOTTOMLEFT", 0, -8)
	stubText:SetText("Settings live in their own window, so you can move it away from the HUD.")

	local open = CreateFrame("Button", nil, stub, "UIPanelButtonTemplate")
	open:SetSize(180, 24)
	open:SetPoint("TOPLEFT", stubText, "BOTTOMLEFT", 0, -16)
	open:SetText("Open settings")
	open:SetScript("OnClick", function()
		if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
		if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
		window:Show()
	end)
end

function ns.OnLoaded()
	RestorePosition()
	if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
		Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(stub, stub.name))
	elseif InterfaceOptions_AddCategory then
		InterfaceOptions_AddCategory(stub)
	end
end

function ns.OpenOptions()
	if window:IsShown() then
		window:Hide()
	else
		window:Show()
	end
end
