local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local VirtualInputManager = game:GetService("VirtualInputManager")

local lp = Players.LocalPlayer
local pg = lp:WaitForChild("PlayerGui")

local existingGui = pg:FindFirstChild("MovementMacroSPTS")
if existingGui then
	existingGui:Destroy()
end

-- State
local stepDuration = 0.175
local orbInterval = 0.18
local bulletInterval = 0.15
local soulInterval = 0.16
local auraInterval = 0.22

local moveEnabled = false
local jumpEnabled = false
local forwardEnabled = false
local orbsEnabled = false
local bulletEnabled = false
local soulEnabled = false
local auraEnabled = false
local fullBrightEnabled = false
local nightModeEnabled = false

-- Save original Lighting values so toggles restore cleanly
local origLighting = {
	Brightness = Lighting.Brightness,
	ClockTime = Lighting.ClockTime,
	Ambient = Lighting.Ambient,
	OutdoorAmbient = Lighting.OutdoorAmbient,
	FogEnd = Lighting.FogEnd,
	GlobalShadows = Lighting.GlobalShadows,
}

local function applyLighting()
	if fullBrightEnabled then
		Lighting.Brightness = 2
		Lighting.ClockTime = 14
		Lighting.Ambient = Color3.fromRGB(190, 190, 190)
		Lighting.OutdoorAmbient = Color3.fromRGB(190, 190, 190)
		Lighting.FogEnd = 100000
		Lighting.GlobalShadows = false
	elseif nightModeEnabled then
		Lighting.Brightness = 0.15
		Lighting.ClockTime = 0
		Lighting.Ambient = Color3.fromRGB(15, 18, 32)
		Lighting.OutdoorAmbient = Color3.fromRGB(12, 15, 28)
		Lighting.FogEnd = 180
		Lighting.GlobalShadows = true
	else
		Lighting.Brightness = origLighting.Brightness
		Lighting.ClockTime = origLighting.ClockTime
		Lighting.Ambient = origLighting.Ambient
		Lighting.OutdoorAmbient = origLighting.OutdoorAmbient
		Lighting.FogEnd = origLighting.FogEnd
		Lighting.GlobalShadows = origLighting.GlobalShadows
	end
end

local function getParts()
	local char = lp.Character or lp.CharacterAdded:Wait()
	local hrp = char:WaitForChild("HumanoidRootPart")
	local hum = char:WaitForChild("Humanoid")
	return char, hrp, hum
end

local function getCameraRelativeMove(rawInput)
	if rawInput.Magnitude == 0 then
		return Vector3.zero
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return rawInput.Unit
	end
	local forward = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
	local right = Vector3.new(cam.CFrame.RightVector.X, 0, cam.CFrame.RightVector.Z)
	if forward.Magnitude > 0 then forward = forward.Unit end
	if right.Magnitude > 0 then right = right.Unit end
	local vec = (forward * -rawInput.Z) + (right * rawInput.X)
	if vec.Magnitude > 0 then
		vec = vec.Unit
	end
	return vec
end

local function tapKey(keyCode)
	pcall(function()
		VirtualInputManager:SendKeyEvent(true, keyCode, false, game)
		task.wait(0.025)
		VirtualInputManager:SendKeyEvent(false, keyCode, false, game)
	end)
end

-- Colors: Deep Black + Neon Red
local BG_DARK = Color3.fromRGB(8, 8, 10)
local PANEL_DARK = Color3.fromRGB(14, 14, 18)
local BTN_OFF = Color3.fromRGB(24, 24, 30)
local NEON_RED = Color3.fromRGB(255, 20, 45)
local NEON_RED_DARK = Color3.fromRGB(90, 10, 22)
local TEXT_MAIN = Color3.fromRGB(245, 245, 250)
local TEXT_MUTED = Color3.fromRGB(165, 165, 178)

-- Build UI
local gui = Instance.new("ScreenGui")
gui.Name = "MovementMacroSPTS"
gui.ResetOnSpawn = false
gui.Parent = pg

