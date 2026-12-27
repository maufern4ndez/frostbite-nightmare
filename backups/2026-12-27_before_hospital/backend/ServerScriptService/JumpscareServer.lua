--[[
	JumpscareServer  ·  Script  ·  ServerScriptService
	  · Sets up the jumpscare channel (ReplicatedStorage > JumpscareRemotes > PlayJumpscare).
	    The ReplicatedStorage > Jumpscare module creates it when loaded here.
	  · Jumpscare traps without code: give a Part the JumpscareTrigger tag.
	    When touched, the player sees the jumpscare. Optional Part attributes:
	      Profile   (string)  which jumpscare from GameConfig.Jumpscare.Profiles (default "Trampa")
	      Text      (string)  the on-screen text (otherwise, the jumpscare's)
	      Once      (bool)    true = it only fires once per player (default true)
	      Cooldown  (number)  with Once = false, seconds until it can fire again for the
	                          same player (default 8)
	    The Part can be invisible (Transparency 1, CanCollide off): it only needs
	    CanTouch on. If it is inside a match's map, it only fires for the players of
	    that match, and never for someone hiding in a closet.
	  · Testing with the game running (Command Bar, in the server view):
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

-- The character (and its player) that the part touching the trap belongs to
local function playerFromHit(hit)
	local model = hit.Parent
	for _ = 1, 2 do -- the part may be inside an accessory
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

-- The match map (Workspace > Matches > ...) the trap is in, if it is in one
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
-- Setup warnings (shown in Output, in the server window)
---------------------------------------------------------------------------
local playerScripts = StarterPlayer:FindFirstChild("StarterPlayerScripts")
if not (playerScripts and playerScripts:FindFirstChild("JumpscareClient")) then
	warn("[JumpscareServer] Falta StarterPlayerScripts > JumpscareClient (LocalScript): los sustos del servidor no se verán.")
end
