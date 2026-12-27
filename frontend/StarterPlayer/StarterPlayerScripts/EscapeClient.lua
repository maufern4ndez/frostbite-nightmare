--[[
	EscapeClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Phase 6
	What is seen when someone gets out of the hospital.
	  · If it is YOU: a sequence of about 12 seconds. Your character runs down the tunnel, the
	    lamps die behind it and the creature gains on it; it slides under the shutter, a hand
	    comes out from below... and outside, silence. Almost.
	    It happens on a set only you see, far from the map: nobody can hurt you there.
	  · If it is A TEAMMATE: you see them run down the tunnel with the creature behind them
	    while the lights go out.
	Started by MatchServer (MatchRemotes > EscapeStarted); at the end this script answers with
	EscapeFinished and you go back to the lobby. Settings: GameConfig.Escape.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local CreatureModel = require(ReplicatedStorage:WaitForChild("CreatureModel"))
local Sfx = require(ReplicatedStorage:WaitForChild("Sfx"))
local ESCAPE = Config.Escape or {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("MatchRemotes")
local escapeStarted = remotes:WaitForChild("EscapeStarted")
local escapeFinished = remotes:WaitForChild("EscapeFinished")

local V, C, M = Vector3.new, CFrame.new, Enum.Material
local rad = math.rad
local ORIGIN = C(0, 3000, 0)    -- the set: far from everything
local SHUTTER_Z = -92           -- the runner starts at z = 0 and runs toward -Z
local WIDTH, HEIGHT = 13, 11

---------------------------------------------------------------------------
-- The set
---------------------------------------------------------------------------
local function newPart(parent, name, size, cframe, color, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = ORIGIN * cframe
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function sphere(p)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function buildSet()
	local set = Instance.new("Folder")
	set.Name = "EscapeSet"
	local concrete, dark = Color3.fromRGB(84, 88, 88), Color3.fromRGB(40, 42, 44)
	local length = 40 - SHUTTER_Z
	local middle = (40 + SHUTTER_Z) / 2
	newPart(set, "Floor", V(WIDTH, 1, length), C(0, -0.5, middle), Color3.fromRGB(66, 68, 70), M.Concrete)
	newPart(set, "Ceiling", V(WIDTH, 1, length), C(0, HEIGHT + 0.5, middle), dark, M.Concrete)
	newPart(set, "Wall", V(1, HEIGHT, length), C(-WIDTH / 2, HEIGHT / 2, middle), concrete, M.Concrete)
	newPart(set, "Wall", V(1, HEIGHT, length), C(WIDTH / 2, HEIGHT / 2, middle), concrete, M.Concrete)
	newPart(set, "Back", V(WIDTH, HEIGHT, 1), C(0, HEIGHT / 2, 40), Color3.new(0, 0, 0), M.SmoothPlastic)
	for _, x in ipairs({ -5.6, 5.5 }) do
		local pipe = newPart(set, "Pipe", V(length, 0.7, 0.7), C(x, 9.6, middle) * CFrame.Angles(0, rad(90), 0),
			Color3.fromRGB(92, 58, 42), M.CorrodedMetal)
		pipe.Shape = Enum.PartType.Cylinder
	end
	for z = 30, SHUTTER_Z, -8 do -- ribs: they give a sense of speed
		newPart(set, "Rib", V(0.5, HEIGHT, 0.6), C(-WIDTH / 2 + 0.6, HEIGHT / 2, z), dark, M.Metal)
		newPart(set, "Rib", V(0.5, HEIGHT, 0.6), C(WIDTH / 2 - 0.6, HEIGHT / 2, z), dark, M.Metal)
	end

	local lamps = {}
	for z = 24, SHUTTER_Z + 6, -13 do
		local tube = newPart(set, "Tube", V(0.9, 0.15, 5), C(0, HEIGHT - 0.2, z), Color3.fromRGB(226, 240, 228), M.Neon)
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 130
		light.Range = 22
		light.Brightness = 1.7
		light.Color = Color3.fromRGB(200, 226, 205)
		light.Shadows = true
		light.Parent = tube
		table.insert(lamps, { z = z, tube = tube, light = light, on = true })
	end
	for z = 32, SHUTTER_Z, -26 do -- red lights: they never go out and outline the creature
		for _, x in ipairs({ -1, 1 }) do
			local red = newPart(set, "Red", V(0.3, 0.5, 1.2), C(x * (WIDTH / 2 - 0.7), 7.6, z), Color3.fromRGB(210, 34, 22), M.Neon)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 40, 24)
			light.Range = 14
			light.Brightness = 0.9
			light.Shadows = false
			light.Parent = red
		end
	end

	-- The shutter and the facade
	local shutter = Instance.new("Model")
	shutter.Name = "Shutter"
	local plate = newPart(shutter, "Plate", V(WIDTH - 1, HEIGHT, 0.5), C(0, HEIGHT / 2, SHUTTER_Z), Color3.fromRGB(96, 100, 102), M.CorrodedMetal)
	shutter.PrimaryPart = plate
	for i = 0, 9 do
		newPart(shutter, "Slat", V(WIDTH - 1, 0.2, 0.8), C(0, 0.4 + i * 1.12, SHUTTER_Z), Color3.fromRGB(62, 66, 68), M.Metal)
	end
	shutter.Parent = set
	newPart(set, "Facade", V(70, 14, 1), C(0, HEIGHT + 7, SHUTTER_Z), Color3.fromRGB(58, 60, 62), M.Brick)
	newPart(set, "Facade", V(30, HEIGHT, 1), C(-WIDTH / 2 - 14.5, HEIGHT / 2, SHUTTER_Z), Color3.fromRGB(58, 60, 62), M.Brick)
	newPart(set, "Facade", V(30, HEIGHT, 1), C(WIDTH / 2 + 14.5, HEIGHT / 2, SHUTTER_Z), Color3.fromRGB(58, 60, 62), M.Brick)

	-- Outside: snow, night and a lonely lamp post
	newPart(set, "Snow", V(160, 1, 90), C(0, -0.5, SHUTTER_Z - 45), Color3.fromRGB(196, 208, 224), M.Snow)
	for i = 1, 9 do
		local x = (i - 5) * 13 + (i % 2) * 5
		sphere(newPart(set, "Drift", V(22, 4 + i % 3, 14), C(x, -0.6, SHUTTER_Z - 52 - (i % 3) * 7), Color3.fromRGB(180, 194, 214), M.Snow))
		local trunk = newPart(set, "Tree", V(1, 26, 1), C(x + 6, 12, SHUTTER_Z - 58 - (i % 4) * 5) * CFrame.Angles(0, 0, rad(i % 3 * 3 - 3)),
			Color3.fromRGB(16, 16, 18), M.Wood)
		trunk.CastShadow = false
	end
	local post = newPart(set, "Moon", V(1, 1, 1), C(-7, 15, SHUTTER_Z - 16), Color3.new(1, 1, 1), M.SmoothPlastic)
	post.Transparency = 1
	local moon = Instance.new("PointLight")
	moon.Color = Color3.fromRGB(150, 185, 255)
	moon.Range = 44
	moon.Brightness = 1.5
	moon.Shadows = true
	moon.Parent = post
	local cloud = newPart(set, "Snowfall", V(50, 1, 44), C(0, 20, SHUTTER_Z - 24), Color3.new(1, 1, 1), M.SmoothPlastic)
	cloud.Transparency = 1
	local flakes = Instance.new("ParticleEmitter")
	flakes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	flakes.Color = ColorSequence.new(Color3.fromRGB(225, 235, 255))
	flakes.Size = NumberSequence.new(0.16)
	flakes.Transparency = NumberSequence.new(0.25)
	flakes.EmissionDirection = Enum.NormalId.Bottom
	flakes.Speed = NumberRange.new(4, 8)
	flakes.Lifetime = NumberRange.new(4, 6)
	flakes.Rate = 110
	flakes.SpreadAngle = Vector2.new(18, 18)
	flakes.LightInfluence = 0.2
	flakes.Parent = cloud
	set.Parent = workspace
	flakes:Emit(200)
	return { folder = set, lamps = lamps, shutter = shutter, plate = plate }
end

---------------------------------------------------------------------------
-- Your double
---------------------------------------------------------------------------
local FALLBACK = {
	R15 = { run = "rbxassetid://913376220", sit = "rbxassetid://2506281703", idle = "rbxassetid://507766388" },
	R6 = { run = "rbxassetid://180426354", sit = "rbxassetid://178130996", idle = "rbxassetid://180435571" },
}

local function animationId(character, name, rig)
	local animate = character:FindFirstChild("Animate")
	local value = animate and animate:FindFirstChild(name)
	local animation = value and value:FindFirstChildWhichIsA("Animation")
	if animation and animation.AnimationId ~= "" then
		return animation.AnimationId
	end
	return FALLBACK[rig][name]
end

local function buildDouble(parent)
	local character = player.Character
	if not character or not character:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	local wasArchivable = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = wasArchivable
	local humanoid = copy and copy:FindFirstChildOfClass("Humanoid")
	local root = copy and copy:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return nil
	end
	local rig = humanoid.RigType == Enum.HumanoidRigType.R6 and "R6" or "R15"
	local ids = {}
	for _, name in ipairs({ "run", "sit", "idle" }) do
		ids[name] = animationId(character, name, rig)
	end
	for _, object in ipairs(copy:GetDescendants()) do
		if object:IsA("LuaSourceContainer") or object:IsA("Sound") or object:IsA("ForceField") or object:IsA("Light")
			or object:IsA("Tool") or object:IsA("BillboardGui") then
			object:Destroy()
		elseif object:IsA("BasePart") then
			object.Anchored = object == root
			object.CanCollide = false
			object.CanQuery = false
			object.CanTouch = false
			object.CastShadow = true
			object.LocalTransparencyModifier = 0
		end
	end
	copy.Name = "Doble"
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false
	copy.Parent = parent
	local height = humanoid.HipHeight + root.Size.Y / 2
	if rig == "R6" then
		height = 3
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local tracks = {}
	for name, id in pairs(ids) do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local ok, track = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		if ok then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Action
			tracks[name] = track
		end
	end
	local light = Instance.new("PointLight") -- so it is always visible in front of the camera
	light.Color = Color3.fromRGB(255, 226, 190)
	light.Range = 13
	light.Brightness = 0.55
	light.Shadows = false
	light.Parent = root
	local double = { model = copy, root = root, height = height, light = light }
	function double.play(name, speed)
		for key, track in pairs(tracks) do
			if key == name then
				if not track.IsPlaying then
					track:Play(0.12)
				end
				track:AdjustSpeed(speed or 1)
			elseif track.IsPlaying then
				track:Stop(0.12)
			end
		end
	end
	return double
end

-- A hand that sticks out from under the shutter
local function buildHand(parent)
	local model = Instance.new("Model")
	model.Name = "Hand"
	local skin, bone = Color3.fromRGB(150, 150, 141), Color3.fromRGB(70, 22, 18)
	local arm = sphere(newPart(model, "Arm", V(0.5, 0.44, 5.6), C(0, 0.32, 2.6), skin, M.SmoothPlastic))
	model.PrimaryPart = arm
	sphere(newPart(model, "Palm", V(0.85, 0.35, 0.95), C(0, 0.3, -0.1), skin, M.SmoothPlastic))
	for i = -2, 1 do
		local x = (i + 0.5) * 0.22
		sphere(newPart(model, "Finger", V(0.17, 0.16, 0.95), C(x * 1.25, 0.42, -0.75) * CFrame.Angles(rad(14), rad(-x * 20), 0), skin, M.SmoothPlastic))
		sphere(newPart(model, "Claw", V(0.12, 0.13, 0.75), C(x * 1.7, 0.25, -1.35) * CFrame.Angles(rad(-28), rad(-x * 20), 0), bone, M.SmoothPlastic))
	end
	model.Parent = parent
	return model
end

---------------------------------------------------------------------------
-- Screen
---------------------------------------------------------------------------
local function buildScreen()
	local gui = Instance.new("ScreenGui")
	gui.Name = "EscapeScreen"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 60
	gui.Parent = playerGui
	local function frame(name, position, size, transparency, z)
		local f = Instance.new("Frame")
		f.Name = name
		f.Position = position
		f.Size = size
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = transparency
		f.BorderSizePixel = 0
		f.ZIndex = z
		f.Parent = gui
		return f
	end
	local function label(name, y, height, size, color, font)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, y)
		l.Size = UDim2.fromScale(0.86, height)
		l.BackgroundTransparency = 1
		l.Font = font
		l.TextScaled = true
		l.TextColor3 = color
		l.TextTransparency = 1
		l.Text = ""
		l.ZIndex = 5
		l.Parent = gui
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = size
		limit.Parent = l
		return l
	end
	frame("Top", UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.11), 0, 3)
	frame("Bottom", UDim2.fromScale(0, 0.89), UDim2.fromScale(1, 0.11), 0, 3)
	local screen = {
		gui = gui,
		black = frame("Black", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), 0, 4),
		title = label("Title", 0.42, 0.17, 92, Color3.fromRGB(232, 238, 246), Enum.Font.Bangers),
		subtitle = label("Subtitle", 0.56, 0.08, 34, Color3.fromRGB(190, 40, 32), Enum.Font.Creepster),
		stats = label("Stats", 0.68, 0.06, 22, Color3.fromRGB(150, 160, 172), Enum.Font.GothamMedium),
	}
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(1, 1)
	skip.Position = UDim2.new(1, -18, 1, -12)
	skip.Size = UDim2.fromOffset(190, 34)
	skip.BackgroundTransparency = 1
	skip.Font = Enum.Font.GothamMedium
	skip.TextSize = 15
	skip.TextColor3 = Color3.fromRGB(170, 170, 170)
	skip.TextXAlignment = Enum.TextXAlignment.Right
	skip.Text = "Saltar  >>"
	skip.Visible = false
	skip.ZIndex = 6
	skip.Parent = gui
	screen.skip = skip
	return screen
