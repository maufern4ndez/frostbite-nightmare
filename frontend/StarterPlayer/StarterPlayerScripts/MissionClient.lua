--[[
	MissionClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Phase 6
	What you handle in the hospital mission:
	  · Glow sticks: G, L1 on a gamepad or the BARRA button on touch screens.
	  · The patient records you find, shown as a sheet of paper.
	  · The exit keypad: mouse, finger, number keys or gamepad.
	  · Lives and glow sticks left, on the top right (on the left with touch controls).
	The server (MissionServer) checks everything: here it is only shown and requested.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local Sfx = require(ReplicatedStorage:WaitForChild("Sfx"))
local STICKS = Config.Glowsticks or {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("HospitalRemotes")
local dropGlowstick = remotes:WaitForChild("DropGlowstick")
local recordRemote = remotes:WaitForChild("ShowRecord")
local openKeypad = remotes:WaitForChild("OpenKeypad")
local keypadResult = remotes:WaitForChild("KeypadResult")
local tryCode = remotes:WaitForChild("TryCode")

local function usesTouch()
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

---------------------------------------------------------------------------
-- Lives and glow sticks
---------------------------------------------------------------------------
local hud = Instance.new("ScreenGui")
hud.Name = "MissionHUD"
hud.ResetOnSpawn = false
hud.DisplayOrder = 1
hud.Parent = playerGui

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(1, 0)
status.Position = UDim2.new(1, -16, 0, 44) -- on the right: the chat is on the left
status.Size = UDim2.fromOffset(240, 44)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 15
status.RichText = true
status.TextXAlignment = Enum.TextXAlignment.Right
status.TextYAlignment = Enum.TextYAlignment.Top
status.TextColor3 = Color3.fromRGB(214, 214, 214)
status.TextStrokeTransparency = 0.6
status.Visible = false
status.Parent = hud

local stickButton = Instance.new("TextButton")
stickButton.Name = "GlowstickButton"
stickButton.AnchorPoint = Vector2.new(1, 1)
stickButton.Position = UDim2.new(1, -128, 1, -238) -- next to LUZ
stickButton.Size = UDim2.fromOffset(64, 64)
stickButton.BackgroundColor3 = Color3.fromRGB(24, 40, 24)
stickButton.BackgroundTransparency = 0.2
stickButton.Font = Enum.Font.GothamBold
stickButton.TextSize = 13
stickButton.TextColor3 = Color3.fromRGB(170, 255, 140)
stickButton.Text = "BARRA"
stickButton.Visible = false
stickButton.Parent = hud
corner(stickButton, UDim.new(1, 0))

-- Roblox's jump button is smaller on phones, so the buttons can go lower there: higher up they
-- would cover the objective
local function placeButton()
	local camera = workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1920, 1080)
	stickButton.Position = UDim2.new(1, -128, 1, math.min(view.X, view.Y) <= 500 and -118 or -238)
end
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeButton)
end
placeButton()

-- Roblox's player list goes in the same corner as the lives: it is only shown in the lobby
local listShown = nil
local function updatePlayerList()
	local show = not (player:GetAttribute("InMatch") == true or player:GetAttribute("Downed") == true
		or player:GetAttribute("Escaping") == true)
	if show ~= listShown then
		listShown = show
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, show)
	end
end
for _, name in ipairs({ "InMatch", "Downed", "Escaping" }) do
	player:GetAttributeChangedSignal(name):Connect(updatePlayerList)
end
updatePlayerList()

local function updateStatus()
	local show = player:GetAttribute("InMatch") == true and (Config.Match.MapName == "Hospital")
	status.Visible = show
	stickButton.Visible = show and usesTouch()
	-- With touch controls the right side belongs to the buttons
	local left = usesTouch()
	status.AnchorPoint = Vector2.new(left and 0 or 1, 0)
	status.Position = left and UDim2.fromOffset(16, 44) or UDim2.new(1, -16, 0, 44)
	status.TextXAlignment = left and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right
	if show then
		local lives = player:GetAttribute("Lives") or 0
		local total = math.max(Config.Match.Lives or 1, lives)
		local hearts = string.rep("♥", lives) .. '<font color="#4a4a4a">' .. string.rep("♥", total - lives) .. "</font>"
		local sticks = player:GetAttribute("Glowsticks") or 0
		local key = ""
		if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
			key = "  [" .. (STICKS.Key or Enum.KeyCode.G).Name .. "]"
		elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			key = "  [L1]"
		end
		status.Text = '<font color="#d2413a">' .. hearts .. '</font>\n<font color="#a6f58a">BARRAS DE LUZ ' .. sticks .. key .. "</font>"
		stickButton.Text = "BARRA\n" .. sticks
	end
