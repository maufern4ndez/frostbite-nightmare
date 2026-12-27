--[[
	MissionServer  ·  Script  ·  ServerScriptService  ·  Phase 6
	What has to be done in the hospital, step by step:
	  1. FuseServer: the fuses bring the power back (map attribute PowerOn).
	  2. The basement gate goes up (MazeOpen). In the dark maze there are patient records:
	     each one gives a digit of the code. Every so often some walls move.
	  3. The code goes into the keypad next to the exit. A wrong one rings and the creature
	     hears it.
	  4. The shutter goes up (ExitOpen, which MatchServer moves): run.
	It also handles the glow sticks (on any map) and the P.A. announcements.
	Contract with the other scripts (attributes):
	  · Map: Stage (1 to 4), PowerOn, MazeOpen, RecordsFound, RecordsTotal and Clues (the
	    digits found, for example "4 _ 7"). The whole code is never sent to the clients.
	  · Player: Objective (from stage 2 on) and Glowsticks (how many they have left).
	  · Remotes (ReplicatedStorage > HospitalRemotes): Announce, ShowRecord, OpenKeypad and
	    KeypadResult (to the client); TryCode and DropGlowstick (from the client).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local MISSION = Config.Mission or {}
local MAZE = Config.Maze or {}
local STICKS = Config.Glowsticks or {}
local SOUNDS = Config.Sounds or {}

local KEYPAD_DISTANCE = 14
local STICK_COLORS = {
	Color3.fromRGB(120, 255, 90), Color3.fromRGB(255, 120, 60), Color3.fromRGB(235, 90, 255), Color3.fromRGB(255, 230, 80),
}

---------------------------------------------------------------------------
-- Channels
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
local noiseEvent = getOrCreate(ServerStorage, "BindableEvent", "CreatureNoise")
local matchesFolder = getOrCreate(workspace, "Folder", "Matches")
local remotes = getOrCreate(ReplicatedStorage, "Folder", "HospitalRemotes")
local announceRemote = getOrCreate(remotes, "RemoteEvent", "Announce")
local recordRemote = getOrCreate(remotes, "RemoteEvent", "ShowRecord")
local openKeypad = getOrCreate(remotes, "RemoteEvent", "OpenKeypad")
local keypadResult = getOrCreate(remotes, "RemoteEvent", "KeypadResult")
local tryCode = getOrCreate(remotes, "RemoteEvent", "TryCode")
local dropGlowstick = getOrCreate(remotes, "RemoteEvent", "DropGlowstick")

local rng = Random.new()
local states = {} -- [map] = mission of that match

---------------------------------------------------------------------------
-- Utilities
---------------------------------------------------------------------------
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

local function getRoot(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart")
end

local function notifyAll(map, words, except)
	for _, player in ipairs(playersIn(map)) do
		if player ~= except then
			notifyRemote:FireClient(player, words)
		end
	end
end

local function announce(map, words)
	for _, player in ipairs(playersIn(map)) do
		announceRemote:FireClient(player, words)
	end
end

local function playAt(target, id, volume, speed, range, seconds, start)
	local sound = Instance.new("Sound")
	sound.SoundId = id or ""
	sound.Volume = volume
	sound.PlaybackSpeed = speed or 1
	sound.RollOffMinDistance = 12
	sound.RollOffMaxDistance = range or 120
	sound.TimePosition = start or 0
	sound.Parent = target
	sound:Play()
	task.delay(seconds or 8, function()
		if sound.Parent then
			TweenService:Create(sound, TweenInfo.new(0.6), { Volume = 0 }):Play()
			task.wait(0.7)
			sound:Destroy()
		end
	end)
	return sound
end

local function hideMarker(part)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

---------------------------------------------------------------------------
-- What the records say
---------------------------------------------------------------------------
local RECORDS = {
	{ "PACIENTE 000 · INGRESO",
		"24 de diciembre. Lo encontraron en la nieve, sin ropa y sin nombre. Temperatura corporal: 4 grados.\n\nRespira.\n\nLa enfermera de noche jura que la llamó con la voz de su hijo." },
	{ "PACIENTE 000 · DÍA 6",
		"Ha crecido once centímetros desde el martes. Rechaza la comida.\n\nTuvimos que quitar los espejos. No le gusta la luz: cuando alguien le apunta con una linterna, deja de fingir que duerme." },
	{ "PACIENTE 000 · DÍA 13",
		"Faltan tres pacientes de la planta. Las puertas estaban cerradas por dentro.\n\nHemos encontrado sus batas dobladas, muy bien colocadas, debajo de la cama del 000." },
	{ "ORDEN DE TRASLADO",
		"Se traslada al paciente 000 al archivo del sótano. Las paredes móviles deberían confundirlo.\n\nQue nadie baje solo. Que nadie conteste si oye su propio nombre." },
	{ "ÚLTIMA NOTA",
		"Ya no quedamos nadie que lo vigile. He cambiado el código de la salida y lo he repartido entre los expedientes.\n\nSi estás leyendo esto, no corras.\n\nLe gusta que corran." },
}

---------------------------------------------------------------------------
-- Objective
---------------------------------------------------------------------------
local function objectiveText(state)
	if state.stage == 2 then
		if not state.map:GetAttribute("MazeOpen") then
			return "La reja del SÓTANO se está abriendo, al fondo del pasillo"
		end
		return "Busca los expedientes en el laberinto del SÓTANO  ·  " .. state.found .. "/" .. #state.code
			.. "  ·  código: " .. state.map:GetAttribute("Clues")
	elseif state.stage == 3 then
		return "Código: " .. state.map:GetAttribute("Clues") .. "  ·  vuelve a RECEPCIÓN y márcalo junto a la SALIDA"
	elseif state.stage == 4 then
		return "¡LA SALIDA SE ESTÁ ABRIENDO! ¡CORRE!"
	end
	return nil
end

local function updateObjectives(state)
	local words = objectiveText(state)
	if words then
		for _, player in ipairs(playersIn(state.map)) do
			player:SetAttribute("Objective", words)
		end
	end
end

local function progress(state)
	state.progressAt = os.clock()
	state.hints = 0
end

local function setStage(state, stage)
	state.stage = stage
	state.map:SetAttribute("Stage", stage)
	progress(state)
	updateObjectives(state)
end

---------------------------------------------------------------------------
-- 2) The basement
---------------------------------------------------------------------------
local function openGate(state)
	local map = state.map
	setStage(state, 2)
	announce(map, "Energía restablecida. El archivo del sótano está abierto. No baje solo.")
	task.wait(1.5)
	if state.ended then
		return
	end
	local gate = map:FindFirstChild("MazeGate")
	local seconds = MISSION.GateSeconds or 6
	if gate then
		playAt(gate, SOUNDS.Shutter, 2.5, 0.8, 260, seconds + 1, 3)
		TweenService:Create(gate, TweenInfo.new(seconds, Enum.EasingStyle.Linear), {
			CFrame = gate.CFrame + Vector3.new(0, gate.Size.Y - 0.4, 0),
		}):Play()
		task.wait(seconds)
	end
	if state.ended then
		return
	end
	map:SetAttribute("MazeOpen", true)
	state.nextShift = os.clock() + (MAZE.ShiftSeconds or 45)
	progress(state)
	updateObjectives(state)
	notifyAll(map, "El sótano está abierto. Usa barras de luz para no perderte")
end

local function onRecord(state, index, model, player)
	if state.ended or state.read[index] or not isPlaying(player, state.map) or player:GetAttribute("Hidden") == true then
		return
	end
	local root = getRoot(player)
	if not root or (root.Position - model:GetPivot().Position).Magnitude > 16 then
		return
	end
	state.read[index] = true
	state.found = state.found + 1
	local clues = {}
	for i = 1, #state.code do
		clues[i] = state.read[i] and tostring(state.code[i]) or "_"
	end
	state.map:SetAttribute("Clues", table.concat(clues, " "))
	state.map:SetAttribute("RecordsFound", state.found)
	local entry = state.texts[index]
	recordRemote:FireClient(player, entry[1], entry[2], index, state.code[index])
	notifyAll(state.map, player.DisplayName .. " ha encontrado un expediente: la cifra " .. index .. " es " .. state.code[index], player)
	noiseEvent:Fire(root.Position, 30, state.map)
	model:Destroy()
	if state.found >= #state.code then
		setStage(state, 3)
		task.delay(10, function() -- once the sheet they are reading is gone
			if not state.ended and state.stage == 3 then
				announce(state.map, "El paciente cero cero cero ha abandonado su habitación.")
			end
		end)
	else
		progress(state)
		updateObjectives(state)
	end
end

local function buildRecords(state)
	local spots = state.map:FindFirstChild("RecordSpots")
	local list = spots and spots:GetChildren() or {}
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	local folder = Instance.new("Folder")
	folder.Name = "Records"
	folder.Parent = state.map
	-- The story in order, choosing which chapters appear
	local chosen = {}
	for i = 1, #RECORDS do
		chosen[i] = i
	end
	while #chosen > #list do
		table.remove(chosen, rng:NextInteger(1, #chosen))
	end
	for index, spot in ipairs(list) do
		hideMarker(spot)
		state.code[index] = rng:NextInteger(1, 9)
		state.texts[index] = RECORDS[chosen[index]]
		local model = Instance.new("Model")
		model.Name = "Expediente" .. index
		local base = spot.CFrame * CFrame.new(0, -0.42, 0)
		local function sheet(name, size, offset, color, material)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = base * offset
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.Color = color
			p.Material = material
			p.Parent = model
			return p
		end
		local cover = sheet("Folder", Vector3.new(1.7, 0.1, 1.25), CFrame.Angles(0, 0.2, 0), Color3.fromRGB(150, 118, 66), Enum.Material.Cardboard)
		sheet("Paper", Vector3.new(1.5, 0.06, 1.1), CFrame.new(0.05, 0.08, 0) * CFrame.Angles(0, 0.12, 0), Color3.fromRGB(214, 208, 188), Enum.Material.SmoothPlastic)
		model.PrimaryPart = cover
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 214, 150)
		light.Range = 9
		light.Brightness = 0.7
		light.Shadows = false
		light.Parent = cover
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Leer"
		prompt.ObjectText = "Expediente " .. index
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = MISSION.RecordHoldDuration or 0.8
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = cover
		prompt.Triggered:Connect(function(player)
			onRecord(state, index, model, player)
		end)
		model.Parent = folder
	end
	local clues = {}
	for i = 1, #state.code do
		clues[i] = "_"
	end
	state.map:SetAttribute("Clues", table.concat(clues, " "))
	state.map:SetAttribute("RecordsFound", 0)
	state.map:SetAttribute("RecordsTotal", #state.code)
end

---------------------------------------------------------------------------
-- 3) Keypad
---------------------------------------------------------------------------
local function setDisplay(state, words, color)
	local panel = state.keypad
	local face = panel and panel:FindFirstChild("Face")
	local display = face and face:FindFirstChild("Display")
	if display then
		display.Text = words
		display.TextColor3 = color
	end
end

local RED, GREEN = Color3.fromRGB(255, 70, 50), Color3.fromRGB(90, 255, 120)

local function setupKeypad(state)
	local model = state.map:FindFirstChild("Keypad")
	local panel = model and model:FindFirstChild("Panel")
	if not panel then
		return
	end
	state.keypad = panel
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Marcar código"
	prompt.ObjectText = "Teclado de la salida"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
	state.keypadPrompt = prompt
	setDisplay(state, "OFF", RED)
	prompt.Triggered:Connect(function(player)
		if state.ended or not isPlaying(player, state.map) or player:GetAttribute("Hidden") == true then
			return
		end
		if state.stage < 2 then
			notifyRemote:FireClient(player, "No hay corriente: primero coloca los fusibles")
		elseif state.stage < 3 then
			-- Not before: with two digits the third one could be guessed, skipping the maze
			notifyRemote:FireClient(player, "Faltan cifras: están en los expedientes del SÓTANO")
		elseif state.stage < 4 then
			openKeypad:FireClient(player, #state.code, state.map:GetAttribute("Clues"), panel.Position)
		end
	end)
end

local function openExit(state)
	setStage(state, 4)
	setDisplay(state, "ABRE", GREEN)
	if state.keypadPrompt then
		state.keypadPrompt.Enabled = false
	end
	state.map:SetAttribute("ExitOpen", true) -- MatchServer rolls up the shutter
	-- To everyone: whoever else had the keypad open needs their hands free to run
	for _, player in ipairs(playersIn(state.map)) do
		keypadResult:FireClient(player, true)
	end
	announce(state.map, "Salida desbloqueada. Corre.")
	if state.keypad then
		playAt(state.keypad, SOUNDS.Alarm, 1.1, 1, 300, 60)
		noiseEvent:Fire(state.keypad.Position, 200, state.map)
	end
end

local lastTry = {} -- [player] = last attempt

tryCode.OnServerEvent:Connect(function(player, code)
	if type(code) ~= "string" or #code > 8 or player:GetAttribute("Hidden") == true then
		return
	end
	local now = os.clock()
	if now - (lastTry[player] or 0) < 1 then
		return
	end
	lastTry[player] = now
	for map, state in pairs(states) do
		if isPlaying(player, map) and not state.ended and state.stage == 3 and state.keypad then
			local root = getRoot(player)
			if not root or (root.Position - state.keypad.Position).Magnitude > KEYPAD_DISTANCE then
				return
			end
			if code == table.concat(state.code) then
				openExit(state)
			else
				keypadResult:FireClient(player, false)
				setDisplay(state, "ERROR", RED)
				playAt(state.keypad, SOUNDS.Alarm, 0.8, 1.25, 160, 1.6)
				noiseEvent:Fire(state.keypad.Position, MISSION.WrongCodeNoise or 120, map)
				notifyAll(map, "Código incorrecto... y algo lo ha oído")
				task.delay(2, function()
					if not state.ended and state.stage < 4 then
						setDisplay(state, "---", RED)
					end
				end)
			end
			return
		end
	end
end)

---------------------------------------------------------------------------
-- Walls that move
---------------------------------------------------------------------------
local function someoneNear(state, position, distance)
	local function near(point)
		return Vector3.new(point.X - position.X, 0, point.Z - position.Z).Magnitude < distance
	end
	for _, player in ipairs(playersIn(state.map)) do
		local root = getRoot(player)
		if root and near(root.Position) then
			return true
		end
	end
	local creature = state.map:FindFirstChild("Acechador")
	return creature ~= nil and creature.PrimaryPart ~= nil and near(creature.PrimaryPart.Position)
end

local function shiftWalls(state)
	local folder = state.map:FindFirstChild("MovingWalls")
	local list = folder and folder:GetChildren() or {}
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	local moved = 0
	for _, part in ipairs(list) do
		if moved >= 3 then
			break
		end
		local home = state.walls[part]
		if not home then
			home = part.CFrame
			state.walls[part] = home
		end
		-- Never with someone next to it: they would be crushed or trapped
		if not someoneNear(state, home.Position, 12) then
			moved = moved + 1
			local sink = part:GetAttribute("Sunk") ~= true
			part:SetAttribute("Sunk", sink)
			playAt(part, SOUNDS.Scrape, 2, 0.8, 110, 4, 3)
			TweenService:Create(part, TweenInfo.new(4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
				CFrame = sink and home - Vector3.new(0, part.Size.Y + 0.3, 0) or home,
			}):Play()
		end
	end
	return moved
end

---------------------------------------------------------------------------
-- Hints and ambience, once per second
---------------------------------------------------------------------------
local HINTS = {
	{ "Los fusibles brillan un poco. Revise debajo de las camas y junto a los armarios.",
		"Atención. Quedan fusibles por colocar. La oscuridad no es su amiga." },
	{ "Los expedientes están en los rincones más alejados del archivo.",
		"Marque su camino con barras de luz. Las paredes no recuerdan dónde estaban." },
	{ "El teclado está junto a la salida, en recepción. Él también sabe dónde está.",
		"No deje de moverse. Vuelva a recepción." },
	{ "Corra." },
}

local function step(state)
	local now = os.clock()
	if #playersIn(state.map) == 0 then
		state.progressAt = now
		return
	end
	if state.map:GetAttribute("MazeOpen") and state.stage < 4 and state.nextShift and now >= state.nextShift then
		state.nextShift = now + (MAZE.ShiftSeconds or 45) * rng:NextNumber(0.8, 1.25)
		if shiftWalls(state) > 0 and not state.toldWalls then
			state.toldWalls = true
			notifyAll(state.map, "Las paredes se han movido...")
		end
	end
	local wait = MISSION.HintSeconds or 0
	if wait > 0 and now - state.progressAt > wait * (state.hints + 1) then
		state.hints = state.hints + 1
		local list = HINTS[state.stage]
		announce(state.map, list[(state.hints - 1) % #list + 1])
	end
end

---------------------------------------------------------------------------
-- Matches
---------------------------------------------------------------------------
local function setupMap(map)
	if states[map] or not map:IsA("Model") or map:GetAttribute("Mission") ~= "Hospital" then
		return
	end
	local state = {
		map = map, stage = 1, code = {}, texts = {}, read = {}, found = 0, walls = {},
		ended = false, progressAt = os.clock(), hints = 0,
	}
	states[map] = state
	map:SetAttribute("Stage", 1)
	buildRecords(state)
	setupKeypad(state)

	map:GetAttributeChangedSignal("PowerOn"):Connect(function()
		if map:GetAttribute("PowerOn") == true and state.stage == 1 then
			setDisplay(state, "---", RED)
			openGate(state)
		end
	end)
	local function onState()
		local mapState = map:GetAttribute("State")
		if mapState == "running" and not state.started then
			state.started = true
			state.progressAt = os.clock()
			task.delay(6, function()
				if not state.ended then
					announce(map, "Bienvenidos al Hospital San Escarcha. El horario de visitas terminó hace once años.")
				end
			end)
		elseif mapState == "ended" then
			state.ended = true
		end
	end
	map:GetAttributeChangedSignal("State"):Connect(onState)
	onState()
	task.spawn(function()
		while not state.ended and map.Parent do
			local ok, err = pcall(step, state)
			if not ok then
				warn("[MissionServer] " .. tostring(err))
			end
			task.wait(1)
		end
	end)
end

matchesFolder.ChildAdded:Connect(setupMap)
for _, map in ipairs(matchesFolder:GetChildren()) do
	setupMap(map)
end
matchesFolder.ChildRemoved:Connect(function(map)
	if states[map] then
		states[map].ended = true
		states[map] = nil
	end
end)

---------------------------------------------------------------------------
-- Glow sticks
---------------------------------------------------------------------------
local lastDrop = {}  -- [player] = last one dropped
local stickMatch = {} -- [player] = match their glow sticks belong to (they aren't refilled on coming back)

dropGlowstick.OnServerEvent:Connect(function(player)
	local now = os.clock()
	local left = player:GetAttribute("Glowsticks") or 0
	if player:GetAttribute("InMatch") ~= true or player:GetAttribute("Hidden") == true or now - (lastDrop[player] or 0) < 0.4 then
		return
	end
	if left <= 0 then
		notifyRemote:FireClient(player, "No te quedan barras de luz")
		return
	end
	local root = getRoot(player)
	local map = nil
	for _, candidate in ipairs(matchesFolder:GetChildren()) do
		if isPlaying(player, candidate) then
			map = candidate
		end
	end
	if not root or not map then
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { map }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -14, 0), params)
	if not hit then
		return
	end
	lastDrop[player] = now
	player:SetAttribute("Glowsticks", left - 1)
	local color = STICK_COLORS[player.UserId % #STICK_COLORS + 1]
	local stick = Instance.new("Part")
	stick.Name = "BarraDeLuz"
	stick.Shape = Enum.PartType.Cylinder
	stick.Size = Vector3.new(1.3, 0.2, 0.2)
	stick.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	stick.Anchored = true
	stick.CanCollide = false
	stick.CanQuery = false
	stick.CanTouch = false
	stick.CastShadow = false
	stick.Color = color
	stick.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = STICKS.Range or 11
	light.Brightness = STICKS.Brightness or 0.9
	light.Shadows = false
	light.Parent = stick
	stick.Parent = map
	playAt(stick, "rbxasset://sounds/volume_slider.ogg", 0.5, 1.8, 40, 2)
end)

---------------------------------------------------------------------------
-- Players
---------------------------------------------------------------------------
local function onPlayerAdded(player)
	player:SetAttribute("Glowsticks", 0)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		if player:GetAttribute("InMatch") ~= true then
			return
		end
		local id = player:GetAttribute("MatchId")
		if stickMatch[player] ~= id then
			stickMatch[player] = id
			player:SetAttribute("Glowsticks", STICKS.PerMatch or 0)
		end
		for map, state in pairs(states) do
			if isPlaying(player, map) then
				local words = objectiveText(state)
				if words then
					-- After FuseServer, which clears the objective on the way in and out
					task.defer(function()
						if isPlaying(player, map) then
							player:SetAttribute("Objective", objectiveText(state) or words)
						end
					end)
				end
			end
		end
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end
Players.PlayerRemoving:Connect(function(player)
	lastTry[player] = nil
	lastDrop[player] = nil
	stickMatch[player] = nil
end)
