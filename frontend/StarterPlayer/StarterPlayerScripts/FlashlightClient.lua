--[[
	FlashlightClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts
	First person, controls (F, touch button and gamepad), battery HUD,
	your flashlight attached to the camera and the flicker on low battery.
	The client only ASKS to turn on or off: the server is the one that decides.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

-- What the player is using right now: a laptop with a touch screen is not a phone
local function usesTouch()
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

---------------------------------------------------------------------------
-- First person
---------------------------------------------------------------------------
player.CameraMode = Enum.CameraMode.LockFirstPerson
UserInputService.MouseIconEnabled = false
StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)

-- On YOUR screen your body casts no shadows, so it doesn't block your flashlight
local function hideOwnShadows(character)
	local function apply(object)
		if object:IsA("BasePart") then
			object.CastShadow = false
		end
	end
	for _, object in ipairs(character:GetDescendants()) do
		apply(object)
	end
	character.DescendantAdded:Connect(apply)
end
if player.Character then
	hideOwnShadows(player.Character)
end
player.CharacterAdded:Connect(hideOwnShadows)

---------------------------------------------------------------------------
-- Settings and RemoteEvents (created by FlashlightServer)
---------------------------------------------------------------------------
local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local FL = Config.Flashlight

local remotes = ReplicatedStorage:WaitForChild("FlashlightRemotes")
local toggleRemote = remotes:WaitForChild("ToggleFlashlight")
local aimRemote = remotes:WaitForChild("FlashlightAim")
local notifyRemote = remotes:WaitForChild("FlashlightNotify")

local ATTACHMENT_NAME = "FlashlightAttachment"
local LIGHT_NAME = "Flashlight"

local clickSound = Instance.new("Sound")
clickSound.Name = "FlashlightClick"
clickSound.SoundId = FL.ClickSoundId
clickSound.Volume = 0.6
clickSound.Parent = SoundService

local function playClick(speed)
	clickSound.PlaybackSpeed = speed
	clickSound:Play()
end

---------------------------------------------------------------------------
-- HUD (created in code: nothing needs to be set up in StarterGui)
---------------------------------------------------------------------------
local playerGui = player:WaitForChild("PlayerGui")

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
end

local function makeLabel(parent, alignment)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(200, 200, 200)
	label.TextXAlignment = alignment
	label.Text = ""
	label.Parent = parent
	return label
end

local hud = Instance.new("ScreenGui")
hud.Name = "FlashlightHUD"
hud.ResetOnSpawn = false
hud.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "BatteryPanel"
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -14)
panel.Size = UDim2.fromOffset(250, 46)
panel.BackgroundColor3 = Color3.fromRGB(8, 8, 10)
panel.BackgroundTransparency = 0.35
panel.BorderSizePixel = 0
panel.Parent = hud
addCorner(panel, UDim.new(0, 8))

local titleLabel = makeLabel(panel, Enum.TextXAlignment.Left)
titleLabel.Position = UDim2.fromOffset(12, 5)
titleLabel.Size = UDim2.new(1, -24, 0, 16)

local valueLabel = makeLabel(panel, Enum.TextXAlignment.Right)
valueLabel.Position = UDim2.fromOffset(12, 5)
valueLabel.Size = UDim2.new(1, -24, 0, 16)

local barBack = Instance.new("Frame")
barBack.Position = UDim2.fromOffset(12, 27)
barBack.Size = UDim2.new(1, -24, 0, 10)
barBack.BackgroundColor3 = Color3.fromRGB(40, 40, 45)
barBack.BorderSizePixel = 0
barBack.Parent = panel
addCorner(barBack, UDim.new(0, 4))

local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(1, 1)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
addCorner(barFill, UDim.new(0, 4))

-- Short messages ("Sin batería", "+45 s de batería"...)
local toast = makeLabel(hud, Enum.TextXAlignment.Center)
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0.22, 0)
toast.Size = UDim2.new(1, -40, 0, 30)
toast.TextSize = 20
toast.TextColor3 = Color3.fromRGB(235, 235, 235)
toast.TextTransparency = 1
toast.TextStrokeTransparency = 1

