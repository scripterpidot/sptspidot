-- Enhanced Macro - SPTS
-- Default baseline: 1024x768 @ 75Hz | Toggle UI: Delete (configurable in Settings)

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local VirtualInputManager = nil
pcall(function()
	VirtualInputManager = game:GetService("VirtualInputManager")
end)

local CopyToClipboard = setclipboard or toclipboard or set_clipboard or nil

local LocalPlayer = Players.LocalPlayer

local SCARLET = Color3.fromRGB(255, 36, 0) -- #FF2400
local BG_MAIN = Color3.fromRGB(14, 14, 16)
local BG_HEADER = Color3.fromRGB(22, 22, 26)
local BG_TABBAR = Color3.fromRGB(18, 18, 21)
local BG_ROW = Color3.fromRGB(24, 24, 28)
local BG_BTN_OFF = Color3.fromRGB(36, 36, 42)
local BG_INPUT = Color3.fromRGB(16, 16, 19)
local BORDER_SUBTLE = Color3.fromRGB(48, 48, 56)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_SOFT = Color3.fromRGB(215, 215, 220)

local TICK_SECONDS = 0.72
local WIKI_CALC_URL = "https://superpowertrainingsimulator.wiki/calculator"

local STAT_LIST = {
	"Fist Strength",
	"Body Toughness",
	"Movement Speed",
	"Jump Force",
	"Psychic Power",
}

local SUFFIX_MULTIPLIERS = {
	k = 1e3,
	m = 1e6,
	b = 1e9,
	t = 1e12,
	qa = 1e15,
	qi = 1e18,
	sx = 1e21,
	sp = 1e24,
	oc = 1e27,
	no = 1e30,
	dc = 1e33,
}

-- Clean up any previous GUI instance
do
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("EnhancedMacroSptsGui")
	if existing then
		existing:Destroy()
	end
end

-- ==========================================
-- CONFIGURATION STATE
-- ==========================================
local State = {
	Visible = true,
	UiToggleKey = Enum.KeyCode.Delete,
	ListeningForUiKey = false,

	-- AUTO > Movements
	AutoMove = false,
	AutoJump = false,
	AutoForward = false,
	AutoDash = false,

	-- AUTO > Combat
	AutoPunch = false,
	AutoOrb = false,
	AutoBulletPunch = false,
	AutoSoulAttack = false,

	-- AUTO > Toggles
	WalkRun = false,
	AuraToggle = false,

	-- Calculator (Quick Mode)
	CalcStatIndex = 1,
	CalcGainRaw = "1M",
	CalcCurrentRaw = "0",
	CalcTargetRaw = "1M",

	-- Settings & Visuals
	MoveHold = 0.10,
	FullBright = false,
	NightMode = false,
	Transparency = 0.05,
}

local AutoFeatureMeta = {
	AutoMove = { label = "Move", keyLabel = "F1", toggleKey = Enum.KeyCode.F1, actionKeys = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D } },
	AutoJump = { label = "Jump", keyLabel = "F2", toggleKey = Enum.KeyCode.F2, actionKey = Enum.KeyCode.Space },
	AutoForward = { label = "Forward", keyLabel = "F3", toggleKey = Enum.KeyCode.F3, actionKey = Enum.KeyCode.W },
	AutoDash = { label = "Dash", keyLabel = "F4", toggleKey = Enum.KeyCode.F4, actionKey = Enum.KeyCode.Q },
	AutoPunch = { label = "Punch", keyLabel = "No Key", toggleKey = nil, actionKey = Enum.KeyCode.C },
	AutoOrb = { label = "Energy Sphere", keyLabel = "F5", toggleKey = Enum.KeyCode.F5, actionKey = Enum.KeyCode.R },
	AutoBulletPunch = { label = "Bullet Punch", keyLabel = "F6", toggleKey = Enum.KeyCode.F6, actionKey = Enum.KeyCode.F },
	AutoSoulAttack = { label = "Soul Attack", keyLabel = "F7", toggleKey = Enum.KeyCode.F7, actionKey = Enum.KeyCode.B },
	WalkRun = { label = "Walk/Run", keyLabel = "No Key", toggleKey = nil, actionKey = Enum.KeyCode.LeftControl },
	AuraToggle = { label = "Aura On/Off", keyLabel = "No Key", toggleKey = nil, actionKey = Enum.KeyCode.X },
}

