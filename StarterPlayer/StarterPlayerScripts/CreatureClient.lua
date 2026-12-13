--[[
	CreatureClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts  ·  Fase 4
	Lo que notas cuando la criatura anda cerca:
	  · Los bordes de la pantalla se oscurecen y el corazón late más rápido cuanto más
	    cerca está; si te persigue, el borde se vuelve rojo.
	  · Muy cerca, tu linterna parpadea.
	  · Escondido en un armario: miras hacia la puerta y un aviso te dice cómo salir.
	  · Si te atrapa: susto a pantalla completa.
	Lee los atributos CreatureDistance, Chased, Hidden e InMatch que pone CreatureServer.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local CREATURE = Config.Creature or {}
local player = Players.LocalPlayer
local caughtEvent = ReplicatedStorage:WaitForChild("CreatureRemotes"):WaitForChild("CreatureCaught")
local playerGui = player:WaitForChild("PlayerGui")

local NEAR_RANGE = 38     -- a partir de esta distancia empiezan los efectos
local FLICKER_RANGE = 16  -- más cerca de esto, tu linterna parpadea

---------------------------------------------------------------------------
-- Bordes oscuros (por debajo del resto de la interfaz)
---------------------------------------------------------------------------
local vignetteGui = Instance.new("ScreenGui")
vignetteGui.Name = "CreatureVignette"
vignetteGui.IgnoreGuiInset = true
vignetteGui.ResetOnSpawn = false
vignetteGui.DisplayOrder = -1
vignetteGui.Parent = playerGui

local edges = {}
local function addEdge(position, size, rotation)
	local frame = Instance.new("Frame")
	frame.Position = position
	frame.Size = size
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Color3.new(0, 0, 0)
	frame.BackgroundTransparency = 1
	frame.Parent = vignetteGui
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = frame
	table.insert(edges, frame)
end
addEdge(UDim2.fromScale(0, 0), UDim2.fromScale(0.35, 1), 0)      -- izquierda
addEdge(UDim2.fromScale(0.65, 0), UDim2.fromScale(0.35, 1), 180) -- derecha
addEdge(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.35), 90)     -- arriba
addEdge(UDim2.fromScale(0, 0.65), UDim2.fromScale(1, 0.35), 270) -- abajo

---------------------------------------------------------------------------
-- Aviso de escondido
---------------------------------------------------------------------------
local hudGui = Instance.new("ScreenGui")
hudGui.Name = "CreatureHUD"
hudGui.ResetOnSpawn = false
hudGui.DisplayOrder = 1
hudGui.Parent = playerGui

local exitHint = "mantén E para salir"
if UserInputService.TouchEnabled then
	exitHint = "toca «Salir» para salir"
elseif UserInputService.GamepadEnabled then
	exitHint = "mantén X para salir"
end

local hiddenLabel = Instance.new("TextLabel")
hiddenLabel.AnchorPoint = Vector2.new(0.5, 1)
hiddenLabel.Position = UDim2.new(0.5, 0, 1, -72) -- encima del panel de batería
hiddenLabel.Size = UDim2.new(1, -40, 0, 24)
hiddenLabel.BackgroundTransparency = 1
hiddenLabel.Font = Enum.Font.GothamBold
hiddenLabel.TextScaled = true
hiddenLabel.TextColor3 = Color3.fromRGB(190, 220, 255)
hiddenLabel.TextStrokeTransparency = 0.5
hiddenLabel.Text = "Escondido  ·  " .. exitHint
hiddenLabel.Visible = false
hiddenLabel.Parent = hudGui
local sizeLimit = Instance.new("UITextSizeConstraint")
sizeLimit.MaxTextSize = 18
sizeLimit.MinTextSize = 10
sizeLimit.Parent = hiddenLabel

-- Al esconderte: miras hacia la puerta del armario y su aviso dice «Salir» (solo en tu pantalla)
local localPrompt = nil

local function nearestClosetPrompt(position)
	local matches = workspace:FindFirstChild("Matches")
	if not matches then
		return nil
	end
	local best, bestDistance = nil, 5
	-- Solo se miran los armarios (carpeta Closets de cada partida), no todo el edificio
	for _, map in ipairs(matches:GetChildren()) do
		local closets = map:FindFirstChild("Closets")
		if closets then
			for _, object in ipairs(closets:GetDescendants()) do
				if object:IsA("ProximityPrompt") and object.Name == "ClosetPrompt" and object.Parent
					and object.Parent:IsA("BasePart") then
					local distance = (object.Parent.Position - position).Magnitude
					if distance < bestDistance then
						best, bestDistance = object, distance
					end
				end
			end
		end
	end
	return best
end

player:GetAttributeChangedSignal("Hidden"):Connect(function()
	if player:GetAttribute("Hidden") == true then
		task.wait(0.1) -- deja que llegue la nueva posición
		if player:GetAttribute("Hidden") ~= true then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local prompt = root and nearestClosetPrompt(root.Position)
		if prompt then
			localPrompt = prompt
			prompt.ActionText = "Salir"
			local door = prompt.Parent.Position
			local direction = Vector3.new(door.X - root.Position.X, 0, door.Z - root.Position.Z)
			local camera = workspace.CurrentCamera
			if camera and direction.Magnitude > 0.1 then
				local position = camera.CFrame.Position
				camera.CFrame = CFrame.lookAt(position, position + direction.Unit)
			end
		end
	elseif localPrompt then
		localPrompt.ActionText = "Esconderse"
		localPrompt = nil
	end
end)

---------------------------------------------------------------------------
-- Latido
---------------------------------------------------------------------------
local heartbeat = Instance.new("Sound")
heartbeat.Name = "Heartbeat"
heartbeat.SoundId = CREATURE.HeartbeatSoundId or ""
heartbeat.PlaybackSpeed = 0.55
heartbeat.Volume = 0
heartbeat.Parent = SoundService

local function thump(volume)
	heartbeat.Volume = volume
	heartbeat:Play()
end

---------------------------------------------------------------------------
-- Cada frame (después de FlashlightClient, que va en Camera + 1)
---------------------------------------------------------------------------
local nextBeat = 0
local beatBoost = 0
local shownAlpha, shownChased = nil, nil -- lo último que se puso en los bordes

RunService:BindToRenderStep("CreatureEffects", Enum.RenderPriority.Camera.Value + 2, function(dt)
	local now = os.clock()
	local inMatch = player:GetAttribute("InMatch") == true
	local distance = player:GetAttribute("CreatureDistance") or 999
	local chased = player:GetAttribute("Chased") == true

	local intensity = 0
	if inMatch then
		intensity = math.clamp(1 - (distance - 6) / (NEAR_RANGE - 6), 0, 1)
		if chased then
			intensity = math.max(intensity, 0.6)
		end
	end

	-- Latido: más rápido y más fuerte cuanto más cerca
	if intensity > 0.12 and now >= nextBeat then
		nextBeat = now + 1.1 - 0.7 * intensity
		beatBoost = 0.25
		local volume = 0.15 + 0.5 * intensity
		thump(volume)
		task.delay(0.17, function()
			thump(volume * 0.7)
		end)
	end
	beatBoost = math.max(0, beatBoost - dt)

	-- Los bordes solo se tocan si cambian (en el lobby, casi nunca)
	local alpha = math.clamp(intensity * 0.8 + beatBoost * intensity, 0, 0.95)
	if alpha ~= shownAlpha or chased ~= shownChased then
		shownAlpha, shownChased = alpha, chased
		local color = chased and Color3.fromRGB(90, 0, 0) or Color3.new(0, 0, 0)
		for _, frame in ipairs(edges) do
			frame.BackgroundColor3 = color
			frame.BackgroundTransparency = 1 - alpha
		end
	end

	-- Muy cerca: tu linterna parpadea (FlashlightClient ya le ha puesto el brillo de este frame)
	if inMatch and distance < FLICKER_RANGE then
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		local attachment = head and head:FindFirstChild("FlashlightAttachment")
		local light = attachment and attachment:FindFirstChild("Flashlight")
		if light and light.Enabled then
			local nearness = 1 - distance / FLICKER_RANGE
			if math.noise(now * 13, 4.2) < -0.2 + 0.45 * nearness then
				light.Brightness = light.Brightness * 0.08
			else
				light.Brightness = light.Brightness * (1 - 0.35 * nearness)
			end
		end
	end

	hiddenLabel.Visible = inMatch and player:GetAttribute("Hidden") == true
end)

---------------------------------------------------------------------------
-- Susto cuando te atrapa
-- Lo dibuja el sistema de jumpscares (ReplicatedStorage > Jumpscare, susto «Acechador»).
-- Si ese módulo no está o GameConfig.Jumpscare.Enabled = false, sale el susto sencillo de antes.
---------------------------------------------------------------------------
local jumpscareModule = nil -- false = no se pudo cargar
local function getJumpscare()
	if jumpscareModule == nil then
		local module = ReplicatedStorage:FindFirstChild("Jumpscare")
		if not (module and module:IsA("ModuleScript")) then
			return nil
		end
		local ok, result = pcall(require, module)
		if ok then
			jumpscareModule = result
		else
			warn("[CreatureClient] No se pudo cargar Jumpscare: " .. tostring(result))
			jumpscareModule = false
		end
	end
	return jumpscareModule or nil
end

local function legacyScare(creature)
	local layer = Instance.new("ScreenGui")
	layer.Name = "CreatureScare"
	layer.IgnoreGuiInset = true
	layer.ResetOnSpawn = false
	layer.DisplayOrder = 100
	layer.Parent = playerGui

	local view = Instance.new("ViewportFrame")
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundColor3 = Color3.fromRGB(8, 12, 20)
	view.Ambient = Color3.fromRGB(150, 165, 190)
	view.LightColor = Color3.fromRGB(170, 215, 255)
	view.Parent = layer

	if typeof(creature) == "Instance" and creature:FindFirstChild("Head") then
		local ok, copy = pcall(function()
			return creature:Clone()
		end)
		local copyHead = ok and copy and copy:FindFirstChild("Head")
		if copyHead then
			for _, object in ipairs(copy:GetDescendants()) do
				if object:IsA("Sound") then
					object:Destroy() -- en la copia sobran los sonidos
				end
			end
			copy.Parent = view
			local face = copyHead.Position
			local front = copyHead.CFrame.LookVector
			local camera = Instance.new("Camera")
			camera.FieldOfView = 60
			camera.CFrame = CFrame.lookAt(face + front * 6, face)
			camera.Parent = view
			view.CurrentCamera = camera
			TweenService:Create(camera, TweenInfo.new(0.2), { CFrame = CFrame.lookAt(face + front * 2.4, face) }):Play()
		end
	end

	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	flash.BackgroundTransparency = 0.2
	flash.BorderSizePixel = 0
	flash.Parent = layer
	TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.05, 0.8)
	label.Size = UDim2.fromScale(0.9, 0.1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(220, 235, 255)
	label.Text = string.upper(CREATURE.DisplayName or "La criatura") .. " TE HA ATRAPADO"
	label.Parent = layer

	local scream = Instance.new("Sound")
	scream.SoundId = CREATURE.AlertSoundId or ""
	scream.PlaybackSpeed = 0.7
	scream.Volume = 1
	scream.Parent = layer
	scream:Play()

	Debris:AddItem(layer, 1.8)
end

caughtEvent.OnClientEvent:Connect(function(creature)
	local Jumpscare = getJumpscare()
	if Jumpscare and Jumpscare.Play("Acechador", { Model = creature }) then
		return
	end
	legacyScare(creature)
end)
