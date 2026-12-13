--[[
	CreatureServer  ·  Script  ·  ServerScriptService  ·  Fase 4
	El Acechador (nombre provisional): en cada partida despierta al rato y patrulla el
	edificio. Si te ve o te oye, te persigue; si te alcanza, te atrapa. Para librarte,
	rompe su línea de visión o escóndete en un armario.
	  · Con la linterna encendida te ve de lejos (y al momento si le apuntas con ella);
	    a oscuras, solo de cerca. Si estás muy cerca te oye, salvo dentro de un armario.
	  · Armarios: mantén E para esconderte y otra vez para salir.
	  · Sitios propios (opcional), dentro del mapa:
	      - carpeta PatrolPoints: Parts por las que pasea;
	      - Part CreatureSpawn: donde despierta;
	      - carpeta HidingSpots: cada Part es un armario, que se apoya en su cara de
	        abajo y abre hacia su cara Front.
	    Al empezar la partida se vuelven invisibles. Si no existen, se usan sitios del
	    edificio de prueba.
	Contrato con los demás scripts:
	  · Atributos del jugador: CreatureDistance (studs hasta la criatura), Chased (te
	    persigue) y Hidden (escondido). Los usan CreatureClient y FuseServer.
	  · Para atrapar se pone Humanoid.Health = 0: MatchServer saca al jugador de la
	    partida y FuseServer suelta sus fusibles.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
if (Config.Version or 1) < 4 or not Config.Creature or not Config.Hiding then
	error("[CreatureServer] GameConfig es de una fase anterior: reemplaza todo su contenido por el de la fase 4.")
end
local CREATURE = Config.Creature
local HIDING = Config.Hiding

local FLOOR_Y = 1   -- el suelo del edificio de prueba acaba en y = 1
local TICK = 0.1    -- segundos entre decisiones de la criatura
-- AgentCanJump = true: no salta, pero flota a 3 studs del suelo y pasa por encima de escalones bajos
local AGENT = { AgentRadius = 2, AgentHeight = 7, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4 }
-- Persiguiendo, si te tiene cerca y a la vista va recto sin calcular camino (0 = siempre lo calcula)
local DIRECT_CHASE_RANGE = CREATURE.DirectChaseRange or 24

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
-- Cada criatura reutiliza sus parámetros y la lista se renueva una vez por decisión
-- (antes se creaban unos nuevos en cada rayo, varias veces cada 0,1 s).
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
local maps = {}        -- [mapa] = { map, closets, creature, ended, scheduled }
local hiddenIn = {}    -- [jugador] = armario donde está escondido
local doomed = {}      -- [jugador] = true si ya lo ha atrapado (no puede esconderse antes de caer)
local lastWarned = {}  -- [jugador] = último aviso de «te ha visto»
local rng = Random.new()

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
-- La criatura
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
	for _, side in ipairs({ -1, 1 }) do
		limb("Eye", Vector3.new(0.28, 0.14, 0.1), headOffset * CFrame.new(side * 0.3, 0.15, -0.66), EYES, Enum.Material.Neon)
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

	return model, humanoid, root, head, footsteps, alert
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

local function farthestFromPlayers(map, points)
	-- Las posiciones de los jugadores se leen una vez, no una por cada punto
	local positions = {}
	for _, player in ipairs(playersIn(map)) do
		local root = getRoot(player)
		if root then
			table.insert(positions, root.Position)
		end
	end
	local best, bestScore = points[1], -1
	for _, point in ipairs(points) do
		local nearest = math.huge
		for _, position in ipairs(positions) do
			nearest = math.min(nearest, (position - point).Magnitude)
		end
		if nearest > bestScore then
			best, bestScore = point, nearest
		end
	end
	return best
end

---------------------------------------------------------------------------
-- Movimiento (PathfindingService)
---------------------------------------------------------------------------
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

-- Calcula un camino hasta goal (como mucho cada repathEvery segundos si el destino no cambia)
local function goTo(c, goal, repathEvery)
	local now = os.clock()
	if c.pathGoal and flatDistance(c.pathGoal, goal) < 3 and now - c.pathTime < repathEvery then
		return
	end
	c.pathGoal = goal
	c.pathTime = now
	local ok = pcall(function()
		c.path:ComputeAsync(c.root.Position, goal)
	end)
	if c.stopped then
		return
	end
	if ok and c.path.Status == Enum.PathStatus.Success then
		c.waypoints = c.path:GetWaypoints()
		c.waypointIndex = 1
		c.lastProgressPos = c.root.Position
		c.lastProgressTime = os.clock()
		advanceWaypoint(c)
	else
		c.waypoints = nil
		c.retryAt = os.clock() + 0.5 -- no lo vuelve a intentar enseguida
		c.humanoid:MoveTo(goal) -- sin camino: lo intenta en línea recta
	end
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

-- El suelo justo debajo de una posición (o nil si no hay suelo cerca)
local function groundAt(c, position)
	local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0), worldParams(c))
	return hit and hit.Position
