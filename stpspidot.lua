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

-- Clean up previous UI instance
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

	-- AUTO > Movements (no original key names shown)
	AutoMove = false,
	AutoJump = false,
	AutoForward = false,
	AutoDash = false,

	-- AUTO > Combat (no original key names shown)
	AutoOrb = false,
	AutoBulletPunch = false,
	AutoSoulAttack = false,

	-- AUTO > Toggles (no original key names shown)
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

-- Internal key codes used for actual input dispatch (hidden from row labels)
local InternalKeys = {
	MoveSequence = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D },
	Jump = Enum.KeyCode.Space,
	Forward = Enum.KeyCode.W,
	Dash = Enum.KeyCode.Q,
	Orb = Enum.KeyCode.R,
	BulletPunch = Enum.KeyCode.F,
	SoulAttack = Enum.KeyCode.B,
	WalkRun = Enum.KeyCode.LeftControl,
	Aura = Enum.KeyCode.X,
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
	Pages = {},
}

-- ==========================================
-- INPUT & RESOLUTION HELPERS
-- ==========================================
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
-- LIGHTING & STATE HELPERS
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
			frame.BackgroundTransparency = math.clamp(State.Transparency, 0, 0.80)
		end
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
			tapKey(InternalKeys.WalkRun, 0.03)
		end)
	elseif stateKey == "AuraToggle" then
		task.spawn(function()
			tapKey(InternalKeys.Aura, 0.03)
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
-- BUILD GUI (580x430, Black / White / Red)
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
mainFrame.BackgroundColor3 = Color3.fromRGB(14, 14, 16)
mainFrame.BorderColor3 = Color3.fromRGB(205, 32, 44)
mainFrame.BorderSizePixel = 2
mainFrame.Active = true
mainFrame.Draggable = true
mainFrame.Parent = screenGui
UIRefs.MainFrame = mainFrame
table.insert(UIRefs.SkinnableFrames, mainFrame)

-- Header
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
titleLabel.Text = "Enhanced Macro - SPTS"
titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
titleLabel.Font = Enum.Font.GothamBold
titleLabel.TextSize = 15
titleLabel.TextXAlignment = Enum.TextXAlignment.Left
titleLabel.Parent = header

local stopAllBtn = Instance.new("TextButton")
stopAllBtn.Size = UDim2.fromOffset(92, 26)
stopAllBtn.Position = UDim2.new(1, -104, 0, 7)
stopAllBtn.BackgroundColor3 = Color3.fromRGB(205, 32, 44)
stopAllBtn.BorderSizePixel = 0
stopAllBtn.Text = "STOP ALL"
stopAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
stopAllBtn.Font = Enum.Font.GothamBold
stopAllBtn.TextSize = 11
stopAllBtn.Parent = header
stopAllBtn.MouseButton1Click:Connect(stopAllAutomations)

-- Tab Bar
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
	page.ScrollBarThickness = 6
	page.ScrollBarImageColor3 = Color3.fromRGB(205, 32, 44)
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
	table.insert(UIRefs.Pages, page)

	btn.MouseButton1Click:Connect(function()
		for tName, tPage in pairs(tabPages) do
			local selected = (tName == name)
			tPage.Visible = selected
			tabButtons[tName].BackgroundColor3 = selected and Color3.fromRGB(205, 32, 44) or Color3.fromRGB(26, 26, 30)
			tabButtons[tName].TextColor3 = Color3.fromRGB(255, 255, 255)
		end
	end)

	return page
end

local function addSectionHeader(parent, text, order)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, -6, 0, 24)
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

local function addToggleRow(parent, labelText, stateKey, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -6, 0, 38)
	row.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
	row.BorderColor3 = Color3.fromRGB(45, 45, 52)
	row.BorderSizePixel = 1
	row.LayoutOrder = order
	row.Parent = parent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.72, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = labelText
	lbl.TextColor3 = Color3.fromRGB(245, 245, 248)
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = row

	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(78, 26)
	btn.Position = UDim2.new(1, -88, 0.5, -13)
	btn.BackgroundColor3 = Color3.fromRGB(34, 34, 38)
	btn.BorderSizePixel = 0
	btn.Text = "OFF"
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Parent = row

	UIRefs.ToggleButtons[stateKey] = btn
	btn.MouseButton1Click:Connect(function()
		onStateToggled(stateKey, not State[stateKey])
	end)
end

local function addStepperRow(parent, labelText, getDisplayFn, onStepFn, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -6, 0, 38)
	row.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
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