local OriginalLighting = {
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	FogEnd = Lighting.FogEnd,
	GlobalShadows = Lighting.GlobalShadows,
}

local UIRefs = {
	ToggleButtons = {},
	KeybindButtons = {},
	SkinnableFrames = {},
	NumberSyncFns = {},
	MainFrame = nil,
	CalcUpdateFn = nil,
}

-- ==========================================
-- STYLE, INPUT & STAT PARSING HELPERS
-- ==========================================
local function addCorner(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius or 6)
	corner.Parent = instance
	return corner
end

local function sendKeyDown(keyCode)
	if VirtualInputManager then
		pcall(function()
			VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
		end)
	end
end

local function sendKeyUp(keyCode)
	if VirtualInputManager then
		pcall(function()
			VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
		end)
	end
end

local function tapKey(keyCode, holdTime)
	sendKeyDown(keyCode)
	task.wait(holdTime or 0.03)
	sendKeyUp(keyCode)
end

local function holdKey(keyCode, duration)
	sendKeyDown(keyCode)
	task.wait(duration)
	sendKeyUp(keyCode)
end

local function parseStatNumber(raw)
	if type(raw) ~= "string" then
		return nil
	end
	local cleaned = raw:gsub(",", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
	if cleaned == "" then
		return nil
	end

	local numPart, suffixPart = cleaned:match("^([+-]?%d*%.?%d+)([a-z]*)$")
	if not numPart then
		return nil
	end

	local baseVal = tonumber(numPart)
	if not baseVal then
		return nil
	end

	if suffixPart == "" then
		return baseVal
	end

	local mult = SUFFIX_MULTIPLIERS[suffixPart]
	if not mult then
		return nil
	end

	return baseVal * mult
end

local function formatCompactStat(val)
	if type(val) ~= "number" or val ~= val then
		return "0"
	end
	if val == math.huge then
		return "INF"
	end

	local absVal = math.abs(val)
	local ordered = {
		{ 1e33, "Dc" },
		{ 1e30, "No" },
		{ 1e27, "Oc" },
		{ 1e24, "Sp" },
		{ 1e21, "Sx" },
		{ 1e18, "Qi" },
		{ 1e15, "Qa" },
		{ 1e12, "T" },
		{ 1e9, "B" },
		{ 1e6, "M" },
		{ 1e3, "K" },
	}

	for _, item in ipairs(ordered) do
		if absVal >= item[1] then
			return string.format("%.2f%s", val / item[1], item[2])
		end
	end

	if absVal >= 100 then
		return string.format("%.0f", val)
	elseif absVal >= 1 then
		return string.format("%.2f", val)
	else
		return string.format("%.2f", val)
	end
end

local function formatDurationShort(totalSeconds)
	if totalSeconds <= 0 then
		return "< 1s"
	end
	if totalSeconds < 1 then
		return "< 1s"
	end

	local secs = math.floor(totalSeconds)
	local days = math.floor(secs / 86400)
	secs = secs % 86400
	local hours = math.floor(secs / 3600)
	secs = secs % 3600
	local mins = math.floor(secs / 60)
	secs = secs % 60

	local parts = {}
	if days > 0 then
		table.insert(parts, days .. "d")
	end
	if hours > 0 then
		table.insert(parts, hours .. "h")
	end
	if mins > 0 then
		table.insert(parts, mins .. "m")
	end
	if secs > 0 or #parts == 0 then
		table.insert(parts, secs .. "s")
	end

	return table.concat(parts, " ")
end

-- ==========================================
-- LIGHTING, VISIBILITY & STATE HELPERS
-- ==========================================
local function applyLightingState()
	if State.FullBright then
		Lighting.GlobalShadows = false
		Lighting.Brightness = 3
		Lighting.ClockTime = 14
		Lighting.Ambient = Color3.fromRGB(220, 220, 220)
		Lighting.OutdoorAmbient = Color3.fromRGB(220, 220, 220)
		Lighting.FogEnd = 1e6
	elseif State.NightMode then
		Lighting.GlobalShadows = true
		Lighting.Brightness = 0.35
		Lighting.ClockTime = 0
		Lighting.Ambient = Color3.fromRGB(25, 25, 35)
		Lighting.OutdoorAmbient = Color3.fromRGB(20, 20, 32)
		Lighting.FogEnd = 250
	else
		Lighting.GlobalShadows = OriginalLighting.GlobalShadows
		Lighting.Brightness = OriginalLighting.Brightness
		Lighting.ClockTime = OriginalLighting.ClockTime
		Lighting.Ambient = OriginalLighting.Ambient
		Lighting.OutdoorAmbient = OriginalLighting.OutdoorAmbient
		Lighting.FogEnd = OriginalLighting.FogEnd
	end
end

local function refreshAllVisuals()
	for stateKey, btn in pairs(UIRefs.ToggleButtons) do
		local active = State[stateKey] == true
		btn.Text = active and "ON" or "OFF"
		btn.BackgroundColor3 = active and SCARLET or BG_BTN_OFF
		btn.TextColor3 = TEXT_WHITE
	end

	for keyId, btn in pairs(UIRefs.KeybindButtons) do
		if keyId == "UiToggle" then
			btn.Text = State.ListeningForUiKey and "[Key...]" or ("Key: " .. State.UiToggleKey.Name)
		end
	end

	for _, frame in ipairs(UIRefs.SkinnableFrames) do
		if frame and frame:IsA("GuiObject") then
			frame.BackgroundTransparency = math.clamp(State.Transparency, 0, 0.80)
		end
	end

	for _, syncFn in ipairs(UIRefs.NumberSyncFns) do
		pcall(syncFn)
	end

	if UIRefs.CalcUpdateFn then
		pcall(UIRefs.CalcUpdateFn)
	end
end

local function setPanelVisible(vis)
	State.Visible = vis
	if UIRefs.MainFrame then
		UIRefs.MainFrame.Visible = vis
	end
end

local function onStateToggled(stateKey, value)
	State[stateKey] = value

	if stateKey == "FullBright" then
		if value then
			State.NightMode = false
		end
		applyLightingState()
	elseif stateKey == "NightMode" then
		if value then
			State.FullBright = false
		end
		applyLightingState()
	elseif stateKey == "WalkRun" then
		task.spawn(function()
			tapKey(AutoFeatureMeta.WalkRun.actionKey, 0.03)
		end)
	end

	refreshAllVisuals()
end

local function stopAllAutomations()
	State.AutoMove = false
	State.AutoJump = false
	State.AutoForward = false
	State.AutoDash = false
	State.AutoPunch = false
	State.AutoOrb = false
	State.AutoBulletPunch = false
	State.AutoSoulAttack = false
	State.AuraToggle = false
	refreshAllVisuals()
end

-- ==========================================
-- BUILD GUI (520x360, Rounded, Scarlet #FF2400)
-- ==========================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "EnhancedMacroSptsGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainPanel"
mainFrame.Size = UDim2.fromOffset(520, 360)
mainFrame.Position = UDim2.new(0.5, -260, 0.5, -180)
mainFrame.BackgroundColor3 = BG_MAIN
mainFrame.BorderColor3 = SCARLET
mainFrame.BorderSizePixel = 2
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = screenGui
UIRefs.MainFrame = mainFrame
table.insert(UIRefs.SkinnableFrames, mainFrame)
addCorner(mainFrame, 12)

-- Header
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, -12, 0, 36)
header.Position = UDim2.fromOffset(6, 6)
header.BackgroundColor3 = BG_HEADER
header.BorderSizePixel = 0
header.Parent = mainFrame
addCorner(header, 8)

local titleAccent = Instance.new("Frame")
titleAccent.Size = UDim2.fromOffset(4, 18)
titleAccent.Position = UDim2.fromOffset(10, 9)
titleAccent.BackgroundColor3 = SCARLET
titleAccent.BorderSizePixel = 0
titleAccent.Parent = header
addCorner(titleAccent, 2)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -54, 1, 0)
titleLabel.Position = UDim2.fromOffset(20, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Enhanced Macro - SPTS"
titleLabel.TextColor3 = TEXT_WHITE
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 14
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

-- Upper-right Close ("X") button
local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseButton"
closeBtn.Size = UDim2.fromOffset(26, 26)
closeBtn.Position = UDim2.new(1, -32, 0.5, -13)
closeBtn.BackgroundColor3 = SCARLET
closeBtn.BorderSizePixel = 0
closeBtn.Text = "X"
closeBtn.TextColor3 = TEXT_WHITE
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Parent = header
addCorner(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function()
	setPanelVisible(false)
end)

-- Tab Bar (3 tabs: AUTO, Calculator, Settings)
local tabBar = Instance.new("Frame")
tabBar.Name = "TabBar"
tabBar.Size = UDim2.new(1, -12, 0, 32)
tabBar.Position = UDim2.fromOffset(6, 46)
tabBar.BackgroundColor3 = BG_TABBAR
tabBar.BorderSizePixel = 0
tabBar.Parent = mainFrame
addCorner(tabBar, 8)

local tabPages = {}
local tabButtons = {}

local function createTabButton(name, index, total)
	local widthScale = 1 / total
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(widthScale, -6, 1, -6)
	btn.Position = UDim2.new((index - 1) * widthScale, 3, 0, 3)
	btn.BackgroundColor3 = BG_BTN_OFF
	btn.BorderSizePixel = 0
	btn.Text = name
	btn.TextColor3 = TEXT_SOFT
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 12
	btn.Parent = tabBar
	addCorner(btn, 6)

	local page = Instance.new("ScrollingFrame")
	page.Name = name .. "Page"
	page.Size = UDim2.new(1, -14, 1, -88)
	page.Position = UDim2.fromOffset(7, 82)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 5
	page.ScrollBarImageColor3 = SCARLET
	page.CanvasSize = UDim2.fromOffset(0, 500)
	page.Visible = false
	page.Parent = mainFrame

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = page

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 2)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = page

	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		page.CanvasSize = UDim2.fromOffset(0, listLayout.AbsoluteContentSize.Y + 18)
	end)

	tabPages[name] = page
	tabButtons[name] = btn

	btn.MouseButton1Click:Connect(function()
		for tName, tPage in pairs(tabPages) do
			local selected = (tName == name)
			tPage.Visible = selected
			tabButtons[tName].BackgroundColor3 = selected and SCARLET or BG_BTN_OFF
			tabButtons[tName].TextColor3 = TEXT_WHITE
		end
	end)

	return page
