--[[
	CreatureServer  ·  Script  ·  ServerScriptService  ·  Fase 6 (IA de la criatura)
	El Acechador (nombre provisional): en cada partida despierta al rato y recorre el
	edificio. Ya no reacciona al instante: primero sospecha, luego investiga y, si te
	confirma, te persigue. Si te pierde, te busca.

	Cómo piensa (estados):
	  · patrol       pasea entre puntos y elige adónde ir con un «director» (abajo).
	                 Se para, mira a los lados y escucha.
	  · investigate  algo le ha llamado la atención: un ruido o una figura entrevista. Gira
	                 la cabeza hacia ahí y va a mirar (cuanto más lejos fue, menos atina).
	                 A veces va en silencio, con los ojos apagados: acecha.
	  · chase        te ha confirmado: grita, arranca algo más lento y luego corre. Si
	                 dejas de estar a la vista, va adonde calcula que has ido.
	  · search       te ha perdido: va adonde cree que huiste, revisa armarios cercanos y
	                 husmea en círculos cada vez más amplios. A veces se va... y vuelve.
	  · closet       te vio meterte en un armario: va a abrirlo.
	  · retreat      tras atrapar a alguien o tras una persecución larga se aleja un rato
	                 (un respiro antes de la siguiente).
	  · cooldown     el momento del susto.

	Sentidos:
	  · Vista: dentro de su campo de visión y sin nada en medio te va «notando» poco a
	    poco (más rápido de cerca, con la linterna encendida o si te mueves). Si le
	    apuntas con la linterna, te ve al momento.
	  · Oído: a menos de HearRange te oye siempre (salvo dentro de un armario). Si andas,
	    te oye desde más lejos (MoveHearRange, menos a través de paredes); quieto, no.
	  · Ruidos: encender o apagar la linterna, recoger pilas o fusibles, colocar fusibles,
	    entrar o salir de un armario y abrirse la salida hacen ruido. Otros scripts pueden
	    hacer ruido con el BindableEvent ServerStorage > CreatureNoise:
	        CreatureNoise:Fire(posición, radio, mapa)   -- mapa opcional
	Director: si pasa mucho rato sin encuentros, se acerca a la zona de los jugadores y a
	veces se le oye a lo lejos; si acaba de haber mucha tensión, se aparta un rato.

	Armarios: mantén E para esconderte y otra vez para salir. Si te ve entrar, te saca.
	Sitios propios (opcional), dentro del mapa:
	  - carpeta PatrolPoints: Parts por las que pasea;
	  - Part CreatureSpawn: donde despierta;
	  - carpeta HidingSpots: cada Part es un armario, que se apoya en su cara de abajo y
	    abre hacia su cara Front.
	Al empezar la partida se vuelven invisibles. Si no existen, se usan sitios del edificio
	de prueba.

	Ajustes: GameConfig.Creature (los de siempre) y, opcional, GameConfig.Creature.AI (ver
	los valores por defecto en AI_DEFAULTS, abajo). Sin ese bloque funciona igual.

	Contrato con los demás scripts (no cambia):
	  · Atributos del jugador: CreatureDistance (studs hasta la criatura), Chased (te
	    persigue) y Hidden (escondido). Los usan CreatureClient y FuseServer.
	  · Al atrapar: CreatureRemotes.CreatureCaught:FireClient(jugador, modeloDeLaCriatura)
	    (el susto usa su «Head» y sus ojos de Neon) y, 0,6 s después, Humanoid.Health = 0:
	    MatchServer saca al jugador de la partida y FuseServer suelta sus fusibles.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local PathfindingService = game:GetService("PathfindingService")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
if (Config.Version or 1) < 4 or not Config.Creature or not Config.Hiding then
	error("[CreatureServer] GameConfig es de una fase anterior: reemplaza todo su contenido por el de la fase 4.")
end
local CREATURE = Config.Creature
local HIDING = Config.Hiding

-- Ajustes de la IA. Se pueden cambiar en GameConfig.Creature.AI = { Clave = valor, ... }
local AI_DEFAULTS = {
	DetectTime = 0.6,          -- segundos viéndote de cerca hasta confirmarte (de lejos, hasta ~3 veces más)
	AwarenessDecay = 0.3,      -- lo que se le olvida por segundo si deja de percibirte
	SuspiciousAt = 0.35,       -- a partir de aquí (0 a 1) va a investigar
	MoveHearRange = 18,        -- te oye andar desde aquí (quieto no hace ruido)
	WallMuffle = 0.6,          -- a través de paredes oye a esta fracción de la distancia
	HearRate = 0.9,            -- sospecha que gana por segundo oyéndote andar (oír solo nunca confirma)
	ChaseWindup = 1.2,         -- segundos al empezar una persecución en que va algo más lenta
	WindupSlowdown = 3,        -- cuánto más lenta en ese arranque
	ChasePredict = 1,          -- persiguiendo sin verte: segundos que adelanta tu movimiento
	SearchPredict = 2,         -- al perderte: segundos que adelanta tu huida
	StalkChance = 0.5,         -- probabilidad de investigar en silencio, con los ojos apagados
	CatchHiddenIfSeen = true,  -- si te ve meterte en un armario, te saca de él
	SeenHideWindow = 1,        -- «te ha visto entrar» = te vio hace menos de esto al esconderte
	ClosetCheckRadius = 22,    -- buscando, revisa armarios a esta distancia de donde te perdió
	DoubleBackChance = 0.35,   -- al acabar de buscar: probabilidad de fingir que se va y volver
	CalmTime = 45,             -- segundos sin encuentros hasta que se acerca a los jugadores
	RetreatTime = 10,          -- segundos que se aparta tras atrapar a alguien
	LongChaseTime = 20,        -- una persecución más larga que esto puede acabar en retirada
	NoiseLifetime = 4,         -- segundos que un ruido sigue «en el aire»
	PathBudgetPerSecond = 10,  -- caminos calculados por segundo entre TODAS las criaturas del servidor
}
local AI = {}
do
	local custom = type(CREATURE.AI) == "table" and CREATURE.AI or {}
	for key, default in pairs(AI_DEFAULTS) do
		local value = custom[key]
		if value == nil or type(value) ~= type(default) then
			value = default
		end
		AI[key] = value
	end
end

local FLOOR_Y = 1   -- el suelo del edificio de prueba acaba en y = 1
local TICK = 0.1    -- segundos entre decisiones de la criatura
local TURN_SPEED = math.rad(260) -- grados por segundo al girar parada
-- AgentCanJump = true: no salta, pero flota a 3 studs del suelo y pasa por encima de escalones bajos
local AGENT = { AgentRadius = 2, AgentHeight = 7, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4 }
-- Persiguiendo, si te tiene cerca y a la vista va recto sin calcular camino (0 = siempre lo calcula)
local DIRECT_CHASE_RANGE = CREATURE.DirectChaseRange or 24

-- Ruidos (radio en studs)
local NOISE = {
	Flashlight = 12,   -- clic de la linterna
	Battery = 20,      -- recoger una pila
	FusePickup = 28,   -- recoger un fusible
	FusePlace = 50,    -- colocar fusibles en la caja
	Closet = 14,       -- puerta del armario
	ExitOpen = 160,    -- se abre la salida: lo oye en todo el edificio
}

-- Sitios del edificio de prueba (respecto al origen del mapa), por si el mapa no trae los suyos
local DEFAULT_PATROL = {
	Vector3.new(0, 0, 20), Vector3.new(20, 0, 22), Vector3.new(-20, 0, 16),                           -- zona de inicio
	Vector3.new(-14, 0, 3), Vector3.new(-22, 0, -14), Vector3.new(-20, 0, -24), Vector3.new(-5, 0, -12), -- sala oeste
	Vector3.new(8, 0, -15), Vector3.new(22, 0, -10), Vector3.new(20, 0, -22), Vector3.new(8, 0, 2),     -- sala este
}
local DEFAULT_CLOSETS = {
	{ position = Vector3.new(-26.9, 0, 0), facing = Vector3.new(1, 0, 0) },   -- sala oeste, pared oeste
	{ position = Vector3.new(-14, 0, -26.9), facing = Vector3.new(0, 0, 1) }, -- sala oeste, pared norte
	{ position = Vector3.new(26.9, 0, -20), facing = Vector3.new(-1, 0, 0) }, -- sala este, pared este
	{ position = Vector3.new(26.9, 0, 16), facing = Vector3.new(-1, 0, 0) },  -- sala sur (la del inicio), pared este
}

local WOOD = Color3.fromRGB(78, 54, 40)
local SLAT = Color3.fromRGB(96, 68, 50)
local SKIN = Color3.fromRGB(205, 214, 224)
local CLOTH = Color3.fromRGB(18, 20, 28)
local EYES = Color3.fromRGB(120, 220, 255)
local EYES_DIM = Color3.fromRGB(14, 26, 32) -- acechando: casi no se le ven los ojos

---------------------------------------------------------------------------
-- Canales compartidos y carpeta de partidas
---------------------------------------------------------------------------
local function getOrCreate(parent, className, name)
	local object = parent:FindFirstChild(name)
	if not object then
		object = Instance.new(className)
		object.Name = name
		object.Parent = parent
	end
	return object
end

local flashlightRemotes = getOrCreate(ReplicatedStorage, "Folder", "FlashlightRemotes")
local notifyRemote = getOrCreate(flashlightRemotes, "RemoteEvent", "FlashlightNotify")
local creatureRemotes = getOrCreate(ReplicatedStorage, "Folder", "CreatureRemotes")
local caughtEvent = getOrCreate(creatureRemotes, "RemoteEvent", "CreatureCaught")
local noiseEvent = getOrCreate(ServerStorage, "BindableEvent", "CreatureNoise") -- solo servidor
local matchesFolder = getOrCreate(workspace, "Folder", "Matches")

local function notify(player, text)
	if player.Parent == Players then
		notifyRemote:FireClient(player, text)
	end
end

---------------------------------------------------------------------------
-- Utilidades
---------------------------------------------------------------------------
local function getRoot(player)
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function getHumanoid(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function isPlaying(player, map)
	return player:GetAttribute("InMatch") == true
		and player:GetAttribute("MatchId") == map:GetAttribute("MatchId")
end

local function playersIn(map)
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if isPlaying(player, map) then
			table.insert(list, player)
		end
	end
	return list
end

local function flatDistance(a, b)
	local delta = a - b
	return Vector3.new(delta.X, 0, delta.Z).Magnitude
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Ángulo (en el plano) hacia el que mira una dirección, para CFrame.Angles(0, ángulo, 0)
local function yawOf(direction)
	return math.atan2(-direction.X, -direction.Z)
end

-- Marcadores colocados a mano: invisibles y sin colisiones
local function hideMarker(part)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- Lo que los rayos de la criatura ignoran: ella misma y los personajes.
-- Cada criatura reutiliza sus parámetros y la lista se renueva una vez por decisión.
local function newQueryParams()
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.RespectCanCollide = true
	return rayParams, overlapParams
end

local function refreshQueryParams(c)
	local list = { c.model }
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	c.rayParams.FilterDescendantsInstances = list
	c.overlapParams.FilterDescendantsInstances = list
end

local function worldParams(c)
	return c.rayParams
end

---------------------------------------------------------------------------
-- Estado
---------------------------------------------------------------------------
local maps = {}        -- [mapa] = { map, closets, creature, ended, scheduled, noises, lastFusePos }
local hiddenIn = {}    -- [jugador] = armario donde está escondido
local doomed = {}      -- [jugador] = true si ya lo ha atrapado (no puede esconderse antes de caer)
local lastWarned = {}  -- [jugador] = último aviso de «te ha visto»
local rng = Random.new()

local function weakTable()
	return setmetatable({}, { __mode = "k" })
end

---------------------------------------------------------------------------
-- Ruidos: se apuntan en su partida y la criatura los atiende en su siguiente decisión
-- (aquí no se lanza ningún rayo: apuntar un ruido no cuesta casi nada).
---------------------------------------------------------------------------
local function mapOfPlayer(player)
	local id = player:GetAttribute("MatchId")
	if not id or id == 0 then
		return nil
	end
	for map, info in pairs(maps) do
		if not info.ended and map:GetAttribute("MatchId") == id then
			return map
		end
	end
	return nil
end

local function addNoise(map, position, radius, kind)
	local info = map and maps[map]
	if not info or info.ended or typeof(position) ~= "Vector3" then
		return
	end
	table.insert(info.noises, { position = position, radius = radius, time = os.clock(), kind = kind })
	if #info.noises > 12 then
		table.remove(info.noises, 1)
	end
end

local function playerNoise(player, radius, kind)
	if player:GetAttribute("InMatch") ~= true then
		return nil
	end
	local root = getRoot(player)
	local map = mapOfPlayer(player)
	if root and map then
		addNoise(map, root.Position, radius, kind)
		return root.Position, map
	end
	return nil
end

-- Para otros scripts: ServerStorage.CreatureNoise:Fire(posición, radio, mapa)
noiseEvent.Event:Connect(function(position, radius, map)
	if typeof(position) ~= "Vector3" then
		return
	end
	radius = math.clamp(tonumber(radius) or 20, 1, 200)
	if typeof(map) == "Instance" and maps[map] then
		addNoise(map, position, radius, "custom")
		return
	end
	-- Sin mapa: va a la partida cuya criatura esté más cerca (las copias del mapa están muy separadas)
	local best, bestDistance = nil, 250
	for candidate, info in pairs(maps) do
		local c = info.creature
		if c and not info.ended then
			local distance = (c.root.Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = candidate, distance
			end
		end
	end
	if best then
		addNoise(best, position, radius, "custom")
	end
end)

---------------------------------------------------------------------------
-- Armarios
---------------------------------------------------------------------------
local function release(player, moveOut)
	local closet = hiddenIn[player]
	if not closet then
		return
	end
	hiddenIn[player] = nil
	closet.occupant = nil
	local character = player.Character
	local root = getRoot(player)
	if root then
		if moveOut and character then
			character:PivotTo(closet.exitCFrame)
		end
		root.Anchored = false
	end
	if player.Parent == Players then
		player:SetAttribute("Hidden", false)
	end
	local info = maps[closet.map]
	local c = info and info.creature
	if c then
		c.knownHidden[player] = nil
	end
	if moveOut then
		addNoise(closet.map, closet.promptPart.Position, NOISE.Closet, "closet")
	end
end

local function onClosetTriggered(closet, player)
	if hiddenIn[player] == closet then
		release(player, true)
		return
	end
	if hiddenIn[player] or doomed[player] or not isPlaying(player, closet.map) then
		return
	end
	if closet.occupant then
		notify(player, "Ya hay alguien escondido en este armario")
		return
	end
	local character = player.Character
	local root = getRoot(player)
	local humanoid = getHumanoid(player)
	if not character or not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	if (root.Position - closet.promptPart.Position).Magnitude > 10 then
		return -- el servidor comprueba la distancia
	end
	closet.occupant = player
	hiddenIn[player] = closet
	character:PivotTo(closet.hideCFrame)
	root.Anchored = true
	player:SetAttribute("Hidden", true) -- después de moverlo, para que el cliente ya lo vea dentro

	-- ¿Le ha visto meterse? Entonces sabe dónde está
	local info = maps[closet.map]
	local c = info and info.creature
	if c then
		local seenAt = c.lastVisible[player]
		if seenAt and os.clock() - seenAt <= AI.SeenHideWindow then
			c.knownHidden[player] = closet
		else
			c.knownHidden[player] = nil
		end
	end
	addNoise(closet.map, closet.promptPart.Position, NOISE.Closet, "closet")
end

-- base: CFrame en el suelo; la puerta mira hacia su LookVector (cara Front)
local function buildCloset(info, folder, base)
	local model = Instance.new("Model")
	model.Name = "Armario"
	local function panel(name, size, offset, color)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = base * offset
		part.Anchored = true
		part.Color = color
		part.Material = Enum.Material.WoodPlanks
		part.Parent = model
		return part
	end
	panel("Back", Vector3.new(4.6, 7, 0.3), CFrame.new(0, 3.5, 1.35), WOOD)
	panel("Left", Vector3.new(0.3, 7, 3), CFrame.new(-2.15, 3.5, 0), WOOD)
	panel("Right", Vector3.new(0.3, 7, 3), CFrame.new(2.15, 3.5, 0), WOOD)
	panel("Top", Vector3.new(4.6, 0.3, 3), CFrame.new(0, 7.15, 0), WOOD)
	-- Puerta de lamas: desde dentro se ve un poco entre ellas
	for i = 1, 4 do
		panel("Slat" .. i, Vector3.new(4, 1.45, 0.2), CFrame.new(0, 0.9 + (i - 1) * 1.65, -1.4), SLAT)
	end
	-- Tapa invisible: nadie puede subirse encima del armario
	local cap = panel("Cap", Vector3.new(4.6, 7, 3), CFrame.new(0, 10.8, 0), WOOD)
	cap.Transparency = 1
	cap.CanQuery = false
	cap.CanTouch = false
	cap.CastShadow = false

	local promptPart = Instance.new("Part")
	promptPart.Name = "PromptPoint"
	promptPart.Size = Vector3.new(1, 1, 1)
	promptPart.CFrame = base * CFrame.new(0, 3.5, -1.7)
	hideMarker(promptPart)
	promptPart.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ClosetPrompt" -- CreatureClient le cambia el texto a «Salir» a quien está dentro
	prompt.ActionText = "Esconderse"
	prompt.ObjectText = "Armario"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = HIDING.HoldDuration
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = false
	prompt.Parent = promptPart

	local closet = {
		map = info.map,
		model = model,
		prompt = prompt,
		promptPart = promptPart,
		occupant = nil,
		hideCFrame = base * CFrame.new(0, 3, 0.25),  -- dentro, mirando hacia la puerta
		exitCFrame = base * CFrame.new(0, 3, -3.2),  -- delante de la puerta
		front = (base * CFrame.new(0, 0, -3.4)).Position, -- en el suelo, donde se pone la criatura para abrirlo
	}
	prompt.Triggered:Connect(function(player)
		onClosetTriggered(closet, player)
	end)
	model.Parent = folder
	return closet
end

local function buildClosets(info)
	local map = info.map
	local folder = Instance.new("Folder")
	folder.Name = "Closets"
	folder.Parent = map

	local bases = {}
	local custom = map:FindFirstChild("HidingSpots")
	if custom then
		for _, part in ipairs(custom:GetChildren()) do
			if part:IsA("BasePart") then
				hideMarker(part)
				table.insert(bases, part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0))
			end
		end
	end
	if #bases == 0 then
		local pivot = map:GetPivot()
		for _, spot in ipairs(DEFAULT_CLOSETS) do
			local position = spot.position + Vector3.new(0, FLOOR_Y, 0)
			table.insert(bases, pivot * CFrame.lookAt(position, position + spot.facing))
		end
	end
	for _, base in ipairs(bases) do
		table.insert(info.closets, buildCloset(info, folder, base))
	end
end

---------------------------------------------------------------------------
-- La criatura (modelo)
---------------------------------------------------------------------------
local function buildCreature(position)
	local model = Instance.new("Model")
	model.Name = "Acechador"

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Transparency = 1
	root.CFrame = CFrame.new(position + Vector3.new(0, 4, 0))
	root.Parent = model
	model.PrimaryPart = root

	-- Piezas visibles soldadas al tronco (sin colisiones: solo choca el tronco)
	local function limb(name, size, offset, color, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = root.CFrame * offset
		part.Color = color
		part.Material = material
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
		return part
	end
	limb("Torso", Vector3.new(1.8, 3, 1), CFrame.new(0, 1.2, 0), CLOTH, Enum.Material.Fabric)
	limb("LeftLeg", Vector3.new(0.6, 3.6, 0.6), CFrame.new(-0.5, -2.3, 0), CLOTH, Enum.Material.Fabric)
	limb("RightLeg", Vector3.new(0.6, 3.6, 0.6), CFrame.new(0.5, -2.3, 0), CLOTH, Enum.Material.Fabric)
	limb("LeftArm", Vector3.new(0.45, 4.4, 0.45),
		CFrame.new(-1.2, 0.5, -0.1) * CFrame.Angles(math.rad(-8), 0, math.rad(-6)), SKIN, Enum.Material.SmoothPlastic)
	limb("RightArm", Vector3.new(0.45, 4.4, 0.45),
		CFrame.new(1.2, 0.5, -0.1) * CFrame.Angles(math.rad(-8), 0, math.rad(6)), SKIN, Enum.Material.SmoothPlastic)
	local headOffset = CFrame.new(0, 3.6, -0.25) * CFrame.Angles(math.rad(-12), 0, 0)
	local head = limb("Head", Vector3.new(1.3, 1.7, 1.3), headOffset, SKIN, Enum.Material.SmoothPlastic)
	local eyes = {}
	for _, side in ipairs({ -1, 1 }) do
		table.insert(eyes, limb("Eye", Vector3.new(0.28, 0.14, 0.1),
			headOffset * CFrame.new(side * 0.3, 0.15, -0.66), EYES, Enum.Material.Neon))
	end
	local glow = Instance.new("PointLight") -- un brillo frío: a veces se le ve venir
	glow.Color = EYES
	glow.Brightness = 0.5
	glow.Range = 8
	glow.Parent = head

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 3
	humanoid.WalkSpeed = CREATURE.PatrolSpeed
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.AutoJumpEnabled = false
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = 100000
	humanoid.Health = 100000
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	for _, stateType in ipairs({
		Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.Seated,
		Enum.HumanoidStateType.Climbing, Enum.HumanoidStateType.Jumping, Enum.HumanoidStateType.PlatformStanding,
		Enum.HumanoidStateType.Swimming,
	}) do
		humanoid:SetStateEnabled(stateType, false)
	end
	humanoid.Parent = model

	local footsteps = Instance.new("Sound")
	footsteps.Name = "Footsteps"
	footsteps.SoundId = CREATURE.FootstepsSoundId
	footsteps.Looped = true
	footsteps.Volume = 0.9
	footsteps.RollOffMinDistance = 8
	footsteps.RollOffMaxDistance = 70
	footsteps.Parent = root

	local alert = Instance.new("Sound")
	alert.Name = "Alert"
	alert.SoundId = CREATURE.AlertSoundId
	alert.Volume = 0.7
	alert.PlaybackSpeed = 0.45
	alert.RollOffMaxDistance = 90
	alert.Parent = root

	-- Gruñido grave (mismo audio, más lento): investigando, husmeando o a lo lejos
	local growl = Instance.new("Sound")
	growl.Name = "Growl"
	growl.SoundId = CREATURE.GrowlSoundId or CREATURE.AlertSoundId
	growl.Volume = 0.35
	growl.PlaybackSpeed = 0.3
	growl.RollOffMinDistance = 10
	growl.RollOffMaxDistance = 120
	growl.Parent = root

	return {
		model = model, humanoid = humanoid, root = root, head = head, eyes = eyes, glow = glow,
		footsteps = footsteps, alert = alert, growl = growl,
	}
end

local function patrolPoints(map)
	local points = {}
	local custom = map:FindFirstChild("PatrolPoints")
	if custom then
		for _, part in ipairs(custom:GetChildren()) do
			if part:IsA("BasePart") then
				hideMarker(part)
				table.insert(points, (part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)).Position)
			end
		end
	end
	if #points == 0 then
		local pivot = map:GetPivot()
		for _, offset in ipairs(DEFAULT_PATROL) do
			table.insert(points, (pivot * CFrame.new(offset + Vector3.new(0, FLOOR_Y, 0))).Position)
		end
	end
	return points
end

local function playerPositions(map)
	local positions = {}
	for _, player in ipairs(playersIn(map)) do
		local root = getRoot(player)
		if root then
			table.insert(positions, root.Position)
		end
	end
	return positions
end

local function nearestTo(point, positions)
	local nearest = math.huge
	for _, position in ipairs(positions) do
		nearest = math.min(nearest, (position - point).Magnitude)
	end
	return nearest
end

local function farthestFromPlayers(map, points)
	local positions = playerPositions(map) -- se leen una vez, no una por cada punto
	local best, bestScore = points[1], -1
	for _, point in ipairs(points) do
		local nearest = nearestTo(point, positions)
		if nearest > bestScore then
			best, bestScore = point, nearest
		end
	end
	return best
end

---------------------------------------------------------------------------
-- Movimiento (PathfindingService)
---------------------------------------------------------------------------
-- Presupuesto compartido: con muchas partidas a la vez, nunca se calculan más de
-- PathBudgetPerSecond caminos por segundo en todo el servidor.
local PATH_BUDGET = math.max(1, AI.PathBudgetPerSecond)
local pathTokens = PATH_BUDGET
local pathTokensAt = os.clock()

local function takePathToken()
	local now = os.clock()
	pathTokens = math.min(PATH_BUDGET, pathTokens + (now - pathTokensAt) * PATH_BUDGET)
	pathTokensAt = now
	if pathTokens >= 1 then
		pathTokens = pathTokens - 1
		return true
	end
	return false
end

local function stopMoving(c)
	c.waypoints = nil
	c.pathGoal = nil
	c.direct = false
	c.humanoid:MoveTo(c.root.Position)
end

local function advanceWaypoint(c)
	while c.waypoints do
		c.waypointIndex = c.waypointIndex + 1
		local waypoint = c.waypoints[c.waypointIndex]
		if not waypoint then
			c.waypoints = nil
			return
		end
		if flatDistance(waypoint.Position, c.root.Position) > 1.5 then
			c.humanoid:MoveTo(waypoint.Position)
			return
		end
	end
end

-- Calcula un camino hasta goal (como mucho cada repathEvery segundos si el destino no cambia).
-- Devuelve "same" (ya iba ahí), "ok", "fail" (sin camino: prueba en línea recta) o
-- "busy" (no queda presupuesto: lo vuelve a intentar enseguida).
local function goTo(c, goal, repathEvery)
	local now = os.clock()
	if c.pathGoal and flatDistance(c.pathGoal, goal) < 3 and now - c.pathTime < repathEvery then
		return "same"
	end
	if not takePathToken() then
		c.retryAt = now + 0.15
		return "busy"
	end
	c.pathGoal = goal
	c.pathTime = now
	local ok = pcall(function()
		c.path:ComputeAsync(c.root.Position, goal)
	end)
	if c.stopped then
		return "fail"
	end
	if ok and c.path.Status == Enum.PathStatus.Success then
		c.waypoints = c.path:GetWaypoints()
		c.waypointIndex = 1
		c.lastProgressPos = c.root.Position
		c.lastProgressTime = os.clock()
		c.desiredYaw = nil -- al andar, el Humanoid ya mira hacia donde va
		advanceWaypoint(c)
		return "ok"
	end
	c.waypoints = nil
	c.retryAt = os.clock() + 0.5 -- no lo vuelve a intentar enseguida
	c.humanoid:MoveTo(goal) -- sin camino: lo intenta en línea recta
	return "fail"
end

local function stepMovement(c)
	if c.waypoints then
		local waypoint = c.waypoints[c.waypointIndex]
		if waypoint and flatDistance(waypoint.Position, c.root.Position) < 2.5 then
			advanceWaypoint(c)
		end
	end
	local now = os.clock()
	if (c.root.Position - c.lastProgressPos).Magnitude > 1 then
		c.lastProgressPos = c.root.Position
		c.lastProgressTime = now
		c.stalls = 0
	elseif (c.waypoints or c.pathGoal or c.direct) and now - c.lastProgressTime > 2.5 then
		-- Tiene a dónde ir y no avanza: tira el camino para que se recalcule
		c.lastProgressTime = now
		c.stalls = c.stalls + 1
		c.waypoints = nil
		c.pathGoal = nil
		if c.direct then
			-- Algo que los rayos no vieron le corta el paso: un rato solo con caminos calculados
			c.direct = false
			c.noDirectUntil = now + 3
		end
	end
end

-- Si se atasca varias veces seguidas, reaparece en el punto de patrulla más lejano a los jugadores
local function unstick(c)
	local point = farthestFromPlayers(c.map, c.points)
	if point then
		c.model:PivotTo(CFrame.new(point + Vector3.new(0, 4, 0)))
	end
	c.stalls = 0
	c.waypoints = nil
	c.pathGoal = nil
	c.direct = false
	c.patrolGoal = nil
	c.spot = nil
	c.lookAroundUntil = nil
	c.lastProgressPos = c.root.Position
	c.lastProgressTime = os.clock()
end

-- El suelo que hay debajo de una posición (si salta o está subido a algo)
local function floorBelow(c, position)
	local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -15, 0), worldParams(c))
	if hit then
		return hit.Position
	end
	return position
end

-- Un sitio con suelo y libre de obstáculos cerca de position (o nil)
local function openSpot(c, position)
	local hit = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), worldParams(c))
	if not hit or hit.Normal.Y < 0.7 then
		return nil
	end
	if #workspace:GetPartBoundsInRadius(hit.Position + Vector3.new(0, 3, 0), 1.8, c.overlapParams) > 0 then
		return nil
	end
	return hit.Position