-- Crosshair (not needed on mobile)
local crosshairGui = Instance.new("ScreenGui")
crosshairGui.Name = "Crosshair"
crosshairGui.IgnoreGuiInset = true
crosshairGui.ResetOnSpawn = false
crosshairGui.Enabled = not usesTouch()
crosshairGui.Parent = playerGui

local dot = Instance.new("Frame")
dot.AnchorPoint = Vector2.new(0.5, 0.5)
dot.Position = UDim2.fromScale(0.5, 0.5)
dot.Size = UDim2.fromOffset(3, 3)
dot.BackgroundColor3 = Color3.new(1, 1, 1)
dot.BackgroundTransparency = 0.6
dot.BorderSizePixel = 0
dot.Parent = crosshairGui
addCorner(dot, UDim.new(1, 0))

-- Touch button (only while playing with touch), above the jump button
local touchButton = Instance.new("TextButton")
touchButton.Name = "FlashlightButton"
touchButton.AnchorPoint = Vector2.new(1, 1)
touchButton.Size = UDim2.fromOffset(80, 80)
touchButton.BackgroundTransparency = 0.2
touchButton.Font = Enum.Font.GothamBold
touchButton.TextSize = 16
touchButton.Text = "LUZ"
touchButton.Visible = usesTouch()
touchButton.Parent = hud
addCorner(touchButton, UDim.new(1, 0))

local touchStroke = Instance.new("UIStroke")
touchStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
touchStroke.Thickness = 2
touchStroke.Color = Color3.fromRGB(255, 240, 210)
touchStroke.Transparency = 0.4
touchStroke.Parent = touchButton

-- Roblox's jump button is smaller on phones, so this one goes lower: higher up it would cover
-- the objective
local function placeTouchButton()
	local camera = workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1920, 1080)
	touchButton.Position = UDim2.new(1, -36, 1, math.min(view.X, view.Y) <= 500 and -110 or -230)
end
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeTouchButton)
end
placeTouchButton()

local function readBattery()
	local max = player:GetAttribute("BatteryMax") or FL.BaseBatterySeconds
	local battery = player:GetAttribute("Battery")
	if battery == nil then
		battery = max
	end
	return battery, max
end

local function updateHud()
	local battery, max = readBattery()
	local fraction = math.clamp(battery / math.max(max, 1), 0, 1)
	local on = player:GetAttribute("FlashlightOn") == true

	local title = "LINTERNA"
	if player:GetAttribute("HasExtendedBattery") then
		title = "LINTERNA+"
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		title = title .. "  [" .. FL.ToggleKey.Name .. "]"
	elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		title = title .. "  [" .. FL.ToggleGamepadButton.Name:gsub("Button", "") .. "]"
	end
	titleLabel.Text = title
	valueLabel.Text = math.floor(fraction * 100 + 0.5) .. "%  ·  " .. math.ceil(battery) .. " s"

	barFill.Size = UDim2.fromScale(fraction, 1)
	if fraction <= FL.LowBatteryFraction then
		barFill.BackgroundColor3 = Color3.fromRGB(220, 60, 50)
	elseif on then
		barFill.BackgroundColor3 = Color3.fromRGB(255, 232, 170)
	else
		barFill.BackgroundColor3 = Color3.fromRGB(150, 140, 110)
	end

	if on then
		touchButton.BackgroundColor3 = Color3.fromRGB(255, 232, 170)
		touchButton.TextColor3 = Color3.fromRGB(20, 20, 20)
	else
		touchButton.BackgroundColor3 = Color3.fromRGB(25, 25, 28)
		touchButton.TextColor3 = Color3.fromRGB(230, 230, 230)
	end
end

local toastId = 0
local toastTween = nil
local function showToast(text)
	toastId = toastId + 1
	local myId = toastId
	if toastTween then
		toastTween:Cancel()
	end
	toast.Text = text
	toast.TextTransparency = 0
	toast.TextStrokeTransparency = 0.6
	task.delay(2.2, function()
		if myId == toastId then
			toastTween = TweenService:Create(toast, TweenInfo.new(0.8), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			})
			toastTween:Play()
		end
	end)
end