end

local function addSectionHeader(parent, text, order)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, -8, 0, 20)
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = order
	holder.Parent = parent

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromOffset(3, 12)
	bar.Position = UDim2.fromOffset(2, 4)
	bar.BackgroundColor3 = SCARLET
	bar.BorderSizePixel = 0
	bar.Parent = holder
	addCorner(bar, 2)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -12, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text:upper()
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = holder
end

local function addAutoFeatureRow(parent, stateKey, order)
	local meta = AutoFeatureMeta[stateKey]

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 34)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.58, -8, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = meta.label
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local keyLbl = Instance.new("TextLabel")
	keyLbl.Size = UDim2.fromOffset(66, 22)
	keyLbl.Position = UDim2.new(1, -148, 0.5, -11)
	keyLbl.BackgroundColor3 = BG_INPUT
	keyLbl.BorderColor3 = BORDER_SUBTLE
	keyLbl.BorderSizePixel = 1
	keyLbl.Text = meta.keyLabel
	keyLbl.TextColor3 = TEXT_SOFT
	keyLbl.Font = Enum.Font.GothamBold
	keyLbl.TextSize = 10
	keyLbl.Parent = row
	addCorner(keyLbl, 5)

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(72, 24)
	btn.Position = UDim2.new(1, -78, 0.5, -12)
	btn.BackgroundColor3 = BG_BTN_OFF
	btn.BorderSizePixel = 0
	btn.Text = "OFF"
	btn.TextColor3 = TEXT_WHITE
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Parent = row
	addCorner(btn, 5)

	UIRefs.ToggleButtons[stateKey] = btn
	btn.MouseButton1Click:Connect(function()
		onStateToggled(stateKey, not State[stateKey])
	end)
