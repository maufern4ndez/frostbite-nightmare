--[[
	Jumpscare  ·  ModuleScript  ·  ReplicatedStorage  ·  Full-screen jumpscares
	An image (or the creature in 3D) lunges at you with a scream, shaking, flashes,
	a red screen and distortion glitches, and vanishes abruptly.
	Every value is changed in GameConfig.Jumpscare.

	HOW TO TRIGGER A JUMPSCARE
	  From a Script (server):
	      local Jumpscare = require(game.ReplicatedStorage.Jumpscare)
	      Jumpscare.Play(player, "Trampa")                    -- to one player
	      Jumpscare.Play({ player1, player2 }, "Trampa")      -- to several
	      Jumpscare.PlayAll("Trampa", { Text = "NO MIRES ATRÁS" })
	    Returns how many players it was sent to. The server doesn't repeat the
	    jumpscare to the same player before ServerCooldown seconds.
	  From a LocalScript (only on that player's screen):
	      Jumpscare.Play("Acechador", { Model = creature })
	    Returns false only if jumpscares are disabled (Enabled = false).
	  Without code: the JumpscareTrigger tag on a Part (explained in JumpscareServer).

	The last (optional) value can be any GameConfig.Jumpscare setting (Text, ImageId,
	SoundId, Volume, Duration...) plus:
	  Model = a Workspace model: if there is no image, its face is shown in 3D.
	  Name  = the name that replaces {criatura} in the text.

	For other LocalScripts: Jumpscare.IsPlaying(), and the events Jumpscare.Started
	and Jumpscare.Ended (they receive the jumpscare's name).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Jumpscare = {}

---------------------------------------------------------------------------
-- Settings. Each value comes from (in this order): what is passed when triggering it,
-- the jumpscare in GameConfig.Jumpscare.Profiles, GameConfig.Jumpscare and, if
-- missing, this table.
---------------------------------------------------------------------------
local DEFAULTS = {
	Enabled = true,
	ImageId = "",
	ImageScaleType = "Crop",
	SoundId = "rbxassetid://116969678101231",
	Volume = 1.6,
	PlaybackSpeed = 1,
	SoundStart = 0,
	SoundDuration = 2,
	SoundDistortion = 0.3,
	StingSoundId = "rbxasset://sounds/impact_explosion_03.mp3",
	StingVolume = 1.2,
	StingPlaybackSpeed = 0.55,
	Duration = 1.3,
	Aftershock = 0.7,
	ShakeIntensity = 1,
	CameraShake = true,
	Glitch = 0.6,
	RedScreen = true,
	Flashes = true,
	Text = "",
	Priority = 1,
	ServerCooldown = 2,
	ClientCooldown = 0.5,
	StudioTestKey = Enum.KeyCode.J,
	StudioTestProfile = "Acechador",
}
-- These accept text or a number (a bare ID)
local CONTENT_KEYS = { ImageId = true, SoundId = true, StingSoundId = true }

local function settings()
	return Config.Jumpscare or {}
end

local warned = {}
local function warnOnce(key, text)
	if not warned[key] then
		warned[key] = true
		warn("[Jumpscare] " .. text)
	end
end

local function accepts(key, value)
	local kind = typeof(value)
	if CONTENT_KEYS[key] then
		return kind == "string" or kind == "number"
	end
	return kind == typeof(DEFAULTS[key])
end

-- Merges a jumpscare's settings (a mistyped value is warned about and the default is used)
local function resolve(profileName, overrides)
	local section = settings()
	local profiles = type(section.Profiles) == "table" and section.Profiles or {}
	local profile = {}
	if type(profileName) == "string" and profileName ~= "" then
		if type(profiles[profileName]) == "table" then
			profile = profiles[profileName]
		else
			warnOnce("profile:" .. profileName, "No existe el susto «" .. profileName
				.. "» en GameConfig.Jumpscare.Profiles: se usan los valores generales.")
		end
	end
	if type(overrides) ~= "table" then
		overrides = {}
	end
	local result = {}
	for key, default in pairs(DEFAULTS) do
		local value = default
		for _, source in ipairs({ overrides, profile, section }) do
			local candidate = source[key]
			if candidate ~= nil then
				if accepts(key, candidate) then
					value = candidate
				else
					warnOnce("type:" .. key, "El ajuste " .. key .. " tiene un valor que no vale ("
						.. tostring(candidate) .. "): se usa " .. tostring(default) .. ".")
				end
				break
			end
		end
		result[key] = value
	end
	if typeof(overrides.Model) == "Instance" then
		result.Model = overrides.Model
	end
	if type(overrides.Name) == "string" then
		result.Name = overrides.Name
	end
	return result
end

-- Turns 123, "123", "rbxassetid://123" or a link with ?id=123 into a content ID
local function toContent(value)
	if type(value) == "number" then
		return value > 0 and ("rbxassetid://" .. math.floor(value)) or ""
	end
	if type(value) ~= "string" then
		return ""
	end
	value = value:match("^%s*(.-)%s*$")
	if value == "" or value == "0" then
		return ""
	end
	if value:match("^%d+$") then
		return "rbxassetid://" .. value
	end
	local id = value:match("[?&][iI][dD]=(%d+)")
	if id and not value:match("^rbx") then
		return "rbxassetid://" .. id
	end
	return value
end

---------------------------------------------------------------------------
-- SERVER: sends the jumpscare to the players (each client draws it)
---------------------------------------------------------------------------
if RunService:IsServer() then
	local function getOrCreate(parent, className, name)
		local object = parent:FindFirstChild(name)
		if not object then
			object = Instance.new(className)
			object.Name = name
			object.Parent = parent
		end
		return object
	end

	local remotes = getOrCreate(ReplicatedStorage, "Folder", "JumpscareRemotes")
	local playRemote = getOrCreate(remotes, "RemoteEvent", "PlayJumpscare")
	local lastSent = {} -- [player] = os.clock() of the last jumpscare sent

	Players.PlayerRemoving:Connect(function(player)
		lastSent[player] = nil
	end)

	-- Only what the client knows how to use is sent
	local function cleanOverrides(overrides)
		if type(overrides) ~= "table" then
			return nil
		end
		local clean = {}
		for key, value in pairs(overrides) do
			if key == "Model" then
				if typeof(value) == "Instance" then
					clean.Model = value
				end
			elseif key == "Name" then
				if type(value) == "string" then
					clean.Name = value
				end
			elseif type(key) == "string" and DEFAULTS[key] ~= nil and accepts(key, value) then
				clean[key] = value
			end
		end
		return clean
	end

	function Jumpscare.Play(target, profileName, overrides)
		local list
		if typeof(target) == "Instance" and target:IsA("Player") then
			list = { target }
		elseif type(target) == "table" then
			list = target
		else
			warn("[Jumpscare] Play: el primer valor tiene que ser un jugador o una lista de jugadores.")
			return 0
		end
		local options = resolve(profileName, overrides)
		if not options.Enabled then
			return 0
		end
		local clean = cleanOverrides(overrides)
		local now = os.clock()
		local sent = 0
		for _, player in ipairs(list) do
			if typeof(player) == "Instance" and player:IsA("Player") and player.Parent == Players then
				local last = lastSent[player]
				if not last or now - last >= options.ServerCooldown then
					lastSent[player] = now
					playRemote:FireClient(player, profileName, clean)
					sent += 1
				end
			end
		end
		return sent
	end

	function Jumpscare.PlayAll(profileName, overrides)
		return Jumpscare.Play(Players:GetPlayers(), profileName, overrides)
	end

	return Jumpscare
end

---------------------------------------------------------------------------
-- CLIENT: draws the jumpscare on your screen
---------------------------------------------------------------------------
local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local rgb = Color3.fromRGB

local startedEvent = Instance.new("BindableEvent")
local endedEvent = Instance.new("BindableEvent")
Jumpscare.Started = startedEvent.Event
Jumpscare.Ended = endedEvent.Event

local ui = nil            -- the UI (created only once and reused)
local audio = nil         -- the audio chain (same)
local current = nil       -- the jumpscare currently shown: { id, priority }
local lastEnd, lastPriority = -math.huge, 0
local nextId = 0
local imageFallback = {}  -- [ID] = thumbnail used if the ID didn't load as an image
local imageStatus = {}    -- [ID] = "pending" | "ok" | "failed" (already checked with PreloadAsync)
local rng = Random.new()

local function lerp(a, b, k)
	return a + (b - a) * k
end

local function outQuad(k)
	return 1 - (1 - k) * (1 - k)
end

local function make(className, properties, parent)
	local object = Instance.new(className)
	for key, value in pairs(properties) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function round(object)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, object)
end

---------------------------------------------------------------------------
-- Fallback face (no image or model): made of frames, nothing needs to be uploaded
---------------------------------------------------------------------------
local function buildFace(parent)
	local face = make("Frame", {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.05, 1.05),
		BackgroundTransparency = 1,
		Visible = false,
	}, parent)
	make("UIAspectRatioConstraint", { AspectRatio = 0.8, DominantAxis = Enum.DominantAxis.Height }, face)

	local head = make("Frame", {
		Name = "Head",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.84, 0.94),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 1,
	}, face)
	round(head)
	make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(222, 228, 236)),
			ColorSequenceKeypoint.new(0.55, rgb(172, 180, 194)),
			ColorSequenceKeypoint.new(1, rgb(64, 70, 84)),
		}),
	}, head)

	for _, side in ipairs({ -1, 1 }) do
		local socket = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + side * 0.19, 0.4),
			Size = UDim2.fromScale(0.32, 0.17),
			Rotation = -side * 10,
			BackgroundColor3 = rgb(6, 4, 6),
			BorderSizePixel = 0,
		}, head)
		round(socket)
		-- Tiny glowing pupil: three circles, from the halo to the white dot
		for layer, spec in ipairs({ { 0.34, 0.48, 0.82 }, { 0.2, 0.28, 0.55 }, { 0.09, 0.13, 0 } }) do
			local dot = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 - side * 0.06, 0.55),
				Size = UDim2.fromScale(spec[1], spec[2]),
				BackgroundColor3 = layer == 3 and rgb(240, 252, 255) or rgb(120, 220, 255),
				BackgroundTransparency = spec[3],
				BorderSizePixel = 0,
			}, socket)
			round(dot)
		end
		for i = 1, 2 do -- dark streaks under the eyes
			make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.fromScale(0.5 + side * 0.19 + (i - 1.5) * 0.05, 0.47),
				Size = UDim2.fromScale(0.012, 0.16 + 0.06 * i),
				BackgroundColor3 = rgb(40, 30, 36),
				BackgroundTransparency = 0.25,
				BorderSizePixel = 0,
			}, head)
		end
	end

	local mouth = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.75),
		Size = UDim2.fromScale(0.3, 0.34),
		BackgroundColor3 = rgb(4, 2, 3),
		BorderSizePixel = 0,
	}, head)
	round(mouth)
	local throat = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromScale(0.55, 0.5),
		BackgroundColor3 = rgb(70, 0, 6),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
	}, mouth)
	round(throat)
	for i = 1, 7 do
		local x = 0.2 + (i - 1) * 0.1
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(x, 0.04),
			Size = UDim2.fromScale(0.04, 0.22 + (i % 2) * 0.12),
			Rotation = (x - 0.5) * -30,
			BackgroundColor3 = rgb(226, 220, 200),
			BorderSizePixel = 0,
		}, mouth)
	end
	for i = 1, 5 do
		local x = 0.28 + (i - 1) * 0.11
		make("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(x, 0.97),
			Size = UDim2.fromScale(0.05, 0.16 + (i % 2) * 0.06),
			Rotation = (x - 0.5) * 30,
			BackgroundColor3 = rgb(210, 204, 186),
			BorderSizePixel = 0,
		}, mouth)
	end

	-- Strands of black hair falling over the face (the tips fade out)
	local hairRng = Random.new(13)
	local hairFade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.7, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	for _ = 1, 30 do
		local x = hairRng:NextNumber(0.08, 0.92)
		local middle = math.abs(x - 0.5) < 0.22
		local strand = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(x, -0.02),
			Size = UDim2.fromScale(hairRng:NextNumber(0.012, 0.035),
				middle and hairRng:NextNumber(0.12, 0.32) or hairRng:NextNumber(0.35, 0.8)),
			Rotation = hairRng:NextNumber(-5, 5),
			BackgroundColor3 = rgb(6, 6, 8),
			BorderSizePixel = 0,
			ZIndex = 2,
		}, face)
		make("UIGradient", { Rotation = 90, Transparency = hairFade }, strand)
	end
	return face
