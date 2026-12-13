--[[
	BuildPrototype  ·  ModuleScript  ·  ServerStorage  ·  Fase 2
	Construye lo que falte del prototipo:
	  · Workspace > Lobby: suelo, farolas, punto de aparición y 3 salas.
	  · ServerStorage > Maps > TestBuilding: el edificio que se copia en cada partida.
	Además guarda la sala de la fase 1 (TestRoom) en ServerStorage y borra el
	constructor anterior (BuildTestRoom), al que sustituye.
	Se ejecuta en modo edición, desde la Command Bar:

		require(game.ServerStorage.BuildPrototype:Clone())()

	(Con :Clone(), Studio usa siempre la versión actual de este script.)
	Si no lo ejecutas, MatchServer lo ejecuta al pulsar Play (el mundo existe solo
	durante la prueba). Ejecutarlo en la Command Bar sirve para verlo y editarlo.
	Solo crea lo que no existe: para reconstruir algo, bórralo y vuelve a ejecutarlo.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local H = 14             -- altura de las paredes del edificio
local Y = 1 + H / 2      -- centro de las paredes interiores (el suelo acaba en y = 1)
local OY = (H + 1) / 2   -- centro de las paredes exteriores (de y = 0 a y = 15)
local LOBBY_CENTER = Vector3.new(0, 0, 160) -- lejos del origen, donde se edita el mapa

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

-- Invisible y sin colisiones: para marcadores y zonas
local function makeGhost(part)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Texto en una cara de una Part. lines = { {nombre, texto, color, alto de 0 a 1}, ... }
local function addSignText(part, face, lines)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SurfaceGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0 -- se lee igual con luz o a oscuras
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
-- Edificio de prueba (plantilla que se copia en cada partida)
---------------------------------------------------------------------------
local function buildTestBuilding(pickupTag)
	local map = Instance.new("Model")

	-- Suelo, techo y paredes exteriores: 60 x 60 studs
	block(map, "Floor", Vector3.new(60, 1, 60), Vector3.new(0, 0.5, 0), DARK)
	block(map, "Ceiling", Vector3.new(62, 1, 62), Vector3.new(0, H + 1.5, 0), DARK)
	block(map, "WallSouth", Vector3.new(62, H + 1, 1), Vector3.new(0, OY, 30.5))
	block(map, "WallWest", Vector3.new(1, H + 1, 60), Vector3.new(-30.5, OY, 0))
	block(map, "WallEast", Vector3.new(1, H + 1, 60), Vector3.new(30.5, OY, 0))
	-- Pared norte con el hueco de la salida (x = 18..24)
	block(map, "WallNorthA", Vector3.new(49, H + 1, 1), Vector3.new(-6.5, OY, -30.5))
	block(map, "WallNorthB", Vector3.new(7, H + 1, 1), Vector3.new(27.5, OY, -30.5))
	block(map, "ExitLintel", Vector3.new(6, 5, 1), Vector3.new(21, 12.5, -30.5))
	block(map, "ExitThreshold", Vector3.new(6, 1, 1), Vector3.new(21, 0.5, -30.5), DARK)

	-- Pared este-oeste con una puerta (zona de inicio -> sala oeste)
	block(map, "InnerWallA1", Vector3.new(13, H, 1), Vector3.new(-23.5, Y, 10))
	block(map, "InnerWallA2", Vector3.new(41, H, 1), Vector3.new(9.5, Y, 10))
	block(map, "DoorTopA", Vector3.new(6, 5, 1), Vector3.new(-14, 12.5, 10))

	-- Pared norte-sur con una puerta (sala oeste -> sala este)
	block(map, "InnerWallB1", Vector3.new(1, H, 10), Vector3.new(0, Y, -25))
	block(map, "InnerWallB2", Vector3.new(1, H, 24), Vector3.new(0, Y, -2))
	block(map, "DoorTopB", Vector3.new(1, 5, 6), Vector3.new(0, 12.5, -17))

	-- Obstáculos para que la linterna proyecte sombras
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

	-- Pilas (duplica una con Ctrl+D para poner más; la copia conserva la etiqueta)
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
		local glow = Instance.new("PointLight") -- brillo tenue para encontrarla a oscuras
		glow.Color = Color3.fromRGB(120, 255, 120)
		glow.Brightness = 0.6
		glow.Range = 5
		glow.Parent = part
		CollectionService:AddTag(part, pickupTag)
	end
	battery("Battery1", Vector3.new(10, 5.35, 18))    -- encima de Crate1
	battery("Battery2", Vector3.new(-26, 1.35, -27))  -- rincón de la sala oeste
	battery("Battery3", Vector3.new(25, 1.35, -26))   -- sala este, junto a la salida

	-- Luz de emergencia roja sobre la primera puerta
	local emergency = block(map, "EmergencyLight", Vector3.new(3, 0.6, 0.3), Vector3.new(-14, 10.6, 10.65),
		Color3.fromRGB(255, 40, 30), Enum.Material.Neon)
	local red = Instance.new("PointLight")
	red.Color = Color3.fromRGB(255, 50, 40)
	red.Brightness = 0.8
	red.Range = 14
	red.Parent = emergency

	-- Salida: puerta (cerrada en la plantilla; MatchServer la abre según ExitOpen),
	-- letrero y un pequeño vestíbulo con la zona de escape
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

	-- Puntos de aparición de los jugadores (invisibles), justo delante de la puerta de
	-- la luz roja: al entrar se ve de frente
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

	map.WorldPivot = CFrame.new() -- el origen del mapa es (0, 0, 0)
	return map
end

---------------------------------------------------------------------------
-- Lobby (de noche, con farolas: la oscuridad del juego también lo cubre)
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
	spawnPad.CFrame = CFrame.new(c + Vector3.new(0, 1.2, 22)) -- mira hacia las salas
	spawnPad.Anchored = true
	spawnPad.Color = Color3.fromRGB(70, 74, 86)
	spawnPad.Material = Enum.Material.SmoothPlastic
	spawnPad.TopSurface = Enum.SurfaceType.Smooth
	spawnPad.Duration = 0 -- sin campo de fuerza
	spawnPad.Neutral = true
	spawnPad.Parent = lobby

	-- Farolas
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

	-- Cartel de bienvenida, encima de las salas
	local welcome = block(lobby, "WelcomeSign", Vector3.new(36, 3.6, 0.4), c + Vector3.new(0, 15, -18.5), SIGN,
		Enum.Material.SmoothPlastic)
	addSignText(welcome, Enum.NormalId.Back, {
		{ "Line1", "Entra en una sala  ·  de 1 a 4 jugadores", Color3.fromRGB(235, 235, 235), 0.5 },
		{ "Line2", "Pulsa «Estoy listo» en el centro para empezar", Color3.fromRGB(255, 220, 140), 0.5 },
	})

	-- Salas: zona de color + punto central + 3 paredes + letrero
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

		-- Aquí aparece «Estoy listo» (lo crea MatchServer) y una luz del color de la sala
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
			-- MatchServer cambia este texto al arrancar; si se queda así, no está funcionando
			{ "Status", "MatchServer no está activo (mira Output)", Color3.fromRGB(230, 230, 230), 0.45 },
		})

		room.Parent = rooms
	end
	return lobby
end

---------------------------------------------------------------------------
return function()
	-- Lee GameConfig si existe (una copia, para no usar una versión vieja en caché)
	local configModule = ReplicatedStorage:FindFirstChild("GameConfig")
	local config = configModule and require(configModule:Clone())
	local pickupTag = config and config.BatteryPickups and config.BatteryPickups.Tag or "BatteryPickup"
	local mapName = config and config.Match and config.Match.MapName or "TestBuilding"
	local report = {}

	-- Restos de la fase 1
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

	-- Mapa que se copia en cada partida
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
