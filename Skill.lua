-- Colors node names in the minimap tooltip by your Herbalism / Mining skill, the same
-- way the game colors recipes. Blips only give us a name, so this goes by English names.

local _, ns = ...

local HERBS = {
	["Peacebloom"] = 1,
	["Silverleaf"] = 1,
	["Earthroot"] = 15,
	["Mageroyal"] = 50,
	["Briarthorn"] = 70,
	["Stranglekelp"] = 85,
	["Bruiseweed"] = 100,
	["Wild Steelbloom"] = 115,
	["Grave Moss"] = 120,
	["Kingsblood"] = 125,
	["Liferoot"] = 150,
	["Fadeleaf"] = 160,
	["Goldthorn"] = 170,
	["Khadgar's Whisker"] = 185,
	["Wintersbite"] = 195,
	["Firebloom"] = 205,
	["Purple Lotus"] = 210,
	["Arthas' Tears"] = 220,
	["Sungrass"] = 230,
	["Blindweed"] = 235,
	["Ghost Mushroom"] = 245,
	["Gromsblood"] = 250,
	["Golden Sansam"] = 260,
	["Dreamfoil"] = 270,
	["Mountain Silversage"] = 280,
	["Plaguebloom"] = 285,
	["Icecap"] = 290,
	["Bloodvine"] = 300,
	["Black Lotus"] = 300,
}

local ORES = {
	["Copper Vein"] = 1,
	["Tin Vein"] = 65,
	["Incendicite Mineral Vein"] = 65,
	["Silver Vein"] = 75,
	["Ooze Covered Silver Vein"] = 75,
	["Lesser Bloodstone Deposit"] = 75,
	["Iron Deposit"] = 125,
	["Indurium Mineral Vein"] = 150,
	["Gold Vein"] = 155,
	["Ooze Covered Gold Vein"] = 155,
	["Mithril Deposit"] = 175,
	["Ooze Covered Mithril Deposit"] = 175,
	["Truesilver Deposit"] = 230,
	["Ooze Covered Truesilver Deposit"] = 230,
	["Dark Iron Deposit"] = 230,
	["Small Thorium Vein"] = 245,
	["Ooze Covered Thorium Vein"] = 245,
	["Rich Thorium Vein"] = 275,
	["Ooze Covered Rich Thorium Vein"] = 275,
	["Hakkari Thorium Vein"] = 275,
}

local HERBALISM_LINE, MINING_LINE = 182, 186

-- skill above the requirement: orange always gives a point, gray never does
local function Color(skill, required)
	if skill < required then return "ff2020" end
	local over = skill - required
	if over < 25 then return "ff8040" end
	if over < 50 then return "ffff00" end
	if over < 100 then return "40bf40" end
	return "808080"
end

local function GetSkills()
	local herbalism, mining = 0, 0
	if GetProfessions and GetProfessionInfo then
		for _, index in pairs({ GetProfessions() }) do
			local _, _, rank, _, _, _, skillLine, modifier = GetProfessionInfo(index)
			if skillLine == HERBALISM_LINE then herbalism = rank + (modifier or 0) end
			if skillLine == MINING_LINE then mining = rank + (modifier or 0) end
		end
	end
	if herbalism == 0 and mining == 0 and GetNumSkillLines then
		for i = 1, GetNumSkillLines() do
			local name, isHeader, _, rank, _, modifier = GetSkillLineInfo(i)
			if not isHeader then
				if name == "Herbalism" then herbalism = rank + (modifier or 0) end
				if name == "Mining" then mining = rank + (modifier or 0) end
			end
		end
	end
	return herbalism, mining
end

local function Decorate(entry, herbalism, mining)
	-- keep the blip icon in front, look up the bare name
	local prefix = entry:match("^|T.-|t%s*") or ""
	local name = entry:sub(#prefix + 1):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	name = strtrim(name)
	local required = HERBS[name]
	local skill = herbalism
	if not required then
		required = ORES[name]
		skill = mining
	end
	if not required then return entry end
	local text = "|cff" .. Color(skill, required) .. name .. "|r"
	if skill < required then text = text .. " |cffff2020(" .. required .. ")|r" end
	return prefix .. text
end

local lastText = {}

local function Update(tooltip)
	if tooltip:GetOwner() ~= Minimap then return end
	local changed = false
	local herbalism, mining
	for i = 1, tooltip:NumLines() do
		local line = _G["GameTooltipTextLeft" .. i]
		local text = line and line:GetText()
		if text and ns.Readable(text) and text ~= lastText[i] then
			if not herbalism then herbalism, mining = GetSkills() end
			local entries = { strsplit("\n", text) }
			for j, entry in ipairs(entries) do entries[j] = Decorate(entry, herbalism, mining) end
			local decorated = table.concat(entries, "\n")
			lastText[i] = decorated
			if decorated ~= text then
				line:SetText(decorated)
				changed = true
			end
		end
	end
	if changed then tooltip:Show() end
end

GameTooltip:HookScript("OnShow", Update)
GameTooltip:HookScript("OnUpdate", Update)
GameTooltip:HookScript("OnHide", function() wipe(lastText) end)