end
for _, name in ipairs({ "InMatch", "Lives", "Glowsticks" }) do
	player:GetAttributeChangedSignal(name):Connect(updateStatus)
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateStatus)
updateStatus()

local context = Instance.new("InputContext")
context.Name = "HospitalPlay"
local dropAction = Instance.new("InputAction")
dropAction.Name = "DropGlowstick"
dropAction.Type = Enum.InputActionType.Bool
dropAction.Parent = context
for name, key in pairs({
	Keyboard = STICKS.Key or Enum.KeyCode.G,
	Gamepad = STICKS.GamepadButton or Enum.KeyCode.ButtonL1,
}) do
	local binding = Instance.new("InputBinding")
	binding.Name = name
	binding.KeyCode = key
	binding.Parent = dropAction
end
local touchBinding = Instance.new("InputBinding")
touchBinding.Name = "Touch"
touchBinding.UIButton = stickButton
touchBinding.Parent = dropAction
context.Parent = ReplicatedStorage

local keypadOpen = false
dropAction.Pressed:Connect(function()
	if player:GetAttribute("InMatch") == true and not keypadOpen and not UserInputService:GetFocusedTextBox() then
		dropGlowstick:FireServer()
	end
end)

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------
local noteId = 0
recordRemote.OnClientEvent:Connect(function(title, body, index, digit)
	noteId = noteId + 1
	local mine = noteId
	Sfx.play("Page", { Volume = 2.5 })
	local old = playerGui:FindFirstChild("RecordNote")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "RecordNote"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Parent = playerGui
	local paper = Instance.new("Frame")
	paper.AnchorPoint = Vector2.new(0.5, 0.5)
	paper.Position = UDim2.fromScale(0.5, 1.4)
	paper.Size = UDim2.fromScale(0.86, 0.62)
	paper.Rotation = -1.5
	paper.BackgroundColor3 = Color3.fromRGB(206, 198, 174)
	paper.BorderSizePixel = 0
	paper.Parent = gui
	corner(paper, UDim.new(0, 4))
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(470, 400)
	limit.Parent = paper
	local shade = Instance.new("UIGradient")
	shade.Rotation = 70
	shade.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(168, 156, 130))
	shade.Parent = paper
	local function text(words, y, height, size, color, font)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.07, y)
		label.Size = UDim2.fromScale(0.86, height)
		label.Font = font
		label.TextScaled = true
		label.TextWrapped = true
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.TextColor3 = color
		label.Text = words
		label.Parent = paper
		local textLimit = Instance.new("UITextSizeConstraint")
		textLimit.MaxTextSize = size
		textLimit.Parent = label
		return label
	end
	text(title, 0.06, 0.1, 22, Color3.fromRGB(52, 40, 34), Enum.Font.SpecialElite)
	text(body, 0.2, 0.55, 18, Color3.fromRGB(58, 50, 44), Enum.Font.SpecialElite)
	text("Cifra " .. index .. " del código:  " .. digit, 0.8, 0.13, 30, Color3.fromRGB(150, 24, 20), Enum.Font.PermanentMarker)
	TweenService:Create(paper, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.fromScale(0.5, 0.5),
	}):Play()
	-- It leaves on its own: it never locks you in place with something behind you
	task.delay(9, function()
		if mine == noteId and gui.Parent then
			local tween = TweenService:Create(paper, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromScale(0.5, 1.5),
			})
			tween:Play()
			tween.Completed:Wait()
			gui:Destroy()
		end
	end)
end)

---------------------------------------------------------------------------
-- Keypad
---------------------------------------------------------------------------
local closeKeypad = nil
local onResult = nil -- what the open keypad does with the answer

-- Always listening: an answer that arrives with the keypad closed must not wait for the next one
keypadResult.OnClientEvent:Connect(function(right)
	if onResult then
		onResult(right)
	end
end)

