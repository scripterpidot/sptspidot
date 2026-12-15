-- Custom Multi-Tab Utility & Macro Hub
-- Default baseline: 1024x768 @ 75Hz | Toggle UI: Delete (configurable in Settings)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

-- Remove any leftover GUI from previous runs
do
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("PidotHubGui")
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

	-- AUTO > Movement
	AutoMove = false,
	AutoJump = false,
	AutoForward = false,
	AutoDash = false,

	-- AUTO > Combat / Skills
	AutoOrb = false,        -- Energy Sphere (renamed to Orb) -> R
	AutoPunch = false,      -- Bullet Punch -> F
	AutoSoulAttack = false, -- Soul Attack -> B

	-- AUTO > Toggles (non-moving / low-profile)
	WalkRunToggle = false,  -- Ctrl
	AuraToggle = false,     -- X
	AntiAfkPulse = false,   -- Idle pulse for psy/stationary training

	-- NPC Scanner (Resolution-aware)
	NpcScanEnabled = false,
	BaseResolution = Vector2.new(1024, 768),
	ResolutionMode = "1024x768", -- "1024x768", "1280x720", "1366x768", "1920x1080", "Auto"
	ScanBox = { Left = 82, Top = 169, Right = 870, Bottom = 353 },
	TargetHex = "EDC886",
	Tolerance = 25,
	ScanInterval = 0.15, -- 150 ms
	Cooldown = 0.35,     -- 350 ms
	MoveMouse = true,
	NpcTriggerKey = Enum.KeyCode.R,

	-- Settings & Visuals
	MoveHold = 0.40, -- Hold duration for directional movement keys
	FullBright = false,
	NightMode = false,
	Transparency = 0.05, -- 0 = solid, higher = more transparent
}

local ResolutionPresets = {
	["1024x768"] = Vector2.new(1024, 768),
	["1280x720"] = Vector2.new(1280, 720),
	["1366x768"] = Vector2.new(1366, 768),
	["1920x1080"] = Vector2.new(1920, 1080),
}

-- Save original lighting so Full Bright / Night Mode can restore cleanly
local OriginalLighting = {
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	FogEnd = Lighting.FogEnd,
	GlobalShadows = Lighting.GlobalShadows,
}

-- UI reference registry for live updates (toggles, keybind labels, transparency)
local UIRefs = {
	ToggleButtons = {},
	KeybindButtons = {},
	MainFrame = nil,
	SkinnableFrames = {},
}

-- ==========================================
-- INPUT & RESOLUTION HELPERS
-- ==========================================
local function tapKey(keyCode, holdDuration)
	VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
	task.wait(holdDuration or 0.03)
	VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
end

local function holdKeyFor(keyCode, duration)
	VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
	task.wait(duration)
	VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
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

-- Scans for target NPC/part cues whose viewport projection falls inside the scaled scan box
local function findNpcCueInScaledArea()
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
-- LIGHTING & PANIC STOP HELPERS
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
		btn.BackgroundColor3 = active and Color3.fromRGB(205, 32, 44) or Color3.fromRGB(34, 34, 38)
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	end

	for keyId, btn in pairs(UIRefs.KeybindButtons) do
		if keyId == "UiToggle" then
			btn.Text = State.ListeningForUiKey and "[Press Key...]" or ("Key: " .. State.UiToggleKey.Name)
		end
	end

	for _, frame in ipairs(UIRefs.SkinnableFrames) do
		if frame and frame:IsA("GuiObject") then
			frame.BackgroundTransparency = math.clamp(State.Transparency, 0, 0.85)
		end
	end
end

local function setToggle(stateKey, value)
	State[stateKey] = value
	if stateKey == "FullBright" and value then
		State.NightMode = false
		applyLightingState()
	elseif stateKey == "NightMode" and value then
		State.FullBright = false
		applyLightingState()
	elseif stateKey == "FullBright" or stateKey == "NightMode" then
		applyLightingState()
	end
	refreshAllVisuals()
end

