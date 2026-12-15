-- Enhanced Macro - SPTS
-- Default baseline: 1024x768 @ 75Hz | Toggle UI: Delete (configurable in Settings)

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local VirtualInputManager = nil
pcall(function()
	VirtualInputManager = game:GetService("VirtualInputManager")
end)

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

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
	AutoOrb = false,
	AutoBulletPunch = false,
	AutoSoulAttack = false,

	-- AUTO > Toggles
	WalkRun = false,
	AuraToggle = false,

	-- NPC Scanner (Resolution-aware)
	NpcScanEnabled = false,
	BaseResolution = Vector2.new(1024, 768),
	ResolutionMode = "1024x768", -- "1024x768", "1280x720", "1366x768", "1920x1080", "Auto"
	ScanBox = { Left = 82, Top = 169, Right = 870, Bottom = 353 },
	TargetHex = "EDC886",
	Tolerance = 25,
	ScanInterval = 0.15,
	Cooldown = 0.35,
	MoveMouse = true,
	NpcTriggerKey = Enum.KeyCode.R,

	-- Settings & Visuals
	MoveHold = 0.40,
	FullBright = false,
	NightMode = false,
	Transparency = 0.05,
}

local AutoFeatureMeta = {
	AutoMove = { label = "Move", keyLabel = "F1", toggleKey = Enum.KeyCode.F1, actionKeys = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D } },
	AutoJump = { label = "Jump", keyLabel = "F2", toggleKey = Enum.KeyCode.F2, actionKey = Enum.KeyCode.Space },
	AutoForward = { label = "Forward", keyLabel = "F3", toggleKey = Enum.KeyCode.F3, actionKey = Enum.KeyCode.W },
	AutoDash = { label = "Dash", keyLabel = "F4", toggleKey = Enum.KeyCode.F4, actionKey = Enum.KeyCode.Q },
	AutoOrb = { label = "Energy Sphere", keyLabel = "F5", toggleKey = Enum.KeyCode.F5, actionKey = Enum.KeyCode.R },
	AutoBulletPunch = { label = "Bullet Punch", keyLabel = "F6", toggleKey = Enum.KeyCode.F6, actionKey = Enum.KeyCode.F },
	AutoSoulAttack = { label = "Soul Attack", keyLabel = "F7", toggleKey = Enum.KeyCode.F7, actionKey = Enum.KeyCode.B },
	WalkRun = { label = "Walk/Run", keyLabel = "No Key", toggleKey = nil, actionKey = Enum.KeyCode.LeftControl },
	AuraToggle = { label = "Aura On/Off", keyLabel = "No Key", toggleKey = nil, actionKey = Enum.KeyCode.X },
}

local ResolutionPresets = {
	["1024x768"] = Vector2.new(1024, 768),
	["1280x720"] = Vector2.new(1280, 720),
	["1366x768"] = Vector2.new(1366, 768),
	["1920x1080"] = Vector2.new(1920, 1080),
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
}

-- ==========================================
-- STYLE & INPUT HELPERS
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

local function moveMouseTo(x, y)
	if VirtualInputManager then
		pcall(function()
			VirtualInputManager:SendMouseMoveEvent(x, y, game)
		end)
	end
end

local function getActiveResolution()
	if State.ResolutionMode == "Auto" then
		if Camera and Camera.ViewportSize.X > 0 and Camera.ViewportSize.Y > 0 then
			return Camera.ViewportSize
		end
		return State.BaseResolution
	end
	return ResolutionPresets[State.ResolutionMode] or State.BaseResolution
end

local function getScaledScanRect()
	local active = getActiveResolution()
	local sx = active.X / State.BaseResolution.X
	local sy = active.Y / State.BaseResolution.Y
	local b = State.ScanBox
	return Vector2.new(b.Left * sx, b.Top * sy), Vector2.new(b.Right * sx, b.Bottom * sy)
end

local function hexToColor3(hex)
	local clean = hex:gsub("#", "")
	if #clean ~= 6 then
		return Color3.fromRGB(237, 200, 134)
	end
	local r = tonumber(clean:sub(1, 2), 16) or 237
	local g = tonumber(clean:sub(3, 4), 16) or 200
	local b = tonumber(clean:sub(5, 6), 16) or 134
	return Color3.fromRGB(r, g, b)
end

local function colorWithinTolerance(c1, c2, tol)
	local dr = math.abs(c1.R * 255 - c2.R * 255)
	local dg = math.abs(c1.G * 255 - c2.G * 255)
	local db = math.abs(c1.B * 255 - c2.B * 255)
	return dr <= tol and dg <= tol and db <= tol