local main = Instance.new("Frame")
main.Name = "MainPanel"
main.Size = UDim2.new(0, 290, 0, 326)
main.Position = UDim2.new(0.5, -145, 0.5, -163)
main.BackgroundColor3 = BG_DARK
main.BorderSizePixel = 0
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 8)

local stroke = Instance.new("UIStroke")
stroke.Color = NEON_RED
stroke.Thickness = 1.2
stroke.Parent = main

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 32)
topBar.BackgroundColor3 = PANEL_DARK
topBar.BorderSizePixel = 0
topBar.Parent = main
Instance.new("UICorner", topBar).CornerRadius = UDim.new(0, 8)

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -42, 1, 0)
title.Position = UDim2.new(0, 10, 0, 0)
title.BackgroundTransparency = 1
title.Text = "Movement Macro — SPTS"
title.TextColor3 = TEXT_MAIN
title.Font = Enum.Font.GothamBold
title.TextSize = 12
title.TextXAlignment = Enum.TextXAlignment.Left
title.Parent = topBar

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 26, 0, 22)
closeBtn.Position = UDim2.new(1, -32, 0, 5)
closeBtn.BackgroundColor3 = NEON_RED_DARK
closeBtn.Text = "X"
closeBtn.TextColor3 = NEON_RED
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 12
closeBtn.Parent = topBar
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 5)

-- Drag logic
do
	local dragging = false
	local dragStart, startPos
	topBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = main.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

-- Tabs
local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -16, 0, 26)
tabBar.Position = UDim2.new(0, 8, 0, 38)
tabBar.BackgroundTransparency = 1
tabBar.Parent = main

local mainTabBtn = Instance.new("TextButton")
mainTabBtn.Size = UDim2.new(0.5, -3, 1, 0)
mainTabBtn.Position = UDim2.new(0, 0, 0, 0)
mainTabBtn.BackgroundColor3 = NEON_RED
mainTabBtn.Text = "Main"
mainTabBtn.TextColor3 = BG_DARK
mainTabBtn.Font = Enum.Font.GothamBold
mainTabBtn.TextSize = 12
mainTabBtn.Parent = tabBar
Instance.new("UICorner", mainTabBtn).CornerRadius = UDim.new(0, 6)

local settingsTabBtn = Instance.new("TextButton")
settingsTabBtn.Size = UDim2.new(0.5, -3, 1, 0)
settingsTabBtn.Position = UDim2.new(0.5, 3, 0, 0)
settingsTabBtn.BackgroundColor3 = BTN_OFF
settingsTabBtn.Text = "Settings"
settingsTabBtn.TextColor3 = TEXT_MAIN
settingsTabBtn.Font = Enum.Font.GothamBold
settingsTabBtn.TextSize = 12
settingsTabBtn.Parent = tabBar
Instance.new("UICorner", settingsTabBtn).CornerRadius = UDim.new(0, 6)

local function makeScrollPage(visible)
	local sf = Instance.new("ScrollingFrame")
	sf.Size = UDim2.new(1, -16, 1, -74)
	sf.Position = UDim2.new(0, 8, 0, 70)
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ScrollBarThickness = 4
	sf.ScrollBarImageColor3 = NEON_RED
	sf.CanvasSize = UDim2.new(0, 0, 0, 0)
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.Visible = visible
	sf.Parent = main

	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = sf

	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = sf

	return sf
end

local mainPage = makeScrollPage(true)
local settingsPage = makeScrollPage(false)

local function styleToggle(btn, active)
	btn.BackgroundColor3 = active and NEON_RED or BTN_OFF
	btn.TextColor3 = active and BG_DARK or TEXT_MAIN
end

