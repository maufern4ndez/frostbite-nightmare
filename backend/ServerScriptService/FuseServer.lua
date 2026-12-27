--[[
	FuseServer  ·  Script  ·  ServerScriptService  ·  Phase 3 (adjusted in phase 4)
	In every match fuses appear around the building. They must be taken to the fuse
	box next to the EXIT: when the last one is placed, the exit opens.
	  · Pick up or place: hold E (or your finger, or X on a gamepad).
	  · If someone goes down carrying fuses, they stay on the floor where they fell.
	  · Custom spots (optional), inside the map:
	      - a FuseSpawns folder with Parts: each one is a possible spot for a fuse,
	        which rests on the Part's bottom face;
	      - a FuseBoxSpot Part: the box rests on its bottom face and faces its
	        Front face.
	    They become invisible when the match starts. If they don't exist, spots of the
	    test building are used.
	  · On mission maps (the hospital has the Mission attribute) the fuses don't open the exit:
	    they bring the power back (PowerOn) and MissionServer takes over from there.
	Contract with the other scripts (attributes):
	  · Map: FusesPlaced, FusesRequired and ExitOpen (MatchServer opens the door).
	  · Player: FusesCarried and Objective (the text ObjectiveClient shows).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
if (Config.Version or 1) < 3 or not Config.Fuses then
	error("[FuseServer] GameConfig es de una fase anterior: reemplaza todo su contenido por el de la fase 3.")
end
local FUSES = Config.Fuses
local REQUIRED = math.floor(FUSES.Required)

-- Test building spots (relative to the map origin), in case the map doesn't bring its own.
-- They are away from thin walls so they can't be grabbed from the next room.
local DEFAULT_SPOTS = {
	Vector3.new(-26, 0, -14), Vector3.new(-8, 0, 4), Vector3.new(-20, 0, -26), -- west room
	Vector3.new(8, 0, 4), Vector3.new(24, 0, -12), Vector3.new(7, 0, -8),     -- east room
	Vector3.new(22, 0, 24), Vector3.new(-26, 0, 18),                           -- starting area
}
local DEFAULT_BOX = Vector3.new(15, 0, -27.5) -- east room, next to the exit
local FLOOR_Y = 1             -- the test building floor ends at y = 1
local PROMPT_DISTANCE = 7     -- distance to pick up or place
local SERVER_DISTANCE = 12    -- margin the server accepts (it doesn't trust the client)
local STACK = 0.55            -- height of a fuse when they are stacked

local OFF = Color3.fromRGB(150, 30, 25)
local ON = Color3.fromRGB(70, 230, 100)
local FUSE_COLOR = Color3.fromRGB(255, 190, 70)

---------------------------------------------------------------------------
-- Message channel and matches folder (shared with MatchServer and the flashlight)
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
local matchesFolder = getOrCreate(workspace, "Folder", "Matches")

local function notify(player, text)
	if player.Parent == Players then
		notifyRemote:FireClient(player, text)
	end
end

local function getRoot(player)
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

---------------------------------------------------------------------------
-- State
---------------------------------------------------------------------------
local states = {}      -- [map] = fuses of that match
local carriedMap = {}  -- [player] = map of the match in which they carry fuses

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

local function findMap(matchId)
	for _, map in ipairs(matchesFolder:GetChildren()) do
		if map:GetAttribute("MatchId") == matchId then
			return map
		end
	end
	return nil
end

local function playSound(parent, speed, volume)
	local sound = Instance.new("Sound")
	sound.SoundId = FUSES.SoundId
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound.RollOffMaxDistance = 60
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 3)
end

-- Hand-placed markers (FuseSpawns, FuseBoxSpot): invisible and without collisions
local function hideMarker(part)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

---------------------------------------------------------------------------
-- On-screen objective and fuse box
---------------------------------------------------------------------------
local function updateObjectives(state)
	local onGround = #state.folder:GetChildren()
	for _, player in ipairs(playersIn(state.map)) do
		local text
		if state.placed >= state.required then
			if state.mission then
				return -- from here on the objective is MissionServer's
			end
			text = "¡Salida abierta! Corred a la SALIDA"
		else
			local carried = player:GetAttribute("FusesCarried") or 0
			text = "Fusibles colocados " .. state.placed .. "/" .. state.required
			if carried > 0 then
				text = text .. "  ·  llevas " .. carried .. ": ve a la caja junto a la SALIDA"
			elseif onGround > 0 then
				text = text .. "  ·  busca más por el edificio"
			else
				text = text .. "  ·  tus compañeros llevan los que faltan: id a la SALIDA"
			end
		end
		player:SetAttribute("Objective", text)
	end
end

local function refreshBox(state)
	local open = state.placed >= state.required
	if state.label then
		if open then
			state.label.Text = state.mission and "CORRIENTE: OK" or "SALIDA ABIERTA"
			state.label.TextColor3 = ON
		else
			state.label.Text = "FUSIBLES " .. state.placed .. "/" .. state.required
		end
	end
	for i, indicator in ipairs(state.indicators) do
		if i <= state.placed then
			indicator.Color = ON
		else
			indicator.Color = OFF
		end
	end
	if state.light then
		state.light.Color = open and ON or OFF
	end
	if state.prompt then
		state.prompt.Enabled = not open
	end
end

---------------------------------------------------------------------------
-- Pick up and place
---------------------------------------------------------------------------
local function onFuseTriggered(state, fuse, player)
	if state.ended or fuse.Parent == nil or not isPlaying(player, state.map) then
		return
	end
	if player:GetAttribute("Hidden") == true then
		return -- nothing can be picked up from inside a closet (phase 4)
	end
	local root = getRoot(player)
	if not root or (root.Position - fuse.Position).Magnitude > SERVER_DISTANCE then
		return
	end
	local carried = player:GetAttribute("FusesCarried") or 0
	if carried >= FUSES.MaxCarried then
		notify(player, "No puedes llevar más fusibles")
		return
	end
	fuse:Destroy()
	carriedMap[player] = state.map
	player:SetAttribute("FusesCarried", carried + 1)
	playSound(root, 1.3, 0.8)
	for _, other in ipairs(playersIn(state.map)) do
		if other == player then
			notify(other, "Tienes un fusible: llévalo a la caja junto a la SALIDA")
		else
			notify(other, player.DisplayName .. " ha encontrado un fusible")
		end
	end
	updateObjectives(state)
end

local function onBoxTriggered(state, player)
	if state.ended or state.placed >= state.required or not isPlaying(player, state.map) then
		return
	end
	if player:GetAttribute("Hidden") == true then
		return -- nothing can be placed from inside a closet (phase 4)
	end
	local root = getRoot(player)
	if not root or (root.Position - state.boxPart.Position).Magnitude > SERVER_DISTANCE then
		return
	end
	local carried = player:GetAttribute("FusesCarried") or 0
	if carried <= 0 then
		notify(player, "No llevas fusibles: búscalos por el edificio")
		return
	end
	local used = math.min(carried, state.required - state.placed)
	state.placed = state.placed + used
	player:SetAttribute("FusesCarried", carried - used)
	if carried - used <= 0 then
		carriedMap[player] = nil
	end
	state.map:SetAttribute("FusesPlaced", state.placed)
	refreshBox(state)

	if state.placed >= state.required then
		playSound(state.boxPart, 0.5, 1)
		if state.mission then
			state.map:SetAttribute("PowerOn", true) -- MissionServer opens the basement
		else
			state.map:SetAttribute("ExitOpen", true) -- MatchServer opens the door
			for _, other in ipairs(playersIn(state.map)) do
				notify(other, "¡La salida está abierta!")
			end
		end
	else
		playSound(state.boxPart, 0.8, 0.8)
		for _, other in ipairs(playersIn(state.map)) do
			notify(other, "Fusible colocado: " .. state.placed .. "/" .. state.required)
		end
	end
	updateObjectives(state)
end

local function makeFuse(state, position)
	local fuse = Instance.new("Part")
	fuse.Name = "Fusible"
	fuse.Shape = Enum.PartType.Cylinder
	fuse.Size = Vector3.new(1.2, 0.5, 0.5)
	fuse.CFrame = CFrame.new(position)
	fuse.Anchored = true
	fuse.CanCollide = false
	fuse.Color = FUSE_COLOR
	fuse.Material = Enum.Material.SmoothPlastic
	fuse.Parent = state.folder

	local glow = Instance.new("PointLight") -- faint glow to find it in the dark
	glow.Color = FUSE_COLOR
	glow.Brightness = 0.8
	glow.Range = 6
	glow.Parent = fuse

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Recoger"
	prompt.ObjectText = "Fusible"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = FUSES.HoldDuration
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = fuse
	prompt.Triggered:Connect(function(player)
		onFuseTriggered(state, fuse, player)
	end)
	return fuse
end

---------------------------------------------------------------------------
-- Where the fuses and the box go
---------------------------------------------------------------------------
local function candidateSpots(map)
	local spots = {}
	local custom = map:FindFirstChild("FuseSpawns")
	if custom then
		for _, part in ipairs(custom:GetChildren()) do
			if part:IsA("BasePart") then
				hideMarker(part)
				-- The fuse rests on the marker's bottom face
				table.insert(spots, (part.CFrame * CFrame.new(0, -part.Size.Y / 2 + 0.3, 0)).Position)
			end
		end
	end
	if #spots == 0 then
		local pivot = map:GetPivot()
		for _, offset in ipairs(DEFAULT_SPOTS) do
			table.insert(spots, (pivot * CFrame.new(offset + Vector3.new(0, FLOOR_Y + 0.3, 0))).Position)
		end
	end
	return spots
end

local function farFromAll(position, others, distance)
	for _, other in ipairs(others) do
		if (other - position).Magnitude < distance then
			return false
		end
	end
	return true
end

-- Picks random spots: far from the spawn, apart from each other and from the fuses already
-- on the floor (avoid). If there aren't enough spots, it relaxes and, as a last resort,
-- stacks them on already chosen spots (they are never blindly moved toward a wall).
local function pickSpots(map, count, avoid)
	avoid = avoid or {}
	local spots = candidateSpots(map)
	local rng = Random.new()
	for i = #spots, 2, -1 do
		local j = rng:NextInteger(1, i)
		spots[i], spots[j] = spots[j], spots[i]
	end

	local spawnPoints = {}
	local spawnFolder = map:FindFirstChild("PlayerSpawns")
	if spawnFolder then
		for _, part in ipairs(spawnFolder:GetChildren()) do
			if part:IsA("BasePart") then
				table.insert(spawnPoints, part.Position)
			end
		end
	end

	local chosen = {}
	for pass = 1, 3 do
		for _, spot in ipairs(spots) do
			if #chosen < count and not table.find(chosen, spot) and farFromAll(spot, avoid, 2) then
				local okSpawn = pass == 3 or farFromAll(spot, spawnPoints, FUSES.MinSpawnDistance)
				local okSeparation = pass >= 2
					or (farFromAll(spot, chosen, FUSES.MinSeparation) and farFromAll(spot, avoid, FUSES.MinSeparation))
				if okSpawn and okSeparation then
					table.insert(chosen, spot)
				end
			end
		end
	end

	local base = spots
	if #chosen > 0 then
		base = table.clone(chosen)
	end
	local index, layer = 1, 1
	while #chosen < count and #base > 0 do
		table.insert(chosen, base[index] + Vector3.new(0, STACK * layer, 0))
		index = index + 1
		if index > #base then
			index = 1
			layer = layer + 1
		end
	end
	return chosen
end

local function buildBox(state)
	local map = state.map
	local existing = map:FindFirstChild("FuseBox")
	local boxPart = nil
	if existing then
		if existing:IsA("BasePart") then
			boxPart = existing
		else
			boxPart = existing:FindFirstChildWhichIsA("BasePart", true)
		end
	end

	if not boxPart then
		local base
		local spot = map:FindFirstChild("FuseBoxSpot")
		if spot and spot:IsA("BasePart") then
			hideMarker(spot)
			-- Rests on the marker's bottom face and its front faces the Front face
			base = spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0) * CFrame.Angles(0, math.pi, 0)
		else
			base = map:GetPivot() * CFrame.new(DEFAULT_BOX + Vector3.new(0, FLOOR_Y, 0))
		end

		existing = Instance.new("Model")
		existing.Name = "FuseBox"
		boxPart = Instance.new("Part")
		boxPart.Name = "Cabinet"
		boxPart.Size = Vector3.new(3, 4.5, 1)
		boxPart.CFrame = base * CFrame.new(0, 2.25, 0)
		boxPart.Anchored = true
		boxPart.Color = Color3.fromRGB(55, 58, 62)
		boxPart.Material = Enum.Material.DiamondPlate
		boxPart.Parent = existing

		-- Indicator lights: one per fuse, red until each one is placed (they fit on the front)
		local spacing = math.min(0.8, 2.6 / state.required)
		local width = math.min(0.5, spacing * 0.7)
		for i = 1, state.required do
			local indicator = Instance.new("Part")
			indicator.Name = "Indicator" .. i
			indicator.Size = Vector3.new(width, width, 0.1)
			indicator.CFrame = boxPart.CFrame * CFrame.new((i - (state.required + 1) / 2) * spacing, 1.5, 0.55)
			indicator.Anchored = true
			indicator.CanCollide = false
			indicator.Material = Enum.Material.Neon
			indicator.Color = OFF
			indicator.Parent = existing
		end

		-- Text on the front of the box (its Back face, the +Z)
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.LightInfluence = 0
		gui.Parent = boxPart
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.05, 0.45)
		label.Size = UDim2.fromScale(0.9, 0.2)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 220, 150)
		label.Parent = gui

		local light = Instance.new("PointLight")
		light.Range = 9
		light.Brightness = 0.8
		light.Color = OFF
		light.Parent = boxPart

		existing.Parent = map
	end

	for i = 1, state.required do
		local indicator = existing:FindFirstChild("Indicator" .. i, true)
		if indicator and indicator:IsA("BasePart") then
			table.insert(state.indicators, indicator)
		end
	end
	local label = existing:FindFirstChild("Label", true)
	if label and label:IsA("TextLabel") then
		state.label = label
	end
	state.light = boxPart:FindFirstChildOfClass("PointLight")
	state.boxPart = boxPart

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Colocar fusibles"
	prompt.ObjectText = "Caja de fusibles"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = FUSES.HoldDuration
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = boxPart
	prompt.Triggered:Connect(function(player)
		onBoxTriggered(state, player)
	end)
	state.prompt = prompt
