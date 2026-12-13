--[[
	FlashlightServer  ·  Script  ·  ServerScriptService
	El servidor manda: guarda la batería de cada jugador, decide si la linterna
	puede encenderse, la gasta mientras está encendida, aplica las recargas de
	las pilas y comprueba quién tiene el Game Pass de batería extendida.
	Fase 2: cada partida empieza con la batería llena y la linterna apagada
	(lo indica el atributo InMatch, que pone MatchServer).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local FL = Config.Flashlight
local PASS = Config.GamePass
local PICKUP = Config.BatteryPickups
-- Igual que ShopServer: si el ID se escribió con comillas, se sigue entendiendo como número
local PASS_ID = tonumber(PASS.ExtendedBatteryId) or 0

local ATTACHMENT_NAME = "FlashlightAttachment"
local LIGHT_NAME = "Flashlight"
local MAX_PITCH = math.rad(80)

---------------------------------------------------------------------------
-- RemoteEvents: se crean solos al pulsar Play (no los crees a mano)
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

local remotes = getOrCreate(ReplicatedStorage, "Folder", "FlashlightRemotes")
local toggleRemote = getOrCreate(remotes, "RemoteEvent", "ToggleFlashlight")
local aimRemote = getOrCreate(remotes, "UnreliableRemoteEvent", "FlashlightAim")
local notifyRemote = getOrCreate(remotes, "RemoteEvent", "FlashlightNotify")
remotes:SetAttribute("FlashlightServerVersion", 2) -- MatchServer comprueba que este script sea de la fase 2

---------------------------------------------------------------------------
-- Estado de cada jugador (solo vive en el servidor)
---------------------------------------------------------------------------
local states = {}

local function notify(player, text)
	notifyRemote:FireClient(player, text)
end

-- Publica la batería como atributo del jugador, redondeada a décimas
local function pushBattery(player, state)
	local rounded = math.floor(state.battery * 10 + 0.5) / 10
	if rounded ~= state.lastSent then
		state.lastSent = rounded
		player:SetAttribute("Battery", rounded)
	end
end

local function getAttachment(player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	return head and head:FindFirstChild(ATTACHMENT_NAME)
end

local function setLightOn(player, on)
	local state = states[player]
	if not state then
		return
	end
	state.on = on
	player:SetAttribute("FlashlightOn", on)

	local attachment = getAttachment(player)
	local light = attachment and attachment:FindFirstChild(LIGHT_NAME)
	if light then
		light.Enabled = on
	end
end

local function canUseFlashlight(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and getAttachment(player) ~= nil
end

---------------------------------------------------------------------------
-- Game Pass de batería extendida
---------------------------------------------------------------------------
local function ownsExtendedBattery(player)
	if RunService:IsStudio() and PASS.StudioTestExtended then
		return true
	end
	if PASS_ID == 0 then
		return false
	end
	local ok, result = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, PASS_ID)
	end)
	if not ok then
		warn("[Linterna] No se pudo comprobar el Game Pass de " .. player.Name .. ": " .. tostring(result))
		return false
	end
	return result == true
end

local function grantExtendedBattery(player)
	local state = states[player]
	if not state or state.extended then
		return
	end
	state.extended = true
	local bonus = FL.ExtendedBatterySeconds - state.max
	state.max = FL.ExtendedBatterySeconds
	state.battery = math.clamp(state.battery + bonus, 0, state.max)
	player:SetAttribute("BatteryMax", state.max)
	player:SetAttribute("HasExtendedBattery", true)
	pushBattery(player, state)
	print("[Linterna] " .. player.Name .. " tiene batería extendida: " .. state.max .. " s")
end

-- Si alguien compra el pase durante la partida, se le aplica al momento
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
	if wasPurchased and PASS_ID ~= 0 and gamePassId == PASS_ID then
		grantExtendedBattery(player)
	end
end)

---------------------------------------------------------------------------
-- La linterna va en la cabeza del personaje: así todos ven su luz
---------------------------------------------------------------------------
local function mountFlashlight(player, head)
	local old = head:FindFirstChild(ATTACHMENT_NAME)
	if old then
		old:Destroy()
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = ATTACHMENT_NAME
	attachment.CFrame = FL.RemoteOffset

	local light = Instance.new("SpotLight")
	light.Name = LIGHT_NAME
	light.Face = Enum.NormalId.Front -- en un Attachment, Front es su eje -Z (hacia delante)
	light.Brightness = FL.Brightness
	light.Range = FL.Range
	light.Angle = FL.Angle
	light.Color = FL.Color
	light.Shadows = FL.Shadows
	local state = states[player]
	light.Enabled = state ~= nil and state.on == true
	light.Parent = attachment

	attachment.Parent = head
end

local function onCharacterAdded(player, character)
	setLightOn(player, false) -- al reaparecer empieza apagada; la batería se conserva

	local head = character:WaitForChild("Head", 10)
	if head then
		mountFlashlight(player, head)
	end
	-- Si Roblox sustituye la cabeza al cargar el avatar, se vuelve a montar
	character.ChildAdded:Connect(function(child)
		if child.Name == "Head" and child:IsA("BasePart") then
			mountFlashlight(player, child)
		end
	end)

	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Connect(function()
			if player.Character == character then
				setLightOn(player, false)
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Entrada y salida de jugadores
---------------------------------------------------------------------------
local function onPlayerAdded(player)
	if states[player] then
		return
	end
	local state = {
		battery = FL.BaseBatterySeconds,
		max = FL.BaseBatterySeconds,
		on = false,
		extended = false,
		lastToggle = 0,
		lastAim = 0,
		lastSent = -1,
	}
	states[player] = state
	player:SetAttribute("BatteryMax", state.max)
	player:SetAttribute("HasExtendedBattery", false)
	player:SetAttribute("FlashlightOn", false)
	pushBattery(player, state)

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end

	-- Al entrar en una partida, batería llena; al entrar o salir, linterna apagada
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		if player:GetAttribute("InMatch") == true then
			state.battery = state.max
			pushBattery(player, state)
		end
		setLightOn(player, false)
	end)

	-- Comprobar el Game Pass (la respuesta puede tardar un momento)
	if ownsExtendedBattery(player) and states[player] == state then
		grantExtendedBattery(player)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)