local function makeHalfRow(parent, order)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 32)
	row.LayoutOrder = order
	row.BackgroundTransparency = 1
	row.Parent = parent

	local leftBtn = Instance.new("TextButton")
	leftBtn.Size = UDim2.new(0.5, -3, 1, 0)
	leftBtn.Position = UDim2.new(0, 0, 0, 0)
	leftBtn.BackgroundColor3 = BTN_OFF
	leftBtn.TextColor3 = TEXT_MAIN
	leftBtn.Font = Enum.Font.GothamSemibold
	leftBtn.TextSize = 11
	leftBtn.Parent = row
	Instance.new("UICorner", leftBtn).CornerRadius = UDim.new(0, 6)

	local rightBtn = Instance.new("TextButton")
	rightBtn.Size = UDim2.new(0.5, -3, 1, 0)
	rightBtn.Position = UDim2.new(0.5, 3, 0, 0)
	rightBtn.BackgroundColor3 = BTN_OFF
	rightBtn.TextColor3 = TEXT_MAIN
	rightBtn.Font = Enum.Font.GothamSemibold
	rightBtn.TextSize = 11
	rightBtn.Parent = row
	Instance.new("UICorner", rightBtn).CornerRadius = UDim.new(0, 6)

	return leftBtn, rightBtn
end

-- Main Tab Controls
local moveBtn, jumpBtn = makeHalfRow(mainPage, 1)
local orbsBtn, bulletBtn = makeHalfRow(mainPage, 2)
local forwardBtn, soulBtn = makeHalfRow(mainPage, 3)

local auraBtn = Instance.new("TextButton")
auraBtn.Size = UDim2.new(1, 0, 0, 32)
auraBtn.LayoutOrder = 4
auraBtn.BackgroundColor3 = BTN_OFF
auraBtn.Text = "Aura: OFF (F7)"
auraBtn.TextColor3 = TEXT_MAIN
auraBtn.Font = Enum.Font.GothamSemibold
auraBtn.TextSize = 11
auraBtn.Parent = mainPage
Instance.new("UICorner", auraBtn).CornerRadius = UDim.new(0, 6)

-- Live loop timing bar right on Main (auto-syncs with Settings)
local mainTimingBar = Instance.new("Frame")
mainTimingBar.Size = UDim2.new(1, 0, 0, 28)
mainTimingBar.LayoutOrder = 5
mainTimingBar.BackgroundColor3 = PANEL_DARK
mainTimingBar.Parent = mainPage
Instance.new("UICorner", mainTimingBar).CornerRadius = UDim.new(0, 6)

local mainTimingLbl = Instance.new("TextLabel")
mainTimingLbl.Size = UDim2.new(1, -12, 1, 0)
mainTimingLbl.Position = UDim2.new(0, 6, 0, 0)
mainTimingLbl.BackgroundTransparency = 1
mainTimingLbl.Text = string.format("Move Hold: %.3fs", stepDuration)
mainTimingLbl.TextColor3 = NEON_RED
mainTimingLbl.Font = Enum.Font.Code
mainTimingLbl.TextSize = 11
mainTimingLbl.Parent = mainTimingBar

local statusLbl = Instance.new("TextLabel")
statusLbl.Size = UDim2.new(1, 0, 0, 22)
statusLbl.LayoutOrder = 6
statusLbl.BackgroundTransparency = 1
statusLbl.Text = "Status: Idle | Del: Hide UI"
statusLbl.TextColor3 = TEXT_MUTED
statusLbl.Font = Enum.Font.Gotham
statusLbl.TextSize = 11
statusLbl.Parent = mainPage

-- Settings Tab Controls
local timingRow = Instance.new("Frame")
timingRow.Size = UDim2.new(1, 0, 0, 32)
timingRow.LayoutOrder = 1
timingRow.BackgroundColor3 = PANEL_DARK
timingRow.Parent = settingsPage
Instance.new("UICorner", timingRow).CornerRadius = UDim.new(0, 6)

local timingLbl = Instance.new("TextLabel")
timingLbl.Size = UDim2.new(0.56, -6, 1, 0)
timingLbl.Position = UDim2.new(0, 8, 0, 0)
timingLbl.BackgroundTransparency = 1
timingLbl.Text = "Move Hold (s):"
timingLbl.TextColor3 = TEXT_MAIN
timingLbl.Font = Enum.Font.GothamSemibold
timingLbl.TextSize = 11
timingLbl.TextXAlignment = Enum.TextXAlignment.Left
timingLbl.Parent = timingRow