end

---------------------------------------------------------------------------
-- UI (above everything: DisplayOrder 1000)
---------------------------------------------------------------------------
local function edge(parent, position, size, rotation)
	local frame = make("Frame", {
		Position = position,
		Size = size,
		BackgroundColor3 = rgb(70, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	}, parent)
	make("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new(0, 1) }, frame)
	return frame
end

local function ensureGui()
	if ui and ui.gui.Parent then
		return ui
	end
	local playerGui = player:WaitForChild("PlayerGui")
	local full = UDim2.fromScale(1, 1)
	local gui = make("ScreenGui", {
		Name = "JumpscareGui",
		DisplayOrder = 1000,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Enabled = false,
	}, playerGui)
	gui.ScreenInsets = Enum.ScreenInsets.None -- the whole screen, including the top bar and the notch

	local backdrop = make("Frame", {
		Name = "Backdrop", Size = full, BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 1,
	}, gui)

	-- Stage: what moves, spins and grows (image, face or creature)
	local stage = make("Frame", {
		Name = "Stage",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = full,
		BackgroundTransparency = 1,
		ZIndex = 2,
	}, gui)
	local stageScale = make("UIScale", {}, stage)
	local image = make("ImageLabel", {
		Name = "Image", Size = full, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop, ZIndex = 1,
	}, stage)
	-- Two tinted, offset copies: the color split of a broken signal
	local ghostRed = make("ImageLabel", {
		Name = "GhostRed", Size = full, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop,
		ImageColor3 = rgb(255, 30, 30), ImageTransparency = 0.6, ZIndex = 2,
	}, stage)
	local ghostCyan = make("ImageLabel", {
		Name = "GhostCyan", Size = full, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop,
		ImageColor3 = rgb(30, 255, 255), ImageTransparency = 0.68, ZIndex = 2,
	}, stage)
	local face = buildFace(stage)
	local view = make("ViewportFrame", {
		Name = "Creature",
		Size = full,
		BackgroundColor3 = rgb(8, 12, 20),
		Ambient = rgb(150, 165, 190),
		LightColor = rgb(170, 215, 255),
		Visible = false,
		ZIndex = 1,
	}, stage)

	-- Glitches: strips of the image shifted sideways (outside the stage, not rotated)
	local tearLayer = make("Frame", { Name = "Tears", Size = full, BackgroundTransparency = 1, ZIndex = 3 }, gui)
	local tears = {}
	for i = 1, 3 do
		local band = make("Frame", {
			Name = "Tear" .. i,
			Size = UDim2.fromScale(1, 0.08),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			Visible = false,
		}, tearLayer)
		local slice = make("ImageLabel", {
			Size = full, BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop,
		}, band)
		tears[i] = { band = band, slice = slice }
	end

	-- Static: thin lines
	local lineLayer = make("Frame", { Name = "Static", Size = full, BackgroundTransparency = 1, ZIndex = 4 }, gui)
	local lines = {}
	for i = 1, 8 do
		lines[i] = make("Frame", {
			Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false,
		}, lineLayer)
	end

	local red = make("Frame", {
		Name = "Red", Size = full, BackgroundColor3 = rgb(150, 0, 0), BackgroundTransparency = 1,
		BorderSizePixel = 0, ZIndex = 5,
	}, gui)
	local vignette = make("Frame", { Name = "Vignette", Size = full, BackgroundTransparency = 1, ZIndex = 6 }, gui)
	local edges = {
		edge(vignette, UDim2.fromScale(0, 0), UDim2.fromScale(0.3, 1), 0),
		edge(vignette, UDim2.fromScale(0.7, 0), UDim2.fromScale(0.3, 1), 180),
		edge(vignette, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.3), 90),
		edge(vignette, UDim2.fromScale(0, 0.7), UDim2.fromScale(1, 0.3), 270),
	}

	local caption = make("TextLabel", {
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.92),
		Size = UDim2.fromScale(0.9, 0.12),
		BackgroundTransparency = 1,
		Font = Enum.Font.Creepster,
		TextScaled = true,
		TextColor3 = rgb(236, 226, 226),
		TextStrokeColor3 = rgb(70, 0, 0),
		TextStrokeTransparency = 0,
		Text = "",
		Visible = false,
		ZIndex = 7,
	}, gui)
	make("UITextSizeConstraint", { MaxTextSize = 72, MinTextSize = 14 }, caption)

	local flash = make("Frame", {
		Name = "Flash", Size = full, BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1,
		BorderSizePixel = 0, ZIndex = 8,
	}, gui)

	ui = {
		gui = gui, backdrop = backdrop, stage = stage, stageScale = stageScale, image = image,
		ghostRed = ghostRed, ghostCyan = ghostCyan, face = face, view = view, tears = tears,
		lines = lines, red = red, edges = edges, caption = caption, flash = flash,
	}
	return ui
