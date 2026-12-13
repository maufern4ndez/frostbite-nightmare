--[[
	MatchServer  ·  Script  ·  ServerScriptService  ·  Phase 2
	Lobby rooms and the cycle of each match:
	  · Walk into a room's colored area to join (max. 4) and walk out to leave.
	  · «Estoy listo» (I'm ready) appears in the middle of the room (E, tap, or X on a
	    gamepad). When someone is ready the countdown starts; if everyone is, 3 s.
	  · When it reaches 0, the group enters its own copy of the building.
	  · Escaping through the exit, going down or running out of time sends you back to
	    the lobby.
	  · If the lobby or the map is missing when Play is pressed, it runs BuildPrototype
	    itself.
	Contract with the other scripts (attributes):
	  · Player: InMatch (true = alive inside a match), MatchId (0 = none),
	    RoomId ("" = none), Ready.
	  · Map of each match (Workspace > Matches > Match_<id>): MatchId, ExitOpen,
	    State ("starting" | "running" | "ended"), StartedAt and EndsAt
	    (in workspace:GetServerTimeNow() time).
	  · To kill a player (phase 4): Humanoid.Health = 0.
	  · Everything that belongs to a match goes INSIDE its map: it is deleted with it.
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

-- If the lobby or the map is missing, they are built at startup with BuildPrototype (so it works
-- even if you didn't run it from the Command Bar; whatever already exists is left alone)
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

local TICK = 0.2       -- seconds between checks
local LEAVE_TICKS = 4  -- consecutive checks outside the area to leave (~0.8 s: jumping doesn't take you out)

---------------------------------------------------------------------------
-- Folders and message channel (created automatically when Play is pressed)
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

-- Messages use the same channel as the flashlight (created by whichever script starts first)
local flashlightRemotes = getOrCreate(ReplicatedStorage, "Folder", "FlashlightRemotes")
local notifyRemote = getOrCreate(flashlightRemotes, "RemoteEvent", "FlashlightNotify")
local matchesFolder = getOrCreate(workspace, "Folder", "Matches")

local lastNotify = {} -- [player] = time of the last message (so messages don't overlap)

local function notify(player, text)
	if player.Parent == Players then
		lastNotify[player] = os.clock()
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

local function isAlive(player)
	local humanoid = getHumanoid(player)
	return humanoid ~= nil and humanoid.Health > 0
end

-- Is the position inside the Part's footprint, and between minY and maxY relative to its center?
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

-- Warns in Output (server window) about the most common setup mistakes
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
	-- The phase 2 FlashlightServer identifies itself with this attribute
	task.delay(3, function()
		if (flashlightRemotes:GetAttribute("FlashlightServerVersion") or 1) < 2 then
			warn("[MatchServer] Revisa el montaje: FlashlightServer es de la fase 1; pega la versión de la fase 2")
		end
	end)
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local rooms = {}            -- lobby rooms
local playerRoom = {}       -- [player] = room they are waiting in
local outsideTicks = {}     -- [player] = consecutive checks outside their room
local lastFullWarning = {}  -- [player] = last "room full" message
local busy = {}             -- [player] = true from when their room starts until they return to the lobby
local matches = {}          -- [id] = match
local usedSlots = {}        -- world slots taken by map copies
local nextMatchId = 0

---------------------------------------------------------------------------
-- Rooms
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
	-- Grace time for late arrivals (once per countdown, so nobody can extend it forever)
	if room.countdown and not room.lateJoined[player] then
		room.lateJoined[player] = true
		room.countdown = math.max(room.countdown, LOBBY.LateJoinSeconds)
	end
	if os.clock() - (lastNotify[player] or 0) > 2.5 then -- don't overwrite a recent message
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
		stopCountdown(room) -- nobody ready: the countdown stops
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
				lateJoined = {}, -- [player] = true if they already got the late-arrival grace time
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
-- Matches
---------------------------------------------------------------------------
local function allocateSlot()
	local slot = 1
	while usedSlots[slot] do
		slot = slot + 1
	end
	usedSlots[slot] = true
	return slot
end

-- The exit door mirrors the map's ExitOpen attribute (in phase 3 the fuses open it)
local function applyExitState(map)
	local door = map:FindFirstChild("ExitDoor")
	if not door or not door:IsA("BasePart") then
		return
	end
	local open = map:GetAttribute("ExitOpen") == true
	door.CanCollide = not open
	door.CanQuery = not open
	door.CastShadow = not open -- when open it doesn't block the flashlights' light
	if open then
		door.Transparency = 0.85
		door.Color = Color3.fromRGB(60, 200, 90)
	else
		door.Transparency = 0
		door.Color = Color3.fromRGB(110, 30, 25)
	end
end

-- Lobby spawn spots, so players returning at the same time don't overlap
local RETURN_OFFSETS = {
	Vector3.new(0, 4, 0), Vector3.new(-2.5, 4, -2.5), Vector3.new(2.5, 4, -2.5),
	Vector3.new(-2.5, 4, 2.5), Vector3.new(2.5, 4, 2.5),
}
local returnCount = 0

-- Sends a living player back to the lobby (escaped or ran out of time)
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
			return -- while it was loading they already entered another match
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

-- Removes a living player from the match (went down or left)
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
			-- Was still inside: time ran out. The summary is their only message.
			match.status[player] = "timeout"
			returnToLobby(player)
			notify(player, text)
		elseif total > 1 then
			-- Already got their message («Has escapado» / «Has caído»): the summary arrives a bit
			-- later so it doesn't cover it, and only if they aren't already in another match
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
	-- Waits for those who went down to respawn before deleting the map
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
		status = {},       -- [player] = "alive" | "escaped" | "dead" | "left" | "timeout"
		characters = {},   -- [player] = character they entered with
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

	-- With StreamingEnabled, each client loads the area before entering (all at once, max. ~5 s)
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

	-- Checks each one again: they may have left or gone down while it was loading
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

-- Starts a match without an error leaving anyone stuck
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

-- Safety net: detects departures or deaths that didn't fire Humanoid.Died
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
-- Players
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
-- Main loop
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
	-- 1) Who is inside which area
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

	-- 2) Countdowns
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
