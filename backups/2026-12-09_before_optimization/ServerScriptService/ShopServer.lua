--[[
	ShopServer  ·  Script  ·  ServerScriptService  ·  Fase 5
	Tienda del lobby: un mostrador junto al punto de aparición donde se compra el Game
	Pass de batería extendida (más segundos de luz). La partida se puede ganar sin él:
	hay pilas gratis por el mapa.
	  · Mantén E (o toca, o X en el mando) en «Comprar»: sale la ventana de compra de Roblox.
	  · Al comprar, FlashlightServer sube la batería al momento (ya escucha la compra).
	  · El ID del pase va en GameConfig.GamePass.ExtendedBatteryId, solo el número y sin
	    comillas (0 = tienda sin configurar).
	  · Si el juego es de tu cuenta, Roblox te da tu propio pase: verás «Ya tienes...» en
	    vez de la ventana de compra. La ventana la ven los jugadores que no lo tienen.
	  · Sitio propio (opcional): una Part ShopSpot dentro de Workspace > Lobby; el mostrador
	    se apoya en su cara de abajo y mira hacia su cara Front.
	El precio del cartel lo pone ShopClient en cada pantalla (puede variar según el país).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local StarterPlayer = game:GetService("StarterPlayer")
local Players = game:GetService("Players")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local PASS = Config.GamePass
local FL = Config.Flashlight
local PASS_ID = tonumber(PASS.ExtendedBatteryId) or 0

local WOOD = Color3.fromRGB(70, 48, 36)
local SIGN = Color3.fromRGB(20, 20, 24)
local GREEN = Color3.fromRGB(120, 230, 110)
local AMBER = Color3.fromRGB(255, 205, 120)

---------------------------------------------------------------------------
-- Canales compartidos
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
local shopRemotes = getOrCreate(ReplicatedStorage, "Folder", "ShopRemotes")
local mouseRemote = getOrCreate(shopRemotes, "RemoteEvent", "PurchaseMouse") -- true = soltar el ratón

local function notify(player, text)
	if player.Parent == Players then
		notifyRemote:FireClient(player, text)
	end
end

local function hideMarker(part)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

---------------------------------------------------------------------------
-- El mostrador
---------------------------------------------------------------------------
local function shopBase(lobby)
	local spot = lobby:FindFirstChild("ShopSpot")
	if spot and spot:IsA("BasePart") then
		hideMarker(spot)
		return spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0)
	end
	local spawnPad = lobby:FindFirstChild("LobbySpawn")
	if spawnPad and spawnPad:IsA("BasePart") then
		-- A la derecha del punto de aparición, mirando hacia él
		return spawnPad.CFrame * CFrame.new(12, -spawnPad.Size.Y / 2, -2) * CFrame.Angles(0, math.rad(90), 0)
	end
	return nil
end

local function buildShop(lobby, base)
	local model = Instance.new("Model")
	model.Name = "Shop"
	local function block(name, size, offset, color, material)
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = base * offset
		part.Anchored = true
		part.Color = color
		part.Material = material
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = model
		return part
	end

	local counter = block("Counter", Vector3.new(5, 3.5, 2), CFrame.new(0, 1.75, 0), WOOD, Enum.Material.WoodPlanks)
	-- Una pila grande de muestra sobre el mostrador, con brillo para verla a oscuras
	local battery = block("DisplayBattery", Vector3.new(2.6, 1.2, 1.2), CFrame.new(0, 4.1, 0), GREEN, Enum.Material.SmoothPlastic)
	battery.Shape = Enum.PartType.Cylinder
	battery.CanCollide = false
	local cap = block("DisplayCap", Vector3.new(0.3, 0.6, 0.6), CFrame.new(1.45, 4.1, 0), Color3.fromRGB(200, 200, 200),
		Enum.Material.Metal)
	cap.Shape = Enum.PartType.Cylinder
	cap.CanCollide = false
	local glow = Instance.new("PointLight")
	glow.Color = GREEN
	glow.Brightness = 1.2
	glow.Range = 14
	glow.Parent = battery

	-- Cartel sobre dos postes, legible desde el frente (cara Front del mostrador)
	block("PostLeft", Vector3.new(0.25, 5.6, 0.25), CFrame.new(-3.2, 2.8, 0.7), WOOD, Enum.Material.Wood)
	block("PostRight", Vector3.new(0.25, 5.6, 0.25), CFrame.new(3.2, 2.8, 0.7), WOOD, Enum.Material.Wood)
	local sign = block("Sign", Vector3.new(7, 3.2, 0.3), CFrame.new(0, 7.2, 0.7), SIGN, Enum.Material.SmoothPlastic)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Parent = sign
	local function line(name, text, color, top, height)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.Text = text
		label.TextColor3 = color
		label.Position = UDim2.fromScale(0.04, top)
		label.Size = UDim2.fromScale(0.92, height)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Parent = gui
		return label
	end
	line("Title", "BATERÍA EXTENDIDA", AMBER, 0.06, 0.34)
	line("Perk", FL.ExtendedBatterySeconds .. " s de luz en vez de " .. FL.BaseBatterySeconds,
		Color3.fromRGB(230, 230, 230), 0.42, 0.26)
	line("Price", "", GREEN, 0.72, 0.22)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Comprar"
	prompt.ObjectText = "Batería extendida"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	model.Parent = lobby
	return model
end

local function onShopTriggered(player)
	if player:GetAttribute("HasExtendedBattery") == true then
		notify(player, "Ya tienes la batería extendida (" .. FL.ExtendedBatterySeconds .. " s de luz)")
		return
	end
	if PASS_ID == 0 then
		notify(player, "La tienda no está configurada: falta el ID del Game Pass en GameConfig")
		return
	end
	mouseRemote:FireClient(player, true) -- ShopClient suelta el ratón para poder pulsar
	local ok, err = pcall(function()
		MarketplaceService:PromptGamePassPurchase(player, PASS_ID)
	end)
	if not ok then
		mouseRemote:FireClient(player, false)
		warn("[ShopServer] No se pudo abrir la compra: " .. tostring(err))
		notify(player, "No se pudo abrir la compra. Inténtalo otra vez.")
	end
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
	if PASS_ID == 0 or gamePassId ~= PASS_ID or player.Parent ~= Players then
		return
	end
	mouseRemote:FireClient(player, false) -- ventana cerrada: el ratón vuelve a la primera persona
	if wasPurchased then
		notify(player, "¡Gracias! Batería extendida activada: " .. FL.ExtendedBatterySeconds .. " s de luz")
	end
end)

