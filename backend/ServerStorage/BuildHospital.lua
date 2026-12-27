--[[
	BuildHospital  ·  ModuleScript  ·  ServerStorage  ·  Phase 6
	The abandoned hospital: reception, eight rooms joined by three corridors (always two ways
	out of every room) and, behind a gate, a pitch-black maze in the basement.
	  · BuildHospital.build(): returns the Model that MatchServer stores in
	    ServerStorage > Maps > Hospital. It is copied for every match.
	  · BuildHospital.populate(map): called on each copy BEFORE it goes into the Workspace.
	    Draws a new maze and decides where the records, closets, apparitions... go.
	Layout (floor surface at y = 1, +Z is south, studs):
	      reception         x -44..44    z 20..60     (exit on the east wall, tunnel to x 104)
	      central corridor  x -6..6      z -100..20   and two outer ones at x ±34..44
	      rooms             x ±6..34     every 30 studs
	      north corridor    x -44..44    z -112..-100 (gate to the basement in the middle)
	      maze              GameConfig.Maze.Cells x Cells corridors of 12 studs, from z -112
	Markers it leaves for the other scripts: PlayerSpawns, RespawnPoints, FuseSpawns,
	FuseBoxSpot, PatrolPoints (the maze ones have the Maze attribute), CreatureSpawn,
	HidingSpots, Encuentros, RecordSpots, Keypad, MazeGate, ExitDoor, ExitZone,
	MovingWalls, and the HospitalLamp, HospitalProp and WatcherFigure tags.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local MAZE = Config.Maze or {}

local V, C, rgb, M = Vector3.new, CFrame.new, Color3.fromRGB, Enum.Material
local FLOOR, CEILING = 1, 13
local CELL = 12
local N = math.clamp(math.floor(MAZE.Cells or 11), 5, 11)
if N % 2 == 0 then
	N = N - 1
end
local MAZE_TOP = 12 -- underside of the maze ceiling
local MAZE_Z = -112
local HALF = N * CELL / 2

local WALL = rgb(134, 142, 132)
local TILE = rgb(74, 98, 88)
local FLOOR_COLOR = rgb(98, 102, 96)
local DARK = rgb(34, 35, 36)
local STEEL = rgb(120, 126, 128)
local RUST = rgb(92, 58, 42)
local SHEET = rgb(178, 180, 170)
local STAIN = rgb(38, 24, 20)

local BuildHospital = {}

---------------------------------------------------------------------------
-- Basic parts
---------------------------------------------------------------------------
local function part(parent, name, size, cframe, color, material, options)
	local p = Instance.new((options and options.Class) or "Part")
	p.Name = name
	p.Size = size
	p.CFrame = typeof(cframe) == "Vector3" and C(cframe) or cframe
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material or M.SmoothPlastic
	if options then
		if options.Decor then -- can't be bumped into nor blocks anything
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
		if options.Shape then
			p.Shape = options.Shape
		end
		if options.Transparency then
			p.Transparency = options.Transparency
		end
		if options.NoShadow then
			p.CastShadow = false
		end
	end
	p.Parent = parent
	return p
end

local DECOR = { Decor = true }
local FLAT = { Decor = true, NoShadow = true }
local ROUND = { Decor = true, Shape = Enum.PartType.Cylinder }

local function ellipsoid(parent, name, size, cframe, color, material)
	local p = part(parent, name, size, cframe, color, material, DECOR)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

local function marker(parent, name, size, cframe)
	return part(parent, name, size, cframe, rgb(255, 0, 255), M.SmoothPlastic,
		{ Decor = true, Transparency = 1, NoShadow = true })
end

local function folder(parent, name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function text(target, face, words, color, options)
	options = options or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Text"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = options.Pixels or 30
	gui.LightInfluence = options.Glow and 0 or 1
	gui.MaxDistance = 90
	gui.Parent = target
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.94, 0.86)
	label.Position = UDim2.fromScale(0.03, 0.07)
	label.Font = options.Font or Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = color
	label.TextTransparency = options.Transparency or 0
	label.Rotation = options.Rotation or 0
	label.Text = words
	label.Parent = gui
	return label
end

---------------------------------------------------------------------------
-- Walls with doorways
-- axis "x": runs along X at a fixed z · axis "z": runs along Z at a fixed x
-- doors: list of { center, width, height (default 9) }
---------------------------------------------------------------------------
local function wall(parent, axis, fixed, from, to, doors)
	table.sort(doors, function(a, b)
		return a[1] < b[1]
	end)
	local function piece(a, b, y0, y1)
		if b - a < 0.05 then
			return
		end
		local length, height = b - a, y1 - y0
		local middle, y = (a + b) / 2, (y0 + y1) / 2
		local function place(name, thickness, h, cy, color, material, options)
			if axis == "x" then
				return part(parent, name, V(length, h, thickness), V(middle, cy, fixed), color, material, options)
			end
			return part(parent, name, V(thickness, h, length), V(fixed, cy, middle), color, material, options)
		end
		place("Wall", 1, height, y, WALL, M.Plaster)
		if y0 <= FLOOR + 0.1 then
			place("Tiles", 1.14, 4, FLOOR + 2, TILE, M.CeramicTiles, FLAT)
			place("Rail", 1.3, 0.35, FLOOR + 4.1, rgb(52, 60, 56), M.Metal, FLAT)
		end
	end
	local at = from
	for _, door in ipairs(doors) do
		local a, b = door[1] - door[2] / 2, door[1] + door[2] / 2
		local top = FLOOR + (door[3] or 9)
		piece(at, a, FLOOR, CEILING)
		piece(a, b, top, CEILING)
		-- Frame
		for _, edge in ipairs({ a, b }) do
			local size, position
			if axis == "x" then
				size, position = V(0.3, top - FLOOR, 1.4), V(edge, (FLOOR + top) / 2, fixed)
			else
				size, position = V(1.4, top - FLOOR, 0.3), V(fixed, (FLOOR + top) / 2, edge)
			end
			part(parent, "Frame", size, position, rgb(62, 66, 62), M.Metal, FLAT)
		end
		at = b
	end
	piece(at, to, FLOOR, CEILING)
end

---------------------------------------------------------------------------
-- Furniture. base: CFrame on the floor; its front faces the LookVector (-Z)
---------------------------------------------------------------------------
local prop = {}

local function propModel(parent, name, kind)
	local model = Instance.new("Model")
	model.Name = name
	if kind then
		model:SetAttribute("Kind", kind)
		CollectionService:AddTag(model, "HospitalProp")
	end
	model.Parent = parent
	return model
end

-- Head at the back (+Z), feet toward the front
function prop.bed(parent, base, lump)
	local m = propModel(parent, "Bed", lump and "bed" or nil)
	part(m, "Frame", V(3.6, 0.5, 7.4), base * C(0, 1.5, 0), STEEL, M.Metal)
	part(m, "Mattress", V(3.3, 0.6, 7), base * C(0, 2.05, 0), rgb(150, 148, 130), M.Fabric)
	part(m, "Headboard", V(3.6, 3.4, 0.25), base * C(0, 1.9, 3.7), STEEL, M.Metal, DECOR)
	part(m, "Footboard", V(3.6, 2.6, 0.25), base * C(0, 1.4, -3.7), STEEL, M.Metal, DECOR)
	part(m, "Pillow", V(2.4, 0.45, 1.3), base * C(0, 2.5, 2.6) * CFrame.Angles(0.1, 0.12, 0), SHEET, M.Fabric, DECOR)
	part(m, "Sheet", V(3.5, 0.2, 4.4), base * C(0, 2.42, -1.2) * CFrame.Angles(0, 0.04, 0), SHEET, M.Fabric, DECOR)
	if lump then -- someone under the sheet (HospitalClient makes them sit up)
		local body = Instance.new("Model")
		body.Name = "Body"
		body.Parent = m
		body.PrimaryPart = ellipsoid(body, "Chest", V(1.9, 1.3, 2.6), base * C(0, 2.8, 0.7), SHEET, M.Fabric)
		ellipsoid(body, "Head", V(1.1, 1.15, 1.3), base * C(0, 2.95, 2.3), SHEET, M.Fabric)
		ellipsoid(m, "Legs", V(1.7, 0.95, 4), base * C(0, 2.6, -1.8), SHEET, M.Fabric)
	end
	return m
end

function prop.gurney(parent, base, covered, rolls)
	local m = propModel(parent, "Gurney", rolls and "gurney" or nil)
	m.PrimaryPart = part(m, "Top", V(2.8, 0.3, 7), base * C(0, 2.9, 0), STEEL, M.DiamondPlate)
	part(m, "Mattress", V(2.6, 0.4, 6.8), base * C(0, 3.2, 0), rgb(40, 46, 44), M.Leather)
	for _, z in ipairs({ -2.6, 2.6 }) do
		part(m, "Leg", V(2.3, 2.6, 0.2), base * C(0, 1.5, z), STEEL, M.Metal, DECOR)
		part(m, "Wheels", V(2.6, 0.5, 0.5), base * C(0, 0.27, z), DARK, M.Rubber, ROUND)
	end
	if covered then
		ellipsoid(m, "Body", V(2, 1.4, 3), base * C(0, 3.75, 0.4), SHEET, M.Fabric)
		ellipsoid(m, "Head", V(1.1, 1.2, 1.4), base * C(0, 3.85, 2.4), SHEET, M.Fabric)
		ellipsoid(m, "Legs", V(1.6, 1, 4), base * C(0, 3.6, -1.6), SHEET, M.Fabric)
		part(m, "Drape", V(2.95, 1.4, 6.2), base * C(0, 2.9, -0.1), SHEET, M.Fabric, DECOR)
	end
	return m
end

function prop.iv(parent, base)
	local m = propModel(parent, "IV")
	part(m, "Pole", V(6.4, 0.14, 0.14), base * C(0, 3.3, 0) * CFrame.Angles(0, 0, math.pi / 2), STEEL, M.Metal, ROUND)
	part(m, "Foot", V(0.15, 1.5, 1.5), base * C(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi / 2), DARK, M.Metal, ROUND)
	part(m, "Hook", V(1.3, 0.1, 0.1), base * C(0, 6.4, 0), STEEL, M.Metal, DECOR)
	part(m, "Bag", V(0.6, 1.05, 0.2), base * C(0.45, 5.75, 0), rgb(120, 60, 50), M.Glass, { Decor = true, Transparency = 0.25 })
	return m
end

function prop.wheelchair(parent, base, rolls)
	local m = propModel(parent, "Wheelchair", rolls and "wheelchair" or nil)
	m.PrimaryPart = part(m, "Seat", V(1.9, 0.25, 1.9), base * C(0, 1.9, 0), DARK, M.Leather)
	part(m, "Back", V(1.9, 2.1, 0.2), base * C(0, 3, 0.95) * CFrame.Angles(-0.1, 0, 0), DARK, M.Leather, DECOR)
	for _, x in ipairs({ -1.15, 1.15 }) do
		part(m, "Wheel", V(0.15, 2.7, 2.7), base * C(x, 1.37, 0.3), rgb(48, 50, 52), M.Metal, ROUND)
		part(m, "Arm", V(0.18, 0.18, 1.7), base * C(x * 0.86, 2.85, 0.1), STEEL, M.Metal, DECOR)
	end
	part(m, "Footrest", V(1.6, 0.12, 0.6), base * C(0, 0.6, -1.4), STEEL, M.Metal, DECOR)
	return m
end

function prop.curtain(parent, base, width)
	part(parent, "CurtainRod", V(width, 0.14, 0.14), base * C(0, 8.4, 0), STEEL, M.Metal, ROUND)
	local folds = math.max(2, math.floor(width / 1.6))
	for i = 1, folds do
		local x = -width / 2 + (i - 0.5) * width / folds
		part(parent, "Curtain", V(width / folds + 0.12, 6.9 - (i % 3) * 0.3, 0.12),
			base * C(x, 4.95, (i % 2) * 0.24 - 0.12) * CFrame.Angles(0, (i % 2 == 0) and 0.2 or -0.2, 0),
			rgb(118, 136, 126), M.Fabric, DECOR)
	end
end

function prop.shelf(parent, base, seed)
	local m = propModel(parent, "Shelf")
	part(m, "Back", V(5, 7, 0.2), base * C(0, 3.5, 0.9), rgb(86, 90, 86), M.Metal)
	for _, x in ipairs({ -2.5, 2.5 }) do
		part(m, "Side", V(0.2, 7, 2), base * C(x, 3.5, 0), rgb(86, 90, 86), M.Metal)
	end
	for i = 0, 3 do
		part(m, "Board", V(4.8, 0.18, 1.8), base * C(0, 0.6 + i * 2, 0), rgb(98, 102, 98), M.Metal)
	end
	local rng = Random.new(seed)
	local colors = { rgb(104, 60, 36), rgb(150, 150, 138), rgb(52, 82, 70), rgb(120, 116, 80) }
	for i = 1, 9 do
		local height = rng:NextNumber(0.5, 1.15)
		part(m, "Jar", V(height, 0.45, 0.45),
			base * C(rng:NextNumber(-2.1, 2.1), 0.7 + (i % 4) * 2 + height / 2, rng:NextNumber(-0.5, 0.4))
				* CFrame.Angles(0, 0, math.pi / 2), colors[rng:NextInteger(1, #colors)], M.Glass, ROUND)
	end
	return m
end

function prop.desk(parent, base, width)
	local m = propModel(parent, "Desk")
	part(m, "Top", V(width, 0.3, 2.6), base * C(0, 3.1, 0), rgb(98, 82, 62), M.WoodPlanks)
	part(m, "Front", V(width - 0.2, 2.9, 0.25), base * C(0, 1.5, -1), rgb(84, 70, 54), M.WoodPlanks)
	for _, x in ipairs({ -1, 1 }) do
		part(m, "Side", V(0.25, 2.9, 2.2), base * C(x * (width / 2 - 0.2), 1.5, 0), rgb(84, 70, 54), M.WoodPlanks)
	end
	return m
end

function prop.monitor(parent, base, words)
	local m = propModel(parent, "Monitor", "screen")
	part(m, "Case", V(2, 1.7, 1.5), base * C(0, 0.85, 0.1), rgb(150, 146, 128), M.SmoothPlastic, DECOR)
	local screen = part(m, "Screen", V(1.6, 1.25, 0.1), base * C(0, 0.92, -0.68), rgb(24, 44, 34), M.Glass, FLAT)
	text(screen, Enum.NormalId.Front, words, rgb(120, 255, 170), { Glow = true, Font = Enum.Font.Code, Pixels = 60 })
	return m
end

function prop.bench(parent, base)
	local m = propModel(parent, "Bench")
	for i = -1, 1 do
		part(m, "Seat", V(2.1, 0.25, 2), base * C(i * 2.3, 1.7, 0), rgb(66, 86, 92), M.SmoothPlastic)
		part(m, "Back", V(2.1, 1.9, 0.2), base * C(i * 2.3, 2.9, 1) * CFrame.Angles(-0.12, 0, 0), rgb(66, 86, 92), M.SmoothPlastic, DECOR)
	end
	part(m, "Rail", V(6.8, 0.2, 0.3), base * C(0, 1.4, 0), DARK, M.Metal, DECOR)
	for _, x in ipairs({ -2.6, 2.6 }) do
		part(m, "Leg", V(0.2, 1.4, 1.7), base * C(x, 0.7, 0), DARK, M.Metal, DECOR)
	end
	return m
end

-- A figure under a sheet, standing. HospitalClient turns it toward you when you aren't looking.
function prop.watcher(parent, base)
	local m = propModel(parent, "Watcher")
	m.PrimaryPart = ellipsoid(m, "Body", V(2.2, 5.2, 1.7), base * C(0, 3.4, 0), rgb(156, 156, 146), M.Fabric)
	ellipsoid(m, "Head", V(1.4, 1.75, 1.5), base * C(0, 6.35, -0.15), rgb(164, 164, 154), M.Fabric)
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		part(m, "Fold", V(0.95, 4.2 + (i % 3) * 0.25, 0.1),
			base * CFrame.Angles(0, angle, 0) * C(0, 2.2, -0.95) * CFrame.Angles(-0.09, 0, 0), rgb(150, 150, 140), M.Fabric, DECOR)
	end
	for _, x in ipairs({ -0.27, 0.27 }) do
		ellipsoid(m, "EyeHole", V(0.26, 0.42, 0.2), base * C(x, 6.5, -0.82), rgb(6, 5, 6), M.SmoothPlastic)
	end
	CollectionService:AddTag(m, "WatcherFigure")
	return m
end

function prop.boxes(parent, base, seed)
	local rng = Random.new(seed)
	for i = 0, 2 do
		local s = rng:NextNumber(1.5, 2.2)
		part(parent, "Box", V(s, s, s), base * C((i - 1) * 2 * 0.95, s / 2 + (i == 1 and 0 or 0), rng:NextNumber(-0.3, 0.3))
			* CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0), rgb(112, 88, 62), M.Cardboard)
	end
end

---------------------------------------------------------------------------
-- Lights, batteries, stains, writing
---------------------------------------------------------------------------
-- mode: "emergency" (dim red, always), "ward" (needs the power), "flicker" (always, faulty)
local function lamp(parent, position, mode, shadows)
	local m = Instance.new("Model")
	m.Name = "Lamp"
	part(m, "Case", V(1.4, 0.3, 4.4), position + V(0, 0.15, 0), rgb(70, 74, 72), M.Metal, FLAT)
	local tube = part(m, "Tube", V(0.9, 0.12, 4), position - V(0, 0.04, 0), rgb(46, 50, 48), M.SmoothPlastic, FLAT)
	local light = Instance.new("SpotLight")
	light.Name = "Light"
	light.Face = Enum.NormalId.Bottom
	light.Angle = 130
	light.Range = 30
	light.Brightness = 3
	light.Color = rgb(190, 225, 200)
	light.Shadows = shadows == true
	light.Enabled = false
	light.Parent = tube
	m:SetAttribute("Mode", mode)
	CollectionService:AddTag(m, "HospitalLamp")
	m.Parent = parent
end

local function emergency(parent, cframe)
	local m = Instance.new("Model")
	m.Name = "Emergency"
	part(m, "Case", V(1.8, 0.8, 0.35), cframe, DARK, M.Metal, FLAT)
	local tube = part(m, "Tube", V(1.5, 0.45, 0.1), cframe * C(0, 0, -0.2), rgb(190, 34, 24), M.Neon, FLAT)
	local light = Instance.new("PointLight")
	light.Name = "Light"
	light.Color = rgb(255, 46, 30)
	light.Range = 22
	light.Brightness = 1.5
	light.Shadows = false
	light.Parent = tube
	m:SetAttribute("Mode", "emergency")
	CollectionService:AddTag(m, "HospitalLamp")
	m.Parent = parent
end

local function battery(parent, position)
	local p = part(parent, "Battery", V(1.4, 0.7, 0.7), C(position + V(0, 0.35, 0)), rgb(80, 200, 90), M.SmoothPlastic,
		{ Shape = Enum.PartType.Cylinder })
	p.CanCollide = false
	local light = Instance.new("PointLight")
	light.Color = rgb(100, 255, 120)
	light.Brightness = 0.6
	light.Range = 5
	light.Shadows = false
	light.Parent = p
	CollectionService:AddTag(p, (Config.BatteryPickups and Config.BatteryPickups.Tag) or "BatteryPickup")
	return p
end

local function stainAt(parent, base, size) -- base: on the floor
	part(parent, "Stain", V(0.05, size, size * 0.8), base * C(0, 0.03, 0) * CFrame.Angles(0, 0, math.pi / 2),
		STAIN, M.Slate, ROUND).CastShadow = false
end

local function stain(parent, x, z, size)
	stainAt(parent, C(x, FLOOR, z) * CFrame.Angles(0, x + z, 0), size)
end

local function drag(parent, from, to, width) -- something was dragged along here
	local middle = (from + to) / 2
	part(parent, "Drag", V(width, 0.05, (to - from).Magnitude), CFrame.lookAt(middle, to), STAIN, M.Slate, FLAT)
end

-- Writing on a wall. cframe: on the wall's surface, looking out of it (-Z toward the reader)
local function scrawl(parent, cframe, words, size, color)
	local p = part(parent, "Scrawl", V(size.X, size.Y, 0.05), cframe * C(0, 0, 0.0), WALL, M.SmoothPlastic,
		{ Decor = true, Transparency = 1, NoShadow = true })
	text(p, Enum.NormalId.Front, words, color or rgb(96, 22, 18),
		{ Font = Enum.Font.PermanentMarker, Rotation = ((#words * 7) % 9) - 4, Transparency = 0.08 })
	return p
end

local function sign(parent, cframe, words, size, glow)
	local p = part(parent, "Sign", V(size.X, size.Y, 0.2), cframe, rgb(28, 58, 52), M.Metal, FLAT)
	text(p, Enum.NormalId.Front, words, rgb(214, 232, 222), { Glow = glow })
	text(p, Enum.NormalId.Back, words, rgb(214, 232, 222), { Glow = glow })
	return p
end

---------------------------------------------------------------------------
-- The wards
---------------------------------------------------------------------------
local ROOM_Z = { 5, -25, -55, -85 }

local function buildShell(map)
	local shell = folder(map, "Building")
	local function slab(name, x0, x1, z0, z1, y0, y1, color, material)
		return part(shell, name, V(x1 - x0, y1 - y0, z1 - z0), V((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, material)
	end
	slab("Floor", -45, 45, -112.5, 20, 0, FLOOR, FLOOR_COLOR, M.CeramicTiles)
	slab("Floor", -45, 45, 20, 61, 0, FLOOR, rgb(88, 84, 80), M.CeramicTiles)
	slab("Ceiling", -45, 45, -112.5, 61, CEILING, CEILING + 1, rgb(72, 76, 72), M.Plaster)

	-- Outer walls
	wall(shell, "x", 60, -44.5, 44.5, {})
	wall(shell, "z", -44, -112, 60, {})
	wall(shell, "z", 44, -112, 60, { { 40, 10, 10 } })
	wall(shell, "x", -112, -44.5, 44.5, { { 0, 10, 9 } })
	-- Reception | wards
	wall(shell, "x", 20, -44, 44, { { -39, 6 }, { 0, 10 }, { 39, 6 } })
	-- North corridor
	wall(shell, "x", -100, -44, 44, { { -39, 6 }, { 0, 10 }, { 39, 6 } })
	-- Corridors | rooms
	for _, side in ipairs({ -1, 1 }) do
		local inner, outer = {}, {}
		for _, z in ipairs(ROOM_Z) do
			table.insert(inner, { z, 6 })
			table.insert(outer, { z + 9, 6 })
		end
		wall(shell, "z", side * 6, -100, 20, inner)
		wall(shell, "z", side * 34, -100, 20, outer)
		for _, z in ipairs({ -10, -40, -70 }) do
			wall(shell, "x", z, math.min(side * 6, side * 34), math.max(side * 6, side * 34), {})
		end
	end
	-- Pipes along the ceilings
	for _, x in ipairs({ -4.6, 4.9, -36, 42.6 }) do
		part(shell, "Pipe", V(120, 0.6, 0.6), C(x, 12.4, -40) * CFrame.Angles(0, math.pi / 2, 0), RUST, M.CorrodedMetal, ROUND)
	end
	return shell
end

local function buildReception(map, props)
	-- The main entrance, buried in snow and boarded up
	part(props, "OldDoors", V(12, 9, 0.4), V(0, 5.5, 59.3), rgb(40, 46, 50), M.Metal)
	for i, angle in ipairs({ 0.12, -0.08, 0.2, -0.16 }) do
		part(props, "Plank", V(13.5, 1, 0.3), C(0, 1.8 + i * 1.7, 58.95) * CFrame.Angles(0, 0, angle), rgb(92, 70, 50), M.WoodPlanks, DECOR)
	end
	ellipsoid(props, "Snow", V(18, 3.4, 5), C(0, 1.1, 59), rgb(206, 216, 226), M.Snow)
	ellipsoid(props, "Snow", V(9, 2, 4), C(-9, 1, 58), rgb(200, 210, 222), M.Snow)
	scrawl(props, C(0, 10.9, 59.4), "NO HAY SALIDA POR AQUÍ", V(15, 2, 0))

	-- Counter with a dead computer
	prop.desk(props, C(0, FLOOR, 37) * CFrame.Angles(0, math.pi, 0), 17)
	prop.monitor(props, C(3, FLOOR + 3.25, 37) * CFrame.Angles(0, math.pi, 0), "SIN\nCORRIENTE")
	sign(props, C(0, 10.6, 34.5) * CFrame.Angles(0, math.pi, 0), "HOSPITAL SAN ESCARCHA", V(20, 2, 0))
	part(props, "Papers", V(1.6, 0.05, 1.2), C(-3, FLOOR + 3.28, 37) * CFrame.Angles(0, 0.4, 0), SHEET, M.Cardboard, FLAT)

	for i, x in ipairs({ -30, -20, 20, 29 }) do
		prop.bench(props, C(x, FLOOR, 47) * CFrame.Angles(0, (i % 2) * 0.12 - 0.06, 0))
		if i ~= 3 then
			prop.bench(props, C(x, FLOOR, 53.5) * CFrame.Angles(0, math.pi + (i % 3) * 0.1, 0))
		end
	end
	prop.wheelchair(props, C(-14, FLOOR, 30) * CFrame.Angles(0, 0.7, 0), true)
	prop.gurney(props, C(-37, FLOOR, 27) * CFrame.Angles(0, 0.15, 0), true)
	prop.boxes(props, C(36, FLOOR, 57), 3)
	drag(props, V(-37, FLOOR + 0.03, 30), V(-39, FLOOR + 0.03, 10), 1.4)

	sign(props, C(0, 11.3, 20.8) * CFrame.Angles(0, math.pi, 0), "HABITACIONES  ·  SÓTANO AL FONDO", V(15, 1.6, 0))
	sign(props, C(43.35, 12.1, 40) * CFrame.Angles(0, math.pi / 2, 0), "SALIDA", V(9, 1.5, 0), true)
	emergency(props, C(43.3, 10.4, 33.5) * CFrame.Angles(0, math.pi / 2, 0))
	emergency(props, C(-43.3, 9, 40) * CFrame.Angles(0, -math.pi / 2, 0))
	emergency(props, C(15, 9, 20.7) * CFrame.Angles(0, math.pi, 0))
	lamp(props, V(-22, 12.8, 40), "ward")
	lamp(props, V(0, 12.8, 48), "flicker", true)
	lamp(props, V(24, 12.8, 40), "ward")
	scrawl(props, C(-43.4, 7, 50) * CFrame.Angles(0, -math.pi / 2, 0), "SI LO VES,\nAPAGA LA LUZ", V(9, 4, 0))
end

local function buildRooms(map, props, spots)
	local ROOMS = {
		[-1] = { "HABITACIÓN 101", "HABITACIÓN 102", "PEDIATRÍA", "MORGUE" },
		[1] = { "ENFERMERÍA", "RAYOS X", "QUIRÓFANO", "LABORATORIO" },
	}
	for side, names in pairs(ROOMS) do
		for index, name in ipairs(names) do
			local cz = ROOM_Z[index]
			-- u: studs from the corridor wall (0..28) · v: south offset (-15..15)
			-- du, dv: where it faces
			local function at(u, v, du, dv)
				local position = V(side * (6 + u), FLOOR, cz + v)
				return CFrame.lookAt(position, position + V(side * (du or 0), 0, dv or -1))
			end
			local function fuse(u, v, y)
				marker(spots.fuses, "FuseSpot", V(1, 1, 1), at(u, v) * C(0, (y or 0) + 0.5, 0))
			end
			local function closet(u, v, du, dv)
				marker(spots.hiding, "Closet", V(4.6, 7, 3), at(u, v, du, dv) * C(0, 3.5, 0))
			end
			marker(spots.patrol, "Patrol", V(1, 1, 1), at(15, 0) * C(0, 0.5, 0))
			sign(props, C(side * 5.35, 11.2, cz) * CFrame.Angles(0, side * math.pi / 2, 0), name, V(7.5, 1.5, 0))
			lamp(props, V(side * 20, 12.8, cz), (index + side) % 3 == 0 and "flicker" or "ward", index % 2 == 0)

			if name == "HABITACIÓN 101" or name == "HABITACIÓN 102" then
				local second = name == "HABITACIÓN 102"
				prop.bed(props, at(6, -10.6, 0, 1), second)
				prop.bed(props, at(14, -10.6, 0, 1), not second)
				prop.bed(props, at(22, -10.6, 0, 1), false)
				prop.bed(props, at(9, 10.6, 0, -1), false)
				prop.curtain(props, at(10, -10.5, 1, 0), 7.5)
				prop.curtain(props, at(18, -10.5, 1, 0), 7.5)
				prop.iv(props, at(3.5, -12.5))
				prop.iv(props, at(12.2, 12.5))
				prop.wheelchair(props, at(25, -4, -1, 0.4), second)
				closet(17, 13, 0, -1)
				fuse(26.5, -13)
				fuse(3, 12.6)
				fuse(22, -9.6, 2.3)
				scrawl(props, at(27.45, -9, -1, 0) * C(0, 6, 0), second and "RESPIRA\nMÁS BAJO" or "NOS OYE\nCAMINAR", V(8, 4, 0))
			elseif name == "PEDIATRÍA" then
				for i, u in ipairs({ 6, 13, 20 }) do
					prop.bed(props, at(u, -10.6, 0, 1), i == 2)
				end
				part(props, "Carpet", V(0.1, 11, 11), at(14, 2) * C(0, 0.06, 0) * CFrame.Angles(0, 0, math.pi / 2), rgb(108, 62, 60), M.Carpet, ROUND)
				local colors = { rgb(140, 52, 48), rgb(58, 88, 130), rgb(150, 126, 56), rgb(70, 116, 74) }
				for i = 1, 7 do
					part(props, "Block", V(0.9, 0.9, 0.9), at(9 + i * 1.3, 1 + (i * 5 % 4), 0.3, i % 3 - 1.1) * C(0, 0.55, 0),
						colors[i % 4 + 1], M.WoodPlanks, DECOR)
				end
				local ball = part(props, "Ball", V(1.7, 1.7, 1.7), at(17, 6) * C(0, 0.85, 0), rgb(150, 44, 40), M.Rubber,
					{ Decor = true, Shape = Enum.PartType.Ball })
				ball:SetAttribute("Kind", "ball")
				CollectionService:AddTag(ball, "HospitalProp")
				part(props, "TinyTable", V(4, 0.3, 3), at(8, 10) * C(0, 2, 0), rgb(120, 104, 60), M.WoodPlanks)
				closet(16, 13, 0, -1)
				fuse(8, 10, 2.15)
				fuse(26.5, -12.5)
				scrawl(props, at(27.45, -6, -1, 0) * C(0, 5, 0), "JUGAMOS\nAL ESCONDITE", V(9, 4.5, 0), rgb(44, 62, 104))
				scrawl(props, at(4, 14.4, 0, -1) * C(0, 5, 0), "1 2 3 4 5 6 7...", V(7, 1.6, 0), rgb(44, 62, 104))
			elseif name == "MORGUE" then
				for i = 0, 5 do -- drawers
					for j = 0, 1 do
						part(props, "Drawer", V(3.6, 3.4, 1), at(3.4 + i * 4, -14, 0, 1) * C(0, 2 + j * 3.6, 0), rgb(104, 110, 112), M.Metal)
						part(props, "Handle", V(1.2, 0.2, 0.2), at(3.4 + i * 4, -13.4, 0, 1) * C(0, 2.6 + j * 3.6, 0), DARK, M.Metal, FLAT)
					end
				end
				-- One is open
				part(props, "OpenDrawer", V(3, 0.4, 6.5), at(15.4, -10.6, 0, 1) * C(0, 1.4, 0), rgb(120, 126, 128), M.Metal)
				ellipsoid(props, "Body", V(2.2, 1.3, 5.6), at(15.4, -10.6, 0, 1) * C(0, 2.1, 0), SHEET, M.Fabric)
				prop.gurney(props, at(8, 9, 0.2, -1), true, true)
				prop.gurney(props, at(13, 9.6, -0.1, -1), true)
				closet(20, 13, 0, -1)
				fuse(26, -11)
				fuse(3.4, 12.5)
				fuse(15.4, -7.6, 1.65)
				for _, spot in ipairs({ { 12, -3 }, { 9, 5 }, { 18, -5 } }) do
					stain(props, side * (6 + spot[1]), cz + spot[2], 3.2)
				end
				scrawl(props, at(27.45, -5, -1, 0) * C(0, 6, 0), "UNO DE\nELLOS FALTA", V(9, 4.5, 0))
			elseif name == "ENFERMERÍA" then
				prop.desk(props, at(12, 1.5, -1, 0), 8)
				prop.monitor(props, at(12, 2.6, -1, 0) * C(0, 3.25, 0), "PACIENTE\n000\nVIVO")
				prop.shelf(props, at(6, -13.4, 0, 1), 11)
				prop.shelf(props, at(12, -13.4, 0, 1), 12)
				prop.shelf(props, at(8, 13.4, 0, -1), 13)
				prop.boxes(props, at(21, -12.6), 5)
				closet(16.5, 13, 0, -1)
				fuse(17.5, -12.8)
				fuse(12, -0.8, 3.25)
				fuse(26.4, -5)
			elseif name == "RAYOS X" then
				for i = 0, 3 do -- lit films: the only light in the room
					local film = part(props, "XRay", V(3, 3.8, 0.12), at(5 + i * 4.4, -14.4, 0, 1) * C(0, 5.2, 0), rgb(120, 150, 165), M.Neon, FLAT)
					film.Transparency = 0.35
					part(props, "Bones", V(0.5, 3, 0.05), at(5 + i * 4.4, -14.3, 0, 1) * C(0, 5.2, 0), rgb(20, 28, 34), M.SmoothPlastic, FLAT)
					for j = -1, 1 do
						part(props, "Bones", V(2.2 - math.abs(j) * 0.5, 0.2, 0.05), at(5 + i * 4.4, -14.3, 0, 1) * C(0, 5.4 + j * 0.7, 0),
							rgb(20, 28, 34), M.SmoothPlastic, FLAT)
					end
				end
				local glow = marker(props, "XRayGlow", V(1, 1, 1), at(11, -12.5) * C(0, 5, 0))
				local light = Instance.new("PointLight")
				light.Color = rgb(130, 190, 220)
				light.Range = 12
				light.Brightness = 0.5
				light.Shadows = false
				light.Parent = glow
				prop.gurney(props, at(13, -2, 1, 0), false)
				part(props, "Arm", V(1.2, 9, 1.2), at(13, 3.5) * C(0, 7.4, 0), rgb(130, 134, 130), M.Metal, DECOR)
				part(props, "Tube", V(3, 2, 2), at(13, 1) * C(0, 7.2, 0), rgb(150, 152, 144), M.Metal, DECOR)
				part(props, "Screen", V(5, 7, 0.4), at(6, 8, 0, -1) * C(0, 3.5, 0), rgb(60, 66, 64), M.Metal)
				closet(17, 13, 0, -1)
				fuse(6, 11.5)
				fuse(26.3, -12.5)
				scrawl(props, at(27.45, -6, -1, 0) * C(0, 5.5, 0), "NO ES UN\nHUESO", V(8, 4, 0))
			elseif name == "QUIRÓFANO" then
				part(props, "Table", V(3.4, 0.6, 8), at(14, -2, 1, 0) * C(0, 3.1, 0), STEEL, M.Metal)
				part(props, "Pillar", V(1.4, 2.8, 2), at(14, -2, 1, 0) * C(0, 1.4, 0), DARK, M.Metal)
				for i = 0, 2 do
					local angle = i / 3 * math.pi * 2
					part(props, "SurgicalLamp", V(0.5, 2.2, 2.2), at(14, -2) * C(math.sin(angle) * 1.6, 9.6, math.cos(angle) * 1.6)
						* CFrame.Angles(0, 0, math.pi / 2), rgb(150, 156, 150), M.Metal, ROUND)
				end
				part(props, "LampArm", V(3.4, 0.4, 0.4), at(14, -2) * C(0, 11.4, 0) * CFrame.Angles(0, 0, math.pi / 2), STEEL, M.Metal, ROUND)
				for i = 0, 3 do
					stain(props, side * (6 + 12 + i * 1.6), cz - 4 + (i % 2) * 4, 2.6 + i * 0.4)
				end
				drag(props, V(side * 18, FLOOR + 0.04, cz), V(side * 32, FLOOR + 0.04, cz + 9), 1.6)
				part(props, "Tray", V(3, 0.15, 1.6), at(8.5, -4) * C(0, 3.4, 0), STEEL, M.Metal)
				part(props, "TrayPole", V(3.3, 0.2, 0.2), at(8.5, -4) * C(0, 1.7, 0) * CFrame.Angles(0, 0, math.pi / 2), STEEL, M.Metal, ROUND)
				for i = -2, 2 do
					part(props, "Tool", V(0.1, 0.06, 1), at(8.5 + i * 0.5, -4) * C(0, 3.5, 0), rgb(170, 176, 178), M.Metal, FLAT)
				end
				prop.shelf(props, at(5, -13.4, 0, 1), 21)
				prop.iv(props, at(17, -5))
				prop.curtain(props, at(22, -9, 0, 1), 9)
				closet(12, -13, 0, 1)
				fuse(21, -12.8)
				fuse(8.5, 12.5)
				fuse(3.2, 6)
				scrawl(props, at(13, 14.4, 0, -1) * C(0, 6, 0), "ESTABA DESPIERTO", V(13, 2.5, 0))
			else -- LABORATORIO
				prop.desk(props, at(9, -3, 0, 1), 9)
				prop.desk(props, at(19, -3, 0, 1), 7)
				prop.monitor(props, at(19, -3, 0, 1) * C(0, 3.25, 0), "MUESTRA 9\nSE MUEVE")
				prop.shelf(props, at(5, -13.4, 0, 1), 31)
				prop.shelf(props, at(11, -13.4, 0, 1), 32)
				for i = 0, 2 do -- specimen tanks
					local base = at(4.5 + i * 4, 12.4)
					part(props, "TankBase", V(0.8, 3, 3), base * C(0, 0.4, 0) * CFrame.Angles(0, 0, math.pi / 2), DARK, M.Metal,
						{ Shape = Enum.PartType.Cylinder })
					part(props, "Tank", V(5, 2.7, 2.7), base * C(0, 3.3, 0) * CFrame.Angles(0, 0, math.pi / 2), rgb(70, 120, 84), M.Glass,
						{ Shape = Enum.PartType.Cylinder, Transparency = 0.45 })
					ellipsoid(props, "Specimen", V(1.1, 2.4, 1), base * C(0, 3.1 + i * 0.3, 0), rgb(128, 124, 104), M.SmoothPlastic)
				end
				local glow = marker(props, "TankGlow", V(1, 1, 1), at(8.5, 9.5) * C(0, 4, 0))
				local light = Instance.new("PointLight")
				light.Color = rgb(110, 255, 150)
				light.Range = 11
				light.Brightness = 0.45
				light.Shadows = false
				light.Parent = glow
				closet(18.5, -13, 0, 1)
				fuse(9, -3, 3.25)
				fuse(26.4, -12)
				fuse(17.5, 12.4)
			end
		end
	end
end

local function buildCorridors(map, props, spots)
	for i, z in ipairs({ 14, -10, -40, -70, -94 }) do
		lamp(props, V(0, 12.8, z), i % 2 == 0 and "flicker" or "ward", i == 3)
		marker(spots.patrol, "Patrol", V(1, 1, 1), V(0, FLOOR + 0.5, z))
	end
	for _, side in ipairs({ -1, 1 }) do
		for i, z in ipairs({ 5, -45, -88 }) do
			lamp(props, V(side * 39, 12.8, z), i == 2 and "flicker" or "ward")
			marker(spots.patrol, "Patrol", V(1, 1, 1), V(side * 39, FLOOR + 0.5, z))
		end
		emergency(props, C(side * 43.3, 8.5, -28) * CFrame.Angles(0, side * math.pi / 2, 0))
		emergency(props, C(side * 43.3, 8.5, -106) * CFrame.Angles(0, side * math.pi / 2, 0))
		marker(spots.patrol, "Patrol", V(1, 1, 1), V(side * 26, FLOOR + 0.5, -106))
		marker(spots.hiding, "Closet", V(4.6, 7, 3), CFrame.lookAt(V(side * 42, FLOOR + 3.5, -62), V(0, FLOOR + 3.5, -62)))
	end
	marker(spots.patrol, "Patrol", V(1, 1, 1), V(-20, FLOOR + 0.5, 34))
	marker(spots.patrol, "Patrol", V(1, 1, 1), V(24, FLOOR + 0.5, 32))
	marker(spots.hiding, "Closet", V(4.6, 7, 3), CFrame.lookAt(V(-42, FLOOR + 3.5, 38), V(0, FLOOR + 3.5, 38)))
	marker(spots.hiding, "Closet", V(4.6, 7, 3), CFrame.lookAt(V(27, FLOOR + 3.5, 22), V(27, FLOOR + 3.5, 40)))

	prop.gurney(props, C(-37, FLOOR, -20) * CFrame.Angles(0, 0.08, 0), true, true)
	prop.gurney(props, C(41.6, FLOOR, -72) * CFrame.Angles(0, -0.05, 0), false, true)
	prop.wheelchair(props, C(3.6, FLOOR, -39) * CFrame.Angles(0, 0.4, 0), true)
	prop.wheelchair(props, C(-41, FLOOR, -80) * CFrame.Angles(0, -1.4, 0), true)
	prop.iv(props, C(-4.4, FLOOR, -72))
	prop.boxes(props, C(41, FLOOR, -36) * CFrame.Angles(0, math.pi / 2, 0), 8)
	drag(props, V(1.5, FLOOR + 0.03, -30), V(-0.5, FLOOR + 0.03, -100), 1.8)
	drag(props, V(-0.5, FLOOR + 0.03, -100), V(0, FLOOR + 0.03, -112), 1.8)
	stain(props, 1.5, -29, 4)
	scrawl(props, C(-5.4, 7, -40) * CFrame.Angles(0, -math.pi / 2, 0), "NO CORRAS", V(9, 2.4, 0))
	scrawl(props, C(5.4, 7, -70) * CFrame.Angles(0, math.pi / 2, 0), "VIENE DEL SÓTANO", V(11, 2.2, 0))
	scrawl(props, C(-22, 7, -111.4) * CFrame.Angles(0, math.pi, 0), "LAS PAREDES SE MUEVEN", V(17, 2.4, 0))
	scrawl(props, C(24, 7, -111.4) * CFrame.Angles(0, math.pi, 0), "NO SIGAS LA LUZ AZUL", V(17, 2.4, 0))
	sign(props, C(0, 11.4, -111.3) * CFrame.Angles(0, math.pi, 0), "SÓTANO  ·  ARCHIVO", V(11, 1.6, 0))

	-- Batteries in the wards
	for _, spot in ipairs({ V(30, FLOOR, 24), V(-30, FLOOR, 57), V(39, FLOOR, -20), V(-39, FLOOR, -56),
		V(31, FLOOR, -62), V(-32, FLOOR, -84), V(12, FLOOR, -106) }) do
		battery(spots.batteries, spot)
	end
end

---------------------------------------------------------------------------
-- Exit and gate
---------------------------------------------------------------------------
local function buildExit(map, props)
	local exit = folder(map, "ExitTunnel")
	part(exit, "Floor", V(60, 1, 13), V(75, 0.5, 40), rgb(70, 72, 74), M.Concrete)
	part(exit, "Ceiling", V(60, 1, 13), V(75, 12.5, 40), rgb(54, 56, 58), M.Concrete)
	part(exit, "Wall", V(60, 11, 1), V(75, 6.5, 33.5), rgb(80, 84, 84), M.Concrete)
	part(exit, "Wall", V(60, 11, 1), V(75, 6.5, 46.5), rgb(80, 84, 84), M.Concrete)
	part(exit, "End", V(1, 11, 13), V(104, 6.5, 40), rgb(150, 176, 200), M.Snow)
	ellipsoid(exit, "Snow", V(14, 3, 13), C(100, 1, 40), rgb(206, 216, 226), M.Snow)
	for i = 0, 3 do
		lamp(exit, V(52 + i * 13, 11.9, 40), "ward")
	end
	local outside = marker(exit, "Outside", V(1, 1, 1), C(99, 6, 40))
	local light = Instance.new("PointLight")
	light.Color = rgb(170, 200, 255)
	light.Range = 30
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = outside

	local door = part(map, "ExitDoor", V(0.8, 10, 10), V(44, 6, 40), rgb(88, 92, 94), M.CorrodedMetal)
	door:SetAttribute("Rolls", true) -- MatchServer rolls it up instead of making it vanish
	for i = -4, 4 do
		local slat = part(door, "Slat", V(1, 0.18, 9.9), V(44, 6 + i * 1.1, 40), rgb(60, 64, 66), M.Metal, FLAT)
		slat.Anchored = false
		slat.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = door
		weld.Part1 = slat
		weld.Parent = slat
	end
	-- Siren above the door (HospitalClient turns it on when it opens)
	local siren = part(props, "Siren", V(0.9, 1.1, 0.9), V(43, 11.6, 47), rgb(120, 24, 18), M.Glass, FLAT)
	siren:SetAttribute("Kind", "siren")
	CollectionService:AddTag(siren, "HospitalProp")

	marker(map, "ExitZone", V(8, 11, 12), V(52, 6.5, 40))
	marker(map, "ExitRunTo", V(1, 1, 1), V(100, FLOOR + 0.5, 40))
	marker(map, "FuseBoxSpot", V(3, 4.5, 1), CFrame.lookAt(V(43, FLOOR + 2.75, 26.5), V(0, FLOOR + 2.75, 26.5)))

	local keypad = Instance.new("Model")
	keypad.Name = "Keypad"
	local panel = part(keypad, "Panel", V(1.7, 2.5, 0.35), CFrame.lookAt(V(43.3, 5.4, 32.3), V(0, 5.4, 32.3)), rgb(52, 56, 58), M.Metal)
	keypad.PrimaryPart = panel
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Face"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 80
	gui.LightInfluence = 0.2
	gui.Parent = panel
	local display = Instance.new("TextLabel")
	display.Name = "Display"
	display.Position = UDim2.fromScale(0.1, 0.06)
	display.Size = UDim2.fromScale(0.8, 0.2)
	display.BackgroundColor3 = rgb(12, 20, 16)
	display.TextColor3 = rgb(255, 70, 50)
	display.Font = Enum.Font.Code
	display.TextScaled = true
	display.Text = "---"
	display.Parent = gui
	for i = 0, 8 do
		local key = Instance.new("TextLabel")
		key.Position = UDim2.fromScale(0.12 + (i % 3) * 0.27, 0.32 + math.floor(i / 3) * 0.21)
		key.Size = UDim2.fromScale(0.22, 0.17)
		key.BackgroundColor3 = rgb(80, 86, 86)
		key.TextColor3 = rgb(20, 22, 22)
		key.Font = Enum.Font.GothamBold
		key.TextScaled = true
		key.Text = tostring(i + 1)
		key.Parent = gui
	end
	keypad.Parent = map

	local gate = part(map, "MazeGate", V(10, 9, 0.7), V(0, 5.5, -112), rgb(58, 60, 62), M.CorrodedMetal)
	for i = -4, 4 do
		local bar = part(gate, "Bar", V(0.35, 9, 1), V(i * 1.12, 5.5, -112), rgb(42, 44, 46), M.Metal, FLAT)
		bar.Anchored = false
		bar.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = gate
		weld.Part1 = bar
		weld.Parent = bar
	end
end

---------------------------------------------------------------------------
-- Maze: floor, ceiling and outer walls (the inner walls are drawn on every match)
---------------------------------------------------------------------------
local function buildMazeShell(map)
	local shell = folder(map, "MazeShell")
	local z1, z0 = MAZE_Z - 0.5, MAZE_Z - N * CELL
	-- Each quarter has a different floor: it helps you know where you are
	local floors = {
		{ -1, 1, rgb(56, 54, 50), M.Concrete }, { 1, 1, rgb(58, 44, 36), M.CorrodedMetal },
		{ -1, -1, rgb(44, 54, 50), M.CeramicTiles }, { 1, -1, rgb(40, 42, 52), M.Cobblestone },
	}
	local depth = (z1 - z0) / 2
	for _, q in ipairs(floors) do
		part(shell, "Floor", V(HALF + 0.5, 1, depth), V(q[1] * (HALF + 0.5) / 2, 0.5, (z0 + z1) / 2 + q[2] * depth / 2), q[3], q[4])
	end
	part(shell, "Ceiling", V(HALF * 2 + 1, 1, z1 - z0), V(0, MAZE_TOP + 0.5, (z0 + z1) / 2), rgb(30, 31, 32), M.Concrete)
	local color = rgb(92, 92, 88)
	part(shell, "Wall", V(1, 11, N * CELL + 1), V(-HALF, 6.5, (z0 + MAZE_Z) / 2), color, M.Concrete)
	part(shell, "Wall", V(1, 11, N * CELL + 1), V(HALF, 6.5, (z0 + MAZE_Z) / 2), color, M.Concrete)
	part(shell, "Wall", V(HALF * 2 + 1, 11, 1), V(0, 6.5, z0), color, M.Concrete)
	for _, side in ipairs({ -1, 1 }) do -- the part of the maze that is wider than the building
		if HALF > 44 then
			part(shell, "Wall", V(HALF - 44, 11, 1), V(side * (HALF + 44) / 2, 6.5, MAZE_Z), color, M.Concrete)
		end
	end
end

function BuildHospital.build()
	local map = Instance.new("Model")
	map.Name = "Hospital"
	map:SetAttribute("Mission", "Hospital")
	map.WorldPivot = C(0, 0, 0)

	local props = folder(map, "Props")
	local spots = {
		fuses = folder(map, "FuseSpawns"),
		hiding = folder(map, "HidingSpots"),
		patrol = folder(map, "PatrolPoints"),
		batteries = folder(map, "BatteryPickups"),
	}
	folder(map, "Encuentros")
	folder(map, "RecordSpots")
	folder(map, "MovingWalls")
	folder(map, "Maze")

	buildShell(map)
	buildReception(map, props)
	buildRooms(map, props, spots)
	buildCorridors(map, props, spots)
	buildExit(map, props)
	buildMazeShell(map)

	local spawns = folder(map, "PlayerSpawns")
	for i, x in ipairs({ -6, -2, 2, 6 }) do
		marker(spawns, "Spawn" .. i, V(2, 0.2, 2), C(x, FLOOR + 0.1, 51))
	end
	-- Where you come back if you still have lives (MatchServer picks the one farthest from the creature)
	local respawns = folder(map, "RespawnPoints")
	for i, position in ipairs({ V(-6, 0, 50), V(-26, 0, 30), V(39, 0, 10), V(-39, 0, -95), V(39, 0, -95), V(0, 0, -92) }) do
		marker(respawns, "Respawn" .. i, V(2, 0.2, 2), C(position + V(0, FLOOR + 0.1, 0)))
	end
	marker(map, "CreatureSpawn", V(2, 1, 2), V(0, FLOOR + 0.5, -106))
	return map
end

---------------------------------------------------------------------------
-- A different maze for every match
---------------------------------------------------------------------------
local PHRASES = {
	"YA PASASTE\nPOR AQUÍ", "NO MIRES\nATRÁS", "ESTÁ DETRÁS", "VUELVE", "EL CÓDIGO\nNO SIRVE", "NOS TAPÓ\nLOS OJOS",
	"SIGUE\nCONTANDO", "¿OYES ESO?", "NO ES UN\nPACIENTE", "PERDÓNAME", "ERA LA OTRA\nPUERTA", "APAGA LA LUZ",
}
local DIRECTIONS = { { 0, 1 }, { 1, 0 }, { 0, -1 }, { -1, 0 } } -- { column, row }; row 1 is next to the gate

function BuildHospital.populate(map, seed)
	local rng = seed and Random.new(seed) or Random.new()
	local origin = map:GetPivot()
	local maze = map:FindFirstChild("Maze")
	if not maze then
		return
	end

	local function id(column, row)
		return (row - 1) * N + column
	end
	local function inside(column, row)
		return column >= 1 and column <= N and row >= 1 and row <= N
	end
	local function edge(a, b)
		return math.min(a, b) * 1000 + math.max(a, b)
	end
	-- Center of a cell, on the floor (map coordinates)
	local function center(column, row)
		return V((column - (N + 1) / 2) * CELL, FLOOR, MAZE_Z - (row - 0.5) * CELL)
	end
	local function shuffle(list)
		for i = #list, 2, -1 do
			local j = rng:NextInteger(1, i)
			list[i], list[j] = list[j], list[i]
		end
		return list
	end

	-- 1) A maze where every cell is reachable (depth-first)
	local open = {}
	local entrance = { (N + 1) / 2, 1 }
	local visited = { [id(entrance[1], 1)] = true }
	local stack = { entrance }
	while #stack > 0 do
		local cell = stack[#stack]
		local moved = false
		for _, d in ipairs(shuffle(table.clone(DIRECTIONS))) do
			local c, r = cell[1] + d[1], cell[2] + d[2]
			if inside(c, r) and not visited[id(c, r)] then
				visited[id(c, r)] = true
				open[edge(id(cell[1], cell[2]), id(c, r))] = true
				table.insert(stack, { c, r })
				moved = true
				break
			end
		end
		if not moved then
			table.remove(stack)
		end
	end

	-- 2) Extra openings: loops to dodge the creature
	local closed = {}
	for r = 1, N do
		for c = 1, N do
			for _, d in ipairs({ { 1, 0 }, { 0, 1 } }) do
				if inside(c + d[1], r + d[2]) and not open[edge(id(c, r), id(c + d[1], r + d[2]))] then
					table.insert(closed, { a = { c, r }, b = { c + d[1], r + d[2] } })
				end
			end
		end
	end
	shuffle(closed)
	for _ = 1, math.min(MAZE.ExtraOpenings or 14, #closed) do
		local w = table.remove(closed)
		open[edge(id(w.a[1], w.a[2]), id(w.b[1], w.b[2]))] = true
	end

	-- 3) Distance from the entrance and dead ends
	local distance = { [id(entrance[1], 1)] = 0 }
	local queue, head = { entrance }, 1
	while queue[head] do
		local cell = queue[head]
		head = head + 1
		for _, d in ipairs(DIRECTIONS) do
			local c, r = cell[1] + d[1], cell[2] + d[2]
			if inside(c, r) and open[edge(id(cell[1], cell[2]), id(c, r))] and not distance[id(c, r)] then
				distance[id(c, r)] = distance[id(cell[1], cell[2])] + 1
				table.insert(queue, { c, r })
			end
		end
	end
	local cells = {}
	for r = 1, N do
		for c = 1, N do
			local ways, wayOut, back = 0, nil, nil
			for _, d in ipairs(DIRECTIONS) do
				local isOpen = inside(c + d[1], r + d[2]) and open[edge(id(c, r), id(c + d[1], r + d[2]))]
				if isOpen then
					ways = ways + 1
					wayOut = wayOut or d
				end
			end
			-- A closed side to lean things against, better the one opposite to the way in
			for _, d in ipairs(DIRECTIONS) do
				local isOpen = inside(c + d[1], r + d[2]) and open[edge(id(c, r), id(c + d[1], r + d[2]))]
				if not isOpen and not (c == entrance[1] and r == 1) then
					if not back or (wayOut and d[1] == -wayOut[1] and d[2] == -wayOut[2]) then
						back = d
					end
				end
			end
			if back then
				table.insert(cells, {
					c = c, r = r, ways = ways, back = back, used = false,
					distance = distance[id(c, r)] or 0, order = rng:NextNumber(),
				})
			end
		end
	end
	local taken = {}
	-- Picks count cells: dead ends first, far enough from the entrance and from each other
	local function pick(count, minDistance, separation, preferFar)
		local list = {}
		for pass = 1, 3 do
			local options = {}
			for _, cell in ipairs(cells) do
				if not cell.used and cell.distance >= minDistance and (pass > 1 or cell.ways == 1) then
					table.insert(options, cell)
				end
			end
			table.sort(options, function(a, b)
				if preferFar and a.distance ~= b.distance then
					return a.distance > b.distance
				end
				return a.order < b.order
			end)
			for _, cell in ipairs(options) do
				if #list >= count then
					return list
				end
				local ok = not cell.used
				for _, other in ipairs(list) do
					if pass < 3 and math.abs(other.c - cell.c) + math.abs(other.r - cell.r) < separation then
						ok = false
					end
				end
				if ok then
					cell.used = true
					taken[id(cell.c, cell.r)] = true
					table.insert(list, cell)
				end
			end
		end
		return list
	end
	-- Against the closed side of the cell, looking toward the corridor
	local function against(cell, gap)
		local back = V(cell.back[1], 0, -cell.back[2])
		local position = center(cell.c, cell.r) + back * (CELL / 2 - 0.5 - gap)
		return origin * CFrame.lookAt(position, position - back)
	end

	local props = folder(maze, "MazeProps")
	-- Records: the goal
	for i, cell in ipairs(pick(math.clamp(math.floor((Config.Mission and Config.Mission.Records) or 3), 1, 5), 4, 5, true)) do
		local base = against(cell, 1.7)
		part(props, "RecordTable", V(3.2, 0.3, 2), base * C(0, 2.7, 0), STEEL, M.Metal)
		for _, x in ipairs({ -1.4, 1.4 }) do
			part(props, "RecordLeg", V(0.2, 2.6, 1.8), base * C(x, 1.3, 0), DARK, M.Metal, DECOR)
		end
		marker(map.RecordSpots, "Record" .. i, V(1, 1, 1), base * C(0, 3.35, 0))
		scrawl(props, base * C(0, 7, 1.62), "EXPEDIENTE " .. i, V(6, 1.4, 0))
	end
	-- Closets
	for _, cell in ipairs(pick(5, 2, 4)) do
		marker(map.HidingSpots, "Closet", V(4.6, 7, 3), against(cell, 1.6) * C(0, 3.5, 0))
	end
	-- The Musguero (its model faces +Z)
	for _, cell in ipairs(pick(2, 5, 5)) do
		marker(map.Encuentros, "Musguero", V(1, 1, 1), against(cell, 1.4) * CFrame.Angles(0, math.pi, 0))
	end
	-- Figures under sheets
	for _, cell in ipairs(pick(6, 1, 3)) do
		prop.watcher(props, against(cell, 1.6) * CFrame.Angles(0, math.pi + rng:NextNumber(-0.4, 0.4), 0)) -- facing the wall
	end
	for _, cell in ipairs(pick(4, 1, 3)) do
		prop.gurney(props, against(cell, 1.9) * CFrame.Angles(0, math.pi / 2, 0), rng:NextNumber() < 0.6)
	end
	for _, cell in ipairs(pick(3, 1, 3)) do
		prop.boxes(props, against(cell, 1.5), rng:NextInteger(1, 999))
	end
	for _, cell in ipairs(pick(8, 1, 2)) do
		scrawl(props, against(cell, 0) * C(0, 5.5, -0.04), PHRASES[rng:NextInteger(1, #PHRASES)], V(7, 4, 0), rgb(120, 30, 24))
	end
	for _, cell in ipairs(pick(6, 1, 3)) do
		battery(map.BatteryPickups, origin * center(cell.c, cell.r))
	end
	-- Traps: they fire once per player
	for _, cell in ipairs(pick(2, 4, 4)) do
		local trap = marker(props, "Trap", V(7, 7, 7), origin * C(center(cell.c, cell.r) + V(0, 3.5, 0)))
		trap.CanTouch = true
		trap:SetAttribute("Profile", "Trampa")
		CollectionService:AddTag(trap, "JumpscareTrigger")
	end
	for i, cell in ipairs(pick(5, 1, 3)) do
		emergency(props, against(cell, 0.2) * C(0, 8.4, 0))
		if i <= 3 then
			stainAt(props, origin * C(center(cell.c, cell.r)) * CFrame.Angles(0, cell.c, 0), 5)
		end
	end

	-- 4) Moving walls: only closed sides where nothing leans. Opening one never blocks a way.
	local moving = {}
	local movingCount = 0
	for _, w in ipairs(closed) do
		if movingCount >= (MAZE.MovingWalls or 10) then
			break
		end
		if not taken[id(w.a[1], w.a[2])] and not taken[id(w.b[1], w.b[2])] then
			moving[edge(id(w.a[1], w.a[2]), id(w.b[1], w.b[2]))] = true
			movingCount = movingCount + 1
		end
	end

	-- 5) The walls, in as few parts as possible
	local tones = { rgb(98, 98, 92), rgb(88, 96, 90), rgb(104, 92, 82), rgb(86, 90, 100) }
	local function mazeWall(parent, name, a, b, along, fixed)
		local length, middle = b - a, (a + b) / 2
		local size, position
		if along == "x" then
			size, position = V(length, 11, 1), V(middle, FLOOR + 5.5, fixed)
		else
			size, position = V(1, 11, length), V(fixed, FLOOR + 5.5, middle)
		end
		return part(parent, name, size, origin * C(position), tones[rng:NextInteger(1, #tones)],
			name == "MovingWall" and M.CorrodedMetal or M.Concrete)
	end
	-- Rows of walls between row r and r + 1 (they run along X)
	local x0 = -HALF
	for r = 1, N - 1 do
		local start = nil
		for c = 1, N + 1 do
			local key = c <= N and edge(id(c, r), id(c, r + 1))
			local solid = c <= N and not open[key] and not moving[key]
			if solid and not start then
				start = c
			elseif not solid and start then
				mazeWall(maze, "MazeWall", x0 + (start - 1) * CELL - 0.5, x0 + (c - 1) * CELL + 0.5, "x", MAZE_Z - r * CELL)
				start = nil
			end
			if key and moving[key] then
				mazeWall(map.MovingWalls, "MovingWall", x0 + (c - 1) * CELL + 0.5, x0 + c * CELL - 0.5, "x", MAZE_Z - r * CELL)
			end
		end
	end
	for c = 1, N - 1 do
		local start = nil
		for r = 1, N + 1 do
			local key = r <= N and edge(id(c, r), id(c + 1, r))
			local solid = r <= N and not open[key] and not moving[key]
			if solid and not start then
				start = r
			elseif not solid and start then
				mazeWall(maze, "MazeWall", MAZE_Z - (r - 1) * CELL - 0.48, MAZE_Z - (start - 1) * CELL + 0.48, "z", x0 + c * CELL)
				start = nil
			end
			if key and moving[key] then
				mazeWall(map.MovingWalls, "MovingWall", MAZE_Z - r * CELL + 0.5, MAZE_Z - (r - 1) * CELL - 0.5, "z", x0 + c * CELL)
			end
		end
	end

	-- 6) Where the creature walks inside the maze
	for r = 2, N, 3 do
		for c = 2, N, 3 do
			local point = marker(map.PatrolPoints, "MazePatrol", V(1, 1, 1), origin * C(center(c, r) + V(0, 0.5, 0)))
			point:SetAttribute("Maze", true)
		end
	end
end

return BuildHospital