end

local function addToggleRow(parent, labelText, stateKey, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 34)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.72, -8, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(72, 24)
	btn.Position = UDim2.new(1, -78, 0.5, -12)
	btn.BackgroundColor3 = BG_BTN_OFF
	btn.BorderSizePixel = 0
	btn.Text = "OFF"
	btn.TextColor3 = TEXT_WHITE
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Parent = row
	addCorner(btn, 5)

	UIRefs.ToggleButtons[stateKey] = btn
	btn.MouseButton1Click:Connect(function()
		onStateToggled(stateKey, not State[stateKey])
	end)
end

local function addEditableNumberRow(parent, labelText, getValueFn, setValueFn, stepAmount, minVal, maxVal, formatTextFn, parseInputFn, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 34)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.52, -8, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.fromOffset(26, 24)
	minusBtn.Position = UDim2.new(1, -142, 0.5, -12)
	minusBtn.BackgroundColor3 = BG_BTN_OFF
	minusBtn.BorderSizePixel = 0
	minusBtn.Text = "-"
	minusBtn.TextColor3 = TEXT_WHITE
	minusBtn.Font = Enum.Font.GothamBold
	minusBtn.TextSize = 13
	minusBtn.Parent = row
	addCorner(minusBtn, 5)

	local box = Instance.new("TextBox")
	box.Size = UDim2.fromOffset(80, 24)
	box.Position = UDim2.new(1, -112, 0.5, -12)
	box.BackgroundColor3 = BG_INPUT
	box.BorderColor3 = BORDER_SUBTLE
	box.BorderSizePixel = 1
	box.ClearTextOnFocus = false
	box.Text = formatTextFn(getValueFn())
	box.TextColor3 = TEXT_WHITE
	box.Font = Enum.Font.GothamBold
	box.TextSize = 11
	box.Parent = row
	addCorner(box, 5)

	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.fromOffset(26, 24)
	plusBtn.Position = UDim2.new(1, -28, 0.5, -12)
	plusBtn.BackgroundColor3 = SCARLET
	plusBtn.BorderSizePixel = 0
	plusBtn.Text = "+"
	plusBtn.TextColor3 = TEXT_WHITE
	plusBtn.Font = Enum.Font.GothamBold
	plusBtn.TextSize = 13
	plusBtn.Parent = row
	addCorner(plusBtn, 5)

	local function syncBox()
		box.Text = formatTextFn(getValueFn())
	end

	local function applyClamped(num)
		local clamped = math.clamp(num, minVal, maxVal)
		setValueFn(clamped)
		syncBox()
	end

	minusBtn.MouseButton1Click:Connect(function()
		applyClamped(getValueFn() - stepAmount)
	end)

	plusBtn.MouseButton1Click:Connect(function()
		applyClamped(getValueFn() + stepAmount)
	end)

	box.FocusLost:Connect(function()
		local parsed = parseInputFn(box.Text)
		if parsed then
			applyClamped(parsed)
		else
			syncBox()
		end
	end)

	table.insert(UIRefs.NumberSyncFns, syncBox)
