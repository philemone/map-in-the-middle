-- One time hello next to the minimap button, so new folks know where to click.

local _, ns = ...

local popup = CreateFrame("Frame", "MinimapInTheMiddleWelcome", UIParent, "BackdropTemplate")
popup:SetSize(240, 92)
popup:SetFrameStrata("DIALOG")
popup:SetClampedToScreen(true)
popup:EnableMouse(true)
popup:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	edgeSize = 12,
	insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
popup:SetBackdropColor(0, 0, 0, 0.85)
popup:SetBackdropBorderColor(1, 0.82, 0, 1)
popup:Hide()

local text = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
text:SetPoint("TOPLEFT", 10, -10)
text:SetPoint("TOPRIGHT", -10, -10)
text:SetJustifyH("LEFT")
text:SetText("Sup bro! If you want your minimap in the middle, just click the spyglass on your minimap. I'll be hanging out there.")

local function Close()
	ns.db.welcomed = true
	popup:Hide()
end

local ok = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
ok:SetSize(70, 20)
ok:SetPoint("BOTTOMLEFT", 10, 10)
ok:SetText("OK")
ok:SetScript("OnClick", Close)

local customize = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
customize:SetSize(90, 20)
customize:SetPoint("LEFT", ok, "RIGHT", 6, 0)
customize:SetText("Customize")
customize:SetScript("OnClick", function()
	Close()
	ns.OpenOptions()
end)

local function Show()
	popup:ClearAllPoints()
	if ns.button:IsVisible() then
		popup:SetPoint("TOPRIGHT", ns.button, "BOTTOMLEFT", 4, 4)
	else
		popup:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT", 0, -20)
	end
	popup:Show()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self)
	self:UnregisterAllEvents()
	if ns.db.welcomed then return end
	-- let the minimap and its button settle first
	C_Timer.After(3, Show)
end)