end

local function skipAction(button)
	local context = Instance.new("InputContext")
	context.Name = "EscapeSkip"
	context.Priority = 3000
	context.Sink = true
	local action = Instance.new("InputAction")
	action.Name = "Skip"
	action.Type = Enum.InputActionType.Bool
	action.Parent = context
	for name, key in pairs({ Keyboard = Enum.KeyCode.Space, Gamepad = Enum.KeyCode.ButtonB }) do
		local binding = Instance.new("InputBinding")
		binding.Name = name
		binding.KeyCode = key
		binding.Parent = action
	end
	local touch = Instance.new("InputBinding")
	touch.Name = "Touch"
	touch.UIButton = button
	touch.Parent = action
	context.Parent = ReplicatedStorage
	return context, action
end

---------------------------------------------------------------------------
-- The sequence
---------------------------------------------------------------------------
local playing = false

local function ease(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function getControls()
	local module = player:FindFirstChild("PlayerScripts") and player.PlayerScripts:FindFirstChild("PlayerModule")
	local ok, controls = pcall(function()
		return require(module):GetControls()
	end)
	return ok and controls or nil
end

local function playOwn(map, info)
	if playing then
		return
	end
	playing = true
	local camera = workspace.CurrentCamera
	local previousFov = camera.FieldOfView
	local screen = buildScreen()

	-- The rest of the interface goes away while it lasts
	local hidden = {}
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and gui ~= screen.gui and gui.Name ~= "TouchGui" and not gui.Name:find("Jumpscare") then
			gui.Enabled = false
			table.insert(hidden, gui)
		end
	end
	local controls = getControls()
	if controls then
		controls:Disable()
	end
	-- The real one keeps running down the tunnel: your teammates see it
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local target = map and map:FindFirstChild("ExitRunTo")
	if humanoid and target then
		humanoid:MoveTo(target.Position)
	end

	local set, double, creature
	local animateState = {}
	local sounds = {}
	local connections = {}
	local finished = false

	local function cleanup()
		if finished then
			return
		end
		finished = true
		RunService:UnbindFromRenderStep("EscapeSequence")
		for _, connection in ipairs(connections) do
			connection:Disconnect()
		end
		for _, sound in ipairs(sounds) do
			sound:Stop(0.4)
		end
		screen.black.BackgroundTransparency = 0
		for _, label in ipairs({ screen.title, screen.subtitle, screen.stats }) do
			label.TextTransparency = 1
		end
		screen.skip.Visible = false
		if set then
			set.folder:Destroy()
		end
		escapeFinished:FireServer()
		-- Until the server puts you in the lobby
		local limit = os.clock() + 4
		while player:GetAttribute("Escaping") == true and os.clock() < limit do
			task.wait(0.05)
		end
		task.wait(0.25)
		camera = workspace.CurrentCamera
		camera.FieldOfView = previousFov
		camera.CameraType = Enum.CameraType.Custom
		local current = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if current then
			camera.CameraSubject = current
			current:MoveTo(current.RootPart and current.RootPart.Position or Vector3.zero)
		end
		if controls then
			controls:Enable()
		end
		for _, gui in ipairs(hidden) do
			if gui.Parent then
				gui.Enabled = true
			end
		end
		TweenService:Create(screen.black, TweenInfo.new(0.9), { BackgroundTransparency = 1 }):Play()
		for _, name in ipairs({ "Top", "Bottom" }) do
			TweenService:Create(screen.gui[name], TweenInfo.new(0.7), { BackgroundTransparency = 1 }):Play()
		end
		task.wait(1)
		screen.gui:Destroy()
		playing = false
	end

	local ok, err = pcall(function()
		set = buildSet()
		double = buildDouble(set.folder)
		creature = CreatureModel.build(ORIGIN * C(0, 4, 30))
		creature.root.Anchored = true
		creature.glow.Brightness = 1
		creature.glow.Range = 11
		creature.model.Parent = set.folder
	end)
	if not ok or not double then
		if not ok then
			warn("[EscapeClient] " .. tostring(err))
		end
		cleanup()
		return
	end

	local hand = buildHand(set.folder)
	hand:PivotTo(ORIGIN * C(0, -20, 0))
	-- Two eyes looking at you through the slit under the shutter
	local slitEyes = {}
	for i = -1, 1, 2 do
		table.insert(slitEyes, sphere(newPart(set.folder, "SlitEye", V(0.2, 0.15, 0.1), C(-1.5 + i * 0.24, -20, SHUTTER_Z), CreatureModel.EYES, M.Neon)))
	end
	local shake = 0
	local runner = { z = 0, x = 0, y = 0, pitch = 0, yaw = 0 }
	local chaser = { z = 30, x = 0, mode = "chase", speed = 26, visible = true }
	local shutterGap = 8.5
	local dents = 0
	local eyesInDark = nil

	local function sound(name, options)
		local handle = Sfx.play(name, options)
		table.insert(sounds, handle)
		return handle
	end
	local function dent()
		dents = dents + 1
		local x = dents == 1 and -2 or (dents == 2 and 1.8 or 0)
		sphere(newPart(set.shutter, "Dent", V(4.4, 3.6, 0.9), C(x, 4.4 + dents * 0.5, SHUTTER_Z - 0.22), Color3.fromRGB(96, 100, 102), M.CorrodedMetal))
		shake = 1.1
		sound("Bang", { Volume = 3, Start = 2.1, Duration = 1.6, Speed = 0.95 })
	end

	local alarm, steps, wind, drone
	-- What happens and when
	local events = {
		{ 0, function()
			sound("Boom", { Volume = 1.2 })
			alarm = sound("Alarm", { Volume = 0.7, Loop = true })
			drone = sound("Ambience", { Volume = 2, Loop = true, FadeIn = 0.4 })
			steps = sound("rbxasset://sounds/action_footsteps_plastic.mp3", { Volume = 1.4, Loop = true, Speed = 1.7 })
			TweenService:Create(screen.black, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		end },
		{ 0.75, function()
			sound("Roar", { Volume = 3, Speed = 0.9 })
			shake = 0.5
		end },
		{ 1.9, function()
			sound("Shutter", { Volume = 2, Start = 3.5, Duration = 3.4, Speed = 1.2 })
		end },
		{ 3.15, function()
			sound("Growl", { Volume = 3, Start = 0.8, Duration = 1.6 })
		end },
		{ 5.05, function() -- it slams shut
			sound("Slam", { Volume = 3, Start = 0.6, Duration = 4 })
			shake = 1.6
			if steps then
				steps:Stop(0.05)
			end
			alarm:Stop(0.1)
			drone:Stop(0.3)
			wind = sound("Wind", { Volume = 1.6, Loop = true, FadeIn = 0.8 })
			chaser.visible = false
		end },
		{ 5.2, function()
			sound("Scrape", { Volume = 2.4, Speed = 1.7, Start = 3.6, Duration = 1 })
			sound("Roar", { Volume = 2, Speed = 0.75 })
		end },
		{ 6.35, function()
			sound("Slam", { Volume = 1.6, Start = 0.6, Duration = 1.5, Speed = 1.3 })
			shake = 0.5
		end },
		{ 7.9, dent },
		{ 8.7, dent },
		{ 9.25, function()
			sound("Whisper", { Volume = 2.4, Start = 3, Duration = 2.2 })
			-- Two eyes, in the dark, on this side of the door
			eyesInDark = CreatureModel.build(ORIGIN * C(-9.5, 4, SHUTTER_Z - 2.2) * CFrame.Angles(0, rad(-125), 0))
			eyesInDark.root.Anchored = true
			eyesInDark.glow.Brightness = 0.25
			eyesInDark.model.Parent = set.folder
		end },
		{ 10.55, function()
			screen.black.BackgroundTransparency = 0
			sound("Boom", { Volume = 1.4, Speed = 0.8 })
			wind:SetVolume(0.7, 0.5)
			screen.title.Text = "HAS ESCAPADO"
			local minutes = math.floor((info.Seconds or 0) / 60)
			screen.stats.Text = string.format("Tiempo  %d:%02d      Vidas  %d/%d", minutes, (info.Seconds or 0) % 60, info.Lives or 1, info.MaxLives or 1)
			TweenService:Create(screen.title, TweenInfo.new(0.5), { TextTransparency = 0 }):Play()
			TweenService:Create(screen.stats, TweenInfo.new(1), { TextTransparency = 0 }):Play()
		end },
		{ 12, function()
			screen.subtitle.Text = "...de momento"
			TweenService:Create(screen.subtitle, TweenInfo.new(0.5), { TextTransparency = 0.05 }):Play()
			sound("Breath", { Volume = 2.5, Duration = 1.4 })
		end },
	}
	local duration = 13.4
	if ESCAPE.LastScare ~= false then
		table.insert(events, { 13.3, function()
			local okModule, Jumpscare = pcall(require, ReplicatedStorage:WaitForChild("Jumpscare"))
			if okModule then
				creature.model.Parent = set.folder
				Jumpscare.Play("Salida", { Model = creature.model })
			end
			for _, label in ipairs({ screen.title, screen.subtitle, screen.stats }) do
				label.TextTransparency = 1
			end
		end })
		duration = 14.5
	end

	-- Skipping
	if ESCAPE.CanSkip ~= false then
		local context, action = skipAction(screen.skip)
		context.Enabled = false
		table.insert(connections, {
			Disconnect = function()
				context:Destroy()
			end,
		})
		table.insert(events, 1, { 2, function()
			local input = UserInputService.PreferredInput
			screen.skip.Text = input == Enum.PreferredInput.KeyboardAndMouse and "Saltar  [Espacio]"
				or input == Enum.PreferredInput.Gamepad and "Saltar  [B]" or "Saltar  >>"
			screen.skip.Visible = true
			context.Enabled = true
		end })
		table.insert(connections, action.Pressed:Connect(function()
			task.spawn(cleanup)
		end))
	end
	table.sort(events, function(a, b)
		return a[1] < b[1]
	end)

	local lampSound = 0
	local t = 0
	local nextEvent = 1

	-- The limbs are moved right before the physics step
	table.insert(connections, RunService.PreSimulation:Connect(function(dt)
		if creature.model.Parent then
			CreatureModel.animate(creature.joints, animateState, dt, chaser.mode, chaser.speed)
		end
		if eyesInDark then
			eyesInDark.state = eyesInDark.state or {}
			CreatureModel.animate(eyesInDark.joints, eyesInDark.state, dt, "stare", 0)
		end
	end))

	RunService:BindToRenderStep("EscapeSequence", Enum.RenderPriority.Camera.Value + 20, function(dt)
		if finished then
			return
		end
		t = t + math.min(dt, 0.1)
		while events[nextEvent] and t >= events[nextEvent][1] do
			local run = events[nextEvent][2]
			nextEvent = nextEvent + 1
			local okEvent, message = pcall(run)
			if not okEvent then
				warn("[EscapeClient] " .. tostring(message))
			end
		end
		if finished then
			return
		end
		camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable

		-- Runner: runs, slides under the shutter and ends up outside, looking back
		if t < 3.9 then
			runner.z = -t * 20.5
			runner.x = 1.7 + math.sin(t * 2.3) * 0.5 -- to one side: that way the other one can be seen
			double.play("run", 1.35)
		elseif t < 5 then
			local k = (t - 3.9) / 1.1
			runner.z = -3.9 * 20.5 - (1 - (1 - k) * (1 - k)) * 24
			runner.x = 1.7 * (1 - ease(k * 2))
			local lie = math.sin(math.clamp(k * 1.8, 0, 1) * math.pi * 0.5)
			runner.pitch = 34 * lie
			runner.y = (1.45 - double.height) * lie
			double.play("sit", 1)
		elseif t < 6.7 then
			runner.pitch, runner.y = 34 - 24 * ease((t - 5.2) / 0.6), 1.45 - double.height
			runner.z = -3.9 * 20.5 - 24 - ease((t - 5.2) / 1.2) * 3
		else
			local k = ease((t - 6.7) / 0.7)
			runner.pitch, runner.y = 10 * (1 - k), (1.45 - double.height) * (1 - k)
			runner.yaw = 180 * k
			double.play("idle", 1)
		end
		double.root.CFrame = ORIGIN * C(runner.x, double.height + runner.y, runner.z)
			* CFrame.Angles(0, rad(runner.yaw), 0) * CFrame.Angles(rad(runner.pitch), 0, 0)

		-- The creature gains on it
		if chaser.visible then
			local gap = 24 - 16.5 * ease(t / 3.4)
			chaser.z = math.max(runner.z + gap, SHUTTER_Z + 1.5)
			-- At the end it drops to the floor and crawls: it doesn't fit under the shutter
			local crawl = ease((t - 3.95) / 0.5)
			if t > 3.95 then
				chaser.z = math.max(SHUTTER_Z + 5.4, chaser.z)
				chaser.mode = "reach"
			end
			chaser.x = -1.9 * math.clamp(1 - (t - 3.6) / 0.8, 0, 1) + math.sin(t * 3.1) * 0.7
			creature.root.CFrame = ORIGIN * C(chaser.x, 4 - crawl * 2.5, chaser.z) * CFrame.Angles(rad(-74) * crawl, 0, 0)
		else
			creature.root.CFrame = ORIGIN * C(0, 4, 34)
		end

		-- The lamps die as it goes by
		for _, lamp in ipairs(set.lamps) do
			local on = true
			if lamp.z - chaser.z < 9 and lamp.z - chaser.z > -1 then
				on = math.noise(t * 22, lamp.z) > 0 -- stuttering, about to die
			end
			if chaser.z < lamp.z - 1 or t > 5.05 then
				on = false
			end
			if on ~= lamp.on then
				lamp.on = on
				lamp.light.Enabled = on
				lamp.tube.Color = on and Color3.fromRGB(226, 240, 228) or Color3.fromRGB(30, 32, 31)
				lamp.tube.Material = on and M.Neon or M.SmoothPlastic
				if not on and t - lampSound > 0.18 and t < 5 then
					lampSound = t
					sound("Zap", { Volume = 0.9, Speed = 0.8 + math.random() * 0.5, Duration = 0.7 })
				end
			end
		end

		-- The shutter comes down
		if t < 5.05 then
			shutterGap = 8.5 - 7.6 * math.clamp((t - 1.9) / 3.15, 0, 1) ^ 1.4
		elseif t < 6.35 then
			shutterGap = 0.55
		else
			shutterGap = 0
		end
		set.shutter:PivotTo(ORIGIN * C(0, HEIGHT / 2 + shutterGap, SHUTTER_Z))

		-- The hand
		if t > 5.12 and t < 6.45 then
			local out = ease((t - 5.12) / 0.14) - ease((t - 6.15) / 0.18)
			local claw = math.sin(t * 17) * 0.45
			hand:PivotTo(ORIGIN * C(0.8 + math.sin(t * 9) * 0.5, 0.34 + math.abs(claw) * 0.3, SHUTTER_Z + 3.8 - out * 4.4 + claw)
				* CFrame.Angles(rad(claw * 14), rad(math.sin(t * 7) * 11), 0))
		elseif t >= 6.45 then
			hand:PivotTo(ORIGIN * C(0, -20, 0))
		end

		local peeking = t > 5.3 and t < 6.3 and not (t > 5.72 and t < 5.8) -- it blinks once
		for i, eye in ipairs(slitEyes) do
			eye.CFrame = ORIGIN * C(-1.5 + (i * 2 - 3) * 0.24 + math.sin(t * 2) * 0.12, peeking and 0.3 or -20, SHUTTER_Z + 0.35)
		end

		-- Camera
		shake = shake * math.exp(-dt * 3.4)
		local handheld = V(math.noise(t * 2.4, 1), math.noise(t * 2.4, 5), 0) * (t < 5 and 0.55 or 0.16)
		local jolt = V(math.noise(t * 30, 11), math.noise(t * 30, 17), math.noise(t * 30, 23)) * shake
		local from, at, fov
		if t < 1.95 or (t >= 2.75 and t < 3.75) then
			-- Facing you: you don't see what the camera sees
			from = V(0.3, 3.3 - t * 0.2, runner.z - 9 + t * 0.35)
			at = V(0.1, 3.9, runner.z + 7)
			fov = 62 + t * 2
		elseif t < 2.75 then
			-- From behind it, reaching for you
			from = V(chaser.x - 1.9, 7.9, chaser.z + 5.4)
			at = V(runner.x, 3, runner.z - 4)
			fov = 56
		elseif t < 5.05 then
			-- On the floor, on the other side of the shutter
			local k = ease((t - 3.75) / 1.3)
			from = V(4.9 - k * 0.5, 1, SHUTTER_Z - 17.5 - k * 1.5)
			at = V(0.4, 1.7, SHUTTER_Z + 6)
			fov = 44
		elseif t < 6.7 then
			from = V(3.6, 1.25, SHUTTER_Z - 7.6 - (t - 5.05) * 0.9)
			at = V(0.1, 0.75, SHUTTER_Z)
			fov = 48
		else
			-- Over your shoulder: the door, the snow and the silence
			local k = ease((t - 6.7) / 3.6)
			from = V(4.6 - k * 1.2, 5.4, runner.z - 8.5 - k * 3.5)
			at = V(-1.6 - k * 1.6, 4.1, SHUTTER_Z)
			fov = 54 - k * 6
		end
		camera.FieldOfView = fov
		camera.CFrame = ORIGIN * CFrame.lookAt(from + handheld + jolt, at + handheld * 0.5)
			* CFrame.Angles(0, 0, rad(math.noise(t * 1.7, 31) * (t < 5 and 5 or 1.5) + jolt.X * 2))
		camera.Focus = camera.CFrame * C(0, 0, -10)

		if t >= duration then
			task.spawn(cleanup)
		end
	end)
end

---------------------------------------------------------------------------
-- A teammate gets out: seen from inside the hospital
---------------------------------------------------------------------------
local function watchOther(who, map)
	local target = map and map:FindFirstChild("ExitRunTo")
	local door = map and map:FindFirstChild("ExitDoor")
	local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not target or not door or not myRoot or player:GetAttribute("InMatch") ~= true
		or (myRoot.Position - target.Position).Magnitude > 190 then
		return
	end
	local pivot = map:GetPivot()
	local start = pivot:PointToObjectSpace(target.Position) - V(54, 0, 0) -- right behind the door
	local creature = CreatureModel.build(pivot * C(start.X, 5, start.Z) * CFrame.Angles(0, rad(-90), 0))
	creature.root.Anchored = true
	creature.model.Parent = workspace
	local roar = Sfx.at(creature.root, "Roar", { Volume = 2.5, Range = 160, Duration = 5 })
	roar.PlaybackSpeed = 0.9
	local state, t = {}, -0.9
	local lamps = {}
	local tunnel = map:FindFirstChild("ExitTunnel")
	for _, object in ipairs(tunnel and tunnel:GetDescendants() or {}) do
		if object:IsA("SpotLight") then
			table.insert(lamps, object)
		end
	end
	local connection
	connection = RunService.PreSimulation:Connect(function(dt)
		t = t + dt
		local x = start.X + math.max(0, t) * 21
		if x > start.X + 50 or not map.Parent then
			connection:Disconnect()
			creature.model:Destroy()
			return
		end
		creature.root.CFrame = pivot * C(x, 5, start.Z + math.sin(t * 3) * 0.8) * CFrame.Angles(0, rad(-90), 0)
		CreatureModel.animate(creature.joints, state, dt, "chase", 21)
		for _, light in ipairs(lamps) do
			if light.Parent and pivot:PointToObjectSpace(light.Parent.Position).X < x + 3 then
				light:SetAttribute("Dead", true) -- HospitalClient leaves it off
				light.Enabled = false
			end
		end
	end)
	if who:IsA("Player") and who.Character then
		task.delay(2.6, function()
			Sfx.at(target.Position, "Slam", { Volume = 2.5, Start = 0.6, Range = 220, Duration = 4 })
		end)
	end
end

escapeStarted.OnClientEvent:Connect(function(who, map, info)
	if who == player then
		playOwn(map, type(info) == "table" and info or {})
	elseif typeof(who) == "Instance" and typeof(map) == "Instance" then
		watchOther(who, map)
	end
end)