end

-- If someone goes down carrying fuses, they stay stacked on the floor where they fell
local function dropFuses(state, player, count)
	local map = state.map
	local position = nil
	local root = getRoot(player)
	if root then
		local boxCFrame, boxSize = map:GetBoundingBox()
		local relative = boxCFrame:PointToObjectSpace(root.Position)
		if math.abs(relative.X) <= boxSize.X / 2
			and math.abs(relative.Y) <= boxSize.Y / 2
			and math.abs(relative.Z) <= boxSize.Z / 2 then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = { map }
			params.RespectCanCollide = true -- only the floor and what is solid
			local hit = workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), params)
			if hit then
				position = hit.Position + Vector3.new(0, 0.3, 0)
			end
		end
	end

	local spots = {}
	if position then
		for i = 1, count do
			table.insert(spots, position + Vector3.new(0, (i - 1) * STACK, 0))
		end
	else
		-- Unknown where they fell: they return to free spots in the building
		local occupied = {}
		for _, fuse in ipairs(state.folder:GetChildren()) do
			if fuse:IsA("BasePart") then
				table.insert(occupied, fuse.Position)
			end
		end
		spots = pickSpots(map, count, occupied)
	end
	for _, spot in ipairs(spots) do
		makeFuse(state, spot)
	end

	local what = "un fusible"
	if count > 1 then
		what = count .. " fusibles"
	end
	for _, other in ipairs(playersIn(map)) do
		notify(other, player.DisplayName .. " ha perdido " .. what)
	end
	updateObjectives(state)
