--[[
	HospitalClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Phase 6
	The atmosphere of the hospital. Everything here is only seen and heard on your screen:
	  · Lamps: dead without power, faulty with it, and red when the exit opens.
	  · The maze: thicker darkness and closer fog than in the rest of the building.
	  · Ambient sound and the P.A. (text-to-speech with subtitles).
	  · Small scares: a gurney that rolls, a body that sits up, a ball, figures under sheets
	    that turn around when you aren't looking, footsteps behind you and, now and then,
	    something standing at the end of the corridor.
	  · The black screen while you wait to come back after going down.
	Settings: GameConfig.Atmosphere, GameConfig.Maze and GameConfig.Darkness.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local CreatureModel = require(ReplicatedStorage:WaitForChild("CreatureModel"))
local Sfx = require(ReplicatedStorage:WaitForChild("Sfx"))
local ATMOSPHERE = Config.Atmosphere or {}
local MAZE = Config.Maze or {}
local DARKNESS = Config.Darkness or {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local matchesFolder = workspace:WaitForChild("Matches")
local announceRemote = ReplicatedStorage:WaitForChild("HospitalRemotes"):WaitForChild("Announce")

local LAMP_RANGE = 95 -- lamps farther than this aren't updated
local rng = Random.new()

---------------------------------------------------------------------------
-- Where am I?
---------------------------------------------------------------------------
local function currentMap()
	if player:GetAttribute("InMatch") ~= true then
		return nil
	end
	local id = player:GetAttribute("MatchId")
	for _, map in ipairs(matchesFolder:GetChildren()) do
		if map:GetAttribute("MatchId") == id and map:GetAttribute("Mission") == "Hospital" then
			return map
		end
	end
	return nil
end

local function myRoot()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

-- Nothing solid between the camera and the point (ignore: model that doesn't count)
local function canSee(point, ignore)
	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	rayParams.FilterDescendantsInstances = { player.Character, ignore }
	return workspace:Raycast(origin, point - origin, rayParams) == nil
end

local function facing(point) -- 1 = right in the middle of the screen, -1 = right behind
	local camera = workspace.CurrentCamera
	local delta = point - camera.CFrame.Position
	return delta.Magnitude > 0.1 and camera.CFrame.LookVector:Dot(delta.Unit) or 1
end

---------------------------------------------------------------------------
-- Lamps
---------------------------------------------------------------------------
local TUBE_ON, TUBE_OFF = Color3.fromRGB(196, 222, 202), Color3.fromRGB(46, 50, 48)
local lamps = {} -- [model] = { tube, light, mode, seed, on, base }

local function readLamp(model)
	local tube = model:FindFirstChild("Tube")
	local light = tube and tube:FindFirstChild("Light")
	if not light then
		return nil
	end
	local lamp = {
		tube = tube, light = light, mode = model:GetAttribute("Mode"), seed = rng:NextNumber(0, 900),
		on = nil, base = light.Brightness,
	}
	lamps[model] = lamp
	return lamp
end

CollectionService:GetInstanceRemovedSignal("HospitalLamp"):Connect(function(model)
	lamps[model] = nil
end)

local function setLamp(lamp, on, level)
	if lamp.on ~= on then
		lamp.on = on
		lamp.light.Enabled = on
		if lamp.mode ~= "emergency" then
			lamp.tube.Color = on and TUBE_ON or TUBE_OFF
			lamp.tube.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
		end
	end
	if on then
		lamp.light.Brightness = lamp.base * level
	end
end

local function updateLamps(map, now)
	local power = map:GetAttribute("PowerOn") == true
	local stage = map:GetAttribute("Stage") or 1
	local alarm = map:GetAttribute("ExitOpen") == true
	local here = workspace.CurrentCamera.CFrame.Position
	for _, model in ipairs(CollectionService:GetTagged("HospitalLamp")) do
		local lamp = lamps[model] or (model:IsDescendantOf(map) and readLamp(model))
		if lamp and lamp.tube:IsDescendantOf(map) and (lamp.tube.Position - here).Magnitude < LAMP_RANGE then
			local noise = math.noise(now * 5, lamp.seed)
			if lamp.light:GetAttribute("Dead") then
				setLamp(lamp, false, 0)
			elseif lamp.mode == "emergency" then
				if alarm then
					setLamp(lamp, true, 1.2 + 2 * math.abs(math.sin(now * 4 + lamp.seed)))
				else
					setLamp(lamp, true, 0.75 + 0.25 * math.sin(now * 1.3 + lamp.seed))
				end
			elseif not power then
				-- Without power, only a spark in the faulty ones every so often
				local spark = lamp.mode == "flicker" and math.noise(now * 0.6, lamp.seed) > 0.42 and noise > 0
				setLamp(lamp, spark, 0.7)
			elseif alarm then
				setLamp(lamp, noise > 0.3, 0.6)
			elseif lamp.mode == "flicker" then
				setLamp(lamp, noise > -0.12, 0.6 + noise * 0.6)
			elseif stage >= 3 then
				-- On the way back almost none of them work
				setLamp(lamp, lamp.seed % 3 < 1 and noise > -0.25, 0.7)
			else
				setLamp(lamp, noise > -0.52, 0.9 + noise * 0.25)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Darkness of the maze
---------------------------------------------------------------------------
local zone = nil -- "maze" | "ward"
local function setZone(new)
	if new == zone then
		return
	end
	zone = new
	local maze = new == "maze"
	TweenService:Create(Lighting, TweenInfo.new(1.6), {
		FogEnd = maze and (MAZE.FogEnd or 44) or (DARKNESS.FogEnd or 120),
		Ambient = maze and (MAZE.Ambient or Color3.new()) or (DARKNESS.Ambient or Color3.fromRGB(7, 7, 10)),
		OutdoorAmbient = maze and (MAZE.Ambient or Color3.new()) or (DARKNESS.Ambient or Color3.fromRGB(7, 7, 10)),
	}):Play()
end

---------------------------------------------------------------------------
-- Ambient sound
---------------------------------------------------------------------------
local drone, whispers = nil, nil

local function updateAmbience(map, inMaze)
	local volume = ATMOSPHERE.AmbienceVolume or 0.55
	if map and not drone and volume > 0 then
		drone = Sfx.play("Ambience", { Loop = true, Volume = volume * 3, FadeIn = 4 })
	elseif not map and drone then
		drone:Stop(1.5)
		drone = nil
	end
	if map and inMaze and not whispers and volume > 0 then
		whispers = Sfx.play("Whisper", { Loop = true, Volume = volume * 1.6, Speed = 0.8, FadeIn = 5 })
	elseif whispers and not (map and inMaze) then
		whispers:Stop(2)
		whispers = nil
	end
end

---------------------------------------------------------------------------
-- P.A. announcements
---------------------------------------------------------------------------
local hud = Instance.new("ScreenGui")
hud.Name = "HospitalHUD"
hud.ResetOnSpawn = false
hud.DisplayOrder = 2
hud.Parent = playerGui

local subtitle = Instance.new("TextLabel")
subtitle.Name = "Subtitle"
subtitle.AnchorPoint = Vector2.new(0.5, 1)
subtitle.Position = UDim2.new(0.5, 0, 0.8, 0)
subtitle.Size = UDim2.new(0.8, 0, 0, 44)
subtitle.BackgroundTransparency = 1
subtitle.Font = Enum.Font.GothamMedium
subtitle.TextScaled = true
subtitle.TextWrapped = true
subtitle.TextColor3 = Color3.fromRGB(226, 214, 190)
subtitle.TextStrokeTransparency = 0.4
subtitle.TextTransparency = 1
subtitle.Text = ""
subtitle.Parent = hud
local subtitleLimit = Instance.new("UITextSizeConstraint")
subtitleLimit.MaxTextSize = 20
subtitleLimit.Parent = subtitle

-- On phones the lower part is taken by the «Escondido» hint and the battery: it goes under the messages
local function placeSubtitle()
	local camera = workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1920, 1080)
	local phone = math.min(view.X, view.Y) <= 500
	subtitle.AnchorPoint = Vector2.new(0.5, phone and 0 or 1)
	subtitle.Position = UDim2.fromScale(0.5, phone and 0.33 or 0.8)
end
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeSubtitle)
end
placeSubtitle()

local voice, voiceFilter = nil, nil
if ATMOSPHERE.Announcements ~= false then
	pcall(function()
		voice = Instance.new("AudioTextToSpeech")
		voice.VoiceId = ATMOSPHERE.VoiceId or "102"
		voice.Pitch = ATMOSPHERE.VoicePitch or -4
		voice.Speed = 0.85
		voice.Volume = 1.6
		-- An old loudspeaker: no lows, no highs
		voiceFilter = Instance.new("AudioEqualizer")
		voiceFilter.LowGain = -24
		voiceFilter.MidGain = 3
		voiceFilter.HighGain = -14
		local output = Instance.new("AudioDeviceOutput")
		for _, pair in ipairs({ { voice, voiceFilter }, { voiceFilter, output } }) do
			local wire = Instance.new("Wire")
			wire.SourceInstance = pair[1]
			wire.TargetInstance = pair[2]
			wire.Parent = pair[2]
		end
		output.Name = "Megafonia"
		voice.Parent = output
		voiceFilter.Parent = output
		output.Parent = SoundService
	end)
end

local announcement = 0
announceRemote.OnClientEvent:Connect(function(words)
	announcement = announcement + 1
	local mine = announcement
	if voice then
		pcall(function()
			voice:Pause()
			voice.Text = words
			voice.TimePosition = 0
			voice:Play()
		end)
	end
	subtitle.Text = "«" .. words .. "»"
	subtitle.TextTransparency = 0
	subtitle.TextStrokeTransparency = 0.4
	task.delay(3.5 + #words * 0.05, function()
		if mine == announcement then
			TweenService:Create(subtitle, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end)

---------------------------------------------------------------------------
-- Black screen between going down and coming back
---------------------------------------------------------------------------
local downGui = Instance.new("ScreenGui")
downGui.Name = "DownedScreen"
downGui.IgnoreGuiInset = true
downGui.ResetOnSpawn = false
downGui.DisplayOrder = 40
downGui.Enabled = false
downGui.Parent = playerGui
local downBack = Instance.new("Frame")
downBack.Size = UDim2.fromScale(1, 1)
downBack.BackgroundColor3 = Color3.new(0, 0, 0)
downBack.BorderSizePixel = 0
downBack.Parent = downGui
local downLabel = Instance.new("TextLabel")
downLabel.AnchorPoint = Vector2.new(0.5, 0.5)
downLabel.Position = UDim2.fromScale(0.5, 0.5)
downLabel.Size = UDim2.fromScale(0.8, 0.2)
downLabel.BackgroundTransparency = 1
downLabel.Font = Enum.Font.Creepster
downLabel.TextScaled = true
downLabel.TextColor3 = Color3.fromRGB(150, 26, 22)
downLabel.Parent = downGui
local downLimit = Instance.new("UITextSizeConstraint")
downLimit.MaxTextSize = 54
downLimit.Parent = downLabel

player:GetAttributeChangedSignal("Downed"):Connect(function()
	if player:GetAttribute("Downed") == true then
		task.wait(1.1) -- let the jumpscare end
		if player:GetAttribute("Downed") ~= true then
			return
		end
		local lives = player:GetAttribute("Lives") or 0
		downLabel.Text = lives == 1 and "TE QUEDA UNA VIDA" or ("TE QUEDAN " .. lives .. " VIDAS")
		downLabel.TextTransparency = 0
		downBack.BackgroundTransparency = 0
		downGui.Enabled = true
		Sfx.play("Breath", { Volume = 2, Duration = 5 })
	elseif downGui.Enabled then
		TweenService:Create(downBack, TweenInfo.new(1.6), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(downLabel, TweenInfo.new(0.8), { TextTransparency = 1 }):Play()
		task.delay(1.7, function()
			if player:GetAttribute("Downed") ~= true then
				downGui.Enabled = false
			end
		end)
	end
end)

---------------------------------------------------------------------------
-- Small scares
---------------------------------------------------------------------------
local used = setmetatable({}, { __mode = "k" }) -- what already happened doesn't repeat

local function animateOver(seconds, step)
	local start = os.clock()
	while true do
		local k = math.min(1, (os.clock() - start) / seconds)
		if step(k) == false or k >= 1 then
			return
		end
		RunService.PreRender:Wait()
	end
end

-- A gurney or a wheelchair rolls on its own
local function rollProp(model)
	local from = model:GetPivot()
	local direction = from.LookVector
	rayParams.FilterDescendantsInstances = { player.Character, model }
	local function free(way)
		local hit = workspace:Raycast(from.Position + Vector3.new(0, 1, 0), way * 18, rayParams)
		return hit and hit.Distance or 18
	end
	local ahead, behind = free(direction), free(-direction)
	if behind > ahead then
		direction, ahead = -direction, behind
	end
	local distance = math.min(9, ahead - 5)
	if distance < 2.5 or not model.PrimaryPart then
		return false
	end
	Sfx.at(model.PrimaryPart, "Cart", { Volume = 1.6, Speed = 0.9, Range = 70, Duration = 3 })
	Sfx.at(model.PrimaryPart, "Scrape", { Volume = 0.6, Speed = 2, Start = 3.4, Range = 60, Duration = 2.2 })
	animateOver(2.6, function(k)
		if not model.Parent then
			return false
		end
		local eased = 1 - (1 - k) ^ 3
		model:PivotTo(from + direction * distance * eased)
	end)
	return true
end

-- Someone under a sheet sits up
local function riseBody(model)
	local body = model:FindFirstChild("Body")
	if not body or not body.PrimaryPart then
		return false
	end
	local from = body:GetPivot()
	local hinge = from * CFrame.new(0, -0.5, -1.2)
	local offset = hinge:ToObjectSpace(from)
	Sfx.at(body.PrimaryPart, "Growl", { Volume = 2, Speed = 1.1, Start = 0.8, Range = 60, Duration = 1.6 })
	Sfx.play("Boom", { Volume = 1.3, Speed = 1.3, Duration = 2 })
	animateOver(0.28, function(k)
		body:PivotTo(hinge * CFrame.Angles(math.rad(-72 * k), 0, 0) * offset)
	end)
	task.wait(1.5)
	animateOver(0.16, function(k)
		body:PivotTo(hinge * CFrame.Angles(math.rad(-72 * (1 - k)), 0, 0) * offset)
	end)
	return true
end

local function rollBall(ball)
	local root = myRoot()
	if not root then
		return false
	end
	local from = ball.Position
	local way = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
	if way.Magnitude < 6 then
		return false
	end
	local distance = way.Magnitude - 4
	way = way.Unit
	local axis = Vector3.yAxis:Cross(way)
	Sfx.at(ball, "Knock", { Volume = 0.8, Speed = 0.7, Range = 50, Duration = 2 })
	animateOver(3, function(k)
		local eased = 1 - (1 - k) ^ 2
		ball.CFrame = CFrame.new(from + way * distance * eased) * CFrame.fromAxisAngle(axis, distance * eased / 0.85)
	end)
	return true
end

local PROP_SCARES = {
	gurney = { near = 8, far = 26, chance = 0.7, run = rollProp },
	wheelchair = { near = 7, far = 22, chance = 0.7, run = rollProp },
	bed = { near = 0, far = 11, chance = 0.55, run = riseBody },
	ball = { near = 8, far = 22, chance = 1, run = rollBall },
}

local nextPropScare = 0
local function updateProps(map, now)
	if now < nextPropScare then
		return
	end
	local here = workspace.CurrentCamera.CFrame.Position
	for _, prop in ipairs(CollectionService:GetTagged("HospitalProp")) do
		local scare = PROP_SCARES[prop:GetAttribute("Kind")]
		if scare and not used[prop] and prop:IsDescendantOf(map) then
			local position = prop:GetPivot().Position
			local distance = (position - here).Magnitude
			if distance >= scare.near and distance <= scare.far and facing(position) > 0.75 and canSee(position + Vector3.new(0, 2, 0), prop) then
				used[prop] = true
				if rng:NextNumber() < scare.chance then
					nextPropScare = now + rng:NextNumber(22, 45)
					task.spawn(scare.run, prop)
					return
				end
			end
		end
	end
end

-- Figures under sheets: they turn toward you (and get a bit closer) only while you aren't looking
local watchers = setmetatable({}, { __mode = "k" }) -- [model] = { home, moved, seen }
local function updateWatchers(map)
	local root = myRoot()
	if not root then
		return
	end
	for _, model in ipairs(CollectionService:GetTagged("WatcherFigure")) do
		if model:IsDescendantOf(map) then
			local info = watchers[model]
			if not info then
				info = { home = model:GetPivot(), moved = 0, seen = false }
				watchers[model] = info
			end
			local position = model:GetPivot().Position
			local delta = root.Position - position
			local distance = delta.Magnitude
			if distance < 34 then
				local head = position + Vector3.new(0, 3, 0)
				local looking = facing(head) > 0.35 and canSee(head, model)
				if looking then
					if info.seen == false and distance < 16 then
						info.seen = true
					end
				elseif info.seen and distance > 5 then
					-- It was seen facing the wall. Now it is looking at you.
					local flat = Vector3.new(delta.X, 0, delta.Z)
					if flat.Magnitude > 1 then
						local step = 0
						if info.moved < 3 then
							step = math.min(1, 3 - info.moved)
							info.moved = info.moved + step
						end
						local target = position + flat.Unit * step
						model:PivotTo(CFrame.lookAt(target, target + flat))
						info.seen = "turned"
					end
				end
			end
		end
	end
end

-- Something at the end of the corridor. It isn't the real creature: it vanishes if you get close
-- or point your light at it for a moment.
local apparition = nil
local nextApparition = 0

local function tryApparition(map, now)
	if apparition or now < nextApparition or player:GetAttribute("Hidden") == true
		or (player:GetAttribute("CreatureDistance") or 999) < 60 or (map:GetAttribute("Stage") or 1) >= 4 then
		return
	end
	local root = myRoot()
	local camera = workspace.CurrentCamera
	if not root then
		return
	end
	local look = camera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.5 then
		return
	end
	flat = flat.Unit
	rayParams.FilterDescendantsInstances = { player.Character }
	local range = zone == "maze" and 34 or 62
	local hit = workspace:Raycast(root.Position + Vector3.new(0, 1, 0), flat * range, rayParams)
	local distance = (hit and hit.Distance or range) - 3
	if distance < (zone == "maze" and 20 or 34) then
		return
	end
	local spot = root.Position + flat * distance
	local ground = workspace:Raycast(spot, Vector3.new(0, -12, 0), rayParams)
	if not ground then
		return
	end
	nextApparition = now + rng:NextNumber(80, 150)
	local body = CreatureModel.build(CFrame.lookAt(ground.Position + Vector3.new(0, 4, 0),
		Vector3.new(root.Position.X, ground.Position.Y + 4, root.Position.Z)))
	body.root.Anchored = true
	body.glow.Brightness = 0.35
	body.model.Name = "Aparicion"
	body.model.Parent = workspace
	apparition = { body = body, state = {}, born = now, lit = 0 }
	Sfx.play("Breath", { Volume = 1.8, Speed = 0.9, Duration = 3 })
end

local function updateApparition(now, dt)
	local a = apparition
	if not a then
		return
	end
	local root = myRoot()
	local distance = root and (root.Position - a.body.root.Position).Magnitude or 0
	if facing(a.body.head.Position) > 0.93 and player:GetAttribute("FlashlightOn") == true then
		a.lit = a.lit + dt
	end
	if not root or distance < 17 or a.lit > 1.1 or now - a.born > 7 or player:GetAttribute("InMatch") ~= true then
		if root and facing(a.body.head.Position) > 0.6 then
			Sfx.play("Zap", { Volume = 1.4, Speed = 0.7, Duration = 0.8 })
		end
		a.body.model:Destroy()
		apparition = nil
	end
end

RunService.PreSimulation:Connect(function(dt)
	if apparition then
		CreatureModel.animate(apparition.body.joints, apparition.state, dt, "stare", 0)
	end
end)

-- Noises behind you
local nextNoise = 0
local BEHIND = {
	{ "Knock", { Volume = 1.4, Range = 60, Duration = 3 } },
	{ "Creak", { Volume = 1.6, Range = 60, Duration = 4 } },
	{ "Wood", { Volume = 1.6, Range = 60, Duration = 3 } },
	{ "Scrape", { Volume = 1, Speed = 1.2, Start = 3.4, Range = 70, Duration = 2 } },
	{ "Whisper", { Volume = 2.4, Speed = 1, Start = 2, Range = 40, Duration = 3 } },
	{ "Bang", { Volume = 1, Speed = 0.8, Start = 2.1, Range = 120, Duration = 3 } },
}

local function updateNoises(now)
	if now < nextNoise then
		return
	end
	nextNoise = now + rng:NextNumber(24, 55)
	local root = myRoot()
	if root and player:GetAttribute("Chased") ~= true then
		local look = workspace.CurrentCamera.CFrame.LookVector
		local pick = BEHIND[rng:NextInteger(1, #BEHIND)]
		local side = Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8))
		Sfx.at(root.Position - Vector3.new(look.X, 0, look.Z) * rng:NextNumber(10, 22) + side, pick[1], pick[2])
	end
end

---------------------------------------------------------------------------
-- Loop: ten times per second (nothing here needs every frame)
---------------------------------------------------------------------------
local lastMap = nil
local function step(now, dt)
	local map = currentMap()
	if map ~= lastMap then
		lastMap = map
		nextApparition = now + rng:NextNumber(45, 80)
		nextNoise = now + rng:NextNumber(15, 30)
		nextPropScare = now + 12
	end
	local inMaze = false
	if map then
		local here = map:GetPivot():PointToObjectSpace(workspace.CurrentCamera.CFrame.Position)
		inMaze = here.Z < -113
	end
	updateAmbience(map, inMaze)
	updateApparition(now, dt)
	if not map then
		if player:GetAttribute("Downed") ~= true then
			setZone("ward")
		end
		return
	end
	setZone(inMaze and "maze" or "ward")
	updateLamps(map, now)
	if ATMOSPHERE.LocalScares ~= false then
		updateProps(map, now)
		updateWatchers(map)
		tryApparition(map, now)
		updateNoises(now)
	end
end

while true do
	local dt = task.wait(0.1)
	local ok, err = pcall(step, os.clock(), dt)
	if not ok then
		warn("[HospitalClient] " .. tostring(err))
		task.wait(2)
	end
end