end

-- Un sitio libre al azar a como mucho radius studs de center (o nil)
local function randomOpenSpot(c, center, radius)
	for _ = 1, 5 do
		local spot = openSpot(c, center + Vector3.new(rng:NextNumber(-radius, radius), 0, rng:NextNumber(-radius, radius)))
		if spot then
			return spot
		end
	end
	return nil
end

-- El suelo justo debajo de una posición (o nil si no hay suelo cerca)
local function groundAt(c, position)
	local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0), worldParams(c))
	return hit and hit.Position
end

-- ¿Puede ir en línea recta hasta targetPosition? Cerca, en el mismo suelo y sin nada en medio
-- (rayos a la altura de los pies y del pecho, por el centro y por los dos lados del cuerpo).
local function directPathClear(c, targetPosition)
	if DIRECT_CHASE_RANGE <= 0 then
		return false
	end
	local from = groundAt(c, c.root.Position - Vector3.new(0, 3, 0))
	local to = groundAt(c, targetPosition - Vector3.new(0, 2, 0))
	if not from or not to or math.abs(from.Y - to.Y) > 1 then
		return false
	end
	local delta = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local distance = delta.Magnitude
	if distance > DIRECT_CHASE_RANGE then
		return false
	end
	if distance < 0.5 then
		return true
	end
	local side = delta.Unit:Cross(Vector3.yAxis) * AGENT.AgentRadius
	for _, height in ipairs({ 1.2, 4.5 }) do
		for _, offset in ipairs({ Vector3.zero, side, -side }) do
			if workspace:Raycast(from + Vector3.new(0, height, 0) + offset, delta, worldParams(c)) then
				return false
			end
		end
	end
	-- Sin huecos ni escalones a mitad de camino
	local middle = groundAt(c, (from + to) / 2 + Vector3.new(0, 2, 0))
	return middle ~= nil and math.abs(middle.Y - from.Y) <= 1