end

---------------------------------------------------------------------------
-- Audio: AudioPlayer -> Distortion -> player's speaker (2D)
-- One AudioPlayer per sound, created at startup: already loaded when needed
---------------------------------------------------------------------------
local function wire(source, target, parent)
	local link = Instance.new("Wire")
	link.SourceInstance = source
	link.TargetInstance = target
	link.Parent = parent
	return link
end

local function ensureAudio()
	if audio and audio.folder.Parent then
		return audio
	end
	local folder = make("Folder", { Name = "JumpscareAudio" }, SoundService)
	local output = make("AudioDeviceOutput", { Name = "Output", Player = player }, folder)
	local distortion = make("AudioDistortion", { Name = "Distortion", Level = 0.3 }, folder)
	wire(distortion, output, folder)
	audio = { folder = folder, output = output, distortion = distortion, players = {} }
	return audio
end

local function getAudioPlayer(content, distorted)
	local rig = ensureAudio()
	local key = (distorted and "scream|" or "sting|") .. content
	local existing = rig.players[key]
	if existing and existing.Parent then
		return existing
	end
	local audioPlayer = make("AudioPlayer", {
		Name = distorted and "Scream" or "Sting",
		AutoLoad = true,
		Asset = content,
	}, rig.folder)
	wire(audioPlayer, distorted and rig.distortion or rig.output, rig.folder)
	rig.players[key] = audioPlayer
	return audioPlayer