end

local function addCalcInputRow(parent, labelText, initialText, placeholderText, onChangedFn, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 34)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.54, -8, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(0.44, -8, 0, 24)
	box.Position = UDim2.new(0.55, 0, 0.5, -12)
	box.BackgroundColor3 = BG_INPUT
	box.BorderColor3 = BORDER_SUBTLE
	box.BorderSizePixel = 1
	box.ClearTextOnFocus = false
	box.PlaceholderText = placeholderText or ""
	box.PlaceholderColor3 = TEXT_SOFT
	box.Text = initialText
	box.TextColor3 = TEXT_WHITE
	box.Font = Enum.Font.GothamBold
	box.TextSize = 11
	box.Parent = row
	addCorner(box, 5)

	box.FocusLost:Connect(function()
		onChangedFn(box.Text)
		if UIRefs.CalcUpdateFn then
			pcall(UIRefs.CalcUpdateFn)
		end
	end)

	return box
end

local autoPage = createTabButton("AUTO", 1, 3)
local calcPage = createTabButton("Calculator", 2, 3)
local settingsPage = createTabButton("Settings", 3, 3)

-- ==========================================
-- TAB 1: AUTO
-- ==========================================
addSectionHeader(autoPage, "Movements", 1)
addAutoFeatureRow(autoPage, "AutoMove", 2)
addAutoFeatureRow(autoPage, "AutoJump", 3)
addAutoFeatureRow(autoPage, "AutoForward", 4)
addAutoFeatureRow(autoPage, "AutoDash", 5)