end

---------------------------------------------------------------------------
-- Gestos: girar la cabeza (todo el cuerpo), mirar alrededor, ojos, gruñir
---------------------------------------------------------------------------
local function currentYaw(c)
	return yawOf(c.root.CFrame.LookVector)
end

local function faceTowards(c, position)
	local direction = flat(position - c.root.Position)
	if direction.Magnitude > 0.1 then
		c.desiredYaw = yawOf(direction)
	end
end

local function lookAround(c, now)
	if now >= c.nextLook then
		c.nextLook = now + rng:NextNumber(0.5, 1.3)
		local turn = math.rad(rng:NextNumber(50, 140))
		if rng:NextNumber() < 0.5 then
			turn = -turn
		end
		c.desiredYaw = currentYaw(c) + turn
	end
end

-- Parada, gira poco a poco hacia desiredYaw (andando, ya lo orienta el Humanoid)
local function updateTurn(c)
	if not c.desiredYaw or flat(c.root.AssemblyLinearVelocity).Magnitude > 2 then
		return
	end
	local yaw = currentYaw(c)
	local diff = (c.desiredYaw - yaw + math.pi) % (2 * math.pi) - math.pi
	local step = TURN_SPEED * TICK
	if math.abs(diff) <= step then
		yaw = c.desiredYaw
		c.desiredYaw = nil
	else
		yaw = yaw + step * math.sign(diff)
	end
	c.root.CFrame = CFrame.new(c.root.Position) * CFrame.Angles(0, yaw, 0)
