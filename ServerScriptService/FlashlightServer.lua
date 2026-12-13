--[[
	FlashlightServer  ·  Script  ·  ServerScriptService
	The server is in charge: it stores each player's battery, decides whether the
	flashlight can turn on, drains it while it is on, applies battery pickup
	recharges and checks who owns the extended battery Game Pass.
	Phase 2: every match starts with a full battery and the flashlight off
	(signaled by the InMatch attribute, set by MatchServer).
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
-- Same as ShopServer: if the ID was written with quotes, it is still read as a number
local PASS_ID = tonumber(PASS.ExtendedBatteryId) or 0

local ATTACHMENT_NAME = "FlashlightAttachment"
local LIGHT_NAME = "Flashlight"
local MAX_PITCH = math.rad(80)

---------------------------------------------------------------------------
-- RemoteEvents: created automatically when Play is pressed (don't create them by hand)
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
remotes:SetAttribute("FlashlightServerVersion", 2) -- MatchServer checks that this script is the phase 2 version

---------------------------------------------------------------------------
-- Per-player state (lives only on the server)
---------------------------------------------------------------------------
local states = {}

local function notify(player, text)
	notifyRemote:FireClient(player, text)
end

-- Publishes the battery as a player attribute, rounded to tenths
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
-- Extended battery Game Pass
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

-- If someone buys the pass during the match, it is applied immediately
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
	if wasPurchased and PASS_ID ~= 0 and gamePassId == PASS_ID then
		grantExtendedBattery(player)
	end
end)

---------------------------------------------------------------------------
-- The flashlight goes on the character's head: that way everyone sees its light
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
	light.Face = Enum.NormalId.Front -- in an Attachment, Front is its -Z axis (forward)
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
	setLightOn(player, false) -- on respawn it starts off; the battery is kept

	local head = character:WaitForChild("Head", 10)
	if head then
		mountFlashlight(player, head)
	end
	-- If Roblox replaces the head when loading the avatar, it is set up again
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
-- Players joining and leaving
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

	-- On entering a match, full battery; on entering or leaving, flashlight off
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		if player:GetAttribute("InMatch") == true then
			state.battery = state.max
			pushBattery(player, state)
		end
		setLightOn(player, false)
	end)

	-- Check the Game Pass (the answer can take a moment)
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
-- Toggle on / off: the client asks, the server decides
---------------------------------------------------------------------------
toggleRemote.OnServerEvent:Connect(function(player)
	local state = states[player]
	if not state then
		return
	end
	local now = os.clock()
	if now - state.lastToggle < 0.1 then
		return -- spam protection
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

-- The client sends whether it looks up or down, to aim the light the others see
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
-- Battery drain: only while the flashlight is on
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
-- Batteries: any Part with the BatteryPickup tag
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
	-- Only batteries in the world: the ones in the ServerStorage template are
	-- prepared when their copy enters Workspace at the start of a match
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
		-- The server checks the distance: it doesn't trust the client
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
