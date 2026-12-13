--[[
	JumpscareClient  ·  LocalScript  ·  StarterPlayer > StarterPlayerScripts
	  · Muestra los sustos que manda el servidor (JumpscareServer, trampas o tus scripts).
	  · Carga de antemano imágenes y gritos para que el susto salga al instante.
	  · Solo en Studio: con el juego en marcha, pulsa J (GameConfig.Jumpscare.StudioTestKey)
	    para ver un susto de prueba.
	El susto lo dibuja el módulo ReplicatedStorage > Jumpscare.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local Jumpscare = require(ReplicatedStorage:WaitForChild("Jumpscare"))
local settings = Config.Jumpscare or {}

-- Cargar de antemano (tarda un poco: no bloquea el resto)
task.spawn(function()
	local ok, err = pcall(Jumpscare.Preload)
	if not ok then
		warn("[JumpscareClient] " .. tostring(err))
	end
end)

-- Sustos que manda el servidor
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

-- Prueba rápida en Studio
if RunService:IsStudio() and typeof(settings.StudioTestKey) == "EnumItem" then
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not gameProcessed and input.KeyCode == settings.StudioTestKey then
			Jumpscare.Play(settings.StudioTestProfile or "Acechador")
		end
	end)
end