addSectionHeader(autoPage, "Combat", 6)
addAutoFeatureRow(autoPage, "AutoPunch", 7)
addAutoFeatureRow(autoPage, "AutoOrb", 8)
addAutoFeatureRow(autoPage, "AutoBulletPunch", 9)
addAutoFeatureRow(autoPage, "AutoSoulAttack", 10)

addSectionHeader(autoPage, "Toggles", 11)
addAutoFeatureRow(autoPage, "WalkRun", 12)
addAutoFeatureRow(autoPage, "AuraToggle", 13)

-- ==========================================
-- TAB 2: Calculator (Quick Mode + Per Minute)
-- ==========================================
addSectionHeader(calcPage, "Quick Mode Stat Calculator", 1)

-- Stat selector row
local statSelectorBtn = nil
do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 34)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = 2
	row.Parent = calcPage
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.45, -8, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = "Stat"
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	statSelectorBtn = Instance.new("TextButton")
	statSelectorBtn.Size = UDim2.new(0.52, -8, 0, 24)
	statSelectorBtn.Position = UDim2.new(0.47, 0, 0.5, -12)
	statSelectorBtn.BackgroundColor3 = BG_BTN_OFF
	statSelectorBtn.BorderSizePixel = 0
	statSelectorBtn.Text = STAT_LIST[State.CalcStatIndex] .. " >"
	statSelectorBtn.TextColor3 = TEXT_WHITE
	statSelectorBtn.Font = Enum.Font.GothamBold
	statSelectorBtn.TextSize = 11
	statSelectorBtn.Parent = row
	addCorner(statSelectorBtn, 5)

	statSelectorBtn.MouseButton1Click:Connect(function()
		State.CalcStatIndex = (State.CalcStatIndex % #STAT_LIST) + 1
		if UIRefs.CalcUpdateFn then
			pcall(UIRefs.CalcUpdateFn)
		end
	end)
end

addCalcInputRow(
	calcPage,
	"Gain per tick (with presence)",
	State.CalcGainRaw,
	"e.g. 1M, 250K",
	function(txt)
		State.CalcGainRaw = txt
	end,
	3
)

addCalcInputRow(
	calcPage,
	"Current stat",
	State.CalcCurrentRaw,
	"0",
	function(txt)
		State.CalcCurrentRaw = txt
	end,
	4
)

addCalcInputRow(
	calcPage,
	"Target stat",
	State.CalcTargetRaw,
	"e.g. 1M, 10Qa",
	function(txt)
		State.CalcTargetRaw = txt
	end,
	5
)

-- Output card
local calcResultLabel = nil
do
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -8, 0, 96)
	card.BackgroundColor3 = BG_ROW
	card.BorderColor3 = SCARLET
	card.BorderSizePixel = 1
	card.LayoutOrder = 6
	card.Parent = calcPage
	addCorner(card, 6)

	calcResultLabel = Instance.new("TextLabel")
	calcResultLabel.Size = UDim2.new(1, -16, 1, -10)
	calcResultLabel.Position = UDim2.fromOffset(8, 5)
	calcResultLabel.BackgroundTransparency = 1
	calcResultLabel.Text = "Calculating..."
	calcResultLabel.TextColor3 = TEXT_WHITE
	calcResultLabel.Font = Enum.Font.GothamMedium
	calcResultLabel.TextSize = 11
	calcResultLabel.TextWrapped = true
	calcResultLabel.TextXAlignment = Enum.TextXAlignment.Left
	calcResultLabel.TextYAlignment = Enum.TextYAlignment.Top
	calcResultLabel.Parent = card
end