local timingBox = Instance.new("TextBox")
timingBox.Size = UDim2.new(0.4, -6, 0, 24)
timingBox.Position = UDim2.new(0.6, 0, 0, 4)
timingBox.BackgroundColor3 = BG_DARK
timingBox.Text = tostring(stepDuration)
timingBox.TextColor3 = NEON_RED
timingBox.Font = Enum.Font.Code
timingBox.TextSize = 12
timingBox.Parent = timingRow
Instance.new("UICorner", timingBox).CornerRadius = UDim.new(0, 5)

local lightRow = Instance.new("Frame")
lightRow.Size = UDim2.new(1, 0, 0, 32)
lightRow.LayoutOrder = 2
lightRow.BackgroundTransparency = 1
lightRow.Parent = settingsPage

local fullBrightBtn = Instance.new("TextButton")
fullBrightBtn.Size = UDim2.new(0.5, -3, 1, 0)
fullBrightBtn.Position = UDim2.new(0, 0, 0, 0)
fullBrightBtn.BackgroundColor3 = BTN_OFF
fullBrightBtn.Text = "Full Bright: OFF"
fullBrightBtn.TextColor3 = TEXT_MAIN
fullBrightBtn.Font = Enum.Font.GothamSemibold
fullBrightBtn.TextSize = 11
fullBrightBtn.Parent = lightRow
Instance.new("UICorner", fullBrightBtn).CornerRadius = UDim.new(0, 6)

local nightBtn = Instance.new("TextButton")
nightBtn.Size = UDim2.new(0.5, -3, 1, 0)
nightBtn.Position = UDim2.new(0.5, 3, 0, 0)
nightBtn.BackgroundColor3 = BTN_OFF
nightBtn.Text = "Night Mode: OFF"
nightBtn.TextColor3 = TEXT_MAIN
nightBtn.Font = Enum.Font.GothamSemibold
nightBtn.TextSize = 11
nightBtn.Parent = lightRow
Instance.new("UICorner", nightBtn).CornerRadius = UDim.new(0, 6)

local settingsNote = Instance.new("TextLabel")
settingsNote.Size = UDim2.new(1, 0, 0, 44)
settingsNote.LayoutOrder = 3
settingsNote.BackgroundTransparency = 1
settingsNote.TextWrapped = true
settingsNote.Text = "F1 Move | F2 Jump | F3 Forward | F4 Orbs\nF5 Bullet | F6 Soul | F7 Aura(X) | Del: UI"
settingsNote.TextColor3 = TEXT_MUTED
settingsNote.Font = Enum.Font.Gotham
settingsNote.TextSize = 10
settingsNote.Parent = settingsPage

local function refreshMainReadouts()
	mainTimingLbl.Text = string.format("Move Hold: %.3fs", stepDuration)
	if not moveEnabled then
		statusLbl.Text = string.format("Idle (%.3fs) | Del: Hide UI", stepDuration)
	end
end

local function applyTimingValue(rawText)
	local num = tonumber(rawText)
	if num and num >= 0.05 and num <= 10 then
		stepDuration = num
		timingBox.Text = tostring(stepDuration)
		refreshMainReadouts()
	else
		timingBox.Text = tostring(stepDuration)
	end
end

timingBox.FocusLost:Connect(function()
	applyTimingValue(timingBox.Text)
end)

-- Tab switching
local function selectTab(isMain)
	mainPage.Visible = isMain
	settingsPage.Visible = not isMain
	mainTabBtn.BackgroundColor3 = isMain and NEON_RED or BTN_OFF
	mainTabBtn.TextColor3 = isMain and BG_DARK or TEXT_MAIN
	settingsTabBtn.BackgroundColor3 = (not isMain) and NEON_RED or BTN_OFF
	settingsTabBtn.TextColor3 = (not isMain) and BG_DARK or TEXT_MAIN
end

mainTabBtn.MouseButton1Click:Connect(function()
	selectTab(true)
end)

settingsTabBtn.MouseButton1Click:Connect(function()
	selectTab(false)
end)