---------------------------------------------------------------------------
-- Encender / apagar: lo pide el cliente, decide el servidor
---------------------------------------------------------------------------
toggleRemote.OnServerEvent:Connect(function(player)
	local state = states[player]
	if not state then
		return
	end
	local now = os.clock()
	if now - state.lastToggle < 0.1 then
		return -- protección contra spam
	end
	state.lastToggle = now

	if state.on then
		setLightOn(player, false)
	elseif state.battery <= 0 then
		notify(player, "Sin batería. Busca una pila o a un compañero.")
	elseif canUseFlashlight(player) then
		setLightOn(player, true)
	end
end)

-- El cliente envía si mira arriba o abajo, para orientar la luz que ven los demás
aimRemote.OnServerEvent:Connect(function(player, pitch)
	local state = states[player]
	if not state or type(pitch) ~= "number" or pitch ~= pitch then
		return
	end
	local now = os.clock()
	if now - state.lastAim < 0.5 / FL.AimSendRate then
		return
	end
	state.lastAim = now

	local attachment = getAttachment(player)
	if attachment then
		pitch = math.clamp(pitch, -MAX_PITCH, MAX_PITCH)
		attachment.CFrame = FL.RemoteOffset * CFrame.Angles(pitch, 0, 0)
	end
end)

---------------------------------------------------------------------------
-- Gasto de batería: solo mientras la linterna está encendida
---------------------------------------------------------------------------
RunService.Heartbeat:Connect(function(dt)
	for player, state in pairs(states) do
		if state.on then
			state.battery = math.max(0, state.battery - dt * FL.DrainPerSecond)
			pushBattery(player, state)
			if state.battery <= 0 then
				setLightOn(player, false)
				notify(player, "Tu linterna se ha quedado sin batería.")
			end
		end
	end
end)

---------------------------------------------------------------------------
-- Pilas: cualquier Part con la etiqueta BatteryPickup
---------------------------------------------------------------------------
local function setPickupAvailable(part, available)
	part:SetAttribute("Taken", not available)
	if available then
		part.Transparency = part:GetAttribute("BaseTransparency") or 0
	else
		part.Transparency = 1
	end
	for _, child in ipairs(part:GetDescendants()) do
		if child:IsA("Light") or child:IsA("ProximityPrompt") then
			child.Enabled = available
		end
	end
end

local function setupPickup(part)
	-- Solo las pilas que están en el mundo: las de la plantilla de ServerStorage se
	-- preparan cuando su copia entra en Workspace al empezar una partida
	if not part:IsDescendantOf(workspace) or part:FindFirstChild("BatteryPrompt") then
		return
	end
	if not part:IsA("BasePart") then
		warn("[Linterna] La etiqueta " .. PICKUP.Tag .. " solo funciona en Parts: " .. part:GetFullName())
		return
	end
	part:SetAttribute("BaseTransparency", part.Transparency)

	local sound = Instance.new("Sound")
	sound.Name = "PickupSound"
	sound.SoundId = PICKUP.SoundId
	sound.PlaybackSpeed = PICKUP.SoundPlaybackSpeed
	sound.Volume = 0.8
	sound.RollOffMaxDistance = 40
	sound.Parent = part

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BatteryPrompt"
	prompt.ObjectText = "Pila"
	prompt.ActionText = "Recoger (+" .. PICKUP.RechargeSeconds .. " s)"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = PICKUP.HoldDuration
	prompt.MaxActivationDistance = PICKUP.MaxDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	prompt.Triggered:Connect(function(player)
		local state = states[player]
		if not state or part:GetAttribute("Taken") then
			return
		end
		-- El servidor comprueba la distancia: no se fía del cliente
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or (root.Position - part.Position).Magnitude > PICKUP.MaxDistance + 6 then
			return
		end
		if state.battery >= state.max - 0.5 then
			notify(player, "Tu batería ya está llena.")
			return
		end

		local before = state.battery
		state.battery = math.min(state.max, state.battery + PICKUP.RechargeSeconds)
		pushBattery(player, state)
		notify(player, "+" .. math.floor(state.battery - before + 0.5) .. " s de batería")
		sound:Play()

		setPickupAvailable(part, false)
		if PICKUP.RespawnSeconds > 0 then
			task.delay(PICKUP.RespawnSeconds, function()
				if part.Parent then
					setPickupAvailable(part, true)
				end
			end)
		end
	end)
end

for _, part in ipairs(CollectionService:GetTagged(PICKUP.Tag)) do
	setupPickup(part)
end
CollectionService:GetInstanceAddedSignal(PICKUP.Tag):Connect(setupPickup)
