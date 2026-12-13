--[[
	BuildPrototype  ·  ModuleScript  ·  ServerStorage  ·  Phase 2
	Builds whatever is missing from the prototype:
	  · Workspace > Lobby: floor, lamps, spawn point and 3 rooms.
	  · ServerStorage > Maps > TestBuilding: the building copied for every match.
	It also stores the phase 1 room (TestRoom) in ServerStorage and deletes the
	previous builder (BuildTestRoom), which it replaces.
	It is run in edit mode, from the Command Bar:

		require(game.ServerStorage.BuildPrototype:Clone())()

	(With :Clone(), Studio always uses the current version of this script.)
	If you don't run it, MatchServer runs it when Play is pressed (the world exists only
	during the test). Running it from the Command Bar lets you see and edit it.
	It only creates what doesn't exist: to rebuild something, delete it and run it again.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local H = 14             -- height of the building walls
local Y = 1 + H / 2      -- center of the interior walls (the floor ends at y = 1)
local OY = (H + 1) / 2   -- center of the exterior walls (from y = 0 to y = 15)
local LOBBY_CENTER = Vector3.new(0, 0, 160) -- far from the origin, where the map is edited

local WALL = Color3.fromRGB(92, 90, 86)
local DARK = Color3.fromRGB(58, 56, 53)
local WOOD = Color3.fromRGB(105, 82, 60)
local METAL = Color3.fromRGB(70, 70, 76)
local SIGN = Color3.fromRGB(20, 20, 24)
local ROOM_COLORS = {
	Color3.fromRGB(70, 140, 255),
	Color3.fromRGB(80, 210, 120),
	Color3.fromRGB(190, 110, 255),
}

local function block(parent, name, size, position, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = CFrame.new(position)
	part.Color = color or WALL
	part.Material = material or Enum.Material.Concrete
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Invisible and without collisions: for markers and areas
local function makeGhost(part)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Text on a face of a Part. lines = { {name, text, color, height from 0 to 1}, ... }
local function addSignText(part, face, lines)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SurfaceGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0 -- reads the same in light or darkness
	gui.Parent = part
	local top = 0
	for _, line in ipairs(lines) do
		local label = Instance.new("TextLabel")
		label.Name = line[1]
		label.Text = line[2]
		label.TextColor3 = line[3]
		label.Position = UDim2.fromScale(0.04, top)
		label.Size = UDim2.fromScale(0.92, line[4])
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Parent = gui
		top = top + line[4]
	end
	return gui
end

---------------------------------------------------------------------------
-- Test building (template copied for every match)
---------------------------------------------------------------------------
local function buildTestBuilding(pickupTag)
	local map = Instance.new("Model")

	-- Floor, ceiling and exterior walls: 60 x 60 studs
	block(map, "Floor", Vector3.new(60, 1, 60), Vector3.new(0, 0.5, 0), DARK)
	block(map, "Ceiling", Vector3.new(62, 1, 62), Vector3.new(0, H + 1.5, 0), DARK)
	block(map, "WallSouth", Vector3.new(62, H + 1, 1), Vector3.new(0, OY, 30.5))
	block(map, "WallWest", Vector3.new(1, H + 1, 60), Vector3.new(-30.5, OY, 0))
	block(map, "WallEast", Vector3.new(1, H + 1, 60), Vector3.new(30.5, OY, 0))
	-- North wall with the exit opening (x = 18..24)
	block(map, "WallNorthA", Vector3.new(49, H + 1, 1), Vector3.new(-6.5, OY, -30.5))
	block(map, "WallNorthB", Vector3.new(7, H + 1, 1), Vector3.new(27.5, OY, -30.5))
	block(map, "ExitLintel", Vector3.new(6, 5, 1), Vector3.new(21, 12.5, -30.5))
	block(map, "ExitThreshold", Vector3.new(6, 1, 1), Vector3.new(21, 0.5, -30.5), DARK)

	-- East-west wall with a door (starting area -> west room)
	block(map, "InnerWallA1", Vector3.new(13, H, 1), Vector3.new(-23.5, Y, 10))
	block(map, "InnerWallA2", Vector3.new(41, H, 1), Vector3.new(9.5, Y, 10))
	block(map, "DoorTopA", Vector3.new(6, 5, 1), Vector3.new(-14, 12.5, 10))

	-- North-south wall with a door (west room -> east room)
	block(map, "InnerWallB1", Vector3.new(1, H, 10), Vector3.new(0, Y, -25))
	block(map, "InnerWallB2", Vector3.new(1, H, 24), Vector3.new(0, Y, -2))
	block(map, "DoorTopB", Vector3.new(1, 5, 6), Vector3.new(0, 12.5, -17))

	-- Obstacles so the flashlight casts shadows
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = map
	block(props, "Crate1", Vector3.new(4, 4, 4), Vector3.new(10, 3, 18), WOOD, Enum.Material.WoodPlanks)
	block(props, "Crate2", Vector3.new(3, 3, 3), Vector3.new(-23, 2.5, 25), WOOD, Enum.Material.WoodPlanks)
	block(props, "Pillar1", Vector3.new(2, H, 2), Vector3.new(16, Y, 14), WALL, Enum.Material.Concrete)
	block(props, "Shelf1", Vector3.new(12, 6, 2), Vector3.new(-18, 4, -4), METAL, Enum.Material.Metal)
	block(props, "Crate3", Vector3.new(4, 4, 4), Vector3.new(-8, 3, -25), WOOD, Enum.Material.WoodPlanks)
	block(props, "Pillar2", Vector3.new(2, H, 2), Vector3.new(-15, Y, -16), WALL, Enum.Material.Concrete)
	block(props, "Crate4", Vector3.new(4, 4, 4), Vector3.new(12, 3, -8), WOOD, Enum.Material.WoodPlanks)
	block(props, "Crate5", Vector3.new(3, 3, 3), Vector3.new(12, 2.5, -22), WOOD, Enum.Material.WoodPlanks)
	block(props, "Shelf2", Vector3.new(2, 6, 10), Vector3.new(26, 4, 2), METAL, Enum.Material.Metal)

	-- Batteries (duplicate one with Ctrl+D to add more; the copy keeps the tag)
	local pickups = Instance.new("Folder")
	pickups.Name = "BatteryPickups"
	pickups.Parent = map
	local function battery(name, position)
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(1.4, 0.7, 0.7)
		part.CFrame = CFrame.new(position)
		part.Anchored = true
		part.CanCollide = false
		part.Color = Color3.fromRGB(120, 210, 90)
		part.Material = Enum.Material.SmoothPlastic
		part.Parent = pickups
		local glow = Instance.new("PointLight") -- faint glow to find it in the dark
		glow.Color = Color3.fromRGB(120, 255, 120)
		glow.Brightness = 0.6
		glow.Range = 5
		glow.Parent = part
		CollectionService:AddTag(part, pickupTag)
	end
	battery("Battery1", Vector3.new(10, 5.35, 18))    -- on top of Crate1
	battery("Battery2", Vector3.new(-26, 1.35, -27))  -- corner of the west room
	battery("Battery3", Vector3.new(25, 1.35, -26))   -- east room, next to the exit

	-- Red emergency light above the first door
	local emergency = block(map, "EmergencyLight", Vector3.new(3, 0.6, 0.3), Vector3.new(-14, 10.6, 10.65),
		Color3.fromRGB(255, 40, 30), Enum.Material.Neon)
	local red = Instance.new("PointLight")
	red.Color = Color3.fromRGB(255, 50, 40)
	red.Brightness = 0.8
	red.Range = 14
	red.Parent = emergency

	-- Exit: door (closed in the template; MatchServer opens it according to ExitOpen),
	-- sign and a small vestibule with the escape area
	block(map, "ExitDoor", Vector3.new(6, 9, 0.6), Vector3.new(21, 5.5, -30.5),
		Color3.fromRGB(110, 30, 25), Enum.Material.Metal)
	local exitSign = block(map, "ExitSign", Vector3.new(5, 1.2, 0.3), Vector3.new(21, 10.75, -29.85),
		Color3.fromRGB(15, 20, 15), Enum.Material.SmoothPlastic)
	addSignText(exitSign, Enum.NormalId.Back, { { "Label", "SALIDA", Color3.fromRGB(90, 255, 120), 1 } })
	local green = Instance.new("PointLight")
	green.Color = Color3.fromRGB(90, 255, 120)
	green.Brightness = 0.5
	green.Range = 10
	green.Parent = exitSign

	block(map, "VestibuleFloor", Vector3.new(8, 1, 11), Vector3.new(21, 0.5, -36.5), DARK)
	block(map, "VestibuleWallW", Vector3.new(1, H, 10), Vector3.new(17.5, Y, -36))
	block(map, "VestibuleWallE", Vector3.new(1, H, 10), Vector3.new(24.5, Y, -36))
	block(map, "VestibuleWallN", Vector3.new(8, H, 1), Vector3.new(21, Y, -41.5))
	block(map, "VestibuleCeiling", Vector3.new(8, 1, 11), Vector3.new(21, H + 1.5, -36.5), DARK)
	makeGhost(block(map, "ExitZone", Vector3.new(6, 8, 7), Vector3.new(21, 5, -37)))

	-- Player spawn points (invisible), right in front of the door with the
	-- red light: you see it head-on when you enter
	local spawns = Instance.new("Folder")
	spawns.Name = "PlayerSpawns"
	spawns.Parent = map
	local spawnSpots = {
		Vector3.new(-16.5, 1.1, 25), Vector3.new(-11.5, 1.1, 25),
		Vector3.new(-16.5, 1.1, 21), Vector3.new(-11.5, 1.1, 21),
	}
	for i, position in ipairs(spawnSpots) do
		makeGhost(block(spawns, "Spawn" .. i, Vector3.new(2, 0.2, 2), position))
	end

	map.WorldPivot = CFrame.new() -- the map origin is (0, 0, 0)
	return map
end

---------------------------------------------------------------------------
-- Lobby (at night, with lamps: the game's darkness covers it too)
---------------------------------------------------------------------------
local function buildLobby()
	local c = LOBBY_CENTER
	local lobby = Instance.new("Folder")
	lobby.Name = "Lobby"

	block(lobby, "Floor", Vector3.new(100, 1, 70), c + Vector3.new(0, 0.5, 0),
		Color3.fromRGB(46, 50, 58), Enum.Material.Slate)

	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Name = "LobbySpawn"
	spawnPad.Size = Vector3.new(8, 0.4, 8)
	spawnPad.CFrame = CFrame.new(c + Vector3.new(0, 1.2, 22)) -- faces the rooms
	spawnPad.Anchored = true
	spawnPad.Color = Color3.fromRGB(70, 74, 86)
	spawnPad.Material = Enum.Material.SmoothPlastic
	spawnPad.TopSurface = Enum.SurfaceType.Smooth
	spawnPad.Duration = 0 -- no force field
	spawnPad.Neutral = true
	spawnPad.Parent = lobby

	-- Lamps
	local lamps = Instance.new("Folder")
	lamps.Name = "Lamps"
	lamps.Parent = lobby
	local lampSpots = {
		Vector3.new(-40, 0, 4), Vector3.new(-13, 0, 4), Vector3.new(13, 0, 4), Vector3.new(40, 0, 4),
		Vector3.new(-14, 0, 30), Vector3.new(14, 0, 30),
	}
	for i, offset in ipairs(lampSpots) do
		local base = c + offset
		block(lamps, "Post" .. i, Vector3.new(0.6, 10, 0.6), base + Vector3.new(0, 6, 0), METAL, Enum.Material.Metal)
		local bulb = block(lamps, "Bulb" .. i, Vector3.new(1.4, 1.4, 1.4), base + Vector3.new(0, 11.6, 0),
			Color3.fromRGB(255, 214, 160), Enum.Material.Neon)
		bulb.Shape = Enum.PartType.Ball
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 210, 150)
		light.Brightness = 1.4
		light.Range = 30
		light.Shadows = true
		light.Parent = bulb
	end

	-- Welcome sign, above the rooms
	local welcome = block(lobby, "WelcomeSign", Vector3.new(36, 3.6, 0.4), c + Vector3.new(0, 15, -18.5), SIGN,
		Enum.Material.SmoothPlastic)
	addSignText(welcome, Enum.NormalId.Back, {
		{ "Line1", "Entra en una sala  ·  de 1 a 4 jugadores", Color3.fromRGB(235, 235, 235), 0.5 },
		{ "Line2", "Pulsa «Estoy listo» en el centro para empezar", Color3.fromRGB(255, 220, 140), 0.5 },
	})

	-- Rooms: colored area + center point + 3 walls + sign
	local rooms = Instance.new("Folder")
	rooms.Name = "Rooms"
	rooms.Parent = lobby
	for i, x in ipairs({ -26, 0, 26 }) do
		local color = ROOM_COLORS[i]
		local center = c + Vector3.new(x, 0, -12)
		local room = Instance.new("Model")
		room.Name = "Room" .. i
		room:SetAttribute("DisplayName", "Sala " .. i)

		local zone = block(room, "Zone", Vector3.new(12, 0.2, 12), center + Vector3.new(0, 1.1, 0), color, Enum.Material.Neon)
		zone.Transparency = 0.6
		zone.CanCollide = false
		zone.CanQuery = false
		zone.CanTouch = false

		-- «Estoy listo» (I'm ready) appears here (created by MatchServer) plus a light in the room's color
		local readyPoint = makeGhost(block(room, "ReadyPoint", Vector3.new(1, 1, 1), center + Vector3.new(0, 4, 0)))
		local glow = Instance.new("PointLight")
		glow.Color = color
		glow.Brightness = 1
		glow.Range = 14
		glow.Parent = readyPoint

		block(room, "BackWall", Vector3.new(14, 8, 1), center + Vector3.new(0, 5, -6.5))
		block(room, "LeftWall", Vector3.new(1, 8, 12), center + Vector3.new(-6.5, 5, 0))
		block(room, "RightWall", Vector3.new(1, 8, 12), center + Vector3.new(6.5, 5, 0))

		local sign = block(room, "Sign", Vector3.new(12, 3.5, 0.4), center + Vector3.new(0, 10.75, -6.5), SIGN,
			Enum.Material.SmoothPlastic)
		addSignText(sign, Enum.NormalId.Back, {
			{ "Title", "SALA " .. i, color, 0.55 },
			-- MatchServer changes this text on startup; if it stays like this, it isn't working
			{ "Status", "MatchServer no está activo (mira Output)", Color3.fromRGB(230, 230, 230), 0.45 },
		})

		room.Parent = rooms
	end
	return lobby
end

---------------------------------------------------------------------------
return function()
	-- Reads GameConfig if it exists (a copy, to avoid using an old cached version)
	local configModule = ReplicatedStorage:FindFirstChild("GameConfig")
	local config = configModule and require(configModule:Clone())
	local pickupTag = config and config.BatteryPickups and config.BatteryPickups.Tag or "BatteryPickup"
	local mapName = config and config.Match and config.Match.MapName or "TestBuilding"
	local report = {}

	-- Phase 1 leftovers
	local oldRoom = workspace:FindFirstChild("TestRoom")
	if oldRoom then
		local oldBackup = ServerStorage:FindFirstChild("TestRoom_Fase1")
		if oldBackup then
			oldBackup:Destroy()
		end
		oldRoom.Name = "TestRoom_Fase1"
		oldRoom.Parent = ServerStorage
		table.insert(report, "la sala de la fase 1 se ha guardado en ServerStorage > TestRoom_Fase1")
	end
	local oldBuilder = ServerStorage:FindFirstChild("BuildTestRoom")
	if oldBuilder then
		oldBuilder:Destroy()
		table.insert(report, "borrado ServerStorage > BuildTestRoom (lo sustituye este script)")
	end
	local defaultSpawn = workspace:FindFirstChild("SpawnLocation")
	if defaultSpawn and defaultSpawn:IsA("SpawnLocation") then
		defaultSpawn:Destroy()
		table.insert(report, "borrado el SpawnLocation de la plantilla Baseplate")
	end

	-- Map copied for every match
	local maps = ServerStorage:FindFirstChild("Maps")
	if not maps then
		maps = Instance.new("Folder")
		maps.Name = "Maps"
		maps.Parent = ServerStorage
	end
	if maps:FindFirstChild(mapName) then
		table.insert(report, "ServerStorage > Maps > " .. mapName .. " ya existía: no se ha tocado")
	else
		local map = buildTestBuilding(pickupTag)
		map.Name = mapName
		map.Parent = maps
		table.insert(report, "creado ServerStorage > Maps > " .. mapName)
	end

	-- Lobby
	if workspace:FindFirstChild("Lobby") then
		table.insert(report, "Workspace > Lobby ya existía: no se ha tocado")
	else
		buildLobby().Parent = workspace
		table.insert(report, "creado Workspace > Lobby")
	end

	print("[BuildPrototype]\n  · " .. table.concat(report, "\n  · "))
end
