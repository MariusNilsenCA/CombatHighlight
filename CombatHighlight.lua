-- Switches the game's Self Highlight (Options > Combat) when you enter and leave combat.
-- The values are the same as the game's own dropdown: circle 1, outline 2, icon 4, added up.

local ADDON = "CombatHighlight"
local DEFAULTS = {
	inCombat = 2,  -- Outline
	outOfCombat = 0, -- Off
	minimapAngle = 225, -- degrees around the minimap
	minimapHidden = false,
}

local function ApplyHighlight(value)
	-- The same steps as the game's own Self Highlight setting.
	SetCVar("findYourselfAnywhere", value > 0)
	SetCVar("findYourselfModeIcon", bit.band(value, 4) ~= 0)
	SetCVar("findYourselfModeOutline", bit.band(value, 2) ~= 0)
	SetCVar("findYourselfModeCircle", bit.band(value, 1) ~= 0)
end

local function ApplyFor(inCombat)
	ApplyHighlight(inCombat and CombatHighlightDB.inCombat or CombatHighlightDB.outOfCombat)
end

local function IsInCombat()
	return UnitAffectingCombat("player") and true or false
end

-- The same choices, in the same order, as the game's dropdown.
local CHOICES = {
	{ 0, OFF },
	{ 1, SELF_HIGHLIGHT_MODE_CIRCLE },
	{ 2, SELF_HIGHLIGHT_MODE_OUTLINE },
	{ 4, SELF_HIGHLIGHT_MODE_ICON },
	{ 3, SELF_HIGHLIGHT_MODE_CIRCLE_AND_OUTLINE },
	{ 5, SELF_HIGHLIGHT_MODE_CIRCLE_AND_ICON },
	{ 6, SELF_HIGHLIGHT_MODE_OUTLINE_AND_ICON },
	{ 7, SELF_HIGHLIGHT_MODE_CIRCLE_OUTLINE_AND_ICON },
}

local function ChoiceIndex(value)
	for i, choice in ipairs(CHOICES) do
		if choice[1] == value then return i end
	end
	return 1
end

-- A small window of its own, opened with /chl. It is deliberately not in the game's
-- Options window: the Options window reading this addon's settings made closing it
-- block the controller action bar (ADDON_ACTION_FORBIDDEN).
local win

