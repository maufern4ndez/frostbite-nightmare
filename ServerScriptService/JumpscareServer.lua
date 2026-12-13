--[[
	JumpscareServer  ·  Script  ·  ServerScriptService
	  · Prepara el canal de los sustos (ReplicatedStorage > JumpscareRemotes > PlayJumpscare).
	    Lo crea el módulo ReplicatedStorage > Jumpscare al cargarse aquí.
	  · Trampas de susto sin programar: pon la etiqueta (Tag) JumpscareTrigger a una Part.
	    Al tocarla, el jugador ve el susto. Atributos opcionales de la Part:
	      Profile   (texto)   qué susto de GameConfig.Jumpscare.Profiles (por defecto "Trampa")
	      Text      (texto)   el texto en pantalla (si no, el del susto)
	      Once      (bool)    true = a cada jugador solo le salta una vez (por defecto true)
	      Cooldown  (número)  con Once = false, segundos hasta que puede volver a saltarle
	                          al mismo jugador (por defecto 8)
	    La Part puede ser invisible (Transparency 1, CanCollide desactivado): solo necesita
	    CanTouch activado. Si está dentro del mapa de una partida, solo les salta a los
	    jugadores de esa partida, y nunca a quien está escondido en un armario.
	  · Probar con el juego en marcha (Command Bar, en la vista del servidor):
	      require(game.ReplicatedStorage.Jumpscare).PlayAll("Trampa")
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local StarterPlayer = game:GetService("StarterPlayer")

local Jumpscare = require(ReplicatedStorage:WaitForChild("Jumpscare"))

local TAG = "JumpscareTrigger"
local DEFAULT_PROFILE = "Trampa"
local DEFAULT_COOLDOWN = 8

local traps = {} -- [Part] = { connection, seen = { [UserId] = true }, nextTime = { [UserId] = os.clock() } }

-- El personaje (y su jugador) al que pertenece la pieza que ha tocado la trampa
local function playerFromHit(hit)
	local model = hit.Parent
	for _ = 1, 2 do -- la pieza puede estar dentro de un accesorio
		if not model then
			return nil
		end
		local player = Players:GetPlayerFromCharacter(model)
		if player then
			return player, model
		end
		model = model.Parent
	end
	return nil
end

-- El mapa de partida (Workspace > Matches > ...) en el que está la trampa, si está en uno
local function matchMapOf(part)
	local matches = workspace:FindFirstChild("Matches")
	if not matches or not part:IsDescendantOf(matches) then
		return nil
	end
	local map = part
	while map.Parent ~= matches do
		map = map.Parent
	end
	return map
end

local function onTouched(part, trap, hit)
	local player, character = playerFromHit(hit)
	if not player then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or player:GetAttribute("Hidden") == true then
		return
	end
	local map = matchMapOf(part)
	if map and not (player:GetAttribute("InMatch") == true
		and player:GetAttribute("MatchId") == map:GetAttribute("MatchId")) then
		return
	end

	local userId = player.UserId
	local once = part:GetAttribute("Once")
	if once == nil then
		once = true
	end
	if once and trap.seen[userId] then
		return
	end
	local now = os.clock()
	if now < (trap.nextTime[userId] or 0) then
		return
	end

	local profile = part:GetAttribute("Profile")
	if type(profile) ~= "string" or profile == "" then
		profile = DEFAULT_PROFILE
	end
	local text = part:GetAttribute("Text")
	local overrides = (type(text) == "string" and text ~= "") and { Text = text } or nil
	if Jumpscare.Play(player, profile, overrides) > 0 then
		trap.seen[userId] = true
		local cooldown = part:GetAttribute("Cooldown")
		trap.nextTime[userId] = now + (type(cooldown) == "number" and cooldown or DEFAULT_COOLDOWN)
	end
end

local function addTrap(part)
	if traps[part] or not part:IsA("BasePart") then
		return
	end
	local trap = { seen = {}, nextTime = {} }
	trap.connection = part.Touched:Connect(function(hit)
		onTouched(part, trap, hit)
	end)
	traps[part] = trap
end

local function removeTrap(part)
	local trap = traps[part]
	if trap then
		trap.connection:Disconnect()
		traps[part] = nil
	end
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(addTrap)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(removeTrap)
for _, part in ipairs(CollectionService:GetTagged(TAG)) do
	addTrap(part)
end

Players.PlayerRemoving:Connect(function(player)
	for _, trap in pairs(traps) do
		trap.nextTime[player.UserId] = nil
	end
end)

---------------------------------------------------------------------------
-- Avisos de montaje (salen en Output, en la ventana del servidor)
---------------------------------------------------------------------------
local playerScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
if not (playerScripts and playerScripts:FindFirstChild("JumpscareClient")) then
	warn("[JumpscareServer] Falta StarterPlayerScripts > JumpscareClient (LocalScript): los sustos del servidor no se verán.")
end