end

-- ¿Puede ir en línea recta hasta targetPosition? Cerca, en el mismo suelo y sin nada en medio
-- (rayos a la altura de los pies y del pecho, por el centro y por los dos lados del cuerpo).
-- Si es así no hace falta calcular un camino: es lo que más gasta durante una persecución.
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

-- Devuelve el jugador detectado más cercano, su distancia y la del objetivo actual (si sigue detectado)
local function senseTarget(c)
	local best, bestDistance, currentDistance = nil, math.huge, nil
	local look = c.root.CFrame.LookVector
	local cosView = math.cos(math.rad(CREATURE.FieldOfView / 2))
	for _, player in ipairs(playersIn(c.map)) do
		local root = getRoot(player)
		local humanoid = getHumanoid(player)
		if not hiddenIn[player] and root and humanoid and humanoid.Health > 0 then
			local offset = root.Position - c.root.Position
			local distance = offset.Magnitude
			local detected = distance <= CREATURE.HearRange
			if not detected and distance > 0 then
				local lit = player:GetAttribute("FlashlightOn") == true
				local range = lit and CREATURE.SightRangeLit or CREATURE.SightRange
				if distance <= range then
					local inView = look:Dot(offset.Unit) >= cosView
					if (inView or (lit and lightPointsAt(c, player))) and hasLineOfSight(c, player) then
						detected = true
					end
				end
			end
			if detected then
				if player == c.target then
					currentDistance = distance
				end
				if distance < bestDistance then
					best, bestDistance = player, distance
				end
			end
		end
	end
	return best, bestDistance, currentDistance
end

---------------------------------------------------------------------------
-- Comportamiento: patrullar, perseguir, buscar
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

local function startPatrol(c)
	setTarget(c, nil)
	c.state = "patrol"
	c.humanoid.WalkSpeed = CREATURE.PatrolSpeed
	c.patrolGoal = nil
	c.pathGoal = nil
	c.waypoints = nil
	c.direct = false
end

local function startChase(c, player)
	local isNew = c.state ~= "chase"
	setTarget(c, player)
	c.state = "chase"
	c.humanoid.WalkSpeed = CREATURE.ChaseSpeed
	c.pathGoal = nil
	if isNew then
		c.alert:Play()
	end
	if os.clock() - (lastWarned[player] or 0) > 10 then
		lastWarned[player] = os.clock()
		notify(player, "¡Te ha visto! Corre y escóndete en un armario")
	end
end

local function startSearch(c)
	setTarget(c, nil)
	c.state = "search"
	c.humanoid.WalkSpeed = CREATURE.SearchSpeed
	c.searchUntil = os.clock() + CREATURE.SearchTime + 4 -- tiempo para llegar y husmear
	c.pathGoal = nil
	c.waypoints = nil
	c.direct = false
	if c.lastSeenPos then
		goTo(c, floorBelow(c, c.lastSeenPos), 99)
	end
end

local function catch(c, player)
	doomed[player] = true -- ya no puede esconderse: el susto es definitivo
	c.state = "cooldown"
	c.cooldownUntil = os.clock() + 3
	stopMoving(c)
	setTarget(c, nil)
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