end

local function findNpcCueInScaledArea()
	if not Camera then
		Camera = workspace.CurrentCamera
	end
	if not Camera then
		return nil
	end

	local minPt, maxPt = getScaledScanRect()
	local targetCol = hexToColor3(State.TargetHex)

	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("BasePart") then
			local nameLower = obj.Name:lower()
			local looksLikeNpc = nameLower:find("npc") or nameLower:find("dummy") or nameLower:find("target") or nameLower:find("psy")
			local colorMatches = colorWithinTolerance(obj.Color, targetCol, State.Tolerance)

			if looksLikeNpc or colorMatches then
				local screenPos, onScreen = Camera:WorldToViewportPoint(obj.Position)
				if onScreen
					and screenPos.X >= minPt.X and screenPos.X <= maxPt.X
					and screenPos.Y >= minPt.Y and screenPos.Y <= maxPt.Y then
					return Vector2.new(screenPos.X, screenPos.Y)
				end
			end
		end
	end

	return nil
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
			btn.Text = State.ListeningForUiKey and "[Press Key...]" or ("Key: " .. State.UiToggleKey.Name)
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
	elseif stateKey == "AuraToggle" then
		task.spawn(function()
			tapKey(AutoFeatureMeta.AuraToggle.actionKey, 0.03)
		end)
	end

	refreshAllVisuals()
end

local function stopAllAutomations()
	State.AutoMove = false
	State.AutoJump = false
	State.AutoForward = false
	State.AutoDash = false
	State.AutoOrb = false
	State.AutoBulletPunch = false
	State.AutoSoulAttack = false
	State.NpcScanEnabled = false
	refreshAllVisuals()
end

-- ==========================================
-- BUILD GUI (580x430, Rounded, Scarlet #FF2400)
-- ==========================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "EnhancedMacroSptsGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainPanel"
mainFrame.Size = UDim2.fromOffset(580, 430)
mainFrame.Position = UDim2.new(0.5, -290, 0.5, -215)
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
header.Size = UDim2.new(1, -12, 0, 40)
header.Position = UDim2.fromOffset(6, 6)
header.BackgroundColor3 = BG_HEADER
header.BorderSizePixel = 0
header.Parent = mainFrame
addCorner(header, 8)

local titleAccent = Instance.new("Frame")
titleAccent.Size = UDim2.fromOffset(5, 20)
titleAccent.Position = UDim2.fromOffset(12, 10)
titleAccent.BackgroundColor3 = SCARLET
titleAccent.BorderSizePixel = 0
titleAccent.Parent = header
addCorner(titleAccent, 3)

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -60, 1, 0)
titleLabel.Position = UDim2.fromOffset(24, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "Enhanced Macro - SPTS"
titleLabel.TextColor3 = TEXT_WHITE
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 15
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

-- Upper-right Close ("X") button
local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseButton"
closeBtn.Size = UDim2.fromOffset(28, 28)
closeBtn.Position = UDim2.new(1, -35, 0.5, -14)
closeBtn.BackgroundColor3 = SCARLET
closeBtn.BorderSizePixel = 0
closeBtn.Text = "X"
closeBtn.TextColor3 = TEXT_WHITE
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 13
closeBtn.Parent = header
addCorner(closeBtn, 6)
closeBtn.MouseButton1Click:Connect(function()
	setPanelVisible(false)
end)

-- Tab Bar
local tabBar = Instance.new("Frame")
tabBar.Name = "TabBar"
tabBar.Size = UDim2.new(1, -12, 0, 36)
tabBar.Position = UDim2.fromOffset(6, 52)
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
	btn.TextSize = 13
	btn.Parent = tabBar
	addCorner(btn, 6)

	local page = Instance.new("ScrollingFrame")
	page.Name = name .. "Page"
	page.Size = UDim2.new(1, -16, 1, -100)
	page.Position = UDim2.fromOffset(8, 94)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 6
	page.ScrollBarImageColor3 = SCARLET
	page.CanvasSize = UDim2.fromOffset(0, 520)
	page.Visible = false
	page.Parent = mainFrame

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 8)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = page

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 14)
	pad.Parent = page

	listLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		page.CanvasSize = UDim2.fromOffset(0, listLayout.AbsoluteContentSize.Y + 24)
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
	holder.Size = UDim2.new(1, -8, 0, 24)
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = order
	holder.Parent = parent

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromOffset(4, 14)
	bar.Position = UDim2.fromOffset(2, 5)
	bar.BackgroundColor3 = SCARLET
	bar.BorderSizePixel = 0
	bar.Parent = holder
	addCorner(bar, 2)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -14, 1, 0)
	lbl.Position = UDim2.fromOffset(12, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text:upper()
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = holder
end

-- Formats AUTO rows as: Feature Name - Key - ON/OFF
local function addAutoFeatureRow(parent, stateKey, order)
	local meta = AutoFeatureMeta[stateKey]

	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 38)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.62, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = meta.label
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local keyLbl = Instance.new("TextLabel")
	keyLbl.Size = UDim2.fromOffset(74, 24)
	keyLbl.Position = UDim2.new(1, -172, 0.5, -12)
	keyLbl.BackgroundColor3 = BG_INPUT
	keyLbl.BorderColor3 = BORDER_SUBTLE
	keyLbl.BorderSizePixel = 1
	keyLbl.Text = meta.keyLabel
	keyLbl.TextColor3 = TEXT_SOFT
	keyLbl.Font = Enum.Font.GothamBold
	keyLbl.TextSize = 11
	keyLbl.Parent = row
	addCorner(keyLbl, 5)

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(78, 26)
	btn.Position = UDim2.new(1, -88, 0.5, -13)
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
	row.Size = UDim2.new(1, -8, 0, 38)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.72, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(78, 26)
	btn.Position = UDim2.new(1, -88, 0.5, -13)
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