---------------------------------------------------------------------------
-- Avisos de montaje (salen en Output, en la ventana del servidor)
---------------------------------------------------------------------------
if type(PASS.ExtendedBatteryId) ~= "number" then
	warn("[ShopServer] GameConfig.GamePass.ExtendedBatteryId tiene que ser un número sin comillas.")
end
local playerScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
local shopClient = playerScripts and playerScripts:FindFirstChild("ShopClient")
if not (shopClient and shopClient:IsA("LocalScript")) then
	warn("[ShopServer] Falta el LocalScript StarterPlayerScripts > ShopClient: en PC no se podrá pulsar la compra.")
end

---------------------------------------------------------------------------
-- Arranque: espera al lobby (MatchServer puede construirlo al pulsar Play)
---------------------------------------------------------------------------
local lobby = workspace:WaitForChild("Lobby", 60)
if not lobby then
	warn("[ShopServer] No hay Workspace > Lobby: no se ha puesto la tienda.")
	return
end

local shop = lobby:FindFirstChild("Shop")
if not shop then
	local base = shopBase(lobby)
	if not base then
		warn("[ShopServer] No encuentro LobbySpawn ni ShopSpot en el lobby: no se ha puesto la tienda.")
		return
	end
	shop = buildShop(lobby, base)
end

local prompt = shop:FindFirstChildWhichIsA("ProximityPrompt", true)
if prompt then
	prompt.Triggered:Connect(onShopTriggered)
else
	warn("[ShopServer] La tienda del lobby no tiene ProximityPrompt.")
end

-- Texto común del precio (ShopClient lo cambia en cada pantalla por el precio de ese jugador)
local priceLabel = shop:FindFirstChild("Price", true)
if priceLabel and priceLabel:IsA("TextLabel") then
	if PASS_ID == 0 then
		priceLabel.Text = "Sin configurar: pon el ID del pase en GameConfig"
	else
		priceLabel.Text = "Game Pass  ·  pulsa «Comprar»"
	end
end
if PASS_ID == 0 then
	print("[ShopServer] Tienda puesta. Funcionará cuando pongas el ID del Game Pass en GameConfig.")
end