-- Copy Wiki Link button
do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 36)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = 7
	row.Parent = calcPage
	addCorner(row, 6)

	local copyBtn = Instance.new("TextButton")
	copyBtn.Size = UDim2.new(1, -14, 0, 24)
	copyBtn.Position = UDim2.fromOffset(7, 6)
	copyBtn.BackgroundColor3 = SCARLET
	copyBtn.BorderSizePixel = 0
	copyBtn.Text = "Copy Wiki Link (superpowertrainingsimulator.wiki)"
	copyBtn.TextColor3 = TEXT_WHITE
	copyBtn.Font = Enum.Font.GothamBold
	copyBtn.TextSize = 11
	copyBtn.Parent = row
	addCorner(copyBtn, 6)

	copyBtn.MouseButton1Click:Connect(function()
		if CopyToClipboard then
			pcall(function()
				CopyToClipboard(WIKI_CALC_URL)
			end)
			copyBtn.Text = "Copied! Paste link in your browser tab"
		else
			copyBtn.Text = "Clipboard unsupported: superpowertrainingsimulator.wiki/calculator"
		end
		task.delay(2, function()
			if copyBtn then
				copyBtn.Text = "Copy Wiki Link (superpowertrainingsimulator.wiki)"
			end
		end)
	end)
end

UIRefs.CalcUpdateFn = function()
	local statName = STAT_LIST[State.CalcStatIndex] or "Fist Strength"
	if statSelectorBtn then
		statSelectorBtn.Text = statName .. " >"
	end

	local gainPerTick = parseStatNumber(State.CalcGainRaw)
	local currentStat = parseStatNumber(State.CalcCurrentRaw) or 0
	local targetStat = parseStatNumber(State.CalcTargetRaw) or 0

	if not gainPerTick or gainPerTick <= 0 then
		if calcResultLabel then
			calcResultLabel.Text = string.format("[%s]\nEnter a valid positive Gain per tick (e.g. 1M, 500K, 10T).", statName)
		end
		return
	end

	local remaining = math.max(0, targetStat - currentStat)
	local ticksNeeded = (remaining > 0) and math.ceil(remaining / gainPerTick) or 0
	local totalSeconds = ticksNeeded * TICK_SECONDS

	local perSecond = gainPerTick / TICK_SECONDS
	local perMinute = perSecond * 60
	local perHour = perSecond * 3600

	if calcResultLabel then
		calcResultLabel.Text = string.format(
			"[%s]  Time: %s\nPer tick (0.72s): +%s  |  Per second: %s  |  Per minute: %s\nPer hour: %s  |  Remaining: %s  |  Ticks needed: %s",
			statName,
			formatDurationShort(totalSeconds),
			formatCompactStat(gainPerTick),
			formatCompactStat(perSecond),
			formatCompactStat(perMinute),
			formatCompactStat(perHour),
			formatCompactStat(remaining),
			formatCompactStat(ticksNeeded)
		)
	end
end

-- ==========================================
-- TAB 3: Settings
-- ==========================================
addSectionHeader(settingsPage, "Settings", 1)

addEditableNumberRow(
	settingsPage,
	"Move Hold",
	function() return State.MoveHold end,
	function(v) State.MoveHold = tonumber(string.format("%.2f", v)) or v end,
	0.05,
	0.05,
	3.00,
	function(v) return string.format("%.2fs", v) end,
	function(txt)
		local cleaned = txt:gsub("s", ""):gsub("^%s+", ""):gsub("%s+$", "")
		return tonumber(cleaned)
	end,
	2
)

addToggleRow(settingsPage, "Full Bright", "FullBright", 3)
addToggleRow(settingsPage, "Night Mode", "NightMode", 4)