local function addStepperRow(parent, labelText, getDisplayFn, onStepFn, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 38)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.55, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.fromOffset(30, 26)
	minusBtn.Position = UDim2.new(1, -158, 0.5, -13)
	minusBtn.BackgroundColor3 = BG_BTN_OFF
	minusBtn.BorderSizePixel = 0
	minusBtn.Text = "-"
	minusBtn.TextColor3 = TEXT_WHITE
	minusBtn.Font = Enum.Font.GothamBold
	minusBtn.TextSize = 14
	minusBtn.Parent = row
	addCorner(minusBtn, 5)

	local valLbl = Instance.new("TextLabel")
	valLbl.Size = UDim2.fromOffset(86, 26)
	valLbl.Position = UDim2.new(1, -124, 0.5, -13)
	valLbl.BackgroundColor3 = BG_INPUT
	valLbl.BorderColor3 = BORDER_SUBTLE
	valLbl.BorderSizePixel = 1
	valLbl.Text = getDisplayFn()
	valLbl.TextColor3 = TEXT_WHITE
	valLbl.Font = Enum.Font.GothamBold
	valLbl.TextSize = 11
	valLbl.Parent = row
	addCorner(valLbl, 5)

	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.fromOffset(30, 26)
	plusBtn.Position = UDim2.new(1, -34, 0.5, -13)
	plusBtn.BackgroundColor3 = SCARLET
	plusBtn.BorderSizePixel = 0
	plusBtn.Text = "+"
	plusBtn.TextColor3 = TEXT_WHITE
	plusBtn.Font = Enum.Font.GothamBold
	plusBtn.TextSize = 14
	plusBtn.Parent = row
	addCorner(plusBtn, 5)

	minusBtn.MouseButton1Click:Connect(function()
		onStepFn(-1)
		valLbl.Text = getDisplayFn()
	end)

	plusBtn.MouseButton1Click:Connect(function()
		onStepFn(1)
		valLbl.Text = getDisplayFn()
	end)
end

-- Row with "-" button, typeable TextBox, and "+" button
local function addEditableNumberRow(parent, labelText, getValueFn, setValueFn, stepAmount, minVal, maxVal, formatTextFn, parseInputFn, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -8, 0, 38)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.54, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.fromOffset(30, 26)
	minusBtn.Position = UDim2.new(1, -162, 0.5, -13)
	minusBtn.BackgroundColor3 = BG_BTN_OFF
	minusBtn.BorderSizePixel = 0
	minusBtn.Text = "-"
	minusBtn.TextColor3 = TEXT_WHITE
	minusBtn.Font = Enum.Font.GothamBold
	minusBtn.TextSize = 14
	minusBtn.Parent = row
	addCorner(minusBtn, 5)

	local box = Instance.new("TextBox")
	box.Size = UDim2.fromOffset(90, 26)
	box.Position = UDim2.new(1, -128, 0.5, -13)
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
	plusBtn.Size = UDim2.fromOffset(30, 26)
	plusBtn.Position = UDim2.new(1, -34, 0.5, -13)
	plusBtn.BackgroundColor3 = SCARLET
	plusBtn.BorderSizePixel = 0
	plusBtn.Text = "+"
	plusBtn.TextColor3 = TEXT_WHITE
	plusBtn.Font = Enum.Font.GothamBold
	plusBtn.TextSize = 14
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

