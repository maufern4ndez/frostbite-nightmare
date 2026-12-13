--[[
	Jumpscare  ·  ModuleScript  ·  ReplicatedStorage  ·  Sustos a pantalla completa
	Una imagen (o la criatura en 3D) se te echa encima con un grito, sacudidas,
	destellos, pantalla roja y cortes de distorsión, y desaparece de golpe.
	Todos los valores se cambian en GameConfig.Jumpscare.

	CÓMO LANZAR UN SUSTO
	  Desde un Script (servidor):
	      local Jumpscare = require(game.ReplicatedStorage.Jumpscare)
	      Jumpscare.Play(player, "Trampa")                    -- a un jugador
	      Jumpscare.Play({ jugador1, jugador2 }, "Trampa")    -- a varios
	      Jumpscare.PlayAll("Trampa", { Text = "NO MIRES ATRÁS" })
	    Devuelve a cuántos jugadores se lo ha enviado. El servidor no repite el
	    susto a un mismo jugador antes de ServerCooldown segundos.
	  Desde un LocalScript (solo en la pantalla de ese jugador):
	      Jumpscare.Play("Acechador", { Model = criatura })
	    Devuelve false solo si los sustos están desactivados (Enabled = false).
	  Sin programar: etiqueta JumpscareTrigger en una Part (lo explica JumpscareServer).

	Lo que puedes pasar en el último valor (opcional) es cualquier ajuste de
	GameConfig.Jumpscare (Text, ImageId, SoundId, Volume, Duration...) y además:
	  Model = un modelo del Workspace: si no hay imagen, se ve su cara en 3D.
	  Name  = el nombre que sustituye a {criatura} en el texto.

	Para otros LocalScripts: Jumpscare.IsPlaying(), y los eventos Jumpscare.Started
	y Jumpscare.Ended (reciben el nombre del susto).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))

local Jumpscare = {}

---------------------------------------------------------------------------
-- Ajustes. Cada valor sale de (en este orden): lo que se pasa al lanzarlo,
-- el susto en GameConfig.Jumpscare.Profiles, GameConfig.Jumpscare y, si
-- falta, esta tabla.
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
-- Estos aceptan texto o número (un ID suelto)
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

-- Junta los ajustes de un susto (un valor mal escrito se avisa y se usa el de por defecto)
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

-- Convierte 123, "123", "rbxassetid://123" o un enlace con ?id=123 en un ID de contenido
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
-- SERVIDOR: envía el susto a los jugadores (lo dibuja su propio cliente)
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
	local lastSent = {} -- [jugador] = os.clock() del último susto enviado

	Players.PlayerRemoving:Connect(function(player)
		lastSent[player] = nil
	end)

	-- Solo viaja lo que el cliente sabe usar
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
-- CLIENTE: dibuja el susto en tu pantalla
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

local ui = nil            -- la interfaz (se crea una sola vez y se reutiliza)
local audio = nil         -- la cadena de audio (ídem)
local current = nil       -- el susto que se está viendo: { id, priority }
local lastEnd, lastPriority = -math.huge, 0
local nextId = 0
local imageFallback = {}  -- [ID] = miniatura que se usa si el ID no cargó como imagen
local imageStatus = {}    -- [ID] = "pending" | "ok" | "failed" (ya comprobado con PreloadAsync)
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
-- Cara de reserva (sin imagen ni modelo): hecha con marcos, no hace falta subir nada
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
		-- Pupila diminuta que brilla: tres círculos, del halo al punto blanco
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
		for i = 1, 2 do -- regueros oscuros bajo los ojos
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

	-- Mechones de pelo negro que caen sobre la cara (las puntas se difuminan)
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
-- Interfaz (por encima de todo: DisplayOrder 1000)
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
	gui.ScreenInsets = Enum.ScreenInsets.None -- toda la pantalla, también la barra de arriba y la muesca

	local backdrop = make("Frame", {
		Name = "Backdrop", Size = full, BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 1,
	}, gui)

	-- Escenario: lo que se mueve, gira y crece (imagen, cara o criatura)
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
	-- Dos copias teñidas y desplazadas: el desdoblamiento de color de una señal rota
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

	-- Cortes: franjas de la imagen desplazadas de lado (fuera del escenario, sin girar)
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

	-- Estática: rayas finas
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
-- Audio: AudioPlayer -> Distorsión -> altavoz del jugador (2D)
-- Un AudioPlayer por sonido, creado al empezar: ya está cargado cuando hace falta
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
local activeScream = nil  -- el AudioPlayer del grito que suena ahora
local activeFade = nil    -- su fundido de salida, si ya empezó