local autoPage = createTabButton("AUTO", 1, 3)
local npcPage = createTabButton("NPC", 2, 3)
local settingsPage = createTabButton("Settings", 3, 3)

-- ==========================================
-- TAB 1: AUTO
-- ==========================================
addSectionHeader(autoPage, "Movements", 1)
addToggleRow(autoPage, "Move", "AutoMove", 2)
addToggleRow(autoPage, "Jump", "AutoJump", 3)
addToggleRow(autoPage, "Forward", "AutoForward", 4)
addToggleRow(autoPage, "Dash", "AutoDash", 5)

addSectionHeader(autoPage, "Combat", 6)
addToggleRow(autoPage, "Orb", "AutoOrb", 7)
addToggleRow(autoPage, "Bullet Punch", "AutoBulletPunch", 8)
addToggleRow(autoPage, "Soul Attack", "AutoSoulAttack", 9)

addSectionHeader(autoPage, "Toggles", 10)
addToggleRow(autoPage, "Walk/Run", "WalkRun", 11)
addToggleRow(autoPage, "Aura On/Off", "AuraToggle", 12)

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

addStepperRow(settingsPage, "Move Hold", function()
	return string.format("%.2fs", State.MoveHold)
end, function(dir)
	State.MoveHold = math.clamp(State.MoveHold + (dir * 0.05), 0.05, 2.00)
end, 2)

addToggleRow(settingsPage, "Full Bright", "FullBright", 3)
addToggleRow(settingsPage, "Night Mode", "NightMode", 4)

do
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, -6, 0, 38)
	row.BackgroundColor3 = Color3.fromRGB(24, 24, 28)
	row.BorderColor3 = Color3.fromRGB(45, 45, 52)
	row.BorderSizePixel = 1
	row.LayoutOrder = 5
	row.Parent = settingsPage

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.55, -10, 1, 0)
	lbl.Position = UDim2.fromOffset(10, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = "UI Toggle"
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

-- Initial tab selection
autoPage.Visible = true
tabButtons["AUTO"].BackgroundColor3 = Color3.fromRGB(205, 32, 44)
tabButtons["AUTO"].TextColor3 = Color3.fromRGB(255, 255, 255)
refreshAllVisuals()

-- ==========================================
-- UI TOGGLE KEY LISTENER
-- ==========================================
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Keyboard then
		if State.ListeningForUiKey then
			if input.KeyCode ~= Enum.KeyCode.Unknown then
				State.UiToggleKey = input.KeyCode
			end
			State.ListeningForUiKey = false
			refreshAllVisuals()
			return
		end

		if input.KeyCode == State.UiToggleKey then
			State.Visible = not State.Visible
			mainFrame.Visible = State.Visible
		end
	end
end)

-- ==========================================
-- INDEPENDENT LOOPS
-- ==========================================
-- 1. Directional movement loop
task.spawn(function()
	local idx = 1
	while true do
		if State.AutoMove then
			local keyCode = InternalKeys.MoveSequence[idx]
			idx = (idx % #InternalKeys.MoveSequence) + 1
			holdKey(keyCode, State.MoveHold)
		elseif State.AutoForward then
			holdKey(InternalKeys.Forward, State.MoveHold)
		else
			task.wait(0.05)
		end
	end
end)

-- 2. Jump loop
task.spawn(function()
	while true do
		if State.AutoJump then
			tapKey(InternalKeys.Jump, 0.03)
			task.wait(0.15)
		else
			task.wait(0.05)
		end
	end
end)

-- 3. Dash loop
task.spawn(function()
	while true do
		if State.AutoDash then
			tapKey(InternalKeys.Dash, 0.03)
			task.wait(0.15)
		else
			task.wait(0.05)
		end
	end
end)

-- 4. Combat loops (independent so toggling one never stalls another)
task.spawn(function()
	while true do
		if State.AutoOrb then
			tapKey(InternalKeys.Orb, 0.03)
			task.wait(0.08)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoBulletPunch then
			tapKey(InternalKeys.BulletPunch, 0.03)
			task.wait(0.08)
		else
			task.wait(0.05)
		end
	end
end)

task.spawn(function()
	while true do
		if State.AutoSoulAttack then
			tapKey(InternalKeys.SoulAttack, 0.03)
			task.wait(0.08)
		else
			task.wait(0.05)
		end
	end
end)

-- 5. NPC resolution-scaled scanner loop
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