---------------------------------------------------------------------------
-- Toggle on / off: F, touch button or Y on a gamepad
---------------------------------------------------------------------------
local lastPress = 0
local lastPitchSent = nil

local function requestToggle()
	local now = os.clock()
	if now - lastPress < FL.ToggleCooldown then
		return
	end
	lastPress = now

	local battery = readBattery()
	local isOn = player:GetAttribute("FlashlightOn") == true
	if not isOn and battery <= 0 then
		playClick(0.6) -- "dead" click: no battery
	else
		playClick(1)
	end
	toggleRemote:FireServer()
end

ContextActionService:BindAction("ToggleFlashlight", function(_, inputState)
	if inputState == Enum.UserInputState.Begin then
		requestToggle()
	end
	return Enum.ContextActionResult.Sink
end, false, FL.ToggleKey, FL.ToggleGamepadButton)

touchButton.Activated:Connect(requestToggle)

notifyRemote.OnClientEvent:Connect(showToast)

-- Only these attributes change the HUD (the rest, like CreatureDistance, don't redraw it)
local HUD_ATTRIBUTES = { Battery = true, BatteryMax = true, FlashlightOn = true, HasExtendedBattery = true }

player.AttributeChanged:Connect(function(attribute)
	if not HUD_ATTRIBUTES[attribute] then
		return
	end
	if attribute == "FlashlightOn" then
		if player:GetAttribute("FlashlightOn") then
			lastPitchSent = nil -- when turning on, send the orientation right away
		elseif readBattery() <= 0.15 then
			playClick(0.6) -- it turned off by itself due to lack of battery
		end
	end
	updateHud()
end)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	crosshairGui.Enabled = not usesTouch()
	touchButton.Visible = usesTouch()
	updateHud()
end)
updateHud()

---------------------------------------------------------------------------
-- Every frame
---------------------------------------------------------------------------
local lastAimSent = 0

local function getFlashlight(character)
	local head = character and character:FindFirstChild("Head")
	local attachment = head and head:FindFirstChild(ATTACHMENT_NAME)
	local light = attachment and attachment:FindFirstChild(LIGHT_NAME)
	return attachment, light
end

-- Returns 1 with normal battery; when low, the light weakens and stutters
local function flickerFactor(owner, now)
	local max = owner:GetAttribute("BatteryMax")
	local battery = owner:GetAttribute("Battery")
	if not max or not battery or max <= 0 then
		return 1
	end
	local fraction = battery / max
	if fraction >= FL.FlickerBelowFraction then
		return 1
	end
	local lowness = 1 - fraction / FL.FlickerBelowFraction -- from 0 to 1 as it runs out
	local noise = math.noise(now * 9, (owner.UserId % 997) + 0.37)
	if noise < -0.45 + 0.45 * lowness then
		return 0.05 -- momentary blackout
	end
	return 1 - 0.45 * lowness
end

RunService:BindToRenderStep("FlashlightFollow", Enum.RenderPriority.Camera.Value + 1, function()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()

	-- 1) Your flashlight follows your camera exactly (this change is only visible on your screen)
	local myAttachment = getFlashlight(player.Character)
	if myAttachment then
		myAttachment.WorldCFrame = camera.CFrame * FL.LocalOffset
	end

	-- 2) Sends whether you look up or down, so your teammates see your beam move
	if player:GetAttribute("FlashlightOn") and now - lastAimSent >= 1 / FL.AimSendRate then
		local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
		if lastPitchSent == nil or math.abs(pitch - lastPitchSent) > 0.02 then
			lastAimSent = now
			lastPitchSent = pitch
			aimRemote:FireServer(pitch)
		end
	end

	-- 3) Low battery flicker: your flashlight and your teammates'
	for _, other in ipairs(Players:GetPlayers()) do
		local _, light = getFlashlight(other.Character)
		if light then
			light.Brightness = FL.Brightness * flickerFactor(other, now)
		end
	end

	-- 4) The bar pulses when the battery is low
	local battery, max = readBattery()
	if battery / math.max(max, 1) <= FL.LowBatteryFraction then
		barFill.BackgroundTransparency = 0.3 + 0.3 * math.sin(now * 8)
	else
		barFill.BackgroundTransparency = 0
	end
end)