-- Lighting toggles
local function syncLightingButtons()
	fullBrightBtn.Text = "Full Bright: " .. (fullBrightEnabled and "ON" or "OFF")
	nightBtn.Text = "Night Mode: " .. (nightModeEnabled and "ON" or "OFF")
	styleToggle(fullBrightBtn, fullBrightEnabled)
	styleToggle(nightBtn, nightModeEnabled)
	applyLighting()
end

fullBrightBtn.MouseButton1Click:Connect(function()
	fullBrightEnabled = not fullBrightEnabled
	if fullBrightEnabled then
		nightModeEnabled = false
	end
	syncLightingButtons()
end)

nightBtn.MouseButton1Click:Connect(function()
	nightModeEnabled = not nightModeEnabled
	if nightModeEnabled then
		fullBrightEnabled = false
	end
	syncLightingButtons()
end)

-- RenderStepped: Jump pulsing and standalone Forward
local jumpPulse = false
local renderConn
renderConn = RunService.RenderStepped:Connect(function()
	if not gui.Parent then
		if renderConn then renderConn:Disconnect() end
		return
	end

	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum then return end

	if jumpEnabled then
		jumpPulse = not jumpPulse
		hum.Jump = jumpPulse
		local state = hum:GetState()
		if state ~= Enum.HumanoidStateType.Jumping and state ~= Enum.HumanoidStateType.Freefall then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		elseif hrp and math.abs(hrp.AssemblyLinearVelocity.Y) < 0.5 then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end

	if forwardEnabled and not moveEnabled then
		hum:Move(getCameraRelativeMove(Vector3.new(0, 0, -1)), false)
	end
end)

-- Orbs (R) loop on F4
task.spawn(function()
	while gui and gui.Parent do
		if orbsEnabled then
			tapKey(Enum.KeyCode.R)
			task.wait(orbInterval)
		else
			task.wait(0.05)
		end
	end
end)

-- Bullet (F) loop on F5
task.spawn(function()
	while gui and gui.Parent do
		if bulletEnabled then
			tapKey(Enum.KeyCode.F)
			task.wait(bulletInterval)
		else
			task.wait(0.05)
		end
	end
end)

-- Soul Attack (B) loop on F6
task.spawn(function()
	while gui and gui.Parent do
		if soulEnabled then
			tapKey(Enum.KeyCode.B)
			task.wait(soulInterval)
		else
			task.wait(0.05)
		end
	end
end)

-- Aura (X) loop on F7 for PSY AFK & FS AFK
task.spawn(function()
	while gui and gui.Parent do
		if auraEnabled then
			tapKey(Enum.KeyCode.X)
			task.wait(auraInterval)
		else
			task.wait(0.05)
		end
	end
end)

local function setMoveLoopState(state)
	moveEnabled = state
	moveBtn.Text = "Move: " .. (moveEnabled and "ON (F1)" or "OFF (F1)")
	styleToggle(moveBtn, moveEnabled)

	if moveEnabled then
		task.spawn(function()
			local sequence = {
				{ name = "W", vec = Vector3.new(0, 0, -1) },
				{ name = "A", vec = Vector3.new(-1, 0, 0) },
				{ name = "S", vec = Vector3.new(0, 0, 1) },
				{ name = "D", vec = Vector3.new(1, 0, 0) },
			}

			while moveEnabled do
				local _, _, hum = getParts()
				for _, step in ipairs(sequence) do
					if not moveEnabled then break end
					statusLbl.Text = string.format("Holding %s (%.3fs)", step.name, stepDuration)
					local elapsed = 0
					while moveEnabled and elapsed < stepDuration do
						local dt = RunService.RenderStepped:Wait()
						elapsed += dt
						hum:Move(getCameraRelativeMove(step.vec), false)
					end
				end
			end

			pcall(function()
				local _, _, hum = getParts()
				if not forwardEnabled then
					hum:Move(Vector3.zero, false)
				end
				if not jumpEnabled then
					hum.Jump = false
				end
			end)
			refreshMainReadouts()
		end)
	else
		refreshMainReadouts()
	end