-- UI Toggle key selector row
do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 34)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = 5
	row.Parent = settingsPage
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.55, -8, 1, 0)
	lbl.Position = UDim2.fromOffset(8, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = "UI Toggle"
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 11
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local keyBtn = Instance.new("TextButton")
	keyBtn.Size = UDim2.fromOffset(116, 24)
	keyBtn.Position = UDim2.new(1, -122, 0.5, -12)
	keyBtn.BackgroundColor3 = BG_BTN_OFF
	keyBtn.BorderSizePixel = 0
	keyBtn.Text = "Key: " .. State.UiToggleKey.Name
	keyBtn.TextColor3 = TEXT_WHITE
	keyBtn.Font = Enum.Font.GothamBold
	keyBtn.TextSize = 10
	keyBtn.Parent = row
	addCorner(keyBtn, 5)

	UIRefs.KeybindButtons["UiToggle"] = keyBtn
	keyBtn.MouseButton1Click:Connect(function()
		State.ListeningForUiKey = not State.ListeningForUiKey
		refreshAllVisuals()
	end)
end

addEditableNumberRow(
	settingsPage,
	"Panel Transparency",
	function() return math.round(State.Transparency * 100) end,
	function(v)
		State.Transparency = math.clamp(v / 100, 0, 0.80)
		refreshAllVisuals()
	end,
	5,
	0,
	80,
	function(v) return tostring(math.round(v)) .. "%" end,
	function(txt)
		local cleaned = txt:gsub("%%", ""):gsub("^%s+", ""):gsub("%s+$", "")
		return tonumber(cleaned)
	end,
	6
)

-- STOP ALL button inside Settings tab
do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 36)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = 7
	row.Parent = settingsPage
	addCorner(row, 6)

	local stopBtn = Instance.new("TextButton")
	stopBtn.Size = UDim2.new(1, -14, 0, 24)
	stopBtn.Position = UDim2.fromOffset(7, 6)
	stopBtn.BackgroundColor3 = SCARLET
	stopBtn.BorderSizePixel = 0
	stopBtn.Text = "STOP ALL"
	stopBtn.TextColor3 = TEXT_WHITE
	stopBtn.Font = Enum.Font.GothamBold
	stopBtn.TextSize = 11
	stopBtn.Parent = row
	addCorner(stopBtn, 6)
	stopBtn.MouseButton1Click:Connect(stopAllAutomations)
end

-- Default to AUTO tab
autoPage.Visible = true
tabButtons["AUTO"].BackgroundColor3 = SCARLET
tabButtons["AUTO"].TextColor3 = TEXT_WHITE
refreshAllVisuals()

-- ==========================================
-- HOTKEYS (UI Toggle + F1-F7)
-- ==========================================
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end

	if State.ListeningForUiKey then
		if input.KeyCode ~= Enum.KeyCode.Unknown then
			State.UiToggleKey = input.KeyCode
		end
		State.ListeningForUiKey = false
		refreshAllVisuals()
		return
	end

	if input.KeyCode == State.UiToggleKey then
		setPanelVisible(not State.Visible)
		return
	end

	for stateKey, meta in pairs(AutoFeatureMeta) do
		if meta.toggleKey and input.KeyCode == meta.toggleKey then
			onStateToggled(stateKey, not State[stateKey])
			return
		end
	end
end)

-- ==========================================
-- INDEPENDENT EXECUTION LOOPS
-- ==========================================
task.spawn(function()
	local idx = 1
	while true do
		if State.AutoMove then
			local seq = AutoFeatureMeta.AutoMove.actionKeys
			local keyCode = seq[idx]
			idx = (idx % #seq) + 1
			holdKey(keyCode, State.MoveHold)
		elseif State.AutoForward then
			holdKey(AutoFeatureMeta.AutoForward.actionKey, State.MoveHold)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoJump then
			tapKey(AutoFeatureMeta.AutoJump.actionKey, 0.03)
			task.wait(0.15)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoDash then
			tapKey(AutoFeatureMeta.AutoDash.actionKey, 0.03)
			task.wait(0.15)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoPunch then
			tapKey(AutoFeatureMeta.AutoPunch.actionKey, 0.03)
			task.wait(0.08)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoOrb then
			tapKey(AutoFeatureMeta.AutoOrb.actionKey, 0.03)
			task.wait(0.08)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoBulletPunch then
			tapKey(AutoFeatureMeta.AutoBulletPunch.actionKey, 0.03)
			task.wait(0.08)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoSoulAttack then
			tapKey(AutoFeatureMeta.AutoSoulAttack.actionKey, 0.03)
			task.wait(0.08)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AuraToggle then
			tapKey(AutoFeatureMeta.AuraToggle.actionKey, 0.03)
			task.wait(0.25)
		else
			task.wait(0.05)
		end
	end
end)