local function nextPatrolPoint(c)
	local options = {}
	for _, point in ipairs(c.points) do
		if flatDistance(point, c.root.Position) > 12 then
			table.insert(options, point)
		end
	end
	if #options == 0 then
		options = c.points
	end
	return options[rng:NextInteger(1, #options)]
end

local function think(c)
	local now = os.clock()
	if c.state == "cooldown" then
		if now >= c.cooldownUntil then
			startPatrol(c)
		end
		return
	end

	local seen, seenDistance, currentDistance = senseTarget(c)
	-- Sigue al mismo jugador salvo que otro esté claramente más cerca (no salta de uno a otro)
	if c.state == "chase" and currentDistance and seen ~= c.target and seenDistance > currentDistance - 4 then
		seen = c.target
	end
	if seen then
		if c.state ~= "chase" or seen ~= c.target then
			startChase(c, seen)
		end
		c.lastSeenPos = getRoot(seen).Position
		c.lastSeenTime = now
	end

	if c.state == "chase" then
		local target = c.target
		local root = target and getRoot(target)
		if not root or not isPlaying(target, c.map) or hiddenIn[target] or now - c.lastSeenTime > CREATURE.LoseTime then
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
		if seen == target and now >= c.noDirectUntil and directPathClear(c, root.Position) then
			-- Te tiene a la vista y no hay nada en medio: va recto, sin calcular camino
			c.direct = true
			c.waypoints = nil
			c.pathGoal = nil
			c.humanoid:MoveTo(root.Position)
		else
			c.direct = false
			goTo(c, floorBelow(c, c.lastSeenPos), 0.4)
		end
	elseif c.state == "search" then
		if now >= c.searchUntil then
			startPatrol(c)
		elseif not c.waypoints and now >= c.retryAt then
			-- Ha llegado: husmea por los alrededores de donde te perdió (solo sitios con suelo libre)
			local center = c.lastSeenPos or c.root.Position
			local spot = nil
			for _ = 1, 5 do
				spot = openSpot(c, center + Vector3.new(rng:NextNumber(-8, 8), 0, rng:NextNumber(-8, 8)))
				if spot then
					break
				end
			end
			c.pathGoal = nil
			goTo(c, spot or floorBelow(c, center), 99)
		end
	else -- patrulla
		if now < c.pauseUntil or c.waypoints or now < c.retryAt then
			return
		end
		if c.patrolGoal and flatDistance(c.patrolGoal, c.root.Position) < 4 then
			c.patrolGoal = nil
			stopMoving(c)
			c.pauseUntil = now + rng:NextNumber(1, 2.5) -- se para a escuchar
			return
		end
		if not c.patrolGoal then
			c.patrolGoal = nextPatrolPoint(c)
		end
		c.pathGoal = nil
		goTo(c, c.patrolGoal, 99)
		if not c.waypoints then
			c.patrolGoal = nil -- no hay camino: la próxima vez elige otro punto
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
	while not c.stopped and c.model.Parent ~= nil do
		local ok, err = pcall(function()
			refreshQueryParams(c)
			think(c)
			if not c.stopped then
				stepMovement(c)
				if c.stalls >= 3 then
					unstick(c)
				end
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

	local model, humanoid, root, head, footsteps, alert = buildCreature(spawnPosition)
	model.Parent = map
	pcall(function()
		root:SetNetworkOwner(nil) -- la mueve el servidor, no un jugador
	end)
	local rayParams, overlapParams = newQueryParams()

	local c = {
		map = map,
		model = model,
		humanoid = humanoid,
		root = root,
		head = head,
		footsteps = footsteps,
		alert = alert,
		points = points,
		path = PathfindingService:CreatePath(AGENT),
		rayParams = rayParams,         -- los renueva refreshQueryParams en cada decisión
		overlapParams = overlapParams,
		state = "patrol",
		target = nil,
		lastSeenPos = nil,
		lastSeenTime = 0,
		waypoints = nil,
		waypointIndex = 0,
		pathGoal = nil,
		pathTime = 0,
		patrolGoal = nil,
		pauseUntil = 0,
		searchUntil = 0,
		cooldownUntil = 0,
		retryAt = 0,
		lastProgressPos = root.Position,
		lastProgressTime = os.clock(),
		stalls = 0,
		direct = false,        -- true = persigue en línea recta, sin camino calculado
		noDirectUntil = 0,     -- hasta entonces no va recto (se atascó yendo recto)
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
end

local function setupMap(map)
	if maps[map] or not map:IsA("Model") then
		return
	end
	local info = { map = map, closets = {}, creature = nil, ended = false, scheduled = false }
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

local function onPlayerAdded(player)
	player:SetAttribute("Hidden", false)
	player:SetAttribute("Chased", false)
	player:SetAttribute("CreatureDistance", 999)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		onInMatchChanged(player)
	end)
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