end

local screamToken = 0
local activeScream = nil  -- the AudioPlayer of the scream playing now
local activeFade = nil    -- its fade-out, if it already started

-- Cuts the scream that is playing, even if it belongs to another jumpscare with another sound
local function stopScream()
	screamToken += 1
	if activeFade then
		activeFade:Cancel()
		activeFade = nil
	end
	if activeScream then
		activeScream:Stop()
		activeScream = nil
	end
end

local function playSounds(p)
	stopScream() -- never two screams at once
	local token = screamToken
	local scream = toContent(p.SoundId)
	if scream ~= "" then
		local rig = ensureAudio()
		local audioPlayer = getAudioPlayer(scream, true)
		activeScream = audioPlayer
		rig.distortion.Level = math.clamp(p.SoundDistortion, 0, 1)
		rig.distortion.Bypass = p.SoundDistortion <= 0
		audioPlayer:Stop()
		audioPlayer.Volume = math.clamp(p.Volume, 0, 10)
		audioPlayer.PlaybackSpeed = math.clamp(p.PlaybackSpeed, 0.05, 20)
		audioPlayer.TimePosition = math.max(p.SoundStart, 0)
		audioPlayer:Play()
		if p.SoundDuration > 0 then
			task.delay(p.SoundDuration, function()
				if token ~= screamToken then
					return -- another scream already started: leave it alone
				end
				local fade = TweenService:Create(audioPlayer, TweenInfo.new(0.25), { Volume = 0 })
				activeFade = fade
				fade:Play()
				fade.Completed:Wait()
				if token == screamToken then
					activeFade = nil
					activeScream = nil
					audioPlayer:Stop()
				end
			end)
		end
	end
	local sting = toContent(p.StingSoundId)
	if sting ~= "" then
		local audioPlayer = getAudioPlayer(sting, false)
		audioPlayer:Stop()
		audioPlayer.Volume = math.clamp(p.StingVolume, 0, 10)
		audioPlayer.PlaybackSpeed = math.clamp(p.StingPlaybackSpeed, 0.05, 20)
		audioPlayer.TimePosition = 0
		audioPlayer:Play()
	end