openKeypad.OnClientEvent:Connect(function(length, clues, position)
	if closeKeypad or type(length) ~= "number" then
		return
	end
	keypadOpen = true
	local entered = ""
	local waiting = false
	local attempt = 0
	local connections = {}

	local gui = Instance.new("ScreenGui")
	gui.Name = "KeypadScreen"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 30
	gui.Parent = playerGui
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.9, 0.86)
	panel.BackgroundColor3 = Color3.fromRGB(34, 37, 39)
	panel.BorderSizePixel = 0
	panel.Parent = gui
	corner(panel, UDim.new(0, 12))
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 0.72
	ratio.Parent = panel
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(320, 445)
	limit.Parent = panel

	local display = Instance.new("TextLabel")
	display.Position = UDim2.fromScale(0.07, 0.05)
	display.Size = UDim2.fromScale(0.86, 0.15)
	display.BackgroundColor3 = Color3.fromRGB(10, 18, 14)
	display.TextColor3 = Color3.fromRGB(255, 78, 58)
	display.Font = Enum.Font.Code
	display.TextScaled = true
	display.Parent = panel
	corner(display, UDim.new(0, 6))
	local hint = Instance.new("TextLabel")
	hint.Position = UDim2.fromScale(0.07, 0.205)
	hint.Size = UDim2.fromScale(0.86, 0.055)
	hint.BackgroundTransparency = 1
	hint.TextColor3 = Color3.fromRGB(150, 156, 158)
	hint.Font = Enum.Font.GothamMedium
	hint.TextScaled = true
	hint.Text = "Pistas:  " .. tostring(clues)
	hint.Parent = panel

	local function show()
		display.Text = entered .. string.rep("_", length - #entered)
	end
	show()

	local function close()
		if closeKeypad == nil then
			return
		end
		closeKeypad = nil
		onResult = nil
		keypadOpen = false
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		UserInputService.MouseIconEnabled = false
		GuiService.SelectedObject = nil
		gui:Destroy()
	end
	closeKeypad = close

	local function press(digit)
		if waiting then
			return
		end
		Sfx.play("Beep", { Volume = 3, Speed = 0.9 + digit * 0.05, Duration = 0.18 })
		entered = entered .. digit
		show()
		if #entered >= length then
			waiting = true
			attempt = attempt + 1
			local mine = attempt
			tryCode:FireServer(entered)
			task.delay(2.5, function() -- in case the server doesn't answer (you moved away)
				if closeKeypad == close and waiting and mine == attempt then
					close()
				end
			end)
		end
	end
	local function erase()
		if not waiting then
			entered = entered:sub(1, -2)
			show()
		end
	end

	local first = nil
	local function key(words, column, row, color, action)
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromScale(0.07 + column * 0.295, 0.28 + row * 0.172)
		button.Size = UDim2.fromScale(0.27, 0.15)
		button.BackgroundColor3 = color
		button.TextColor3 = Color3.fromRGB(232, 236, 236)
		button.Font = Enum.Font.GothamBold
		button.TextScaled = true
		button.Text = words
		button.Modal = true -- frees the mouse in first person
		button.Parent = panel
		corner(button, UDim.new(0, 8))
		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0.2, 0)
		pad.PaddingBottom = UDim.new(0.2, 0)
		pad.Parent = button
		button.Activated:Connect(action)
		first = first or button
		return button
	end
	local grey = Color3.fromRGB(74, 80, 82)
	for digit = 1, 9 do
		key(tostring(digit), (digit - 1) % 3, math.floor((digit - 1) / 3), grey, function()
			press(digit)
		end)
	end
	key("X", 0, 3, Color3.fromRGB(120, 38, 32), close)
	key("0", 1, 3, grey, function()
		press(0)
	end)
	key("◄", 2, 3, Color3.fromRGB(92, 78, 36), erase)

	UserInputService.MouseIconEnabled = true
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = first
	end

	-- Number keys
	local NUMBERS = {}
	for i, name in ipairs({ "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }) do
		NUMBERS[Enum.KeyCode[name]] = i - 1
		NUMBERS[Enum.KeyCode["Keypad" .. name]] = i - 1
	end
	table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
		if processed and input.UserInputType == Enum.UserInputType.Keyboard then
			return -- writing in the chat
		end
		if NUMBERS[input.KeyCode] then
			press(NUMBERS[input.KeyCode])
		elseif input.KeyCode == Enum.KeyCode.Backspace then
			erase()
		elseif input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.X then
			close()
		end
	end))
	onResult = function(right)
		if right then
			waiting = true
			attempt = attempt + 1
			display.TextColor3 = Color3.fromRGB(96, 255, 130)
			display.Text = "ABIERTO"
			task.wait(0.7)
			if closeKeypad == close then
				close()
			end
		else
			display.Text = "ERROR"
			attempt = attempt + 1
			local mine = attempt
			task.wait(1)
			if closeKeypad == close and mine == attempt then
				entered = ""
				waiting = false
				show()
			end
		end
	end
	-- It closes if you walk away, go down or get out
	task.spawn(function()
		while closeKeypad == close do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not root or player:GetAttribute("InMatch") ~= true
				or (typeof(position) == "Vector3" and (root.Position - position).Magnitude > 13) then
				close()
				return
			end
			task.wait(0.2)
		end
	end)
end)