-- Corta el grito que esté sonando, aunque sea de otro susto y con otro sonido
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
	stopScream() -- nunca dos gritos a la vez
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
					return -- ya empezó otro grito: no se toca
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
-- Sacudida de cámara sin desviarla: antes de que la cámara se mueva se quita
-- la sacudida del frame anterior, y después de moverse se pone la nueva.
-- Así no se acumula ni pelea con la cámara en primera persona ni con la linterna.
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
	undoShake() -- deja la cámara exactamente donde estaba
	RunService:UnbindFromRenderStep(SHAKE_UNDO)
end

---------------------------------------------------------------------------
-- Criatura en 3D (si no hay imagen y se pasó un Model)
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
			object:Destroy() -- en la copia sobran sonidos y scripts
		end
	end
	local focus = copy:FindFirstChild("Head", true) or copy.PrimaryPart
	if not focus or not focus:IsA("BasePart") then
		copy:Destroy()
		return false
	end
	-- La cara mira hacia sus partes brillantes (los ojos), si las tiene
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

-- Comprueba con PreloadAsync que unas imágenes cargan (y las deja en memoria). Si un ID no
-- es una imagen (suele ser el ID de un Decal), se usa su miniatura. Espera hasta acabar.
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
				-- Suele pasar al pegar el ID de un Decal en vez del de su imagen:
				-- se usa su miniatura (se ve, aunque con menos detalle)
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

-- La imagen que se puede mostrar ya ("" = ninguna: se ve la criatura o la cara de reserva).
-- Un ID que no se había comprobado (por ejemplo, pasado al lanzar el susto) se comprueba
-- aquí, esperando como mucho 0,2 s.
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
-- El susto, frame a frame
---------------------------------------------------------------------------
local function setTears(visible)
	for _, tear in ipairs(ui.tears) do
		tear.band.Visible = visible and tear.wanted or false
	end
end

local function run(id, p, profileName, fx)
	local u = ensureGui()

	-- Qué se ve: la imagen, la criatura en 3D o la cara de reserva
	local imageContent = resolveImage(p.ImageId)
	if not current or current.id ~= id then
		return -- mientras se comprobaba la imagen llegó otro susto más importante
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

	-- Texto ({criatura} = el nombre de la criatura)
	local creatureName = p.Name or (Config.Creature and Config.Creature.DisplayName) or ""
	local text = p.Text:gsub("{criatura}", function()
		return string.upper(creatureName)
	end)
	u.caption.Text = text
	u.caption.Visible = false
	u.caption.TextTransparency = 0
	u.caption.TextStrokeTransparency = 0

	-- Estado inicial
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

	-- Efectos en tu cámara (solo en tu pantalla; se borran al terminar)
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
			return -- otro susto más importante ha tomado el relevo
		end
		local t = os.clock() - start
		if t >= duration + after then
			break
		end
		local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
		local unit = math.min(viewport.X, viewport.Y)

		if t < duration then
			-- 1) Se te echa encima: crece de golpe, rebota y se sigue acercando
			local scale
			if t < 0.08 then
				scale = lerp(0.4, 1.22, outQuad(t / 0.08))
			elseif t < 0.22 then
				scale = lerp(1.22, 1.08, outQuad((t - 0.08) / 0.14))
			else
				scale = 1.08 + 0.08 * math.clamp((t - 0.22) / math.max(duration - 0.22, 0.01), 0, 1)
			end
			-- Fuerza de la sacudida: máxima al principio, luego algo menos
			local strength = 1
			if t > 0.35 then
				strength = lerp(1, 0.45, math.clamp((t - 0.35) / math.max(duration - 0.35, 0.01), 0, 1))
			end

			-- 2) Ráfagas de distorsión: cortes, desdoblamiento y algún parpadeo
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

			-- 3) Sacudida de la imagen (en píxeles, igual en PC que en móvil)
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

			-- Estática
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

			-- 4) Destellos: uno al aparecer y dos breves después (como mucho 3)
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

			-- 5) Pantalla roja que late (suave: la cara se tiene que ver bien)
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
			-- 6) Desaparece de golpe: un instante de negro y vuelve tu vista,
			--    todavía roja, borrosa y temblando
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

-- Recoge todo: también si algo falló a mitad (la pantalla nunca se queda tapada)
local function cleanup(id, fx, profileName, priority)
	if fx.color then
		fx.color:Destroy()
	end
	if fx.blur then
		fx.blur:Destroy()
	end
	if not current or current.id ~= id then
		return -- el relevo es de otro susto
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
-- API del cliente
---------------------------------------------------------------------------
function Jumpscare.Play(profileName, overrides)
	local p = resolve(profileName, overrides)
	if not p.Enabled then
		return false
	end
	if current then
		if p.Priority <= current.priority then
			return true -- ya hay uno en pantalla: no se repite ni se amontona
		end
	elseif p.Priority <= lastPriority and os.clock() - lastEnd < p.ClientCooldown then
		return true -- acaba de terminar uno igual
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

-- Prepara la interfaz y carga de antemano imágenes y sonidos de todos los sustos,
-- para que salgan al instante. La llama JumpscareClient al empezar (tarda un poco).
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