end

---------------------------------------------------------------------------
-- Camera shake without drifting: before the camera moves, the previous frame's shake
-- is removed, and after it moves, the new one is applied.
-- That way it doesn't accumulate or fight the first-person camera or the flashlight.
---------------------------------------------------------------------------
local SHAKE_UNDO = "JumpscareShakeUndo"
local SHAKE_APPLY = "JumpscareShakeApply"
local shakeAmount = 0
local shakeOffset = CFrame.identity
local shakeCamera = nil
local shakeBound = false

local function undoShake()
	if shakeCamera and shakeCamera == workspace.CurrentCamera and shakeOffset ~= CFrame.identity then
		shakeCamera.CFrame = shakeCamera.CFrame * shakeOffset:Inverse()
	end
	shakeOffset = CFrame.identity
	shakeCamera = nil
end

local function startShake()
	if shakeBound then
		return
	end
	shakeBound = true
	RunService:BindToRenderStep(SHAKE_UNDO, Enum.RenderPriority.Camera.Value - 1, undoShake)
	RunService:BindToRenderStep(SHAKE_APPLY, Enum.RenderPriority.Last.Value, function()
		local camera = workspace.CurrentCamera
		if not camera or shakeAmount <= 0.001 then
			return
		end
		local t = os.clock() * 20
		local a = shakeAmount
		local offset = CFrame.new(math.noise(t, 1.3) * 0.3 * a, math.noise(t, 4.1) * 0.3 * a, 0)
			* CFrame.Angles(
				math.rad(math.noise(t, 7.7) * 5 * a),
				math.rad(math.noise(t, 11.2) * 5 * a),
				math.rad(math.noise(t, 15.9) * 7 * a)
			)
		camera.CFrame = camera.CFrame * offset
		shakeOffset = offset
		shakeCamera = camera
	end)
end

local function stopShake()
	shakeAmount = 0
	if not shakeBound then
		return
	end
	shakeBound = false
	RunService:UnbindFromRenderStep(SHAKE_APPLY)
	undoShake() -- leaves the camera exactly where it was
	RunService:UnbindFromRenderStep(SHAKE_UNDO)
end

---------------------------------------------------------------------------
-- Creature in 3D (if there is no image and a Model was passed)
---------------------------------------------------------------------------
local function showModel(view, model)
	view:ClearAllChildren()
	if typeof(model) ~= "Instance" or not model:IsA("Model") then
		return false
	end
	local ok, copy = pcall(function()
		return model:Clone()
	end)
	if not ok or not copy then
		return false
	end
	for _, object in ipairs(copy:GetDescendants()) do
		if object:IsA("Sound") or object:IsA("AudioPlayer") or object:IsA("LuaSourceContainer") then
			object:Destroy() -- sounds and scripts aren't needed in the copy
		end
	end
	local focus = copy:FindFirstChild("Head", true) or copy.PrimaryPart
	if not focus or not focus:IsA("BasePart") then
		copy:Destroy()
		return false
	end
	-- The face looks toward its glowing parts (the eyes), if it has any
	local center = focus.Position
	local front = focus.CFrame.LookVector
	local eyes, count = Vector3.zero, 0
	for _, part in ipairs(copy:GetDescendants()) do
		if part:IsA("BasePart") and part.Material == Enum.Material.Neon
			and (part.Position - focus.Position).Magnitude < 4 then
			eyes += part.Position
			count += 1
		end
	end
	if count > 0 then
		eyes /= count
		local flat = Vector3.new(eyes.X - center.X, 0, eyes.Z - center.Z)
		if flat.Magnitude > 0.05 then
			front = flat.Unit
		end
		center = (eyes + center) / 2
	end
	copy.Parent = view
	local distance = math.max(focus.Size.X, focus.Size.Y) * 1.15 + 0.5
	local camera = Instance.new("Camera")
	camera.FieldOfView = 60
	camera.CFrame = CFrame.lookAt(center + front * (distance + 5), center)
	camera.Parent = view
	view.CurrentCamera = camera
	TweenService:Create(camera, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.lookAt(center + front * distance, center),
	}):Play()
	return true
end