local function CreateWindow()
	win = CreateFrame("Frame", "CombatHighlightWindow", UIParent, "BackdropTemplate")
	win:SetSize(360, 140)
	win:SetPoint("CENTER")
	win:SetFrameStrata("DIALOG")
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	win:SetClampedToScreen(true)
	win:SetBackdrop({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
		edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		tile = true, tileSize = 32, edgeSize = 32,
		insets = { left = 11, right = 12, top = 12, bottom = 11 },
	})

	local title = win:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOP", 0, -18)
	title:SetText(ADDON)

	local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -6, -6)

	-- The open choice list, if any. Only one is open at a time.
	local openList

	local function AddRow(key, label, y, inCombat)
		local text = win:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		text:SetPoint("TOPLEFT", 24, y)
		text:SetText(label)

		-- A dropdown made of plain buttons. The game's own dropdown menus are not used:
		-- an addon's menu makes the controller UI block the action bar when it closes.
		local box = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
		box:SetSize(150, 24)
		box:SetPoint("TOPLEFT", 150, y + 5)
		local arrow = box:CreateTexture(nil, "OVERLAY")
		arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
		arrow:SetSize(20, 20)
		arrow:SetPoint("RIGHT", -2, 0)

		local list = CreateFrame("Frame", nil, box, "BackdropTemplate")
		list:SetFrameStrata("FULLSCREEN_DIALOG")
		list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
		list:SetSize(190, #CHOICES * 20 + 16)
		list:SetBackdrop({
			bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 16,
			insets = { left = 4, right = 4, top = 4, bottom = 4 },
		})
		list:SetBackdropColor(0, 0, 0, 0.95)
		list:Hide()
		list:SetScript("OnHide", function(self) if openList == self then openList = nil end end)

		local entries = {}

		local function Show()
			local current = ChoiceIndex(CombatHighlightDB[key])
			box:SetText(CHOICES[current][2])
			for i, entry in ipairs(entries) do
				entry.check:SetShown(i == current)
			end
		end

		local function Select(i)
			CombatHighlightDB[key] = CHOICES[i][1]
			Show()
			-- A change to the setting for the state you are in now shows at once.
			if IsInCombat() == inCombat then ApplyFor(inCombat) end
		end

		for i, choice in ipairs(CHOICES) do
			local entry = CreateFrame("Button", nil, list)
			entry:SetSize(182, 20)
			entry:SetPoint("TOPLEFT", 4, -8 - (i - 1) * 20)
			entry:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			entry.check = entry:CreateTexture(nil, "ARTWORK")
			entry.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
			entry.check:SetSize(18, 18)
			entry.check:SetPoint("LEFT", 2, 0)
			local label = entry:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
			label:SetPoint("LEFT", 22, 0)
			label:SetText(choice[2])
			entry:SetScript("OnClick", function()
				Select(i)
				list:Hide()
			end)
			entries[i] = entry
		end

		box:SetScript("OnClick", function()
			local wasOpen = list:IsShown()
			if openList then openList:Hide() end
			if not wasOpen then
				list:Show()
				openList = list
			end
		end)

		local function Step(delta)
			if openList then openList:Hide() end
			Select((ChoiceIndex(CombatHighlightDB[key]) - 1 + delta) % #CHOICES + 1)
		end

		local prev = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
		prev:SetSize(24, 22)
		prev:SetPoint("RIGHT", box, "LEFT", -2, 0)
		prev:SetText("<")
		prev:SetScript("OnClick", function() Step(-1) end)

		local nextButton = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
		nextButton:SetSize(24, 22)
		nextButton:SetPoint("LEFT", box, "RIGHT", 2, 0)
		nextButton:SetText(">")
		nextButton:SetScript("OnClick", function() Step(1) end)

		win:HookScript("OnShow", Show)
		Show()
	end

	win:HookScript("OnHide", function() if openList then openList:Hide() end end)

	AddRow("inCombat", "In combat", -58, true)
	AddRow("outOfCombat", "Out of combat", -96, false)

	tinsert(UISpecialFrames, "CombatHighlightWindow") -- closes with Escape
end

local function ToggleWindow()
	if not win then
		CreateWindow()
		win:Show()
	else
		win:SetShown(not win:IsShown())
	end
end

-- A button on the edge of the minimap. Click opens the window; drag moves it around the edge.
local minimapButton

local function PlaceMinimapButton()
	local angle = math.rad(CombatHighlightDB.minimapAngle)
	local radius = Minimap:GetWidth() / 2 + 5
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function CreateMinimapButton()
	local b = CreateFrame("Button", "CombatHighlightMinimapButton", Minimap)
	minimapButton = b
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("AnyUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local background = b:CreateTexture(nil, "BACKGROUND")
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	background:SetSize(20, 20)
	background:SetPoint("TOPLEFT", 7, -5)

	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetSize(22, 22)
	icon:SetPoint("TOPLEFT", 6, -4)
	icon:SetTexture("Interface\\AddOns\\CombatHighlight\\icon") -- a dark silhouette with a gold outline

	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")

	b:SetScript("OnClick", ToggleWindow)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			CombatHighlightDB.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
			PlaceMinimapButton()
		end)
	end)
	b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText(ADDON)
		GameTooltip:AddLine("Click: open settings", 1, 1, 1)
		GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
		GameTooltip:AddLine("/chl minimap: hide or show this button", 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)

	PlaceMinimapButton()
	b:SetShown(not CombatHighlightDB.minimapHidden)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:SetScript("OnEvent", function(_, event, arg)
	if event == "ADDON_LOADED" then
		if arg ~= ADDON then return end
		CombatHighlightDB = CombatHighlightDB or {}
		for key, value in pairs(DEFAULTS) do
			if CombatHighlightDB[key] == nil then CombatHighlightDB[key] = value end
		end
		CreateMinimapButton()
	elseif event == "PLAYER_REGEN_DISABLED" then
		ApplyFor(true)
	elseif event == "PLAYER_REGEN_ENABLED" then
		ApplyFor(false)
	else
		ApplyFor(IsInCombat())
	end
end)

-- /combathighlight or /chl opens the settings window. /chl minimap hides or shows the minimap button.
SLASH_COMBATHIGHLIGHT1 = "/combathighlight"
SLASH_COMBATHIGHLIGHT2 = "/chl"
SlashCmdList.COMBATHIGHLIGHT = function(msg)
	if strlower(strtrim(msg or "")) == "minimap" then
		CombatHighlightDB.minimapHidden = not CombatHighlightDB.minimapHidden
		minimapButton:SetShown(not CombatHighlightDB.minimapHidden)
		print(ADDON .. ": minimap button " .. (CombatHighlightDB.minimapHidden and "hidden" or "shown") .. ".")
	else
		ToggleWindow()
	end
end
