-- One time hello, so new folks know where to click. /mitm welcome brings it back.

local _, ns = ...

local popup = CreateFrame("Frame", "MinimapInTheMiddleWelcome", UIParent, "BackdropTemplate")
popup:SetSize(380, 150)
popup:SetFrameStrata("DIALOG")
popup:SetClampedToScreen(true)
popup:EnableMouse(true)
popup:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	edgeSize = 16,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
popup:SetBackdropColor(0, 0, 0, 0.85)
popup:SetBackdropBorderColor(1, 0.82, 0, 1)
popup:Hide()

local text = popup:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
text:SetPoint("TOPLEFT", 20, -20)
text:SetPoint("TOPRIGHT", -20, -20)
text:SetSpacing(3)
text:SetText("Sup bro! If you want your minimap in the middle, just click the spyglass on your minimap. I'll be hanging out there.")

local function Close()
	ns.db.welcomed = true
	popup:Hide()
end

local ok = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
ok:SetSize(110, 26)
ok:SetPoint("BOTTOMRIGHT", popup, "BOTTOM", -4, 18)
ok:SetText("OK")
ok:SetScript("OnClick", Close)

local customize = CreateFrame("Button", nil, popup, "UIPanelButtonTemplate")
customize:SetSize(110, 26)
customize:SetPoint("LEFT", ok, "RIGHT", 8, 0)
customize:SetText("Customize")
customize:SetScript("OnClick", function()
	Close()
	ns.OpenOptions()
end)

popup:SetPoint("CENTER", 0, 120)

function ns.ShowWelcome()
	popup:Show()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self)
	self:UnregisterAllEvents()
	if ns.db.welcomed then return end
	-- let the minimap and its button settle first
	C_Timer.After(3, ns.ShowWelcome)
end)
