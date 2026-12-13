--[[
	JumpscareClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts
	  · Shows the jumpscares sent by the server (JumpscareServer, traps or your scripts).
	  · Preloads images and screams so the jumpscare appears instantly.
	  · Studio only: with the game running, press J (GameConfig.Jumpscare.StudioTestKey)
	    to see a test jumpscare.
	The jumpscare is drawn by the ReplicatedStorage > Jumpscare module.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local Jumpscare = require(ReplicatedStorage:WaitForChild("Jumpscare"))
local settings = Config.Jumpscare or {}

-- Preload (takes a moment: doesn't block the rest)
task.spawn(function()
	local ok, err = pcall(Jumpscare.Preload)
	if not ok then
		warn("[JumpscareClient] " .. tostring(err))
	end
end)

-- Jumpscares sent by the server
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("JumpscareRemotes", 30)
	local playRemote = remotes and remotes:WaitForChild("PlayJumpscare", 10)
	if not playRemote then
		warn("[JumpscareClient] Falta ServerScriptService > JumpscareServer (Script): solo funcionan los sustos de la criatura.")
		return
	end
	playRemote.OnClientEvent:Connect(function(profileName, overrides)
		Jumpscare.Play(profileName, overrides)
	end)
end)

-- Quick test in Studio
if RunService:IsStudio() and typeof(settings.StudioTestKey) == "EnumItem" then
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == settings.StudioTestKey then
			Jumpscare.Play(settings.StudioTestProfile or "Acechador")
		end
	end)
end