end

---------------------------------------------------------------------------
-- Matches
---------------------------------------------------------------------------
local function setupMap(map)
	if states[map] or not map:IsA("Model") then
		return
	end
	if map:GetAttribute("ExitOpen") == true then
		return -- the exit already starts open: no fuses needed
	end
	if REQUIRED <= 0 then
		map:SetAttribute("ExitOpen", true) -- 0 fuses: exit open from the start
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "Fuses"
	folder.Parent = map

	local state = {
		map = map,
		mission = map:GetAttribute("Mission") ~= nil,
		folder = folder,
		placed = 0,
		required = REQUIRED,
		indicators = {},
		ended = false,
		announced = false,
	}
	states[map] = state
	map:SetAttribute("FusesPlaced", 0)
	map:SetAttribute("FusesRequired", state.required)

	if state.required > #candidateSpots(map) then
		warn("[FuseServer] Hay más fusibles (" .. state.required .. ") que sitios posibles: algunos saldrán apilados.")
	end
	buildBox(state)
	for _, position in ipairs(pickSpots(map, state.required)) do
		makeFuse(state, position)
	end
	refreshBox(state)

	local function onState()
		local mapState = map:GetAttribute("State")
		if mapState == "running" and not state.announced then
			state.announced = true
			updateObjectives(state)
			task.delay(1.5, function() -- after MatchServer's «Encontrad la salida» (Find the exit)
				if not state.ended then
					for _, player in ipairs(playersIn(map)) do
						if state.mission then
							notify(player, "Sin corriente: llevad " .. state.required .. " fusibles a la caja de recepción")
						else
							notify(player, "Salida cerrada: llevad " .. state.required .. " fusibles a la caja junto a ella")
						end
					end
				end
			end)
		elseif mapState == "ended" then
			state.ended = true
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
	local state = states[map]
	if state then
		state.ended = true
		states[map] = nil
	end
	for player, carried in pairs(carriedMap) do
		if carried == map then
			carriedMap[player] = nil
		end
	end
