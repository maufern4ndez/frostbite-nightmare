--[[
	CreatureClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Phase 6
	What you notice when the creature is nearby:
	  · The screen edges darken and your heart beats faster the closer it is; if it is
	    chasing you, the border turns red.
	  · Very close, your flashlight flickers.
	  · Hidden in a closet: you face the door and a hint tells you how to get out.
	  · If it catches you: full-screen jumpscare.
	  · If your battery runs out: it screams at you (Hunted attribute) and your view shakes.
	It also moves its limbs (the server only moves its body and says how: Mode attribute) and
	swings the closet doors when someone gets in or out.
	Reads the CreatureDistance, Chased, Hidden and InMatch attributes set by CreatureServer.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local CREATURE = Config.Creature or {}
local CreatureModel = require(ReplicatedStorage:WaitForChild("CreatureModel"))
local Sfx = require(ReplicatedStorage:WaitForChild("Sfx"))
local player = Players.LocalPlayer
local caughtEvent = ReplicatedStorage:WaitForChild("CreatureRemotes"):WaitForChild("CreatureCaught")
local playerGui = player:WaitForChild("PlayerGui")

local NEAR_RANGE = 38     -- effects start from this distance
local FLICKER_RANGE = 16  -- closer than this, your flashlight flickers

---------------------------------------------------------------------------
-- Dark edges (below the rest of the UI)
---------------------------------------------------------------------------
local vignetteGui = Instance.new("ScreenGui")
vignetteGui.Name = "CreatureVignette"
vignetteGui.IgnoreGuiInset = true
vignetteGui.ResetOnSpawn = false
vignetteGui.DisplayOrder = -1
vignetteGui.Parent = playerGui

local edges = {}
local function addEdge(position, size, rotation)
	local frame = Instance.new("Frame")
	frame.Position = position
	frame.Size = size
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BackgroundTransparency = 1
	frame.Parent = vignetteGui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = frame
	table.insert(edges, frame)
end
addEdge(UDim2.fromScale(0, 0), UDim2.fromScale(0.35, 1), 0)      -- left
addEdge(UDim2.fromScale(0.65, 0), UDim2.fromScale(0.35, 1), 180) -- right
addEdge(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.35), 90)     -- top
addEdge(UDim2.fromScale(0, 0.65), UDim2.fromScale(1, 0.35), 270) -- bottom

---------------------------------------------------------------------------
-- Hidden hint
---------------------------------------------------------------------------
local hudGui = Instance.new("ScreenGui")
hudGui.Name = "CreatureHUD"
hudGui.ResetOnSpawn = false
hudGui.DisplayOrder = 1
hudGui.Parent = playerGui

local function exitHint()
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		return "toca «Salir» para salir"
	elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		return "mantén X para salir"
	end
	return "mantén E para salir"
end

local hiddenLabel = Instance.new("TextLabel")
hiddenLabel.AnchorPoint = Vector2.new(0.5, 1)
hiddenLabel.Position = UDim2.new(0.5, 0, 1, -72) -- above the battery panel
hiddenLabel.Size = UDim2.new(1, -40, 0, 24)
hiddenLabel.BackgroundTransparency = 1
hiddenLabel.Font = Enum.Font.GothamBold
hiddenLabel.TextScaled = true
hiddenLabel.TextColor3 = Color3.fromRGB(190, 220, 255)
hiddenLabel.TextStrokeTransparency = 0.5
hiddenLabel.Text = "Escondido  ·  " .. exitHint()
hiddenLabel.Visible = false
hiddenLabel.Parent = hudGui
local sizeLimit = Instance.new("UITextSizeConstraint")
sizeLimit.MaxTextSize = 18
sizeLimit.MinTextSize = 10
sizeLimit.Parent = hiddenLabel

-- When you hide: you face the closet door and its prompt says «Salir» (Get out) (only on your screen)
local localPrompt = nil

local function nearestClosetPrompt(position)
	local matches = workspace:FindFirstChild("Matches")
	if not matches then
		return nil
	end
	local best, bestDistance = nil, 5
	-- Only the closets are searched (each match's Closets folder), not the whole building
	for _, map in ipairs(matches:GetChildren()) do
		local closets = map:FindFirstChild("Closets")
		if closets then
			for _, object in ipairs(closets:GetDescendants()) do
				if object:IsA("ProximityPrompt") and object.Name == "ClosetPrompt" and object.Parent
					and object.Parent:IsA("BasePart") then
					local distance = (object.Parent.Position - position).Magnitude
					if distance < bestDistance then
						best, bestDistance = object, distance
					end
				end
			end
		end
	end
	return best
end

UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
	hiddenLabel.Text = "Escondido  ·  " .. exitHint()
end)

player:GetAttributeChangedSignal("Hidden"):Connect(function()
	if player:GetAttribute("Hidden") == true then
		task.wait(0.1) -- let the new position arrive
		if player:GetAttribute("Hidden") ~= true then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local prompt = root and nearestClosetPrompt(root.Position)
		if prompt then
			localPrompt = prompt
			prompt.ActionText = "Salir"
			local door = prompt.Parent.Position
			local direction = Vector3.new(door.X - root.Position.X, 0, door.Z - root.Position.Z)
			local camera = workspace.CurrentCamera
			if camera and direction.Magnitude > 0.1 then
				local position = camera.CFrame.Position
				camera.CFrame = CFrame.lookAt(position, position + direction.Unit)
			end
		end
	elseif localPrompt then
		localPrompt.ActionText = "Esconderse"
		localPrompt = nil
	end
end)

---------------------------------------------------------------------------
-- Heartbeat
---------------------------------------------------------------------------
local heartbeat = Instance.new("Sound")
heartbeat.Name = "Heartbeat"
heartbeat.SoundId = CREATURE.HeartbeatSoundId or ""
heartbeat.PlaybackSpeed = 0.55
heartbeat.Volume = 0
heartbeat.Parent = SoundService

local function thump(volume)
	heartbeat.Volume = volume
	heartbeat:Play()
end

---------------------------------------------------------------------------
-- Every frame (after FlashlightClient, which runs at Camera + 1)
---------------------------------------------------------------------------
local nextBeat = 0
local beatBoost = 0
local shownAlpha, shownChased = nil, nil -- the last values applied to the edges

RunService:BindToRenderStep("CreatureEffects", Enum.RenderPriority.Camera.Value + 2, function(dt)
	local now = os.clock()
	local inMatch = player:GetAttribute("InMatch") == true
	local distance = player:GetAttribute("CreatureDistance") or 999
	local chased = player:GetAttribute("Chased") == true

	local intensity = 0
	if inMatch then
		intensity = math.clamp(1 - (distance - 6) / (NEAR_RANGE - 6), 0, 1)
		if chased then
			intensity = math.max(intensity, 0.6)
		end
	end

	-- Heartbeat: faster and louder the closer it is
	if intensity > 0.12 and now >= nextBeat then
		nextBeat = now + 1.1 - 0.7 * intensity
		beatBoost = 0.25
		local volume = 0.15 + 0.5 * intensity
		thump(volume)
		task.delay(0.17, function()
			thump(volume * 0.7)
		end)
	end
	beatBoost = math.max(0, beatBoost - dt)

	-- The edges are only touched when they change (in the lobby, almost never)
	local alpha = math.clamp(intensity * 0.8 + beatBoost * intensity, 0, 0.95)
	if alpha ~= shownAlpha or chased ~= shownChased then
		shownAlpha, shownChased = alpha, chased
		local color = chased and Color3.fromRGB(90, 0, 0) or Color3.new(0, 0, 0)
		for _, frame in ipairs(edges) do
			frame.BackgroundColor3 = color
			frame.BackgroundTransparency = 1 - alpha
		end
	end

	-- Very close: your flashlight flickers (FlashlightClient already set this frame's brightness)
	if inMatch and distance < FLICKER_RANGE then
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		local attachment = head and head:FindFirstChild("FlashlightAttachment")
		local light = attachment and attachment:FindFirstChild("Flashlight")
		if light and light.Enabled then
			local nearness = 1 - distance / FLICKER_RANGE
			if math.noise(now * 13, 4.2) < -0.2 + 0.45 * nearness then
				light.Brightness = light.Brightness * 0.08
			else
				light.Brightness = light.Brightness * (1 - 0.35 * nearness)
			end
		end
	end

	hiddenLabel.Visible = inMatch and player:GetAttribute("Hidden") == true
end)

---------------------------------------------------------------------------
-- Its limbs
---------------------------------------------------------------------------
local ANIMATE_RANGE = 130 -- farther than this it isn't seen: nothing is computed
local bodies = {}         -- [model] = { root, joints, state }

local function trackCreature(model)
	if model.Name ~= "Acechador" or not model:IsA("Model") then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 10)
	if root then
		task.wait(0.2) -- let the rest of the parts arrive
		bodies[model] = { root = root, joints = CreatureModel.joints(model), state = {} }
	end
end

local function trackMap(map)
	map.ChildAdded:Connect(trackCreature)
	for _, child in ipairs(map:GetChildren()) do
		task.spawn(trackCreature, child)
	end
end

task.spawn(function()
	local matches = workspace:WaitForChild("Matches")
	matches.ChildAdded:Connect(trackMap)
	for _, map in ipairs(matches:GetChildren()) do
		trackMap(map)
	end
end)

RunService.PreSimulation:Connect(function(dt)
	local camera = workspace.CurrentCamera
	for model, body in pairs(bodies) do
		if not model:IsDescendantOf(workspace) then
			bodies[model] = nil
		elseif camera and (camera.CFrame.Position - body.root.Position).Magnitude < ANIMATE_RANGE then
			local velocity = body.root.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			CreatureModel.animate(body.joints, body.state, dt, model:GetAttribute("Mode") or "walk", speed)
		end
	end
end)

---------------------------------------------------------------------------
-- Closet doors
---------------------------------------------------------------------------
local swinging = {} -- [model] = true while its door moves

local function swingCloset(model)
	if swinging[model] then
		return
	end
	local slats = {}
	for i = 1, 4 do
		local slat = model:FindFirstChild("Slat" .. i)
		if slat then
			table.insert(slats, { part = slat, home = slat.CFrame })
		end
	end
	if #slats == 0 then
		return
	end
	swinging[model] = true
	Sfx.at(slats[2] and slats[2].part or slats[1].part, "Creak", { Volume = 1.6, Speed = 1.35, Range = 45, Duration = 1.6 })
	local started = os.clock()
	local TOTAL = 1.15
	while model.Parent do
		local k = (os.clock() - started) / TOTAL
		if k >= 1 then
			break
		end
		-- Opens quickly and closes slowly
		local open = k < 0.3 and k / 0.3 or 1 - ((k - 0.3) / 0.7) ^ 1.6
		for _, slat in ipairs(slats) do
			local hinge = CFrame.new(-slat.part.Size.X / 2, 0, 0)
			slat.part.CFrame = slat.home * hinge * CFrame.Angles(0, math.rad(105 * open), 0) * hinge:Inverse()
		end
		RunService.PreRender:Wait()
	end
	for _, slat in ipairs(slats) do
		slat.part.CFrame = slat.home
	end
	if model.Parent and slats[1].part.Parent then
		Sfx.at(slats[1].part, "Knock", { Volume = 0.8, Speed = 0.8, Range = 40, Duration = 0.5 })
	end
	swinging[model] = nil
end

local function trackCloset(model)
	model:GetAttributeChangedSignal("Swing"):Connect(function()
		swingCloset(model)
	end)
end
CollectionService:GetInstanceAddedSignal("Closet"):Connect(trackCloset)
for _, model in ipairs(CollectionService:GetTagged("Closet")) do
	trackCloset(model)
end

---------------------------------------------------------------------------
-- Jumpscare when it catches you
-- Drawn by the jumpscare system (ReplicatedStorage > Jumpscare, «Acechador» jumpscare).
-- If that module is missing or GameConfig.Jumpscare.Enabled = false, the old simple jumpscare is shown.
---------------------------------------------------------------------------
local jumpscareModule = nil -- false = it couldn't be loaded
local function getJumpscare()
	if jumpscareModule == nil then
		local module = ReplicatedStorage:FindFirstChild("Jumpscare")
		if not (module and module:IsA("ModuleScript")) then
			return nil
		end
		local ok, result = pcall(require, module)
		if ok then
			jumpscareModule = result
		else
			warn("[CreatureClient] No se pudo cargar Jumpscare: " .. tostring(result))
			jumpscareModule = false
		end
	end
	return jumpscareModule or nil
end

local function legacyScare(creature)
	local layer = Instance.new("ScreenGui")
	layer.Name = "CreatureScare"
	layer.IgnoreGuiInset = true
	layer.ResetOnSpawn = false
	layer.DisplayOrder = 100
	layer.Parent = playerGui

	local view = Instance.new("ViewportFrame")
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
	view.Ambient = Color3.fromRGB(150, 165, 190)
	view.LightColor = Color3.fromRGB(170, 215, 255)
	view.Parent = layer

	if typeof(creature) == "Instance" and creature:FindFirstChild("Head") then
		local ok, copy = pcall(function()
			return creature:Clone()
		end)
		local copyHead = ok and copy and copy:FindFirstChild("Head")
		if copyHead then
			for _, object in ipairs(copy:GetDescendants()) do
				if object:IsA("Sound") then
					object:Destroy() -- sounds aren't needed in the copy
				end
			end
			copy.Parent = view
			local face = copyHead.Position
			local front = copyHead.CFrame.LookVector
			local camera = Instance.new("Camera")
			camera.FieldOfView = 60
			camera.CFrame = CFrame.lookAt(face + front * 6, face)
			camera.Parent = view
			view.CurrentCamera = camera
			TweenService:Create(camera, TweenInfo.new(0.2), { CFrame = CFrame.lookAt(face + front * 2.4, face) }):Play()
		end
	end

	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	flash.BackgroundTransparency = 0.2
	flash.BorderSizePixel = 0
	flash.Parent = layer
	TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.05, 0.8)
	label.Size = UDim2.fromScale(0.9, 0.1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(220, 235, 255)
	label.Text = string.upper(CREATURE.DisplayName or "La criatura") .. " TE HA ATRAPADO"
	label.Parent = layer

	local scream = Instance.new("Sound")
	scream.SoundId = CREATURE.AlertSoundId or ""
	scream.PlaybackSpeed = 0.7
	scream.Volume = 1
	scream.Parent = layer
	scream:Play()

	Debris:AddItem(layer, 1.8)
end

caughtEvent.OnClientEvent:Connect(function(creature)
	local Jumpscare = getJumpscare()
	if Jumpscare and Jumpscare.Play("Acechador", { Model = creature }) then
		return
	end
	legacyScare(creature)
end)

---------------------------------------------------------------------------
-- Your battery ran out: it screams at you
---------------------------------------------------------------------------
local NO_BATTERY = CREATURE.NoBattery or {}

player:GetAttributeChangedSignal("Hunted"):Connect(function()
	if player:GetAttribute("Hunted") ~= true or NO_BATTERY.Scream == false then
		return
	end
	-- First a breath in the dark... and then the scream
	Sfx.play("Breath", { Volume = 2.2, Speed = 0.9, Duration = 0.7 })
	task.wait(0.7)
	if player:GetAttribute("Hunted") ~= true or player:GetAttribute("InMatch") ~= true then
		return
	end
	Sfx.play("Roar", { Volume = 4, Speed = 0.92, Duration = 3.2 })
	Sfx.play("Boom", { Volume = 1.4, Speed = 0.7 })
	if NO_BATTERY.ScreamFace ~= false then
		local Jumpscare = getJumpscare()
		local body = nil
		for model in pairs(bodies) do
			if model:IsDescendantOf(workspace) then
				body = model
			end
		end
		if Jumpscare then
			Jumpscare.Play("SinBateria", { Model = body })
		end
	end
	local started = os.clock()
	while os.clock() - started < 1.6 do
		local left = 1 - (os.clock() - started) / 1.6
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.CameraOffset = Vector3.new(math.noise(os.clock() * 22, 1), math.noise(os.clock() * 22, 9), 0) * 0.55 * left
		end
		RunService.PreRender:Wait()
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.CameraOffset = Vector3.zero
	end
end)
