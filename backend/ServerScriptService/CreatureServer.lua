--[[
	CreatureServer  ·  Script  ·  ServerScriptService  ·  Phase 6 (creature AI)
	The Stalker («El Acechador», placeholder name): in every match it wakes up after a
	while and roams the building. It no longer reacts instantly: first it gets suspicious,
	then it investigates and, once it confirms you, it chases you. If it loses you, it
	searches for you.

	How it thinks (states):
	  · patrol       walks between points and picks where to go with a «director» (below).
	                 It stops, looks around and listens.
	  · investigate  something caught its attention: a noise or a glimpsed figure. It turns
	                 its head that way and goes to look (the farther away, the less accurate).
	                 Sometimes it goes silently, with its eyes dimmed: stalking.
	  · chase        it has confirmed you: it screams, starts a bit slower and then runs. If
	                 you leave its sight, it heads to where it predicts you went.
	  · search       it has lost you: it goes where it thinks you fled, checks nearby closets
	                 and sniffs around in widening circles. Sometimes it leaves... and comes back.
	  · closet       it saw you get into a closet: it goes to open it.
	  · retreat      after catching someone or after a long chase it backs off for a while
	                 (a breather before the next one).
	  · cooldown     the jumpscare moment.

	Senses:
	  · Sight: inside its field of view with nothing in between it «notices» you little by
	    little (faster up close, with the flashlight on or if you move). If you point the
	    flashlight at it, it sees you instantly.
	  · Hearing: closer than HearRange it always hears you (except inside a closet). If you
	    walk, it hears you from farther away (MoveHearRange, less through walls); standing
	    still, it doesn't.
	  · Without battery (GameConfig.Creature.NoBattery): when your battery runs out it screams
	    at you, comes to where you are, sees you from farther away and chases you faster until
	    you find a battery.
	  · Noises: toggling the flashlight, picking up batteries or fuses, placing fuses,
	    entering or leaving a closet and the exit opening all make noise. Other scripts can
	    make noise with the BindableEvent ServerStorage > CreatureNoise:
	        CreatureNoise:Fire(position, radius, map)   -- map is optional
	Director: if a long time passes without encounters, it moves toward the players' area
	and is sometimes heard in the distance; right after a lot of tension, it backs off.

	Closets: hold E to hide and again to get out. If it sees you get in, it pulls you out.
	Custom spots (optional), inside the map:
	  - PatrolPoints folder: Parts it walks between;
	  - CreatureSpawn Part: where it wakes up;
	  - HidingSpots folder: each Part is a closet, resting on its bottom face and opening
	    toward its Front face.
	They become invisible when the match starts. If they don't exist, spots of the test
	building are used.

	Settings: GameConfig.Creature (the usual ones) and, optionally, GameConfig.Creature.AI
	(see the defaults in AI_DEFAULTS, below). Without that block it works the same.

	Contract with the other scripts (unchanged):
	  · Player attributes: CreatureDistance (studs to the creature), Chased (it is chasing
	    you) and Hidden (hidden). Used by CreatureClient and FuseServer.
	  · Player attribute Hunted: it is after you because you have no battery (CreatureClient
	    shows the scream).
	  · On catch: CreatureRemotes.CreatureCaught:FireClient(player, creatureModel)
	    (the jumpscare uses its «Head» and its Neon eyes) and, 0.6 s later,
	    Humanoid.Health = 0: MatchServer removes the player from the match and FuseServer
	    drops their fuses.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
if (Config.Version or 1) < 4 or not Config.Creature or not Config.Hiding then
	error("[CreatureServer] GameConfig es de una fase anterior: reemplaza todo su contenido por el de la fase 4.")
end
local CREATURE = Config.Creature
local HIDING = Config.Hiding
-- Its body (shared with the clients, which are the ones that move its limbs)
local CreatureModel = require(ReplicatedStorage:WaitForChild("CreatureModel"))

-- AI settings. They can be changed in GameConfig.Creature.AI = { Key = value, ... }
local AI_DEFAULTS = {
	DetectTime = 0.6,          -- seconds seeing you up close until it confirms you (from far away, up to ~3x longer)
	AwarenessDecay = 0.3,      -- how much it forgets per second once it stops perceiving you
	SuspiciousAt = 0.35,       -- from this level on (0 to 1) it goes to investigate
	MoveHearRange = 18,        -- it hears you walking from here (standing still makes no noise)
	WallMuffle = 0.6,          -- through walls it hears at this fraction of the distance
	HearRate = 0.9,            -- suspicion gained per second hearing you walk (hearing alone never confirms)
	ChaseWindup = 1.2,         -- seconds at the start of a chase during which it is somewhat slower
	WindupSlowdown = 3,        -- how much slower during that start
	ChasePredict = 1,          -- chasing without seeing you: seconds of your movement it predicts ahead
	SearchPredict = 2,         -- after losing you: seconds of your escape it predicts ahead
	StalkChance = 0.5,         -- chance of investigating silently, with its eyes dimmed
	CatchHiddenIfSeen = true,  -- if it sees you get into a closet, it pulls you out of it
	SeenHideWindow = 1,        -- «it saw you get in» = it saw you less than this long before you hid
	ClosetCheckRadius = 22,    -- while searching, it checks closets within this distance of where it lost you
	DoubleBackChance = 0.35,   -- when the search ends: chance of pretending to leave and coming back
	CalmTime = 45,             -- seconds without encounters until it moves toward the players
	RetreatTime = 10,          -- seconds it backs off after catching someone
	LongChaseTime = 20,        -- a chase longer than this may end in a retreat
	NoiseLifetime = 4,         -- seconds a noise stays «in the air»
	PathBudgetPerSecond = 10,  -- paths computed per second across ALL creatures on the server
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

-- Without battery it is after you (GameConfig.Creature.NoBattery)
local NO_BATTERY = type(CREATURE.NoBattery) == "table" and CREATURE.NoBattery or { Enabled = false }

local FLOOR_Y = 1   -- the test building floor ends at y = 1
local TICK = 0.1    -- seconds between creature decisions
local TURN_SPEED = math.rad(260) -- degrees per second when turning in place
-- AgentCanJump = true: it doesn't jump, but it hovers 3 studs above the floor and steps over low ledges
local AGENT = { AgentRadius = 2, AgentHeight = 7, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4 }
-- While chasing, if it has you close and in sight it goes straight without computing a path (0 = always computes it)
local DIRECT_CHASE_RANGE = CREATURE.DirectChaseRange or 24

-- Noises (radius in studs)
local NOISE = {
	Flashlight = 12,   -- flashlight click
	Battery = 20,      -- picking up a battery
	FusePickup = 28,   -- picking up a fuse
	FusePlace = 50,    -- placing fuses in the box
	Closet = 14,       -- closet door
	ExitOpen = 160,    -- the exit opens: heard across the whole building
}

-- Test building spots (relative to the map origin), in case the map doesn't bring its own
local DEFAULT_PATROL = {
	Vector3.new(0, 0, 20), Vector3.new(20, 0, 22), Vector3.new(-20, 0, 16),                           -- starting area
	Vector3.new(-14, 0, 3), Vector3.new(-22, 0, -14), Vector3.new(-20, 0, -24), Vector3.new(-5, 0, -12), -- west room
	Vector3.new(8, 0, -15), Vector3.new(22, 0, -10), Vector3.new(20, 0, -22), Vector3.new(8, 0, 2),     -- east room
}
local DEFAULT_CLOSETS = {
	{ position = Vector3.new(-26.9, 0, 0), facing = Vector3.new(1, 0, 0) },   -- west room, west wall
	{ position = Vector3.new(-14, 0, -26.9), facing = Vector3.new(0, 0, 1) }, -- west room, north wall
	{ position = Vector3.new(26.9, 0, -20), facing = Vector3.new(-1, 0, 0) }, -- east room, east wall
	{ position = Vector3.new(26.9, 0, 16), facing = Vector3.new(-1, 0, 0) },  -- south room (the starting one), east wall
}

local WOOD = Color3.fromRGB(78, 54, 40)
local SLAT = Color3.fromRGB(96, 68, 50)
local EYES = CreatureModel.EYES
local EYES_DIM = Color3.fromRGB(14, 26, 32) -- stalking: its eyes can barely be seen

---------------------------------------------------------------------------
-- Shared channels and matches folder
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
local noiseEvent = getOrCreate(ServerStorage, "BindableEvent", "CreatureNoise") -- server only
local matchesFolder = getOrCreate(workspace, "Folder", "Matches")

local function notify(player, text)
	if player.Parent == Players then
		notifyRemote:FireClient(player, text)
	end
end

---------------------------------------------------------------------------
-- Utilities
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

-- Its battery ran out and it is in the match
local function outOfBattery(player)
	return NO_BATTERY.Enabled ~= false and player:GetAttribute("InMatch") == true
		and (player:GetAttribute("Battery") or 1) <= 0
end

local function flatDistance(a, b)
	local delta = a - b
	return Vector3.new(delta.X, 0, delta.Z).Magnitude
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

-- Angle (on the plane) a direction faces, for CFrame.Angles(0, angle, 0)
local function yawOf(direction)
	return math.atan2(-direction.X, -direction.Z)
end

-- Hand-placed markers: invisible and without collisions
local function hideMarker(part)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

-- What the creature's rays ignore: itself and the characters.
-- Each creature reuses its params and the list is refreshed once per decision.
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
-- State
---------------------------------------------------------------------------
local maps = {}        -- [map] = { map, closets, creature, ended, scheduled, noises, lastFusePos }
local hiddenIn = {}    -- [player] = closet where they are hiding
local doomed = {}      -- [player] = true if it already caught them (they can't hide before going down)
local lastWarned = {}  -- [player] = last «it has seen you» warning
local rng = Random.new()

local function weakTable()
	return setmetatable({}, { __mode = "k" })
end

---------------------------------------------------------------------------
-- Noises: they are logged in their match and the creature handles them on its next decision
-- (no ray is cast here: logging a noise costs almost nothing).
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

-- For other scripts: ServerStorage.CreatureNoise:Fire(position, radius, map)
noiseEvent.Event:Connect(function(position, radius, map)
	if typeof(position) ~= "Vector3" then
		return
	end
	radius = math.clamp(tonumber(radius) or 20, 1, 200)
	if typeof(map) == "Instance" and maps[map] then
		addNoise(map, position, radius, "custom")
		return
	end
	-- Without a map: it goes to the match whose creature is closest (map copies are far apart)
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
-- Closets
---------------------------------------------------------------------------
-- The door swings on the clients (CreatureClient): here it is only announced
local function swingDoor(closet)
	closet.model:SetAttribute("Swing", (closet.model:GetAttribute("Swing") or 0) + 1)
end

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
		swingDoor(closet)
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
		return -- the server checks the distance
	end
	closet.occupant = player
	hiddenIn[player] = closet
	swingDoor(closet)
	character:PivotTo(closet.hideCFrame)
	root.Anchored = true
	player:SetAttribute("Hidden", true) -- after moving them, so the client already sees them inside

	-- Did it see them get in? Then it knows where they are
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

-- base: CFrame on the floor; the door faces its LookVector (Front face)
local function buildCloset(info, folder, base)
	local model = Instance.new("Model")
	model.Name = "Armario"
	CollectionService:AddTag(model, "Closet")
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
	-- Slatted door: from inside you can see a little between the slats
	for i = 1, 4 do
		panel("Slat" .. i, Vector3.new(4, 1.45, 0.2), CFrame.new(0, 0.9 + (i - 1) * 1.65, -1.4), SLAT)
	end
	-- Invisible cap: nobody can climb on top of the closet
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
	prompt.Name = "ClosetPrompt" -- CreatureClient changes the text to «Salir» (Get out) for whoever is inside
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
		hideCFrame = base * CFrame.new(0, 3, 0.25),  -- inside, facing the door
		exitCFrame = base * CFrame.new(0, 3, -3.2),  -- in front of the door
		front = (base * CFrame.new(0, 0, -3.4)).Position, -- on the floor, where the creature stands to open it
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
-- The creature (model)
---------------------------------------------------------------------------
local function buildCreature(position)
	local body = CreatureModel.build(CFrame.new(position + Vector3.new(0, 4, 0)))
	local model, root, head, eyes, glow = body.model, body.root, body.head, body.eyes, body.glow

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
	alert.Volume = 2
	alert.PlaybackSpeed = CREATURE.AlertSpeed or 0.85
	alert.RollOffMinDistance = 14
	alert.RollOffMaxDistance = 140
	alert.Parent = root

	-- Low growl: investigating, sniffing or far away
	local growl = Instance.new("Sound")
	growl.Name = "Growl"
	growl.SoundId = CREATURE.GrowlSoundId or CREATURE.AlertSoundId
	growl.Volume = 0.35
	growl.PlaybackSpeed = 0.8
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
		local mazeOpen = map:GetAttribute("MazeOpen") == true
		for _, part in ipairs(custom:GetChildren()) do
			if part:IsA("BasePart") then
				hideMarker(part)
				-- The maze points don't count while its gate is closed: it couldn't get there
				if mazeOpen or part:GetAttribute("Maze") ~= true then
					table.insert(points, (part.CFrame * CFrame.new(0, -part.Size.Y / 2, 0)).Position)
				end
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
	local positions = playerPositions(map) -- read once, not once per point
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
-- Movement (PathfindingService)
---------------------------------------------------------------------------
-- Shared budget: with many matches at once, never more than
-- PathBudgetPerSecond paths per second are computed on the whole server.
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

-- Computes a path to goal (at most every repathEvery seconds if the destination doesn't change).
-- Returns "same" (already heading there), "ok", "fail" (no path: tries in a straight line) or
-- "busy" (no budget left: it tries again right away).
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
		c.desiredYaw = nil -- while walking, the Humanoid already faces where it goes
		advanceWaypoint(c)
		return "ok"
	end
	c.waypoints = nil
	c.retryAt = os.clock() + 0.5 -- don't retry right away
	c.humanoid:MoveTo(goal) -- no path: try in a straight line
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
		-- It has somewhere to go and isn't making progress: drop the path so it gets recomputed
		c.lastProgressTime = now
		c.stalls = c.stalls + 1
		c.waypoints = nil
		c.pathGoal = nil
		if c.direct then
			-- Something the rays didn't see blocks the way: computed paths only for a while
			c.direct = false
			c.noDirectUntil = now + 3
		end
	end
end

-- If it gets stuck several times in a row, it respawns at the patrol point farthest from the players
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

-- The floor below a position (if it is jumping or standing on something)
local function floorBelow(c, position)
	local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -15, 0), worldParams(c))
	if hit then
		return hit.Position
	end
	return position
end

-- A spot with floor and free of obstacles near position (or nil)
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

-- A random free spot at most radius studs from center (or nil)
local function randomOpenSpot(c, center, radius)
	for _ = 1, 5 do
		local spot = openSpot(c, center + Vector3.new(rng:NextNumber(-radius, radius), 0, rng:NextNumber(-radius, radius)))
		if spot then
			return spot
		end
	end
	return nil
end

-- The floor right below a position (or nil if there is no floor nearby)
local function groundAt(c, position)
	local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0), worldParams(c))
	return hit and hit.Position
end

-- Can it go straight to targetPosition? Close, on the same floor and with nothing in between
-- (rays at foot and chest height, through the center and both sides of the body).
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
	-- No gaps or steps halfway
	local middle = groundAt(c, (from + to) / 2 + Vector3.new(0, 2, 0))
	return middle ~= nil and math.abs(middle.Y - from.Y) <= 1
end

---------------------------------------------------------------------------
-- Gestures: turning the head (the whole body), looking around, eyes, growling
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

-- When stopped, turns gradually toward desiredYaw (when walking, the Humanoid orients it)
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
		eye.Color = bright and EYES or EYES_DIM -- they stay Neon (the jumpscare uses them)
	end
	c.glow.Brightness = bright and 0.5 or 0
end

local function playGrowl(c, volume)
	local now = os.clock()
	if now - c.lastGrowl < 6 then
		return
	end
	c.lastGrowl = now
	c.growl.Volume = volume * 3 -- a quiet recording
	c.growl.PlaybackSpeed = rng:NextNumber(0.68, 0.92)
	c.growl:Play()
end

---------------------------------------------------------------------------
-- Senses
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

-- Is this player pointing the flashlight at it?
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

-- Updates what it «knows» about each player (awareness from 0 to 1) and returns:
--   seen, seenDistance: the closest confirmed player (awareness 1 and perceived now)
--   currentDistance:    the distance to the current target, if still confirmed
--   suspect, suspectPos: the most suspicious (unconfirmed) player and where it noticed them
--   targetHeardPos:     where it heard the current target, even if it can't see them
-- Rays are only cast at whoever is within range (and at most one per player).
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
			if outOfBattery(player) then
				sightRange = math.max(sightRange, NO_BATTERY.SightRange or 28)
			end
			if player == c.target then
				sightRange = sightRange * 1.25 -- whoever it is chasing doesn't get away so easily
			end
			local los = nil
			local function sees()
				if los == nil then
					los = hasLineOfSight(c, player)
				end
				return los
			end

			if distance <= CREATURE.HearRange then
				level, perceived = 1, true -- this close it hears you breathing
			elseif distance > 0 and distance <= sightRange then
				local inView = look:Dot(flat(offset).Unit) >= cosView
				if lit and lightPointsAt(c, player) and sees() then
					level, perceived = 1, true -- you pointed it right at its face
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
						level = math.min(0.95, level + AI.HearRate * dt) -- hearing alone never confirms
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

-- The clearest noise it has heard since last time (or nil). If there is a wall in between,
-- it hears it worse.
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
-- Behavior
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

-- reason: "player" (it thought it saw or heard you), "noise", "doubleback" (it comes back for you)
-- or "dark" (you have no battery left: it knows where you are and comes running)
local function startInvestigate(c, position, reason)
	local now = os.clock()
	local isNew = c.state ~= "investigate"
	setTarget(c, nil)
	c.state = "investigate"
	-- The farther away, the less accurate it is about the exact spot
	local distance = flatDistance(position, c.root.Position)
	local err = reason == "dark" and 2 or math.min(6, distance * 0.12)
	local guess = position + Vector3.new(rng:NextNumber(-err, err), 0, rng:NextNumber(-err, err))
	c.investigatePos = openSpot(c, guess) or floorBelow(c, position)
	c.investigateSetAt = now
	-- Comes running (animation and footsteps). Hearing something on the way doesn't slow it down.
	c.hurry = reason == "dark" or (not isNew and c.hurry == true)
	c.investigateUntil = now + (reason == "dark" and 30 or 15)
	c.lookAroundUntil = nil
	c.lastEncounter = now
	clearPath(c)
	if reason == "dark" then
		c.quiet = false
		c.pauseUntil = now + 0.8 -- the scream
		c.humanoid:MoveTo(c.root.Position)
		faceTowards(c, position)
		setEyes(c, true)
		c.humanoid.WalkSpeed = CREATURE.ChaseSpeed
	elseif isNew then
		c.quiet = reason == "doubleback" or (reason == "player" and rng:NextNumber() < AI.StalkChance)
		setEyes(c, not c.quiet)
		c.humanoid.WalkSpeed = c.quiet and CREATURE.PatrolSpeed or CREATURE.SearchSpeed
		-- First it stands still for a moment and turns its head that way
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
	c.searchUntil = now + CREATURE.SearchTime + 4 -- time to get there and sniff around
	c.searchCenter = c.lastSeenPos or c.root.Position
	c.searchSpots = {}
	c.spot = nil
	c.lookAroundUntil = nil
	c.checkingCloset = nil
	c.quiet = false
	setEyes(c, true)
	clearPath(c)

	-- 1) Where it thinks you fled (predicts your last movement ahead)
	if c.lastSeenPos and c.lastSeenVel then
		local ahead = c.lastSeenVel * AI.SearchPredict
		if ahead.Magnitude > 20 then
			ahead = ahead.Unit * 20
		end
		local spot = openSpot(c, c.lastSeenPos + ahead) or openSpot(c, c.lastSeenPos + ahead / 2)
		table.insert(c.searchSpots, { pos = spot or floorBelow(c, c.lastSeenPos) })
	end
	-- 2) The surrounding closets (it doesn't always check them all)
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
	setTarget(c, player) -- still its target: Chased stays on and so does the red border
	c.state = "closet"
	c.huntCloset = closet
	c.huntUntil = os.clock() + 10
	c.humanoid.WalkSpeed = math.max(CREATURE.SearchSpeed, CREATURE.ChaseSpeed - 4) -- it approaches unhurriedly
	c.lookAroundUntil = nil
	clearPath(c)
end

local function catch(c, player)
	doomed[player] = true -- they can no longer hide: the jumpscare is final
	c.state = "cooldown"
	c.cooldownUntil = os.clock() + 3
	c.lastEncounter = os.clock()
	stopMoving(c)
	setTarget(c, nil)
	setEyes(c, true) -- the jumpscare shows its face: with its eyes lit
	caughtEvent:FireClient(player, c.model)
	local character = player.Character
	task.delay(0.6, function() -- time for the jumpscare
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and player.Character == character and isPlaying(player, c.map) then
			local carried = player:GetAttribute("FusesCarried") or 0
			release(player, false)
			humanoid.Health = 0
			-- The message to the others goes after FuseServer's, so it doesn't cover it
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

-- Director: picks the next patrol point. Avoids recently visited ones, prefers the area
-- where it noticed someone and, after a long time without encounters, moves toward the players.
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
		startRetreat(c, rng:NextNumber(8, 14)) -- a lot of tension in a row: a breather
	elseif rng:NextNumber() < AI.DoubleBackChance then
		startPatrol(c) -- pretends to leave...
		c.doubleBackAt = now + rng:NextNumber(5, 9)
		c.doubleBackPos = c.searchCenter
	else
		startPatrol(c)
	end
end

-- It got where it was going: true if it is already there (or as close as the path allows)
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
			startClosetHunt(c, target, closet) -- it saw you get in
		else
			startSearch(c)
		end
		return
	end
	if now - c.lastSeenTime > CREATURE.LoseTime then
		startSearch(c)
		return
	end
	-- Does it reach them? Decided before recomputing the path, which can take a moment
	local offset = root.Position - c.root.Position
	if seen == target and flatDistance(root.Position, c.root.Position) <= CREATURE.CatchDistance
		and math.abs(offset.Y) < 7 and hasLineOfSight(c, target) then
		catch(c, target)
		return
	end
	-- Starts somewhat slower (screams and lunges): gives a moment to react
	local speed = CREATURE.ChaseSpeed
	if now - c.chaseStarted < AI.ChaseWindup then
		speed = speed - AI.WindupSlowdown
	end
	if outOfBattery(target) then
		speed = speed + (NO_BATTERY.ExtraSpeed or 4)
	end
	if c.humanoid.WalkSpeed ~= speed then
		c.humanoid.WalkSpeed = speed
	end
	if seen == target and now >= c.noDirectUntil and directPathClear(c, root.Position) then
		-- It has you in sight and nothing in between: goes straight, without computing a path
		c.direct = true
		c.waypoints = nil
		c.pathGoal = nil
		c.humanoid:MoveTo(root.Position)
		return
	end
	c.direct = false
	local goal = c.lastSeenPos
	if seen ~= target and c.lastSeenVel then
		-- It can't see you: goes where it predicts you went, not where it saw you
		local ahead = c.lastSeenVel * math.min(now - c.lastSeenTime, AI.ChasePredict)
		goal = openSpot(c, c.lastSeenPos + ahead) or c.lastSeenPos
	end
	goal = floorBelow(c, goal)
	if goTo(c, goal, 0.4) == "busy" and not c.waypoints then
		c.humanoid:MoveTo(goal) -- no budget this instant: keep heading there
	end
end

local function closetStep(c, now)
	local closet = c.huntCloset
	if not closet or not c.target or closet.occupant ~= c.target then
		startSearch(c) -- they got out (if it sees them, sight starts the chase again)
		return
	end
	if c.lookAroundUntil then
		-- In front of the door: a moment of silence... and it opens it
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
		return -- turning its head toward what it heard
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
			-- Sniffs in widening circles around where it lost you
			local progress = math.clamp((now - c.searchStarted) / math.max(1, c.searchUntil - c.searchStarted), 0, 1)
			local spot = randomOpenSpot(c, c.searchCenter, 8 + 10 * progress)
			c.spot = { pos = spot or floorBelow(c, c.searchCenter) }
		end
		c.pathGoal = nil
	end
	if arrived(c, c.spot.pos) then
		stopMoving(c)
		if c.spot.closet then
			-- Stops in front of the closet and sniffs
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
			c.spot = nil -- can't get there: try another spot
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
		-- It pretended to leave: silently returns to where it lost you
		c.doubleBackAt = nil
		startInvestigate(c, c.doubleBackPos, "doubleback")
		return
	end
	if now < c.pauseUntil then
		lookAround(c, now) -- stopped, listens and looks around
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
		-- A long time without encounters and far from everyone: sometimes it is heard in the distance
		if now - c.lastEncounter > AI.CalmTime * 0.5 and nearestTo(c.root.Position, playerPositions(c.map)) > 40
			and rng:NextNumber() < 0.35 then
			playGrowl(c, 0.55)
		end
		-- Somewhat irregular pace: it doesn't always walk at the same speed
		c.humanoid.WalkSpeed = CREATURE.PatrolSpeed * rng:NextNumber(0.85, 1.15)
	end
	local result = goTo(c, c.patrolGoal, 99)
	if result == "fail" then
		c.patrolGoal = nil -- no path: next time it picks another point
	end
end

-- Someone has no battery left: the first time it drops what it is doing and goes for them;
-- then, every so often, it sniffs them out again. Returns true if it has just set off.
local function huntInTheDark(c, now)
	local prey, preyDistance, first = nil, math.huge, false
	for _, player in ipairs(playersIn(c.map)) do
		local root = getRoot(player)
		local humanoid = getHumanoid(player)
		if not outOfBattery(player) then
			c.darkNext[player] = nil
			if player:GetAttribute("Hunted") then
				player:SetAttribute("Hunted", false)
			end
		elseif root and humanoid and humanoid.Health > 0 and not hiddenIn[player] and not doomed[player]
			and now >= (c.darkNext[player] or 0) then
			local distance = (root.Position - c.root.Position).Magnitude
			local isFirst = c.darkNext[player] == nil
			if (isFirst and not first) or (isFirst == first and distance < preyDistance) then
				prey, preyDistance, first = player, distance, isFirst
			end
		end
	end
	if not prey or c.state == "closet" then
		return false
	end
	local every = NO_BATTERY.SniffEvery or 18
	c.darkNext[prey] = now + (every > 0 and every or math.huge)
	if first then
		prey:SetAttribute("Hunted", true) -- CreatureClient: the scream
		notify(prey, "Sin luz te huele. ¡Escóndete o busca una pila!")
		if NO_BATTERY.Scream ~= false then
			c.alert:Play()
		end
	end
	if c.state == "chase" then
		return false -- it already has someone: it just goes faster if it is them
	end
	startInvestigate(c, getRoot(prey).Position, "dark")
	return true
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

	if NO_BATTERY.Enabled ~= false and huntInTheDark(c, now) then
		return
	end

	local seen, seenDistance, currentDistance, suspect, suspectPos, targetHeardPos = perceive(c, dt)
	-- While retreating it only reacts to whoever gets right in front of it
	if c.state == "retreat" and seen and seenDistance > 20 then
		seen = nil
	end
	-- Keeps following the same player unless another is clearly closer (doesn't jump between them)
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
		c.lastSeenPos = targetHeardPos -- it can't see you, but it hears you running: it knows which way you're going
	end

	if c.state == "chase" then
		chaseStep(c, now, seen)
	elseif c.state == "closet" then
		closetStep(c, now)
	else
		-- Something catches its attention: a figure or your footsteps (priority) or a noise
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
	local hurry = c.state == "investigate" and c.hurry and moving
	if c.state == "chase" or hurry then
		c.footsteps.PlaybackSpeed = 0.95
	else
		c.footsteps.PlaybackSpeed = 0.6
	end
	c.footsteps.Volume = c.quiet and 0.3 or 0.9 -- stalking, you can barely hear it coming

	-- How the clients move its limbs (CreatureClient)
	local mode = "walk"
	if c.state == "chase" or hurry then
		mode = "chase"
	elseif c.state == "cooldown" then
		mode = "reach"
	elseif c.quiet or c.state == "closet" then
		mode = "stalk"
	elseif c.state == "investigate" and not moving then
		mode = "stare"
	end
	if c.model:GetAttribute("Mode") ~= mode then
		c.model:SetAttribute("Mode", mode)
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
	local lastTick = os.clock()
	while not c.stopped and c.model.Parent ~= nil do
		local now = os.clock()
		local dt = math.min(now - lastTick, 0.5) -- if the server hitches, no huge jumps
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
	c.path:Destroy() -- the path isn't inside the map: it is released here
end

---------------------------------------------------------------------------
-- Matches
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
		parts.root:SetNetworkOwner(nil) -- the server moves it, not a player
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
		rayParams = rayParams,         -- refreshed by refreshQueryParams on every decision
		overlapParams = overlapParams,
		state = "patrol",
		target = nil,
		-- What it knows about each player (weak tables: if someone leaves, it is forgotten automatically)
		awareness = weakTable(),       -- [player] = 0..1
		lastVisible = weakTable(),     -- [player] = last time it truly saw them
		knownHidden = weakTable(),     -- [player] = closet it saw them get into
		darkNext = weakTable(),        -- [player] = without battery: when it sniffs them out again
		lastSeenPos = nil,
		lastSeenVel = nil,
		lastSeenTime = 0,
		chaseStarted = 0,
		chaseLength = 0,
		lastEncounter = now,           -- for the director: last moment of tension
		noiseHandled = now,
		-- Movement
		waypoints = nil,
		waypointIndex = 0,
		pathGoal = nil,
		pathTime = 0,
		retryAt = 0,
		lastProgressPos = parts.root.Position,
		lastProgressTime = now,
		stalls = 0,
		direct = false,        -- true = chasing in a straight line, without a computed path
		noDirectUntil = 0,     -- until then it doesn't go straight (it got stuck going straight)
		desiredYaw = nil,      -- where it turns to when stopped
		nextLook = 0,
		-- States
		patrolGoal = nil,
		visited = {},          -- [point index] = when it went there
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
		-- Presence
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

	-- The basement opens: from now on it also roams the maze
	map:GetAttributeChangedSignal("MazeOpen"):Connect(function()
		local c = info.creature
		if c and not info.ended then
			c.points = patrolPoints(map)
			c.visited = {}
		end
	end)

	-- The exit opens: the crash is heard across the whole building and it heads there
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
-- Players
---------------------------------------------------------------------------
local function onInMatchChanged(player)
	if player:GetAttribute("InMatch") ~= true then
		release(player, false) -- if they were hiding, release them (MatchServer will move them)
		doomed[player] = nil
		player:SetAttribute("Chased", false)
		player:SetAttribute("Hunted", false)
		player:SetAttribute("CreatureDistance", 999)
	end
end

-- What makes noise, read from attributes other scripts already set (without touching them)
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
			return -- when they go down they drop them: that isn't their noise
		end
		if fuses > before then
			playerNoise(player, NOISE.FusePickup, "fuse")
		elseif fuses < before then
			local position, map = playerNoise(player, NOISE.FusePlace, "fusebox")
			if position and maps[map] then
				maps[map].lastFusePos = position -- in case this opens the exit
			end
		end
	end)
	player:GetAttributeChangedSignal("Battery"):Connect(function()
		local battery = player:GetAttribute("Battery") or 0
		local before = lastBattery
		lastBattery = battery
		if battery - before >= 5 then -- draining lowers it one by one; a battery raises it all at once
			playerNoise(player, NOISE.Battery, "battery")
		end
	end)
end

local function onPlayerAdded(player)
	player:SetAttribute("Hidden", false)
	player:SetAttribute("Chased", false)
	player:SetAttribute("Hunted", false)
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
-- Setup warnings (shown in Output, in the server window)
---------------------------------------------------------------------------
local playerScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
if not (playerScripts and playerScripts:FindFirstChild("CreatureClient")) then
	warn("[CreatureServer] Falta StarterPlayerScripts > CreatureClient (LocalScript): no habrá efectos ni susto.")
end