end

local function setEyes(c, bright)
	if c.eyesBright == bright then
		return
	end
	c.eyesBright = bright
	for _, eye in ipairs(c.eyes) do
		eye.Color = bright and EYES or EYES_DIM -- siguen siendo Neon (el susto los usa)
	end
	c.glow.Brightness = bright and 0.5 or 0
end

local function playGrowl(c, volume)
	local now = os.clock()
	if now - c.lastGrowl < 6 then
		return
	end
	c.lastGrowl = now
	c.growl.Volume = volume
	c.growl.PlaybackSpeed = rng:NextNumber(0.26, 0.36)
	c.growl:Play()
end

---------------------------------------------------------------------------
-- Sentidos
---------------------------------------------------------------------------
local function hasLineOfSight(c, player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return false
	end
	local origin = c.head.Position
	return workspace:Raycast(origin, head.Position - origin, worldParams(c)) == nil
end

-- ¿Le está apuntando este jugador con la linterna?
local function lightPointsAt(c, player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local attachment = head and head:FindFirstChild("FlashlightAttachment")
	local light = attachment and attachment:FindFirstChildOfClass("SpotLight")
	if not light or not light.Enabled then
		return false
	end
	local delta = c.head.Position - attachment.WorldPosition
	local distance = delta.Magnitude
	return distance > 0
		and distance <= light.Range
		and attachment.WorldCFrame.LookVector:Dot(delta.Unit) >= math.cos(math.rad(light.Angle / 2))
end

-- Actualiza lo que «sabe» de cada jugador (awareness de 0 a 1) y devuelve:
--   seen, seenDistance: el jugador confirmado (awareness 1 y percibido ahora) más cercano
--   currentDistance:    la distancia al objetivo actual, si sigue confirmado
--   suspect, suspectPos: el jugador más sospechoso (sin confirmar) y dónde lo notó
--   targetHeardPos:     dónde ha oído al objetivo actual, aunque no lo vea
-- Los rayos solo se lanzan a quien está a su alcance (y como mucho uno por jugador).
local function perceive(c, dt)
	local now = os.clock()
	local look = flat(c.root.CFrame.LookVector)
	look = look.Magnitude > 0 and look.Unit or Vector3.new(0, 0, -1)
	local cosView = math.cos(math.rad(CREATURE.FieldOfView / 2))
	local seen, seenDistance, currentDistance = nil, math.huge, nil
	local suspect, suspectPos, suspectLevel = nil, nil, AI.SuspiciousAt
	local targetHeardPos = nil

	for _, player in ipairs(playersIn(c.map)) do
		local root = getRoot(player)
		local humanoid = getHumanoid(player)
		local level = c.awareness[player] or 0
		local perceived, heard = false, false
		if not hiddenIn[player] and root and humanoid and humanoid.Health > 0 then
			local offset = root.Position - c.root.Position
			local distance = offset.Magnitude
			local lit = player:GetAttribute("FlashlightOn") == true
			local moving = flat(root.AssemblyLinearVelocity).Magnitude > 6
			local sightRange = lit and CREATURE.SightRangeLit or CREATURE.SightRange
			if player == c.target then
				sightRange = sightRange * 1.25 -- a quien persigue no lo suelta tan fácil
			end
			local los = nil
			local function sees()
				if los == nil then
					los = hasLineOfSight(c, player)
				end
				return los
			end

			if distance <= CREATURE.HearRange then
				level, perceived = 1, true -- tan cerca te oye respirar
			elseif distance > 0 and distance <= sightRange then
				local inView = look:Dot(flat(offset).Unit) >= cosView
				if lit and lightPointsAt(c, player) and sees() then
					level, perceived = 1, true -- le has apuntado a la cara
				elseif inView and sees() then
					local rate = math.clamp(1.5 - distance / sightRange, 0.35, 1.5) / AI.DetectTime
					if lit then
						rate = rate * 2
					end
					if moving then
						rate = rate * 1.3
					end
					if player == c.target then
						rate = rate * 3
					end
					level = math.min(1, level + rate * dt)
					perceived = true
				end
			end
			if not perceived and moving and distance <= AI.MoveHearRange then
				local range = AI.MoveHearRange
				if not sees() then
					range = range * AI.WallMuffle
				end
				if distance <= range then
					heard = true
					if level < 0.95 then
						level = math.min(0.95, level + AI.HearRate * dt) -- oír solo nunca confirma
					end
				end
			end
			if perceived and sees() then
				c.lastVisible[player] = now
			end
			if player == c.target and heard then
				targetHeardPos = root.Position
			end

			if perceived and level >= 1 then
				if player == c.target then
					currentDistance = distance
				end
				if distance < seenDistance then
					seen, seenDistance = player, distance
				end
			elseif (perceived or heard) and level >= suspectLevel then
				suspect, suspectPos, suspectLevel = player, root.Position, level
			end
		end
		if not perceived and not heard then
			local decay = AI.AwarenessDecay * dt
			if hiddenIn[player] then
				decay = decay * 2
			end
			level = math.max(0, level - decay)
		end
		c.awareness[player] = level
	end
	return seen, seenDistance, currentDistance, suspect, suspectPos, targetHeardPos
end

-- El ruido más claro que ha oído desde la última vez (o nil). Si hay una pared en medio,
-- lo oye peor.
local function pickNoise(c)
	local info = maps[c.map]
	if not info then
		return nil
	end
	local now = os.clock()
	local best, bestScore = nil, 0
	for i = #info.noises, 1, -1 do
		local noise = info.noises[i]
		if now - noise.time > AI.NoiseLifetime then
			table.remove(info.noises, i)
		elseif noise.time > c.noiseHandled then
			local distance = (noise.position - c.root.Position).Magnitude
			local score = noise.radius - distance
			if score > bestScore then
				best, bestScore = noise, score
			end
		end
	end
	if not best then
		return nil
	end
	c.noiseHandled = best.time
	local origin = c.head.Position
	local blocked = workspace:Raycast(origin, best.position + Vector3.new(0, 2, 0) - origin, worldParams(c))
	if blocked and (best.position - c.root.Position).Magnitude > best.radius * AI.WallMuffle then
		return nil
	end
	return best
end

---------------------------------------------------------------------------
-- Comportamiento
---------------------------------------------------------------------------
local function setTarget(c, player)
	if c.target and c.target ~= player and c.target.Parent == Players then
		c.target:SetAttribute("Chased", false)
	end
	c.target = player
	if player then
		player:SetAttribute("Chased", true)
	end
end

local function clearPath(c)
	c.pathGoal = nil
	c.waypoints = nil
	c.direct = false
end

local function startPatrol(c)
	setTarget(c, nil)
	c.state = "patrol"
	c.humanoid.WalkSpeed = CREATURE.PatrolSpeed
	c.patrolGoal = nil
	c.lookAroundUntil = nil
	c.quiet = false
	setEyes(c, true)
	clearPath(c)
end

local function startRetreat(c, duration)
	setTarget(c, nil)
	c.state = "retreat"
	c.retreatUntil = os.clock() + duration
	c.humanoid.WalkSpeed = CREATURE.PatrolSpeed
	c.patrolGoal = farthestFromPlayers(c.map, c.points)
	c.lookAroundUntil = nil
	c.quiet = false
	c.doubleBackAt = nil
	setEyes(c, true)
	clearPath(c)
end

-- reason: "player" (le pareció verte u oírte), "noise" o "doubleback" (vuelve a por ti)
local function startInvestigate(c, position, reason)
	local now = os.clock()
	local isNew = c.state ~= "investigate"
	setTarget(c, nil)
	c.state = "investigate"
	-- Cuanto más lejos, menos atina con el sitio exacto
	local distance = flatDistance(position, c.root.Position)
	local err = math.min(6, distance * 0.12)
	local guess = position + Vector3.new(rng:NextNumber(-err, err), 0, rng:NextNumber(-err, err))
	c.investigatePos = openSpot(c, guess) or floorBelow(c, position)
	c.investigateSetAt = now
	c.investigateUntil = now + 15
	c.lookAroundUntil = nil
	c.lastEncounter = now
	clearPath(c)
	if isNew then
		c.quiet = reason == "doubleback" or (reason == "player" and rng:NextNumber() < AI.StalkChance)
		setEyes(c, not c.quiet)
		c.humanoid.WalkSpeed = c.quiet and CREATURE.PatrolSpeed or CREATURE.SearchSpeed
		-- Primero se queda quieta un instante y gira la cabeza hacia ahí
		c.humanoid:MoveTo(c.root.Position)
		faceTowards(c, position)
		c.pauseUntil = now + rng:NextNumber(0.4, 1.1)
		if not c.quiet and rng:NextNumber() < 0.35 then
			playGrowl(c, 0.3)
		end
	end
end

local function startChase(c, player)
	local now = os.clock()
	local isNew = c.state ~= "chase"
	setTarget(c, player)
	c.state = "chase"
	c.pathGoal = nil
	c.quiet = false
	c.lookAroundUntil = nil
	c.doubleBackAt = nil
	c.desiredYaw = nil
	c.lastEncounter = now
	setEyes(c, true)
	if isNew then
		c.chaseStarted = now
		c.alert:Play()
	end
	if os.clock() - (lastWarned[player] or 0) > 10 then
		lastWarned[player] = os.clock()
		notify(player, "¡Te ha visto! Corre y escóndete en un armario")
	end
end

local function startSearch(c)
	local now = os.clock()
	c.chaseLength = c.state == "chase" and now - c.chaseStarted or 0
	setTarget(c, nil)
	c.state = "search"
	c.humanoid.WalkSpeed = CREATURE.SearchSpeed
	c.searchStarted = now
	c.searchUntil = now + CREATURE.SearchTime + 4 -- tiempo para llegar y husmear
	c.searchCenter = c.lastSeenPos or c.root.Position
	c.searchSpots = {}
	c.spot = nil
	c.lookAroundUntil = nil
	c.checkingCloset = nil
	c.quiet = false
	setEyes(c, true)
	clearPath(c)

	-- 1) Adonde cree que huiste (adelanta tu último movimiento)
	if c.lastSeenPos and c.lastSeenVel then
		local ahead = c.lastSeenVel * AI.SearchPredict
		if ahead.Magnitude > 20 then
			ahead = ahead.Unit * 20
		end
		local spot = openSpot(c, c.lastSeenPos + ahead) or openSpot(c, c.lastSeenPos + ahead / 2)
		table.insert(c.searchSpots, { pos = spot or floorBelow(c, c.lastSeenPos) })
	end
	-- 2) Los armarios de alrededor (no siempre los mira todos)
	local info = maps[c.map]
	if info then
		local nearby = {}
		for _, closet in ipairs(info.closets) do
			local distance = flatDistance(closet.front, c.searchCenter)
			if distance <= AI.ClosetCheckRadius then
				table.insert(nearby, { closet = closet, distance = distance })
			end
		end
		table.sort(nearby, function(a, b)
			return a.distance < b.distance
		end)
		for i = 1, math.min(2, #nearby) do
			if rng:NextNumber() < 0.7 then
				table.insert(c.searchSpots, { pos = nearby[i].closet.front, closet = nearby[i].closet })
			end
		end
	end
end

local function startClosetHunt(c, player, closet)
	setTarget(c, player) -- sigue siendo su objetivo: Chased sigue activo y el borde rojo también
	c.state = "closet"
	c.huntCloset = closet
	c.huntUntil = os.clock() + 10
	c.humanoid.WalkSpeed = math.max(CREATURE.SearchSpeed, CREATURE.ChaseSpeed - 4) -- se acerca sin prisa
	c.lookAroundUntil = nil
	clearPath(c)
end

local function catch(c, player)
	doomed[player] = true -- ya no puede esconderse: el susto es definitivo
	c.state = "cooldown"
	c.cooldownUntil = os.clock() + 3
	c.lastEncounter = os.clock()
	stopMoving(c)
	setTarget(c, nil)
	setEyes(c, true) -- el susto enseña la cara: con los ojos encendidos
	caughtEvent:FireClient(player, c.model)
	local character = player.Character
	task.delay(0.6, function() -- tiempo para el susto
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and player.Character == character and isPlaying(player, c.map) then
			local carried = player:GetAttribute("FusesCarried") or 0
			release(player, false)
			humanoid.Health = 0
			-- El aviso a los demás va después del de FuseServer, para que no lo tape
			task.delay(0.3, function()
				local text = CREATURE.DisplayName .. " ha atrapado a " .. player.DisplayName
				if carried == 1 then
					text = text .. " (ha soltado un fusible)"
				elseif carried > 1 then
					text = text .. " (ha soltado " .. carried .. " fusibles)"
				end
				for _, other in ipairs(playersIn(c.map)) do
					notify(other, text)
				end
			end)
		end
		doomed[player] = nil
	end)
end

-- Director: elige el siguiente punto de patrulla. Evita los visitados hace poco, prefiere
-- la zona donde notó a alguien y, si lleva mucho rato sin encuentros, se acerca a los jugadores.
local function nextPatrolPoint(c)
	local now = os.clock()
	local positions = playerPositions(c.map)
	local calm = now - c.lastEncounter > AI.CalmTime
	local options, total = {}, 0
	for index, point in ipairs(c.points) do
		if flatDistance(point, c.root.Position) > 12 then
			local weight = 1
			local visited = c.visited[index]
			if visited then
				weight = weight * math.clamp((now - visited) / 40, 0.1, 1)
			end
			if c.lastSeenPos and now - c.lastSeenTime < 90 and flatDistance(point, c.lastSeenPos) < 25 then
				weight = weight * 2
			end
			if calm and #positions > 0 and nearestTo(point, positions) < 35 then
				weight = weight * 5
			end
			total = total + weight
			table.insert(options, { index = index, weight = weight })
		end
	end
	if #options == 0 then
		local index = rng:NextInteger(1, #c.points)
		return c.points[index], index
	end
	local pick = rng:NextNumber() * total
	for _, option in ipairs(options) do
		pick = pick - option.weight
		if pick <= 0 then
			return c.points[option.index], option.index
		end
	end
	local last = options[#options]
	return c.points[last.index], last.index
end

local function endSearch(c)
	local now = os.clock()
	local others = #playersIn(c.map)
	if others > 0 and c.chaseLength > AI.LongChaseTime and rng:NextNumber() < 0.5 then
		startRetreat(c, rng:NextNumber(8, 14)) -- mucha tensión seguida: un respiro
	elseif rng:NextNumber() < AI.DoubleBackChance then
		startPatrol(c) -- finge que se va...
		c.doubleBackAt = now + rng:NextNumber(5, 9)
		c.doubleBackPos = c.searchCenter
	else
		startPatrol(c)
	end
end

-- Ha llegado a donde iba: true si ya está ahí (o tan cerca como el camino le deja)
local function arrived(c, position)
	local distance = flatDistance(position, c.root.Position)
	return distance < 3.5 or (distance < 8 and not c.waypoints and c.pathGoal ~= nil
		and os.clock() - c.pathTime > 1)
end

local function chaseStep(c, now, seen)
	local target = c.target
	local root = target and getRoot(target)
	if not root or not isPlaying(target, c.map) then
		startSearch(c)
		return
	end
	local closet = hiddenIn[target]
	if closet then
		if AI.CatchHiddenIfSeen and c.knownHidden[target] == closet then
			startClosetHunt(c, target, closet) -- te ha visto entrar
		else
			startSearch(c)
		end
		return
	end
	if now - c.lastSeenTime > CREATURE.LoseTime then
		startSearch(c)
		return
	end
	-- ¿Lo alcanza? Se decide antes de recalcular el camino, que puede tardar un momento
	local offset = root.Position - c.root.Position
	if seen == target and flatDistance(root.Position, c.root.Position) <= CREATURE.CatchDistance
		and math.abs(offset.Y) < 7 and hasLineOfSight(c, target) then
		catch(c, target)
		return
	end
	-- Arranca algo más lenta (grita y se lanza): da un instante para reaccionar
	local speed = CREATURE.ChaseSpeed
	if now - c.chaseStarted < AI.ChaseWindup then
		speed = speed - AI.WindupSlowdown
	end
	if c.humanoid.WalkSpeed ~= speed then
		c.humanoid.WalkSpeed = speed
	end
	if seen == target and now >= c.noDirectUntil and directPathClear(c, root.Position) then
		-- Te tiene a la vista y no hay nada en medio: va recto, sin calcular camino
		c.direct = true
		c.waypoints = nil
		c.pathGoal = nil
		c.humanoid:MoveTo(root.Position)
		return
	end
	c.direct = false
	local goal = c.lastSeenPos
	if seen ~= target and c.lastSeenVel then
		-- No te ve: va adonde calcula que has ido, no adonde te vio
		local ahead = c.lastSeenVel * math.min(now - c.lastSeenTime, AI.ChasePredict)
		goal = openSpot(c, c.lastSeenPos + ahead) or c.lastSeenPos
	end
	goal = floorBelow(c, goal)
	if goTo(c, goal, 0.4) == "busy" and not c.waypoints then
		c.humanoid:MoveTo(goal) -- sin presupuesto este instante: sigue hacia ahí
	end
end

local function closetStep(c, now)
	local closet = c.huntCloset
	if not closet or not c.target or closet.occupant ~= c.target then
		startSearch(c) -- ha salido (si lo ve, la vista lo vuelve a perseguir)
		return
	end
	if c.lookAroundUntil then
		-- Delante de la puerta: un instante de silencio... y la abre
		if now >= c.lookAroundUntil then
			catch(c, c.target)
		end
		return
	end
	if now >= c.huntUntil then
		startSearch(c)
		return
	end
	if arrived(c, closet.front) then
		stopMoving(c)
		faceTowards(c, closet.promptPart.Position)
		c.lookAroundUntil = now + 1
		playGrowl(c, 0.25)
		return
	end
	if not c.waypoints and now >= c.retryAt then
		goTo(c, closet.front, 99)
	end
end

local function investigateStep(c, now)
	if now < c.pauseUntil then
		return -- girando la cabeza hacia lo que oyó
	end
	if now >= c.investigateUntil then
		startPatrol(c)
		return
	end
	if c.lookAroundUntil then
		if now >= c.lookAroundUntil then
			startPatrol(c)
		else
			lookAround(c, now)
		end
		return
	end
	if arrived(c, c.investigatePos) then
		stopMoving(c)
		c.lookAroundUntil = now + rng:NextNumber(1.5, 3.5)
		return
	end
	if not c.waypoints and now >= c.retryAt then
		goTo(c, c.investigatePos, 99)
	end
end

local function searchStep(c, now)
	if now >= c.searchUntil then
		endSearch(c)
		return
	end
	if c.lookAroundUntil then
		if now < c.lookAroundUntil then
			if not c.checkingCloset then
				lookAround(c, now)
			end
			return
		end
		c.lookAroundUntil = nil
		local closet = c.checkingCloset
		c.checkingCloset = nil
		if closet and AI.CatchHiddenIfSeen and closet.occupant and c.knownHidden[closet.occupant] == closet then
			catch(c, closet.occupant)
			return
		end
	end
	if not c.spot then
		c.spot = table.remove(c.searchSpots, 1)
		if not c.spot then
			-- Husmea en círculos cada vez más amplios alrededor de donde te perdió
			local progress = math.clamp((now - c.searchStarted) / math.max(1, c.searchUntil - c.searchStarted), 0, 1)
			local spot = randomOpenSpot(c, c.searchCenter, 8 + 10 * progress)
			c.spot = { pos = spot or floorBelow(c, c.searchCenter) }
		end
		c.pathGoal = nil
	end
	if arrived(c, c.spot.pos) then
		stopMoving(c)
		if c.spot.closet then
			-- Se para delante del armario y husmea
			faceTowards(c, c.spot.closet.promptPart.Position)
			c.checkingCloset = c.spot.closet
			c.lookAroundUntil = now + rng:NextNumber(1.2, 2.4)
			playGrowl(c, 0.2)
		else
			c.lookAroundUntil = now + rng:NextNumber(0.8, 2)
		end
		c.spot = nil
		return
	end
	if not c.waypoints and now >= c.retryAt then
		if goTo(c, c.spot.pos, 99) == "fail" then
			c.spot = nil -- no llega: prueba otro sitio
		end
	end
end

local function retreatStep(c, now)
	if now >= c.retreatUntil then
		startPatrol(c)
		return
	end
	if c.lookAroundUntil then
		lookAround(c, now)
		return
	end
	if not c.patrolGoal or arrived(c, c.patrolGoal) then
		stopMoving(c)
		c.lookAroundUntil = c.retreatUntil
		return
	end
	if not c.waypoints and now >= c.retryAt then
		goTo(c, c.patrolGoal, 99)
	end
end

local function patrolStep(c, now)
	if c.doubleBackAt and now >= c.doubleBackAt then
		-- Ha fingido irse: vuelve en silencio a donde te perdió
		c.doubleBackAt = nil
		startInvestigate(c, c.doubleBackPos, "doubleback")
		return
	end
	if now < c.pauseUntil then
		lookAround(c, now) -- parada, escucha y mira a los lados
		return
	end
	if c.waypoints or now < c.retryAt then
		return
	end
	if c.patrolGoal and flatDistance(c.patrolGoal, c.root.Position) < 4 then
		c.patrolGoal = nil
		stopMoving(c)
		c.pauseUntil = now + rng:NextNumber(1, 3)
		c.nextLook = now + rng:NextNumber(0.2, 0.6)
		return
	end
	if not c.patrolGoal then
		local index
		c.patrolGoal, index = nextPatrolPoint(c)
		c.visited[index] = now
		-- Mucho rato sin encuentros y lejos de todos: a veces se la oye a lo lejos
		if now - c.lastEncounter > AI.CalmTime * 0.5 and nearestTo(c.root.Position, playerPositions(c.map)) > 40
			and rng:NextNumber() < 0.35 then
			playGrowl(c, 0.55)
		end
		-- Ritmo algo irregular: no siempre pasea igual de rápido
		c.humanoid.WalkSpeed = CREATURE.PatrolSpeed * rng:NextNumber(0.85, 1.15)
	end
	local result = goTo(c, c.patrolGoal, 99)
	if result == "fail" then
		c.patrolGoal = nil -- no hay camino: la próxima vez elige otro punto
	end
end

local function think(c, dt)
	local now = os.clock()
	if c.state == "cooldown" then
		if now >= c.cooldownUntil then
			if #playersIn(c.map) > 0 then
				startRetreat(c, AI.RetreatTime)
			else
				startPatrol(c)
			end
		end
		return
	end

	local seen, seenDistance, currentDistance, suspect, suspectPos, targetHeardPos = perceive(c, dt)
	-- Retirándose solo reacciona a quien se le pone delante
	if c.state == "retreat" and seen and seenDistance > 20 then
		seen = nil
	end
	-- Sigue al mismo jugador salvo que otro esté claramente más cerca (no salta de uno a otro)
	if (c.state == "chase" or c.state == "closet") and currentDistance and seen ~= c.target
		and seenDistance > currentDistance - 4 then
		seen = c.target
	end
	if seen then
		if c.state ~= "chase" or seen ~= c.target then
			startChase(c, seen)
		end
		local root = getRoot(seen)
		c.lastSeenPos = root.Position
		c.lastSeenVel = flat(root.AssemblyLinearVelocity)
		c.lastSeenTime = now
	elseif c.state == "chase" and targetHeardPos then
		c.lastSeenPos = targetHeardPos -- no te ve, pero te oye correr: sabe por dónde vas
	end

	if c.state == "chase" then
		chaseStep(c, now, seen)
	elseif c.state == "closet" then
		closetStep(c, now)
	else
		-- Algo le llama la atención: una figura o tus pasos (prioridad) o un ruido
		if suspect and c.state ~= "retreat" then
			if c.state ~= "investigate" or (now - c.investigateSetAt > 1
				and flatDistance(suspectPos, c.investigatePos) > 6) then
				startInvestigate(c, suspectPos, "player")
				return
			end
		elseif c.state ~= "retreat" then
			local noise = pickNoise(c)
			if noise and (c.state ~= "investigate" or now - c.investigateSetAt > 1) then
				startInvestigate(c, noise.position, "noise")
				return
			end
		end
		if c.state == "investigate" then
			investigateStep(c, now)
		elseif c.state == "search" then
			searchStep(c, now)
		elseif c.state == "retreat" then
			retreatStep(c, now)
		else
			patrolStep(c, now)
		end
	end
end

local function updateFootsteps(c)
	local moving = c.root.AssemblyLinearVelocity.Magnitude > 1.5
	if moving and not c.footsteps.IsPlaying then
		c.footsteps:Play()
	elseif not moving and c.footsteps.IsPlaying then
		c.footsteps:Stop()
	end
	if c.state == "chase" then
		c.footsteps.PlaybackSpeed = 0.95
	else
		c.footsteps.PlaybackSpeed = 0.6
	end
	c.footsteps.Volume = c.quiet and 0.3 or 0.9 -- acechando, casi no se la oye llegar
end

local function updateDistances(c)
	for _, player in ipairs(playersIn(c.map)) do
		local root = getRoot(player)
		local distance = 999
		if root then
			distance = math.floor((root.Position - c.root.Position).Magnitude + 0.5)
		end
		if player:GetAttribute("CreatureDistance") ~= distance then
			player:SetAttribute("CreatureDistance", distance)
		end
	end
end

local function runCreature(c)
	local nextDistances = 0
	local lastTick = os.clock()
	while not c.stopped and c.model.Parent ~= nil do
		local now = os.clock()
		local dt = math.min(now - lastTick, 0.5) -- si el servidor se atasca, no da saltos enormes
		lastTick = now
		local ok, err = pcall(function()
			refreshQueryParams(c)
			think(c, dt)
			if not c.stopped then
				stepMovement(c)
				if c.stalls >= 3 then
					unstick(c)
				end
				updateTurn(c)
				updateFootsteps(c)
				if os.clock() >= nextDistances then
					nextDistances = os.clock() + 0.25
					updateDistances(c)
				end
			end
		end)
		if not ok then
			warn("[CreatureServer] " .. tostring(err))
		end
		task.wait(TICK)
	end
	setTarget(c, nil)
	c.waypoints = nil
	c.path:Destroy() -- el camino no va dentro del mapa: se libera aquí
end

---------------------------------------------------------------------------
-- Partidas
---------------------------------------------------------------------------
local function spawnCreature(info)
	local map = info.map
	if info.ended or info.creature or map.Parent ~= matchesFolder or map:GetAttribute("State") ~= "running" then
		return
	end
	local points = patrolPoints(map)
	local spawnPosition
	local marker = map:FindFirstChild("CreatureSpawn")
	if marker and marker:IsA("BasePart") then
		hideMarker(marker)
		spawnPosition = (marker.CFrame * CFrame.new(0, -marker.Size.Y / 2, 0)).Position
	else
		spawnPosition = farthestFromPlayers(map, points)
	end

	local parts = buildCreature(spawnPosition)
	parts.model.Parent = map
	pcall(function()
		parts.root:SetNetworkOwner(nil) -- la mueve el servidor, no un jugador
	end)
	local rayParams, overlapParams = newQueryParams()
	local now = os.clock()

	local c = {
		map = map,
		model = parts.model,
		humanoid = parts.humanoid,
		root = parts.root,
		head = parts.head,
		eyes = parts.eyes,
		glow = parts.glow,
		footsteps = parts.footsteps,
		alert = parts.alert,
		growl = parts.growl,
		points = points,
		path = PathfindingService:CreatePath(AGENT),
		rayParams = rayParams,         -- los renueva refreshQueryParams en cada decisión
		overlapParams = overlapParams,
		state = "patrol",
		target = nil,
		-- Lo que sabe de cada jugador (tablas débiles: si alguien se va, se olvida solo)
		awareness = weakTable(),       -- [jugador] = 0..1
		lastVisible = weakTable(),     -- [jugador] = última vez que lo vio de verdad
		knownHidden = weakTable(),     -- [jugador] = armario donde lo vio meterse
		lastSeenPos = nil,
		lastSeenVel = nil,
		lastSeenTime = 0,
		chaseStarted = 0,
		chaseLength = 0,
		lastEncounter = now,           -- para el director: último momento de tensión
		noiseHandled = now,
		-- Movimiento
		waypoints = nil,
		waypointIndex = 0,
		pathGoal = nil,
		pathTime = 0,
		retryAt = 0,
		lastProgressPos = parts.root.Position,
		lastProgressTime = now,
		stalls = 0,
		direct = false,        -- true = persigue en línea recta, sin camino calculado
		noDirectUntil = 0,     -- hasta entonces no va recto (se atascó yendo recto)
		desiredYaw = nil,      -- hacia dónde gira cuando está parada
		nextLook = 0,
		-- Estados
		patrolGoal = nil,
		visited = {},          -- [índice de punto] = cuándo fue
		pauseUntil = 0,
		investigatePos = nil,
		investigateSetAt = 0,
		investigateUntil = 0,
		lookAroundUntil = nil,
		searchStarted = 0,
		searchUntil = 0,
		searchCenter = nil,
		searchSpots = {},
		spot = nil,
		checkingCloset = nil,
		huntCloset = nil,
		huntUntil = 0,
		retreatUntil = 0,
		doubleBackAt = nil,
		doubleBackPos = nil,
		cooldownUntil = 0,
		-- Presencia
		quiet = false,
		eyesBright = true,
		lastGrowl = 0,
		stopped = false,
	}
	info.creature = c
	for _, player in ipairs(playersIn(map)) do
		notify(player, "Algo se ha despertado en el edificio...")
	end
	task.spawn(runCreature, c)
end

local function endMap(info)
	if info.ended then
		return
	end
	info.ended = true
	if info.creature then
		info.creature.stopped = true
	end
	for _, closet in ipairs(info.closets) do
		if closet.occupant then
			release(closet.occupant, false)
		end
	end
	table.clear(info.noises)
end

local function setupMap(map)
	if maps[map] or not map:IsA("Model") then
		return
	end
	local info = {
		map = map, closets = {}, creature = nil, ended = false, scheduled = false,
		noises = {}, lastFusePos = nil,
	}
	maps[map] = info
	buildClosets(info)

	local function onState()
		local mapState = map:GetAttribute("State")
		if mapState == "running" and not info.scheduled and CREATURE.Enabled then
			info.scheduled = true
			task.delay(CREATURE.SpawnDelay, function()
				spawnCreature(info)
			end)
		elseif mapState == "ended" then
			endMap(info)
		end
	end
	map:GetAttributeChangedSignal("State"):Connect(onState)
	onState()

	-- Se abre la salida: el estruendo se oye en todo el edificio y va hacia allí
	map:GetAttributeChangedSignal("ExitOpen"):Connect(function()
		if map:GetAttribute("ExitOpen") == true and map:GetAttribute("State") == "running" and info.lastFusePos then
			addNoise(map, info.lastFusePos, NOISE.ExitOpen, "exit")
		end
	end)
end

matchesFolder.ChildAdded:Connect(setupMap)
for _, map in ipairs(matchesFolder:GetChildren()) do
	setupMap(map)
end

matchesFolder.ChildRemoved:Connect(function(map)
	local info = maps[map]
	if info then
		endMap(info)
		maps[map] = nil
	end
end)

---------------------------------------------------------------------------
-- Jugadores
---------------------------------------------------------------------------
local function onInMatchChanged(player)
	if player:GetAttribute("InMatch") ~= true then
		release(player, false) -- si estaba escondido, se suelta (MatchServer lo moverá)
		doomed[player] = nil
		player:SetAttribute("Chased", false)
		player:SetAttribute("CreatureDistance", 999)
	end
end

-- Lo que hace ruido, leído de los atributos que ya ponen otros scripts (sin tocarlos)
local function watchNoises(player)
	local lastFuses = player:GetAttribute("FusesCarried") or 0
	local lastBattery = player:GetAttribute("Battery") or 0

	player:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
		playerNoise(player, NOISE.Flashlight, "flashlight")
	end)
	player:GetAttributeChangedSignal("FusesCarried"):Connect(function()
		local fuses = player:GetAttribute("FusesCarried") or 0
		local before = lastFuses
		lastFuses = fuses
		local humanoid = getHumanoid(player)
		if not humanoid or humanoid.Health <= 0 then
			return -- al caer los suelta: eso no es ruido suyo
		end
		if fuses > before then
			playerNoise(player, NOISE.FusePickup, "fuse")
		elseif fuses < before then
			local position, map = playerNoise(player, NOISE.FusePlace, "fusebox")
			if position and maps[map] then
				maps[map].lastFusePos = position -- por si con esto se abre la salida
			end
		end
	end)
	player:GetAttributeChangedSignal("Battery"):Connect(function()
		local battery = player:GetAttribute("Battery") or 0
		local before = lastBattery
		lastBattery = battery
		if battery - before >= 5 then -- gastarla baja de uno en uno; una pila sube de golpe
			playerNoise(player, NOISE.Battery, "battery")
		end
	end)
end

local function onPlayerAdded(player)
	player:SetAttribute("Hidden", false)
	player:SetAttribute("Chased", false)
	player:SetAttribute("CreatureDistance", 999)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		onInMatchChanged(player)
	end)
	watchNoises(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	release(player, false)
	doomed[player] = nil
	lastWarned[player] = nil
end)

---------------------------------------------------------------------------
-- Avisos de montaje (salen en Output, en la ventana del servidor)
---------------------------------------------------------------------------
local playerScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
if not (playerScripts and playerScripts:FindFirstChild("CreatureClient")) then
	warn("[CreatureServer] Falta StarterPlayerScripts > CreatureClient (LocalScript): no habrá efectos ni susto.")
end