local function stopAllAutomations()
	State.AutoMove = false
	State.AutoJump = false
	State.AutoForward = false
	State.AutoDash = false
	State.AutoOrb = false
	State.AutoPunch = false
	State.AutoSoulAttack = false
	State.AntiAfkPulse = false
	State.NpcScanEnabled = false
	refreshAllVisuals()
end

-- ==========================================
-- BUILD GUI (580x430, Black / White / Red)
-- ==========================================
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "PidotHubGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local mainFrame = Instance.new("Frame")
mainFrame.Name = "MainPanel"
mainFrame.Size = UDim2.fromOffset(580, 430)
mainFrame.Position = UDim2.new(0.5, -290, 0.5, -215)
mainFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
mainFrame.BorderColor3 = Color3.fromRGB(205, 32, 44)
mainFrame.BorderSizePixel = 2
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = screenGui
UIRefs.MainFrame = mainFrame
table.insert(UIRefs.SkinnableFrames, mainFrame)

-- Header Bar
local header = Instance.new("Frame")
header.Name = "Header"
header.Size = UDim2.new(1, 0, 0, 40)
header.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
header.BorderSizePixel = 0
header.Parent = mainFrame

local titleAccent = Instance.new("Frame")
titleAccent.Size = UDim2.fromOffset(5, 20)
titleAccent.Position = UDim2.fromOffset(12, 10)
titleAccent.BackgroundColor3 = Color3.fromRGB(215, 35, 48)
titleAccent.BorderSizePixel = 0
titleAccent.Parent = header

local titleLabel = Instance.new("TextLabel")
titleLabel.Size = UDim2.new(1, -130, 1, 0)
titleLabel.Position = UDim2.fromOffset(24, 0)
titleLabel.BackgroundTransparency = 1
titleLabel.Text = "PIDOT CONTROL PANEL"
titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 15
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local panicBtn = Instance.new("TextButton")
panicBtn.Size = UDim2.fromOffset(92, 26)
panicBtn.Position = UDim2.new(1, -104, 0, 7)
panicBtn.BackgroundColor3 = Color3.fromRGB(205, 32, 44)
panicBtn.BorderSizePixel = 0
panicBtn.Text = "STOP ALL"
panicBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
panicBtn.Font = Enum.Font.GothamBold
panicBtn.TextSize = 11
panicBtn.Parent = header
panicBtn.MouseButton1Click:Connect(stopAllAutomations)

-- Tab Strip
local tabBar = Instance.new("Frame")
tabBar.Name = "TabBar"
tabBar.Size = UDim2.new(1, 0, 0, 36)
tabBar.Position = UDim2.fromOffset(0, 40)
tabBar.BackgroundColor3 = Color3.fromRGB(18, 18, 21)
tabBar.BorderSizePixel = 0
tabBar.Parent = mainFrame

local tabPages = {}
local tabButtons = {}

local function createTabButton(name, index, total)
	local widthScale = 1 / total
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(widthScale, -4, 1, -6)
	btn.Position = UDim2.new((index - 1) * widthScale, 2, 0, 3)
	btn.BackgroundColor3 = Color3.fromRGB(26, 26, 30)
	btn.BorderSizePixel = 0
	btn.Text = name
	btn.TextColor3 = Color3.fromRGB(210, 210, 215)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.Parent = tabBar

	local page = Instance.new("ScrollingFrame")
	page.Name = name .. "Page"
	page.Size = UDim2.new(1, -16, 1, -86)
	page.Position = UDim2.fromOffset(8, 82)
	page.BackgroundTransparency = 1
	page.BorderSizePixel = 0
	page.ScrollBarThickness = 5
	page.ScrollBarImageColor3 = Color3.fromRGB(205, 32, 44)
	page.CanvasSize = UDim2.fromOffset(0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.Visible = false
	page.Parent = mainFrame

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 8)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = page

	local pad = Instance.new("UIPadding")
	pad.PaddingBottom = UDim.new(0, 12)
	pad.Parent = page

	tabPages[name] = page
	tabButtons[name] = btn

	btn.MouseButton1Click:Connect(function()
		for tName, tPage in pairs(tabPages) do
			local isSelected = (tName == name)
			tPage.Visible = isSelected
			tabButtons[tName].BackgroundColor3 = isSelected and Color3.fromRGB(205, 32, 44) or Color3.fromRGB(26, 26, 30)
			tabButtons[tName].TextColor3 = Color3.fromRGB(255, 255, 255)
		end
	end)

	return page