end

local function setJumpState(state)
	jumpEnabled = state
	jumpBtn.Text = "Jump: " .. (jumpEnabled and "ON (F2)" or "OFF (F2)")
	styleToggle(jumpBtn, jumpEnabled)
	if not jumpEnabled then
		pcall(function()
			local _, _, hum = getParts()
			hum.Jump = false
		end)
	end
end

local function setForwardState(state)
	forwardEnabled = state
	forwardBtn.Text = "Forward: " .. (forwardEnabled and "ON (F3)" or "OFF (F3)")
	styleToggle(forwardBtn, forwardEnabled)
	if not forwardEnabled and not moveEnabled then
		pcall(function()
			local _, _, hum = getParts()
			hum:Move(Vector3.zero, false)
		end)
	end
end

local function setOrbsState(state)
	orbsEnabled = state
	orbsBtn.Text = "Orbs: " .. (orbsEnabled and "ON (F4)" or "OFF (F4)")
	styleToggle(orbsBtn, orbsEnabled)
end

local function setBulletState(state)
	bulletEnabled = state
	bulletBtn.Text = "Bullet: " .. (bulletEnabled and "ON (F5)" or "OFF (F5)")
	styleToggle(bulletBtn, bulletEnabled)
end

local function setSoulState(state)
	soulEnabled = state
	soulBtn.Text = "Soul: " .. (soulEnabled and "ON (F6)" or "OFF (F6)")
	styleToggle(soulBtn, soulEnabled)
end

local function setAuraState(state)
	auraEnabled = state
	auraBtn.Text = "Aura: " .. (auraEnabled and "ON (F7)" or "OFF (F7)")
	styleToggle(auraBtn, auraEnabled)
end

setMoveLoopState(false)
setJumpState(false)
setForwardState(false)
setOrbsState(false)
setBulletState(false)
setSoulState(false)
setAuraState(false)
refreshMainReadouts()

moveBtn.MouseButton1Click:Connect(function() setMoveLoopState(not moveEnabled) end)
jumpBtn.MouseButton1Click:Connect(function() setJumpState(not jumpEnabled) end)
forwardBtn.MouseButton1Click:Connect(function() setForwardState(not forwardEnabled) end)
orbsBtn.MouseButton1Click:Connect(function() setOrbsState(not orbsEnabled) end)
bulletBtn.MouseButton1Click:Connect(function() setBulletState(not bulletEnabled) end)
soulBtn.MouseButton1Click:Connect(function() setSoulState(not soulEnabled) end)
auraBtn.MouseButton1Click:Connect(function() setAuraState(not auraEnabled) end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.KeyCode == Enum.KeyCode.F1 then
		setMoveLoopState(not moveEnabled)
	elseif input.KeyCode == Enum.KeyCode.F2 then
		setJumpState(not jumpEnabled)
	elseif input.KeyCode == Enum.KeyCode.F3 then
		setForwardState(not forwardEnabled)
	elseif input.KeyCode == Enum.KeyCode.F4 then
		setOrbsState(not orbsEnabled)
	elseif input.KeyCode == Enum.KeyCode.F5 then
		setBulletState(not bulletEnabled)
	elseif input.KeyCode == Enum.KeyCode.F6 then
		setSoulState(not soulEnabled)
	elseif input.KeyCode == Enum.KeyCode.F7 then
		setAuraState(not auraEnabled)
	elseif input.KeyCode == Enum.KeyCode.Delete then
		main.Visible = not main.Visible
	end
end)

closeBtn.MouseButton1Click:Connect(function()
	moveEnabled = false
	jumpEnabled = false
	forwardEnabled = false
	orbsEnabled = false
	bulletEnabled = false
	soulEnabled = false
	auraEnabled = false
	fullBrightEnabled = false
	nightModeEnabled = false
	applyLighting()
	if renderConn then renderConn:Disconnect() end
	pcall(function()
		local _, _, hum = getParts()
		hum:Move(Vector3.zero, false)
		hum.Jump = false
	end)
	gui:Destroy()
end)