-- Checks with PreloadAsync that some images load (and keeps them in memory). If an ID isn't
-- an image (usually a Decal ID), its thumbnail is used. Waits until done.
local function checkImages(list)
	local pending = {}
	for _, content in ipairs(list) do
		if content ~= "" and imageStatus[content] == nil then
			imageStatus[content] = "pending"
			table.insert(pending, content)
		end
	end
	if #pending == 0 then
		return
	end
	local thumbnails = {}
	local ok = pcall(function()
		ContentProvider:PreloadAsync(pending, function(content, status)
			if status ~= Enum.AssetFetchStatus.Failure then
				imageStatus[content] = "ok"
				return
			end
			imageStatus[content] = "failed"
			local assetId = content:match("^rbxassetid://(%d+)$")
			if assetId then
				-- Usually happens when pasting a Decal ID instead of its image ID:
				-- its thumbnail is used (visible, though with less detail)
				local thumbnail = ("rbxthumb://type=Asset&id=%s&w=420&h=420"):format(assetId)
				imageFallback[content] = thumbnail
				table.insert(thumbnails, thumbnail)
				warn("[Jumpscare] La imagen " .. content .. " no se pudo cargar como imagen. Si es el ID de un"
					.. " Decal, usa el ID de su imagen (Studio > Asset Manager > Images > Copy ID). Mientras,"
					.. " se usa su miniatura.")
			else
				warn("[Jumpscare] No se pudo cargar la imagen " .. content)
			end
		end)
	end)
	for _, content in ipairs(pending) do
		if imageStatus[content] == "pending" then
			imageStatus[content] = ok and "ok" or "failed"
		end
	end
	if #thumbnails > 0 then
		pcall(function()
			ContentProvider:PreloadAsync(thumbnails)
		end)
	end
end

-- The image that can be shown right now ("" = none: the creature or the fallback face is shown).
-- An ID that wasn't checked yet (for example, passed when triggering the jumpscare) is checked
-- here, waiting at most 0.2 s.
local function resolveImage(value)
	local content = toContent(value)
	if content == "" then
		return ""
	end
	if imageStatus[content] == nil then
		task.spawn(checkImages, { content })
	end
	local deadline = os.clock() + 0.2
	while imageStatus[content] == "pending" and os.clock() < deadline do
		task.wait()
	end
	if imageFallback[content] then
		return imageFallback[content]
	end
	return imageStatus[content] == "ok" and content or ""
end

---------------------------------------------------------------------------
-- The jumpscare, frame by frame
---------------------------------------------------------------------------
local function setTears(visible)
	for _, tear in ipairs(ui.tears) do
		tear.band.Visible = visible and tear.wanted or false
	end
end