end

-- UI Row Builders
local function addSectionHeader(parent, text, order)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, 0, 0, 24)
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = order
	holder.Parent = parent

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromOffset(4, 14)
	bar.Position = UDim2.fromOffset(2, 5)
	bar.BackgroundColor3 = Color3.fromRGB(215, 35, 48)
	bar.BorderSizePixel = 0
	bar.Parent = holder

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -14, 1, 0)
	lbl.Position = UDim2.fromOffset(12, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text:upper()
	lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = holder
end

local function addToggleRow(parent, labelText, subText, stateKey, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 38)
	row.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
	row.BorderColor3 = Color3.fromRGB(45, 45, 52)
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.66, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = subText and (labelText .. "  (" .. subText .. ")") or labelText
	lbl.TextColor3 = Color3.fromRGB(245, 245, 248)
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(76, 26)
	btn.Position = UDim2.new(1, -86, 0.5, -13)
	btn.BackgroundColor3 = Color3.fromRGB(34, 34, 38)
	btn.BorderSizePixel = 0
	btn.Text = "OFF"
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Parent = row

	UIRefs.ToggleButtons[stateKey] = btn
	btn.MouseButton1Click:Connect(function()
		setToggle(stateKey, not State[stateKey])
	end)
end

local function addStepperRow(parent, labelText, getDisplayFn, onStepFn, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 38)
	row.BackgroundColor3 = UDim2.fromRGB(24, 24, 28)
	row.BorderColor3 = Color3.fromRGB(45, 45, 52)
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.55, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = Color3.fromRGB(245, 245, 248)
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.fromOffset(30, 26)
	minusBtn.Position = UDim2.new(1, -158, 0.5, -13)
	minusBtn.BackgroundColor3 = Color3.fromRGB(36, 36, 42)
	minusBtn.BorderSizePixel = 0
	minusBtn.Text = "-"
	minusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	minusBtn.Font = Enum.Font.GothamBold
	minusBtn.TextSize = 14
	minusBtn.Parent = row

	local valLbl = Instance.new("TextLabel")
	valLbl.Size = UDim2.fromOffset(86, 26)
	valLbl.Position = UDim2.new(1, -124, 0.5, -13)
	valLbl.BackgroundColor3 = Color3.fromRGB(16, 16, 19)
	valLbl.BorderColor3 = Color3.fromRGB(60, 60, 68)
	valLbl.BorderSizePixel = 1
	valLbl.Text = getDisplayFn()
	valLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	valLbl.Font = Enum.Font.GothamBold
	valLbl.TextSize = 11
	valLbl.Parent = row

	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.fromOffset(30, 26)
	plusBtn.Position = UDim2.new(1, -34, 0.5, -13)
	plusBtn.BackgroundColor3 = Color3.fromRGB(205, 32, 44)
	plusBtn.BorderSizePixel = 0
	plusBtn.Text = "+"
	plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	plusBtn.Font = Enum.Font.GothamBold
	plusBtn.TextSize = 14
	plusBtn.Parent = row

	minusBtn.MouseButton1Click:Connect(function()
		onStepFn(-1)
		valLbl.Text = getDisplayFn()
	end)

	plusBtn.MouseButton1Click:Connect(function()
		onStepFn(1)
		valLbl.Text = getDisplayFn()
	end)
end

-- Create the 3 tabs
local autoPage = createTabButton("AUTO", 1, 3)
local npcPage = createTabButton("NPC", 2, 3)
local settingsPage = createTabButton("Settings", 3, 3)

-- ==========================================
-- TAB 1: AUTO
-- ==========================================
addSectionHeader(autoPage, "Movements", 1)
addToggleRow(autoPage, "Move (WASD)", "F1", "AutoMove", 2)
addToggleRow(autoPage, "Jump (Space)", "F2", "AutoJump", 3)
addToggleRow(autoPage, "Forward (W)", "F3", "AutoForward", 4)
addToggleRow(autoPage, "Dash (Q)", "F4", "AutoDash", 5)

addSectionHeader(autoPage, "Combat / Skills", 6)
addToggleRow(autoPage, "Orb (Energy Sphere)", "R -> F5", "AutoOrb", 7)
addToggleRow(autoPage, "Bullet Punch", "F -> F6", "AutoPunch", 8)
addToggleRow(autoPage, "Soul Attack", "B -> F7", "AutoSoulAttack", 9)

addSectionHeader(autoPage, "Toggles (Low-Profile / No Auto-Key)", 10)
addToggleRow(autoPage, "Walk/Run", "Ctrl", "WalkRunToggle", 11)
addToggleRow(autoPage, "Aura On/Off", "X", "AuraToggle", 12)
addToggleRow(autoPage, "Anti-AFK Idle Pulse", "Stationary / Psy", "AntiAfkPulse", 13)

-- ==========================================
-- TAB 2: NPC (Resolution-Scaled Scanner)
-- ==========================================
addSectionHeader(npcPage, "NPC Scanner & Macro", 1)
addToggleRow(npcPage, "NPC Scan Trigger", "R Key | Tol 25", "NpcScanEnabled", 2)
addToggleRow(npcPage, "Move Mouse to Target", "Optional Aim", "MoveMouse", 3)

local resOrder = { "1024x768", "1280x720", "1366x768", "1920x1080", "Auto" }
local resIndex = 1
addStepperRow(npcPage, "Resolution Preset", function()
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

addStepperRow(npcPage, "Trigger Cooldown", function()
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
-- TAB 3: Settings (No Shortcut Banner)
-- ==========================================
addSectionHeader(settingsPage, "Controls & Visuals", 1)

addStepperRow(settingsPage, "Move Hold", function()
	return string.format("%.2fs", State.MoveHold)
end, function(dir)
	State.MoveHold = math.clamp(State.MoveHold + (dir * 0.05), 0.05, 2.00)
end, 2)

addToggleRow(settingsPage, "Full Bright", "Bright Lighting", "FullBright", 3)
addToggleRow(settingsPage, "Night Mode", "Low-Glare Dark", "NightMode", 4)

-- UI Toggle key selector row
do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 38)
	row.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
	row.BorderColor3 = Color3.fromRGB(45, 45, 52)
	row.BorderSizePixel = 1
	row.LayoutOrder = 5
	row.Parent = settingsPage

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.55, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = "UI Toggle Key"
	lbl.TextColor3 = Color3.fromRGB(245, 245, 248)
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = row

	local keyBtn = Instance.new("TextButton")
	keyBtn.Size = UDim2.fromOffset(130, 26)
	keyBtn.Position = UDim2.new(1, -140, 0.5, -13)
	keyBtn.BackgroundColor3 = Color3.fromRGB(36, 36, 42)
	keyBtn.BorderSizePixel = 0
	keyBtn.Text = "Key: " .. State.UiToggleKey.Name
	keyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	keyBtn.Font = Enum.Font.GothamBold
	keyBtn.TextSize = 11
	keyBtn.Parent = row

	UIRefs.KeybindButtons["UiToggle"] = keyBtn
	keyBtn.MouseButton1Click:Connect(function()
		State.ListeningForUiKey = not State.ListeningForUiKey
		refreshAllVisuals()
	end)
end

addStepperRow(settingsPage, "Panel Transparency", function()
	return tostring(math.round(State.Transparency * 100)) .. "%"
end, function(dir)
	State.Transparency = math.clamp(State.Transparency + (dir * 0.05), 0, 0.80)
	refreshAllVisuals()
end, 6)

-- Default to AUTO tab
tabPages["AUTO"].Visible = true
tabButtons["AUTO"].BackgroundColor3 = Color3.fromRGB(205, 32, 44)
tabButtons["AUTO"].TextColor3 = Color3.fromRGB(255, 255, 255)
refreshAllVisuals()

-- ==========================================
-- HOTKEYS (F1-F7 + Configurable UI Toggle)
-- ==========================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if State.ListeningForUiKey and input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode ~= Enum.KeyCode.Unknown then
			State.UiToggleKey = input.KeyCode
		end
		State.ListeningForUiKey = false
		refreshAllVisuals()
		return
	end

	if input.UserInputType == Enum.UserInputType.Keyboard then
		if input.KeyCode == State.UiToggleKey then
			State.Visible = not State.Visible
			mainFrame.Visible = State.Visible
			return
		end

		if gameProcessed then
			return
		end

		if input.KeyCode == Enum.KeyCode.F1 then
			setToggle("AutoMove", not State.AutoMove)
		elseif input.KeyCode == Enum.KeyCode.F2 then
			setToggle("AutoJump", not State.AutoJump)
		elseif input.KeyCode == Enum.KeyCode.F3 then
			setToggle("AutoForward", not State.AutoForward)
		elseif input.KeyCode == Enum.KeyCode.F4 then
			setToggle("AutoDash", not State.AutoDash)
		elseif input.KeyCode == Enum.KeyCode.F5 then
			setToggle("AutoOrb", not State.AutoOrb)
		elseif input.KeyCode == Enum.KeyCode.F6 then
			setToggle("AutoPunch", not State.AutoPunch)
		elseif input.KeyCode == Enum.KeyCode.F7 then
			setToggle("AutoSoulAttack", not State.AutoSoulAttack)
		end
	end
end)

-- ==========================================
-- EXECUTION LOOPS
-- ==========================================
local wasdKeys = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D }
local wasdIndex = 1

