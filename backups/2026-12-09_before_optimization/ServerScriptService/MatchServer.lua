--[[
	MatchServer  ·  Script  ·  ServerScriptService  ·  Fase 2
	Salas del lobby y ciclo de cada partida:
	  · Entras andando en la zona de color de una sala para unirte (máx. 4) y
	    sales andando.
	  · En el centro de la sala aparece «Estoy listo» (E, tocar, o X en el mando).
	    Cuando alguien está listo empieza la cuenta atrás; si todos lo están, 3 s.
	  · Al llegar a 0, el grupo entra en su propia copia del edificio.
	  · Escapar por la salida, caer o agotar el tiempo te devuelve al lobby.
	  · Si al pulsar Play falta el lobby o el mapa, ejecuta BuildPrototype él mismo.
	Contrato con los demás scripts (atributos):
	  · Jugador: InMatch (true = vivo dentro de una partida), MatchId (0 = ninguna),
	    RoomId ("" = ninguna), Ready.
	  · Mapa de cada partida (Workspace > Matches > Match_<id>): MatchId, ExitOpen,
	    State ("starting" | "running" | "ended"), StartedAt y EndsAt
	    (en tiempo de workspace:GetServerTimeNow()).
	  · Para matar a un jugador (fase 4): Humanoid.Health = 0.
	  · Todo lo que pertenezca a una partida va DENTRO de su mapa: se borra con él.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
if (Config.Version or 1) < 2 or not Config.Lobby or not Config.Match then
	error("[MatchServer] GameConfig es de la fase 1: reemplaza todo su contenido por el de la fase 2.")
end
local LOBBY = Config.Lobby
local MATCH = Config.Match

-- Si falta el lobby o el mapa, se construyen al arrancar con BuildPrototype (así funciona
-- aunque no lo hayas ejecutado desde la Command Bar; lo que ya existe no se toca)
do
	local maps = ServerStorage:FindFirstChild("Maps")
	local hasWorld = workspace:FindFirstChild("Lobby") ~= nil
		and maps ~= nil
		and maps:FindFirstChild(MATCH.MapName) ~= nil
	local builder = ServerStorage:FindFirstChild("BuildPrototype")
	if not hasWorld and builder and builder:IsA("ModuleScript") then
		local ok, err = pcall(function()
			require(builder)()
		end)
		if not ok then
			warn("[MatchServer] BuildPrototype no pudo construir el mundo: " .. tostring(err))
		end
	end
end

local TICK = 0.2       -- segundos entre comprobaciones
local LEAVE_TICKS = 4  -- comprobaciones seguidas fuera de la zona para salir (~0,8 s: saltar no te saca)

---------------------------------------------------------------------------
-- Carpetas y canal de avisos (se crean solos al pulsar Play)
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

-- Los avisos usan el mismo canal que la linterna (lo crea el script que arranque antes)
local flashlightRemotes = getOrCreate(ReplicatedStorage, "Folder", "FlashlightRemotes")
local notifyRemote = getOrCreate(flashlightRemotes, "RemoteEvent", "FlashlightNotify")
local matchesFolder = getOrCreate(workspace, "Folder", "Matches")

local lastNotify = {} -- [jugador] = momento del último aviso (para no pisar mensajes)

local function notify(player, text)
	if player.Parent == Players then
		lastNotify[player] = os.clock()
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

local function isAlive(player)
	local humanoid = getHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0
end

-- ¿Está la posición dentro de la Part en planta, y entre minY y maxY respecto a su centro?
local function isInside(part, position, minY, maxY)
	local relative = part.CFrame:PointToObjectSpace(position)
	local half = part.Size / 2
	return math.abs(relative.X) <= half.X
		and math.abs(relative.Z) <= half.Z
		and relative.Y >= minY
		and relative.Y <= maxY
end

local function getLobbySpawnCFrame()
	local lobby = workspace:FindFirstChild("Lobby")
	local spawnPad = lobby and lobby:FindFirstChild("LobbySpawn")
	if spawnPad and spawnPad:IsA("BasePart") then
		return spawnPad.CFrame
	end
	for _, object in ipairs(workspace:GetDescendants()) do
		if object:IsA("SpawnLocation") then
			return object.CFrame
		end
	end
	return CFrame.new(0, 5, 0)
end

-- Avisa en Output (ventana del servidor) de los errores de montaje más comunes
local function checkSetup()
	local problems = {}
	local lobby = workspace:FindFirstChild("Lobby")
	if not (lobby and lobby:FindFirstChild("Rooms")) then
		table.insert(problems, "falta Workspace > Lobby > Rooms: ejecuta BuildPrototype")
	end
	local maps = ServerStorage:FindFirstChild("Maps")
	local template = maps and maps:FindFirstChild(MATCH.MapName)
	if not template then
		table.insert(problems, "falta ServerStorage > Maps > " .. MATCH.MapName .. ": ejecuta BuildPrototype")
	elseif not template:IsA("Model") then
		table.insert(problems, "ServerStorage > Maps > " .. MATCH.MapName .. " tiene que ser un Model")
	else
		for _, name in ipairs({ "PlayerSpawns", "ExitZone", "ExitDoor" }) do
			if not template:FindFirstChild(name) then
				table.insert(problems, "al mapa " .. MATCH.MapName .. " le falta " .. name)
			end
		end
	end
	if workspace:FindFirstChild(MATCH.MapName) then
		table.insert(problems, "hay un " .. MATCH.MapName .. " en Workspace: devuélvelo a ServerStorage > Maps")
	end
	if workspace:FindFirstChild("TestRoom") then
		table.insert(problems, "Workspace > TestRoom es de la fase 1: ejecuta BuildPrototype para guardarla")
	end
	local activeSpawns = 0
	for _, object in ipairs(workspace:GetDescendants()) do
		if object:IsA("SpawnLocation") and object.Enabled then
			activeSpawns = activeSpawns + 1
		end
	end
	if activeSpawns ~= 1 then
		table.insert(problems, "debe haber un solo SpawnLocation activo en Workspace (hay " .. activeSpawns .. ")")
	end
	for _, problem in ipairs(problems) do
		warn("[MatchServer] Revisa el montaje: " .. problem)
	end
	-- El FlashlightServer de la fase 2 se identifica con este atributo
	task.delay(3, function()
		if (flashlightRemotes:GetAttribute("FlashlightServerVersion") or 1) < 2 then
			warn("[MatchServer] Revisa el montaje: FlashlightServer es de la fase 1; pega la versión de la fase 2")
		end
	end)
end

---------------------------------------------------------------------------
-- Estado
---------------------------------------------------------------------------
local rooms = {}            -- salas del lobby
local playerRoom = {}       -- [jugador] = sala en la que espera
local outsideTicks = {}     -- [jugador] = comprobaciones seguidas fuera de su sala
local lastFullWarning = {}  -- [jugador] = último aviso de "sala llena"
local busy = {}             -- [jugador] = true desde que su sala arranca hasta que vuelve al lobby
local matches = {}          -- [id] = partida
local usedSlots = {}        -- huecos del mundo ocupados por copias del mapa
local nextMatchId = 0

---------------------------------------------------------------------------
-- Salas
---------------------------------------------------------------------------
local function roomName(room)
	return room.model:GetAttribute("DisplayName") or room.model.Name
end

local function countReady(room)
	local ready = 0
	for _, member in ipairs(room.members) do
		if member:GetAttribute("Ready") == true then
			ready = ready + 1
		end
	end
	return ready
end

local function refreshRoom(room)
	local count = #room.members
	local ready = countReady(room)
	local seconds = -1
	if room.countdown then
		seconds = math.max(0, math.ceil(room.countdown))
	end
	room.model:SetAttribute("Count", count)
	room.model:SetAttribute("ReadyCount", ready)
	room.model:SetAttribute("Countdown", seconds)
	if room.status then
		if count == 0 then
			room.status.Text = "Entra para jugar"
		elseif seconds < 0 then
			room.status.Text = count .. "/" .. room.capacity .. "  ·  falta «Estoy listo»"
		elseif ready == count then
			room.status.Text = "¡Todos listos!  " .. seconds .. " s"
		else
			room.status.Text = count .. "/" .. room.capacity .. "  ·  listos " .. ready .. "  ·  " .. seconds .. " s"
		end
	end
end

local function stopCountdown(room)
	room.countdown = nil
	room.lateJoined = {}
end

local function joinRoom(room, player)
	table.insert(room.members, player)
	playerRoom[player] = room
	outsideTicks[player] = 0
	player:SetAttribute("Ready", false)
	player:SetAttribute("RoomId", room.model.Name)
	-- Margen para quien llega tarde (una vez por cuenta atrás, para que nadie la alargue sin fin)
	if room.countdown and not room.lateJoined[player] then
		room.lateJoined[player] = true
		room.countdown = math.max(room.countdown, LOBBY.LateJoinSeconds)
	end
	if os.clock() - (lastNotify[player] or 0) > 2.5 then -- no pisar un aviso reciente
		notify(player, roomName(room) .. ": pulsa «Estoy listo» en el centro cuando queráis empezar")
	end
	refreshRoom(room)
end

local function leaveRoom(player)
	local room = playerRoom[player]
	if not room then
		return
	end
	local index = table.find(room.members, player)
	if index then
		table.remove(room.members, index)
	end
	playerRoom[player] = nil
	outsideTicks[player] = nil
	player:SetAttribute("RoomId", "")
	player:SetAttribute("Ready", false)
	if countReady(room) == 0 then
		stopCountdown(room) -- nadie listo: se para la cuenta atrás
	end
	refreshRoom(room)
end

local function onReadyPrompt(room, player)
	if busy[player] then
		return
	end
	if playerRoom[player] ~= room then
		notify(player, "Entra en la zona de color de la sala para unirte")
		return
	end
	if player:GetAttribute("Ready") == true then
		return
	end
	player:SetAttribute("Ready", true)
	if not room.countdown then
		room.countdown = LOBBY.CountdownSeconds
		room.lateJoined = {}
	end
	if countReady(room) == #room.members then
		room.countdown = math.min(room.countdown, LOBBY.ReadyCountdownSeconds)
	else
		notify(player, "Listo. Empieza cuando todos estén listos o al acabar la cuenta atrás")
	end
	refreshRoom(room)
end

local function setupRooms()
	local lobby = workspace:FindFirstChild("Lobby")
	local folder = lobby and lobby:FindFirstChild("Rooms")
	if not folder then
		return
	end
	for _, model in ipairs(folder:GetChildren()) do
		local zone = model:FindFirstChild("Zone")
		if zone and zone:IsA("BasePart") then
			local sign = model:FindFirstChild("Sign")
			local gui = sign and sign:FindFirstChildOfClass("SurfaceGui")
			local room = {
				model = model,
				zone = zone,
				status = gui and gui:FindFirstChild("Status"),
				capacity = LOBBY.RoomCapacity,
				members = {},
				countdown = nil,
				lateJoined = {}, -- [jugador] = true si ya recibió el margen de llegada tarde
			}
			model:SetAttribute("Capacity", room.capacity)

			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "ReadyPrompt"
			prompt.ActionText = "Estoy listo"
			prompt.ObjectText = roomName(room)
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 0.3
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.Parent = model:FindFirstChild("ReadyPoint") or zone
			prompt.Triggered:Connect(function(player)
				onReadyPrompt(room, player)
			end)

			table.insert(rooms, room)
			refreshRoom(room)
		end
	end
	if #rooms > 0 then
		print("[MatchServer] " .. #rooms .. " salas listas")
	else
		warn("[MatchServer] No hay salas: ejecuta BuildPrototype desde la Command Bar")
	end
end

---------------------------------------------------------------------------
-- Partidas
---------------------------------------------------------------------------
local function allocateSlot()
	local slot = 1
	while usedSlots[slot] do
		slot = slot + 1
	end
	usedSlots[slot] = true
	return slot
end

-- La puerta de salida refleja el atributo ExitOpen del mapa (en la fase 3 lo abrirán los fusibles)
local function applyExitState(map)
	local door = map:FindFirstChild("ExitDoor")
	if not door or not door:IsA("BasePart") then
		return
	end
	local open = map:GetAttribute("ExitOpen") == true
	door.CanCollide = not open
	door.CanQuery = not open
	door.CastShadow = not open -- abierta no tapa la luz de las linternas
	if open then
		door.Transparency = 0.85
		door.Color = Color3.fromRGB(60, 200, 90)
	else
		door.Transparency = 0
		door.Color = Color3.fromRGB(110, 30, 25)
	end
end

-- Sitios del punto de aparición del lobby, para que los que vuelven a la vez no se pisen
local RETURN_OFFSETS = {
	Vector3.new(0, 4, 0), Vector3.new(-2.5, 4, -2.5), Vector3.new(2.5, 4, -2.5),
	Vector3.new(-2.5, 4, 2.5), Vector3.new(2.5, 4, 2.5),
}
local returnCount = 0

-- Devuelve al lobby a un jugador vivo (escapó o se le acabó el tiempo)
local function returnToLobby(player)
	busy[player] = nil
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute("InMatch", false)
	player:SetAttribute("MatchId", 0)
	returnCount = returnCount + 1
	local offset = RETURN_OFFSETS[(returnCount - 1) % #RETURN_OFFSETS + 1]
	task.spawn(function()
		local target = getLobbySpawnCFrame() * CFrame.new(offset)
		pcall(function()
			player:RequestStreamAroundAsync(target.Position, 3)
		end)
		if player:GetAttribute("InMatch") == true then
			return -- mientras cargaba ya entró en otra partida
		end
		local character = player.Character
		local humanoid = getHumanoid(player)
		if character and humanoid and humanoid.Health > 0 then
			humanoid.Health = humanoid.MaxHealth
			pcall(function()
				character:PivotTo(target)
			end)
		end
	end)
end

-- Saca a un jugador vivo de la partida (cayó o se fue)
local function removeFromMatch(match, player, status)
	if match.ended or match.status[player] ~= "alive" then
		return
	end
	match.status[player] = status
	busy[player] = nil
	if player.Parent == Players and player:GetAttribute("MatchId") == match.id then
		player:SetAttribute("InMatch", false)
		player:SetAttribute("MatchId", 0)
	end
	if status == "dead" then
		notify(player, "Has caído... Reaparecerás en el lobby.")
	end
end

local function endMatch(match, reason)
	if match.ended then
		return
	end
	match.ended = true
	matches[match.id] = nil
	match.map:SetAttribute("State", "ended")

	local escaped, total = 0, 0
	for _, status in pairs(match.status) do
		total = total + 1
		if status == "escaped" then
			escaped = escaped + 1
		end
	end
	local text
	if escaped > 0 then
		text = "¡Escapasteis! " .. escaped .. " de " .. total
	elseif reason == "time" then
		text = "Se acabó el tiempo. Nadie escapó."
	else
		text = "Nadie escapó..."
	end

	for player, status in pairs(match.status) do
		if status == "alive" then
			-- Seguía dentro: se acabó el tiempo. El resumen es su único aviso.
			match.status[player] = "timeout"
			returnToLobby(player)
			notify(player, text)
		elseif total > 1 then
			-- Ya recibió su aviso («Has escapado» / «Has caído»): el resumen llega un poco
			-- después para no taparlo, y solo si no está ya en otra partida
			task.delay(2.5, function()
				local current = player:GetAttribute("MatchId")
				if current == 0 or current == match.id then
					notify(player, text)
				end
			end)
		end
	end

	for _, connection in ipairs(match.connections) do
		connection:Disconnect()
	end
	-- Se espera a que reaparezcan los que cayeron antes de borrar el mapa
	task.delay(Players.RespawnTime + 1, function()
		match.map:Destroy()
		usedSlots[match.slot] = nil
	end)
end

local function checkEnd(match)
	if match.ended or not match.running then
		return
	end
	for _, status in pairs(match.status) do
		if status == "alive" then
			return
		end
	end
	endMatch(match, "done")
end

local function escape(match, player)
	if match.ended or match.status[player] ~= "alive" then
		return
	end
	match.status[player] = "escaped"
	notify(player, "¡Has escapado!")
	returnToLobby(player)
end

local function startMatch(members, context)
	local maps = ServerStorage:FindFirstChild("Maps")
	local template = maps and maps:FindFirstChild(MATCH.MapName)
	if not template or not template:IsA("Model") then
		warn("[MatchServer] Falta el Model ServerStorage > Maps > " .. MATCH.MapName .. ": ejecuta BuildPrototype.")
		for _, member in ipairs(members) do
			busy[member] = nil
			notify(member, "No se encuentra el mapa de la partida (mira la ventana Output)")
		end
		return
	end

	nextMatchId = nextMatchId + 1
	local id = nextMatchId
	local slot = allocateSlot()
	context.slot = slot
	local map = template:Clone()
	map.Name = "Match_" .. id
	map:SetAttribute("MatchId", id)
	map:SetAttribute("State", "starting")
	map:SetAttribute("ExitOpen", MATCH.ExitOpenAtStart)
	map:PivotTo(CFrame.new(MATCH.SlotOrigin + Vector3.new((slot - 1) * MATCH.SlotSpacing, 0, 0)))
	map.Parent = matchesFolder

	local match = {
		id = id,
		slot = slot,
		map = map,
		status = {},       -- [jugador] = "alive" | "escaped" | "dead" | "left" | "timeout"
		characters = {},   -- [jugador] = personaje con el que entró
		connections = {},
		startTime = os.clock(),
		running = false,
		ended = false,
		warnedTime = false,
	}
	context.match = match
	matches[id] = match

	applyExitState(map)
	table.insert(match.connections, map:GetAttributeChangedSignal("ExitOpen"):Connect(function()
		applyExitState(map)
	end))

	local spawnFolder = map:FindFirstChild("PlayerSpawns")
	local spawns = spawnFolder and spawnFolder:GetChildren() or {}
	table.sort(spawns, function(a, b)
		return a.Name < b.Name
	end)
	local function spawnFor(index)
		local spot = spawns[(index - 1) % math.max(#spawns, 1) + 1]
		local base = (spot and spot:IsA("BasePart")) and spot.CFrame or map:GetPivot()
		return base + Vector3.new(0, 3, 0)
	end

	-- Con StreamingEnabled, cada cliente carga la zona antes de entrar (todos a la vez, máx. ~5 s)
	local pending = #members
	for index, member in ipairs(members) do
		task.spawn(function()
			pcall(function()
				member:RequestStreamAroundAsync(spawnFor(index).Position, 4)
			end)
			pending = pending - 1
		end)
	end
	local deadline = os.clock() + 5
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end

	-- Comprueba otra vez a cada uno: pudo irse o caer mientras se cargaba
	local placed = 0
	for index, member in ipairs(members) do
		local character = member.Character
		local humanoid = getHumanoid(member)
		local ok = false
		if member.Parent == Players and character and humanoid and humanoid.Health > 0 and getRoot(member) then
			ok = pcall(function()
				character:PivotTo(spawnFor(index))
			end)
		end
		if ok then
			match.status[member] = "alive"
			match.characters[member] = character
			member:SetAttribute("MatchId", id)
			member:SetAttribute("InMatch", true)
			table.insert(match.connections, humanoid.Died:Connect(function()
				removeFromMatch(match, member, "dead")
				checkEnd(match)
			end))
			notify(member, "Encontrad la salida")
			placed = placed + 1
		else
			busy[member] = nil
			notify(member, "No pudiste entrar en la partida")
		end
	end

	match.startTime = os.clock()
	map:SetAttribute("StartedAt", workspace:GetServerTimeNow())
	if MATCH.TimeLimitSeconds > 0 then
		map:SetAttribute("EndsAt", workspace:GetServerTimeNow() + MATCH.TimeLimitSeconds)
	end
	map:SetAttribute("State", "running")
	match.running = true
	if placed == 0 then
		endMatch(match, "empty")
	else
		checkEnd(match)
	end
end

-- Arranca una partida sin que un error deje a nadie bloqueado
local function launch(members)
	local context = {}
	local ok, err = pcall(startMatch, members, context)
	if not ok then
		warn("[MatchServer] No se pudo empezar la partida: " .. tostring(err))
		if context.match then
			endMatch(context.match, "error")
		elseif context.slot then
			usedSlots[context.slot] = nil
		end
		for _, member in ipairs(members) do
			if member:GetAttribute("InMatch") ~= true then
				busy[member] = nil
				notify(member, "No se pudo empezar la partida (mira la ventana Output)")
			end
		end
	end
end

-- Red de seguridad: detecta salidas o muertes que no avisaron con Humanoid.Died
local function validateMembers(match)
	for player, status in pairs(match.status) do
		if status == "alive" then
			local humanoid = getHumanoid(player)
			if player.Parent ~= Players or player:GetAttribute("MatchId") ~= match.id then
				removeFromMatch(match, player, "left")
			elseif player.Character ~= match.characters[player] or not humanoid or humanoid.Health <= 0 then
				removeFromMatch(match, player, "dead")
			end
		end
	end
end

---------------------------------------------------------------------------
-- Jugadores
---------------------------------------------------------------------------
local function onPlayerAdded(player)
	player:SetAttribute("InMatch", false)
	player:SetAttribute("MatchId", 0)
	player:SetAttribute("RoomId", "")
	player:SetAttribute("Ready", false)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	leaveRoom(player)
	busy[player] = nil
	outsideTicks[player] = nil
	lastFullWarning[player] = nil
	lastNotify[player] = nil
	for _, match in pairs(matches) do
		if match.status[player] == "alive" then
			removeFromMatch(match, player, "left")
			checkEnd(match)
		end
	end
end)

---------------------------------------------------------------------------
-- Bucle principal
---------------------------------------------------------------------------
local function findZoneRoom(player)
	local root = getRoot(player)
	if not root or not isAlive(player) then
		return nil
	end
	for _, room in ipairs(rooms) do
		if isInside(room.zone, root.Position, -3, 20) then
			return room
		end
	end
	return nil
end

local function updateRooms(dt)
	-- 1) Quién está dentro de qué zona
	for _, player in ipairs(Players:GetPlayers()) do
		if not busy[player] then
			local zoneRoom = findZoneRoom(player)
			local current = playerRoom[player]
			if current then
				if zoneRoom == current then
					outsideTicks[player] = 0
				else
					outsideTicks[player] = (outsideTicks[player] or 0) + 1
					if zoneRoom or outsideTicks[player] >= LEAVE_TICKS then
						leaveRoom(player)
						current = nil
					end
				end
			end
			if not current and zoneRoom then
				if #zoneRoom.members < zoneRoom.capacity then
					joinRoom(zoneRoom, player)
				else
					local now = os.clock()
					if now - (lastFullWarning[player] or 0) > 3 then
						lastFullWarning[player] = now
						notify(player, "Esta sala está llena")
					end
				end
			end
		end
	end

	-- 2) Cuentas atrás
	for _, room in ipairs(rooms) do
		if room.countdown then
			if countReady(room) == 0 then
				stopCountdown(room)
				refreshRoom(room)
			else
				if countReady(room) == #room.members then
					room.countdown = math.min(room.countdown, LOBBY.ReadyCountdownSeconds)
				end
				room.countdown = room.countdown - dt
				if room.countdown <= 0 then
					local members = table.clone(room.members)
					for _, member in ipairs(members) do
						leaveRoom(member)
						busy[member] = true
						notify(member, "Entrando...")
					end
					stopCountdown(room)
					refreshRoom(room)
					task.spawn(launch, members)
				else
					refreshRoom(room)
				end
			end
		end
	end
end

local function updateMatches()
	local now = os.clock()
	for _, match in pairs(matches) do
		if match.running and not match.ended then
			validateMembers(match)

			local map = match.map
			local exitZone = map:FindFirstChild("ExitZone")
			if exitZone and exitZone:IsA("BasePart") and map:GetAttribute("ExitOpen") == true then
				local halfHeight = exitZone.Size.Y / 2
				for player, status in pairs(match.status) do
					local root = getRoot(player)
					if status == "alive" and root and isInside(exitZone, root.Position, -halfHeight, halfHeight) then
						escape(match, player)
					end
				end
			end

			if MATCH.TimeLimitSeconds > 0 then
				local remaining = MATCH.TimeLimitSeconds - (now - match.startTime)
				if remaining <= 60 and MATCH.TimeLimitSeconds > 90 and not match.warnedTime then
					match.warnedTime = true
					for player, status in pairs(match.status) do
						if status == "alive" then
							notify(player, "Queda 1 minuto")
						end
					end
				end
				if remaining <= 0 then
					endMatch(match, "time")
				end
			end

			checkEnd(match)
		end
	end
end

checkSetup()
setupRooms()

while true do
	local dt = task.wait(TICK)
	local ok, err = pcall(function()
		updateRooms(dt)
		updateMatches()
	end)
	if not ok then
		warn("[MatchServer] " .. tostring(err))
	end
end