end)

---------------------------------------------------------------------------
-- Players
---------------------------------------------------------------------------
-- On entering or leaving a match: drops what they carried and updates the objective
local function onInMatchChanged(player)
	local carried = player:GetAttribute("FusesCarried") or 0
	local oldMap = carriedMap[player]
	carriedMap[player] = nil
	if carried > 0 and oldMap and states[oldMap] and not states[oldMap].ended then
		dropFuses(states[oldMap], player, carried)
	end
	player:SetAttribute("FusesCarried", 0)

	if player:GetAttribute("InMatch") == true then
		local map = findMap(player:GetAttribute("MatchId"))
		if map and states[map] then
			updateObjectives(states[map])
		end
	else
		player:SetAttribute("Objective", "")
	end
end

local function onPlayerAdded(player)
	player:SetAttribute("FusesCarried", 0)
	player:SetAttribute("Objective", "")
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		onInMatchChanged(player)
	end)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	onPlayerAdded(player)
end

Players.PlayerRemoving:Connect(function(player)
	local carried = player:GetAttribute("FusesCarried") or 0
	local oldMap = carriedMap[player]
	carriedMap[player] = nil
	player:SetAttribute("FusesCarried", 0)
	if carried > 0 and oldMap and states[oldMap] and not states[oldMap].ended then
		dropFuses(states[oldMap], player, carried)
	end
end)

---------------------------------------------------------------------------
-- Setup warnings (shown in Output, in the server window)
---------------------------------------------------------------------------
if Config.Match and Config.Match.ExitOpenAtStart then
	warn("[FuseServer] GameConfig.Match.ExitOpenAtStart está en true: la salida empieza abierta y no hay fusibles.")
end
local playerScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
if not (playerScripts and playerScripts:FindFirstChild("ObjectiveClient")) then
	warn("[FuseServer] Falta StarterPlayerScripts > ObjectiveClient (LocalScript): no se verá el objetivo en pantalla.")
end