local autoPage = createTabButton("AUTO", 1, 3)
local npcPage = createTabButton("NPC", 2, 3)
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
addAutoFeatureRow(autoPage, "AutoOrb", 7)
addAutoFeatureRow(autoPage, "AutoBulletPunch", 8)
addAutoFeatureRow(autoPage, "AutoSoulAttack", 9)

addSectionHeader(autoPage, "Toggles", 10)
addAutoFeatureRow(autoPage, "WalkRun", 11)
addAutoFeatureRow(autoPage, "AuraToggle", 12)

-- ==========================================
-- TAB 2: NPC
-- ==========================================
addSectionHeader(npcPage, "NPC Scanner", 1)
addToggleRow(npcPage, "NPC Scan Trigger", "NpcScanEnabled", 2)
addToggleRow(npcPage, "Move Mouse to Target", "MoveMouse", 3)

local resOrder = { "1024x768", "1280x720", "1366x768", "1920x1080", "Auto" }
local resIndex = 1
addStepperRow(npcPage, "Resolution", function()
	return State.ResolutionMode
end, function(dir)
	resIndex = ((resIndex - 1 + dir) % #resOrder) + 1
	State.ResolutionMode = resOrder[resIndex]
end, 4)

addStepperRow(npcPage, "Scan Interval", function()
	return tostring(math.round(State.ScanInterval * 1000)) .. " ms"
end, function(dir)
	State.ScanInterval = math.clamp(State.ScanInterval + (dir * 0.05), 0.05, 1.00)
end, 5)

addStepperRow(npcPage, "Cooldown", function()
	return tostring(math.round(State.Cooldown * 1000)) .. " ms"
end, function(dir)
	State.Cooldown = math.clamp(State.Cooldown + (dir * 0.05), 0.10, 2.00)
end, 6)

addStepperRow(npcPage, "Color Tolerance", function()
	return tostring(State.Tolerance)
end, function(dir)
	State.Tolerance = math.clamp(State.Tolerance + (dir * 5), 0, 100)
end, 7)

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
	row.Size = UDim2.new(1, -8, 0, 38)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = 5
	row.Parent = settingsPage
	addCorner(row, 6)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.55, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = "UI Toggle"
	lbl.TextColor3 = TEXT_WHITE
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local keyBtn = Instance.new("TextButton")
	keyBtn.Size = UDim2.fromOffset(130, 26)
	keyBtn.Position = UDim2.new(1, -140, 0.5, -13)
	keyBtn.BackgroundColor3 = BG_BTN_OFF
	keyBtn.BorderSizePixel = 0
	keyBtn.Text = "Key: " .. State.UiToggleKey.Name
	keyBtn.TextColor3 = TEXT_WHITE
	keyBtn.Font = Enum.Font.GothamBold
	keyBtn.TextSize = 11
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
	row.Size = UDim2.new(1, -8, 0, 40)
	row.BackgroundColor3 = BG_ROW
	row.BorderColor3 = BORDER_SUBTLE
	row.BorderSizePixel = 1
	row.LayoutOrder = 7
	row.Parent = settingsPage
	addCorner(row, 6)

	local stopBtn = Instance.new("TextButton")
	stopBtn.Size = UDim2.new(1, -16, 0, 28)
	stopBtn.Position = UDim2.fromOffset(8, 6)
	stopBtn.BackgroundColor3 = SCARLET
	stopBtn.BorderSizePixel = 0
	stopBtn.Text = "STOP ALL"
	stopBtn.TextColor3 = TEXT_WHITE
	stopBtn.Font = Enum.Font.GothamBold
	stopBtn.TextSize = 12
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
	local lastTrigger = 0
	while true do
		if State.NpcScanEnabled then
			local now = os.clock()
			if (now - lastTrigger) >= State.Cooldown then
				local pos = findNpcCueInScaledArea()
				if pos then
					if State.MoveMouse then
						moveMouseTo(pos.X, pos.Y)
						task.wait(0.02)
					end
					tapKey(State.NpcTriggerKey, 0.03)
					lastTrigger = now
				end
			end
		end
		task.wait(State.ScanInterval)
	end
end)