-- Movement & Anti-AFK loop
task.spawn(function()
	local lastAfk = os.clock()
	while true do
		if State.AutoMove then
			local k = wasdKeys[wasdIndex]
			wasdIndex = (wasdIndex % #wasdKeys) + 1
			holdKeyFor(k, State.MoveHold)
		elseif State.AutoForward then
			holdKeyFor(Enum.KeyCode.W, State.MoveHold)
		end

		if State.AutoJump then
			tapKey(Enum.KeyCode.Space, 0.03)
		end

		if State.AutoDash then
			tapKey(Enum.KeyCode.Q, 0.03)
		end

		if State.AntiAfkPulse and (os.clock() - lastAfk) >= 25 then
			-- Subtle non-moving input nudge for stationary / psy training
			VirtualInputManager:SendMouseMoveEvent(1, 0, game)
			lastAfk = os.clock()
		end

		task.wait(0.08)
	end
end)

-- Combat / Skills loop (Orb = R, Bullet Punch = F, Soul Attack = B)
task.spawn(function()
	while true do
		if State.AutoOrb then
			tapKey(Enum.KeyCode.R, 0.03)
			task.wait(0.08)
		end
		if State.AutoPunch then
			tapKey(Enum.KeyCode.F, 0.03)
			task.wait(0.08)
		end
		if State.AutoSoulAttack then
			tapKey(Enum.KeyCode.B, 0.03)
			task.wait(0.08)
		end
		task.wait(0.06)
	end
end)

-- NPC resolution-scaled scanner loop
task.spawn(function()
	local lastTrigger = 0
	while true do
		if State.NpcScanEnabled then
			local now = os.clock()
			if (now - lastTrigger) >= State.Cooldown then
				local targetPos = findNpcCueInScaledArea()
				if targetPos then
					if State.MoveMouse then
						VirtualInputManager:SendMouseMoveEvent(targetPos.X, targetPos.Y, game)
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
