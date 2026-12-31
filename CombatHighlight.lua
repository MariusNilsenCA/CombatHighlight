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
local openList -- the open choice list, if any. Only one is open at a time.

--------------------------------------------------------------------------------------------------
-- Controller support (the game's controller UI)
--
-- With the controller UI the cursor only reaches windows that the game's focus manager
-- (GamepadMode.FrameControlsManager) knows about. The window joins it as Sorted's and LOF's do:
-- the D-pad moves the cursor, A clicks, B closes an open list, then the window.
-- Only the functions the game opened to addons are called, in pcall and never in combat;
-- nothing is written into the game's tables.
--------------------------------------------------------------------------------------------------

local GP = { registered = false }
local PAD_LEFT, PAD_RIGHT = "PADDLEFT", "PADDRIGHT"

local function InCombat()
	return InCombatLockdown and InCombatLockdown()
end

function GP.IsEnabled()
	local util = _G.InputUtil
	if not (util and util.IsGamepadUIEnabled) then return false end
	local ok, on = pcall(util.IsGamepadUIEnabled)
	return ok and on == true
end

local function Manager()
	return _G.GamepadMode and _G.GamepadMode.FrameControlsManager
end

-- Puts the controller cursor on a button of the window.
function GP.Select(button)
	local nav = _G.SmartNavigation
	if not (GP.registered and button and nav and nav.SetTargetButtonForFrame) or InCombat() then return end
	C_Timer.After(0, function()
		if GP.registered and button:IsVisible() and not InCombat() then
			pcall(nav.SetTargetButtonForFrame, nav, win, button)
		end
	end)
end

-- The window's buttons changed (a list opened or closed): the cursor learns them.
function GP.Refresh(button)
	local nav = _G.SmartNavigation
	if not (GP.registered and nav and nav.RefreshButtonGroups) or InCombat() then return end
	C_Timer.After(0, function()
		if not GP.registered or InCombat() then return end
		pcall(nav.RefreshButtonGroups, nav, win)
		if button and button:IsVisible() then
			pcall(nav.SetTargetButtonForFrame, nav, win, button)
		end
	end)
end

-- As in the game's Options window: up and down move between the rows, left and right change
-- the choice of the row the cursor is on, A opens its list.
local prepared
local function Prepare()
	if prepared then return end
	prepared = true
	local ignoreInput = _G.SmartNavigation_AddIgnoreInputNavigationOverride
	local dirs = _G.SMART_NAV_INPUT_DIRECTION
	local markIgnored = _G.SmartNavigation_MarkFrameIgnored
	for _, box in ipairs(win.boxes) do
		-- Left and right keep the cursor on the row; the catcher below changes the choice.
		if ignoreInput and dirs then
			pcall(ignoreInput, box, dirs.LEFT)
			pcall(ignoreInput, box, dirs.RIGHT)
		end
		-- The < and > buttons are for the mouse: the cursor skips them.
		if markIgnored then
			pcall(markIgnored, box.prev)
			pcall(markIgnored, box.next)
			pcall(markIgnored, box.box)   -- (the field: the cursor stays on the row's name)
		end
		box.OnSmartNavSelect = function(self) GP.current = self end
		box.OnSmartNavDeselect = function(self) if GP.current == self then GP.current = nil end end
	end

	-- Reads the D-pad while the window has the controller. Every press still reaches the game.
	local catcher = CreateFrame("Frame", nil, win)
	catcher:SetScript("OnGamePadButtonDown", function(self, key)
		if (key == PAD_LEFT or key == PAD_RIGHT) and GP.current and not openList and GP.current:IsVisible() then
			GP.current.Step(key == PAD_LEFT and -1 or 1)
		end
	end)
	catcher:Hide()
	GP.catcher = catcher
end

function GP.Register()
	if GP.registered or not win or not win:IsShown() or InCombat() or not GP.IsEnabled() then return end
	local manager = Manager()
	if not (manager and manager.FrameShown) then return end
	Prepare()
	if pcall(manager.FrameShown, manager, win) then
		GP.registered = true
		GP.catcher:Show()
		GP.catcher:EnableGamePadButton(true)
		GP.catcher:SetPropagateKeyboardInput(true)
		GP.Select(win.boxes[1])
	end
end

function GP.Unregister()
	if not GP.registered or InCombat() then return end
	local manager = Manager()
	if manager and manager.FrameHidden then pcall(manager.FrameHidden, manager, win) end
	GP.registered = false
	GP.current = nil
	if GP.catcher then
		GP.catcher:EnableGamePadButton(false)
		GP.catcher:Hide()
	end
end

-- B: closes an open list (the cursor goes back to its button), else the window.
local function CloseHandler(frame)
	if openList then
		local box = openList.box
		openList:Hide()
		GP.Refresh(box.row or box)
	else
		frame:Hide()
	end
	return true
end

local function CreateWindow()
	win = CreateFrame("Frame", "CombatHighlightWindow", UIParent, "BackdropTemplate")
	win:SetSize(430, 140)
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

	win.boxes = {}

	-- the Settings panel's look (as in CameraCompass): yellow square arrows and the grey drop-down field
	local function HasAtlas(name) return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) end
	local function Arrow(dir)   -- dir: "back" or "next"
		local ok, b = pcall(CreateFrame, "Button", nil, win, "WowStyle2IconButtonTemplate")
		if ok and b and HasAtlas("common-dropdown-icon-" .. dir) then
			b.normalAtlas, b.disabledAtlas = "common-dropdown-icon-" .. dir, "common-dropdown-icon-" .. dir .. "-disabled"
			if b.OnButtonStateChanged then b:OnButtonStateChanged() end
			return b
		end
		b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
		b:SetSize(24, 22)
		b:SetText(dir == "back" and "<" or ">")
		return b
	end
	local function Field()   -- Blizzard's grey drop-down field; only its look: our own list opens
		local ok, dd = pcall(CreateFrame, "DropdownButton", nil, win, "WowStyle2DropdownTemplate")
		if ok and dd then
			dd:SetScript("OnMouseDown", nil)   -- (Blizzard's menu does not open)
			dd:SetScript("OnMouseUp", nil)
			local fs = dd.Text
			if not fs then
				fs = dd:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
				fs:SetPoint("CENTER")
			end
			dd.label = fs
			return dd
		end
		local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
		local arrow = b:CreateTexture(nil, "OVERLAY")
		arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
		arrow:SetSize(20, 20)
		arrow:SetPoint("RIGHT", -2, 0)
		b.label = b:GetFontString()
		return b
	end

	local function AddRow(key, label, y, inCombat)
		local text = win:CreateFontString(nil, "ARTWORK", "GameFontNormal")   -- (gold, as in Blizzard's Options)
		text:SetPoint("TOPLEFT", 60, y)   -- (room for the controller's cursor at its left)
		text:SetText(label)
		-- the controller's cursor sits on the row's name ("In combat"), as in Blizzard's Options
		local row = CreateFrame("Button", nil, win)
		row:SetPoint("LEFT", text, "LEFT", -14, 0)   -- (the cursor sits left of the name, not on it)
		row:SetSize(text:GetStringWidth() + 18, 24)

		-- A dropdown made of plain buttons. The game's own dropdown menus are not used:
		-- an addon's menu makes the controller UI block the action bar when it closes.
		local box = Field()
		box:SetSize(150, 26)
		box:SetPoint("TOPLEFT", 200, y + 6)

		-- (the window's child, not the field's: the cursor skips the field and everything in it)
		local list = CreateFrame("Frame", nil, win, "BackdropTemplate")
		list.box = box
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
			if box.label then box.label:SetText(CHOICES[current][2]) else box:SetText(CHOICES[current][2]) end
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
				GP.Refresh(row)
			end)
			entries[i] = entry
		end

		box:SetScript("OnClick", function()
			local wasOpen = list:IsShown()
			if openList then openList:Hide() end
			if not wasOpen then
				list:Show()
				openList = list
				GP.Refresh(entries[ChoiceIndex(CombatHighlightDB[key])])
			else
				GP.Refresh(row)
			end
		end)
		box.row = row
		row:SetScript("OnClick", function() box:Click() end)
		tinsert(win.boxes, row)

		local function Step(delta)
			if openList then openList:Hide() end
			Select((ChoiceIndex(CombatHighlightDB[key]) - 1 + delta) % #CHOICES + 1)
		end

		local prev = Arrow("back")
		prev:SetPoint("RIGHT", box, "LEFT", -4, 0)
		prev:SetScript("OnClick", function() Step(-1) end)

		local nextButton = Arrow("next")
		nextButton:SetPoint("LEFT", box, "RIGHT", 4, 0)
		nextButton:SetScript("OnClick", function() Step(1) end)
		row.prev, row.next, row.Step, row.box = prev, nextButton, Step, box

		win:HookScript("OnShow", Show)
		box:HookScript("OnShow", Show)   -- (after the field's own OnShow, which may set its text)
		Show()
	end

	win:HookScript("OnHide", function()
		if openList then openList:Hide() end
		GP.Unregister()
	end)
	win:HookScript("OnShow", GP.Register)
	win.SmartNavigationCloseHandler = CloseHandler

	AddRow("inCombat", "In combat", -58, true)
	AddRow("outOfCombat", "Out of combat", -96, false)

	tinsert(UISpecialFrames, "CombatHighlightWindow") -- closes with Escape
end

local function ToggleWindow()
	if not win then
		CreateWindow()
		win:Show()
		GP.Register() -- the first OnShow came before the hook was set
	else
		win:SetShown(not win:IsShown())
	end
end

-- A page in the game's Options > AddOns list, made of plain frames like TriggerBar's. It only shows
-- the choices and a button that opens the settings window: the game's own setting controls are not
-- used, because they made closing Options block the controller action bar.
local function ChoiceName(value)
	return CHOICES[ChoiceIndex(value)][2]
end

local function RegisterOptionsPanel()
	local panel = CreateFrame("Frame")
	panel.name = ADDON
	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText(ADDON)

	local about = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	about:SetPoint("TOPLEFT", 16, -48)
	about:SetWidth(560)
	about:SetJustifyH("LEFT")
	about:SetText("Uses one Self Highlight in combat and another out of combat.")

	local current = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	current:SetPoint("TOPLEFT", about, "BOTTOMLEFT", 0, -16)
	current:SetJustifyH("LEFT")
	current:SetSpacing(4)

	local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	open:SetSize(200, 26)
	open:SetPoint("TOPLEFT", current, "BOTTOMLEFT", 0, -16)
	open:SetText("Open settings window")
	open:SetScript("OnClick", function()
		ToggleWindow()
		if win:IsShown() then win:Raise() end
	end)

	local hint = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	hint:SetPoint("TOPLEFT", open, "BOTTOMLEFT", 0, -10)
	hint:SetText("Also: the minimap button, /chl, or a key in Key Bindings > AddOns > CombatHighlight.")

	panel:HookScript("OnShow", function()
		current:SetText(("In combat:  |cffffffff%s|r\nOut of combat:  |cffffffff%s|r"):format(
			ChoiceName(CombatHighlightDB.inCombat), ChoiceName(CombatHighlightDB.outOfCombat)))
	end)

	pcall(function()
		if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
			Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, ADDON))
		elseif InterfaceOptions_AddCategory then
			InterfaceOptions_AddCategory(panel)
		end
	end)
end

-- Key Bindings > AddOns > CombatHighlight (a controller button works too).
BINDING_HEADER_COMBATHIGHLIGHT = ADDON
BINDING_NAME_COMBATHIGHLIGHT_TOGGLE = "Open or close the settings window"
CombatHighlight_ToggleWindow = ToggleWindow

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
		RegisterOptionsPanel()
	elseif event == "PLAYER_REGEN_DISABLED" then
		ApplyFor(true)
		-- The game refuses the controller calls in combat: the window leaves the focus manager
		-- (it stays open for the mouse) and rejoins when combat ends.
		if GP.registered then
			GP.Unregister()
			GP.rejoin = true
		end
	elseif event == "PLAYER_REGEN_ENABLED" then
		ApplyFor(false)
		if GP.rejoin then
			GP.rejoin = nil
			GP.Register()
		end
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