local function run(id, p, profileName, fx)
	local u = ensureGui()

	-- What is shown: the image, the creature in 3D or the fallback face
	local imageContent = resolveImage(p.ImageId)
	if not current or current.id ~= id then
		return -- while the image was being checked, a more important jumpscare arrived
	end
	local mode = "face"
	if imageContent ~= "" then
		mode = "image"
		u.view:ClearAllChildren()
	elseif p.Model and showModel(u.view, p.Model) then
		mode = "model"
	else
		u.view:ClearAllChildren()
	end
	local isImage = mode == "image"
	u.image.Visible = isImage
	u.ghostRed.Visible = isImage
	u.ghostCyan.Visible = isImage
	u.face.Visible = mode == "face"
	u.view.Visible = mode == "model"
	if isImage then
		local okType, scaleType = pcall(function()
			return Enum.ScaleType[p.ImageScaleType]
		end)
		if not okType then
			scaleType = Enum.ScaleType.Crop
		end
		for _, label in ipairs({ u.image, u.ghostRed, u.ghostCyan }) do
			label.Image = imageContent
			label.ScaleType = scaleType
		end
		for _, tear in ipairs(u.tears) do
			tear.slice.Image = imageContent
			tear.slice.ScaleType = scaleType
		end
	end
	for _, tear in ipairs(u.tears) do
		tear.slice.Visible = isImage
		tear.band.BackgroundTransparency = 1
		tear.band.Visible = false
	end

	-- Text ({criatura} = the creature's name)
	local creatureName = p.Name or (Config.Creature and Config.Creature.DisplayName) or ""
	local text = p.Text:gsub("{criatura}", function()
		return string.upper(creatureName)
	end)
	u.caption.Text = text
	u.caption.Visible = false
	u.caption.TextTransparency = 0
	u.caption.TextStrokeTransparency = 0

	-- Initial state
	u.stage.Visible = true
	u.stage.Position = UDim2.fromScale(0.5, 0.5)
	u.stage.Rotation = 0
	u.stageScale.Scale = 0.4
	u.backdrop.BackgroundTransparency = 0
	u.red.BackgroundTransparency = 1
	u.flash.BackgroundTransparency = p.Flashes and 0 or 1
	for _, frame in ipairs(u.edges) do
		frame.BackgroundTransparency = 1
	end
	for _, line in ipairs(u.lines) do
		line.Visible = false
	end

	-- Effects on your camera (only on your screen; removed at the end)
	local camera = workspace.CurrentCamera
	fx.color = make("ColorCorrectionEffect", {
		Name = "JumpscareColor", TintColor = rgb(255, 160, 160), Contrast = 0.25, Saturation = -0.35,
	}, camera)
	fx.blur = make("BlurEffect", { Name = "JumpscareBlur", Size = 0 }, camera)

	u.gui.Enabled = true
	if p.CameraShake then
		startShake()
	end
	playSounds(p)
	startedEvent:Fire(profileName)

	local duration = math.max(p.Duration, 0.2)
	local after = math.max(p.Aftershock, 0)
	local intensity = math.max(p.ShakeIntensity, 0)
	local glitch = math.clamp(p.Glitch, 0, 1)
	local seed = rng:NextNumber(0, 1000)
	local glitchUntil, nextGlitch = 0, rng:NextNumber(0.1, 0.25)
	local blinkUntil = 0
	local blinksLeft = p.Flashes and 2 or 0
	local extraFlashes = p.Flashes and { rng:NextNumber(0.32, 0.45), rng:NextNumber(0.7, 0.85) } or {}
	local tearsShown = false
	local cut = false
	local start = os.clock()

	while true do
		RunService.PreRender:Wait()
		if not current or current.id ~= id then
			return -- another, more important jumpscare took over
		end
		local t = os.clock() - start
		if t >= duration + after then
			break
		end
		local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
		local unit = math.min(viewport.X, viewport.Y)

		if t < duration then
			-- 1) It lunges at you: grows suddenly, bounces and keeps getting closer
			local scale
			if t < 0.08 then
				scale = lerp(0.4, 1.22, outQuad(t / 0.08))
			elseif t < 0.22 then
				scale = lerp(1.22, 1.08, outQuad((t - 0.08) / 0.14))
			else
				scale = 1.08 + 0.08 * math.clamp((t - 0.22) / math.max(duration - 0.22, 0.01), 0, 1)
			end
			-- Shake strength: maximum at the start, then somewhat less
			local strength = 1
			if t > 0.35 then
				strength = lerp(1, 0.45, math.clamp((t - 0.35) / math.max(duration - 0.35, 0.01), 0, 1))
			end

			-- 2) Bursts of distortion: glitches, color split and the occasional flicker
			if glitch > 0 and t >= nextGlitch then
				glitchUntil = t + rng:NextNumber(0.035, 0.09)
				nextGlitch = t + rng:NextNumber(0.1, 0.32) / glitch
				for _, tear in ipairs(u.tears) do
					local y = rng:NextNumber(0, 0.9)
					local h = rng:NextNumber(0.025, 0.12)
					tear.band.Position = UDim2.fromScale(0, y)
					tear.band.Size = UDim2.fromScale(1, h)
					tear.slice.Size = UDim2.fromScale(1, 1 / h)
					tear.slice.Position = UDim2.new(0, rng:NextNumber(-0.08, 0.08) * viewport.X * glitch, -y / h, 0)
					if not isImage then
						tear.band.BackgroundColor3 = rng:NextNumber() < 0.5 and rgb(230, 230, 235) or rgb(120, 0, 0)
						tear.band.BackgroundTransparency = rng:NextNumber(0.35, 0.7)
					end
					tear.wanted = rng:NextNumber() < 0.75
				end
				tearsShown = false
				if blinksLeft > 0 and t > 0.25 and rng:NextNumber() < 0.4 then
					blinksLeft -= 1
					blinkUntil = t + rng:NextNumber(0.03, 0.06)
				end
			end
			local glitching = t < glitchUntil
			if glitching ~= tearsShown then
				tearsShown = glitching
				setTears(glitching)
			end

			-- 3) Image shake (in pixels, the same on PC and mobile)
			local amplitude = unit * 0.028 * intensity * strength * (glitching and 1.8 or 1)
			local ox = (math.noise(t * 28, seed) * 2 + rng:NextNumber(-0.25, 0.25)) * amplitude
			local oy = (math.noise(seed, t * 28) * 2 + rng:NextNumber(-0.25, 0.25)) * amplitude
			u.stage.Position = UDim2.new(0.5, ox, 0.5, oy)
			u.stage.Rotation = math.noise(t * 18, seed + 7) * 6 * intensity * strength
			u.stageScale.Scale = scale + (glitching and rng:NextNumber(-0.03, 0.05) or 0)
			u.stage.Visible = t >= blinkUntil

			if isImage then
				local split = unit * (0.006 + 0.004 * strength + (glitching and 0.03 * glitch or 0))
				local wobble = math.noise(t * 40, seed + 3)
				u.ghostRed.Position = UDim2.fromOffset(-split * (1 + wobble), split * 0.3 * wobble)
				u.ghostCyan.Position = UDim2.fromOffset(split * (1 - wobble), -split * 0.3 * wobble)
				u.ghostRed.ImageTransparency = glitching and 0.35 or 0.6
				u.ghostCyan.ImageTransparency = glitching and 0.45 or 0.68
			end

			-- Static
			local staticChance = glitching and 1 or 0.25 * glitch
			for _, line in ipairs(u.lines) do
				local show = rng:NextNumber() < staticChance
				line.Visible = show
				if show then
					line.Position = UDim2.fromScale(0, rng:NextNumber())
					line.Size = UDim2.new(1, 0, 0, rng:NextInteger(1, 4))
					line.BackgroundTransparency = rng:NextNumber(0.55, 0.9)
				end
			end

			-- 4) Flashes: one when it appears and two brief ones afterwards (at most 3)
			local flashTransparency = 1
			if p.Flashes then
				if t < 0.045 then
					flashTransparency = 0
				elseif t < 0.2 then
					flashTransparency = (t - 0.045) / 0.155
				end
				for _, flashTime in ipairs(extraFlashes) do
					if math.abs(t - flashTime) < 0.03 then
						flashTransparency = math.min(flashTransparency, 0.45)
					end
				end
			end
			u.flash.BackgroundTransparency = flashTransparency

			-- 5) Pulsing red screen (soft: the face has to stay clearly visible)
			if p.RedScreen then
				local pulse = math.sin(t * 24)
				u.red.BackgroundTransparency = 0.76 + 0.1 * pulse - (glitching and 0.1 or 0)
				for _, frame in ipairs(u.edges) do
					frame.BackgroundTransparency = 0.25 + 0.15 * pulse
				end
			end

			if text ~= "" and t > 0.22 then
				u.caption.Visible = true
				local jitter = unit * 0.004 * strength
				u.caption.Position = UDim2.new(0.5, rng:NextNumber(-1, 1) * jitter, 0.92, rng:NextNumber(-1, 1) * jitter)
			end

			shakeAmount = p.CameraShake and intensity * strength or 0
		else
			-- 6) It vanishes abruptly: a moment of black and your view returns,
			--    still red, blurry and shaking
			if not cut then
				cut = true
				u.stage.Visible = false
				setTears(false)
				tearsShown = false
				for _, line in ipairs(u.lines) do
					line.Visible = false
				end
				u.flash.BackgroundTransparency = 1
			end
			local k = math.clamp((t - duration) / math.max(after, 0.01), 0, 1)
			local since = t - duration
			u.backdrop.BackgroundTransparency = since < 0.07 and 0 or math.clamp((since - 0.07) / 0.3, 0, 1)
			u.red.BackgroundTransparency = p.RedScreen and lerp(0.55, 1, k) or 1
			for _, frame in ipairs(u.edges) do
				frame.BackgroundTransparency = p.RedScreen and lerp(0.2, 1, k) or 1
			end
			u.caption.TextTransparency = math.min(k * 1.3, 1)
			u.caption.TextStrokeTransparency = math.min(k * 1.3, 1)
			fx.blur.Size = 24 * (1 - k)
			fx.color.TintColor = rgb(255, 160, 160):Lerp(Color3.new(1, 1, 1), k)
			fx.color.Contrast = 0.25 * (1 - k)
			fx.color.Saturation = -0.35 * (1 - k)
			shakeAmount = p.CameraShake and intensity * 0.6 * (1 - k) or 0
		end
	end
end

-- Cleans everything up: also if something failed halfway (the screen is never left covered)
local function cleanup(id, fx, profileName, priority)
	if fx.color then
		fx.color:Destroy()
	end
	if fx.blur then
		fx.blur:Destroy()
	end
	if not current or current.id ~= id then
		return -- the takeover belongs to another jumpscare
	end
	current = nil
	lastEnd, lastPriority = os.clock(), priority
	stopShake()
	if ui then
		ui.gui.Enabled = false
		ui.view:ClearAllChildren()
		ui.stage.Visible = true
		setTears(false)
	end
	endedEvent:Fire(profileName)
end

---------------------------------------------------------------------------
-- Client API
---------------------------------------------------------------------------
function Jumpscare.Play(profileName, overrides)
	local p = resolve(profileName, overrides)
	if not p.Enabled then
		return false
	end
	if current then
		if p.Priority <= current.priority then
			return true -- one is already on screen: it isn't repeated or stacked
		end
	elseif p.Priority <= lastPriority and os.clock() - lastEnd < p.ClientCooldown then
		return true -- an identical one just finished
	end
	nextId += 1
	local id = nextId
	current = { id = id, priority = p.Priority }
	task.spawn(function()
		local fx = {}
		local ok, err = pcall(run, id, p, profileName, fx)
		if not ok then
			warn("[Jumpscare] " .. tostring(err))
		end
		cleanup(id, fx, profileName, p.Priority)
	end)
	return true
end

function Jumpscare.IsPlaying()
	return current ~= nil
end

-- Prepares the UI and preloads the images and sounds of every jumpscare,
-- so they appear instantly. Called by JumpscareClient at startup (takes a moment).
function Jumpscare.Preload()
	ensureGui()
	ensureAudio()
	local section = settings()
	local names = { "" }
	if type(section.Profiles) == "table" then
		for name in pairs(section.Profiles) do
			table.insert(names, name)
		end
	end
	local images, seen = {}, {}
	for _, name in ipairs(names) do
		local p = resolve(name ~= "" and name or nil, nil)
		local scream = toContent(p.SoundId)
		if scream ~= "" then
			getAudioPlayer(scream, true)
		end
		local sting = toContent(p.StingSoundId)
		if sting ~= "" then
			getAudioPlayer(sting, false)
		end
		local image = toContent(p.ImageId)
		if image ~= "" and not seen[image] then
			seen[image] = true
			table.insert(images, image)
		end
	end
	checkImages(images)
end

return Jumpscare
