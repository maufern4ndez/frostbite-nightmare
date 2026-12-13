--[[
	DarknessSetup  ·  Script  ·  ServerScriptService
	Oscurece el mundo al pulsar Play. En modo edición sigues viendo con luz
	para construir cómodo; estos cambios desaparecen al detener la prueba.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local D = Config.Darkness

-- Iluminación realista: las luces locales (las linternas) proyectan sombras.
-- Sustituye a la antigua opción Technology = Future.
local styleOk = pcall(function()
	Lighting.LightingStyle = Enum.LightingStyle.Realistic
	-- true = calidad de luz antes que distancia de visión (GameConfig.Darkness)
	Lighting.PrioritizeLightingQuality = D.PrioritizeLightingQuality ~= false
end)
if not styleOk then
	warn("[DarknessSetup] Esta versión no tiene LightingStyle: pon Lighting > Technology = Future a mano.")
end

Lighting.ClockTime = D.ClockTime
Lighting.Brightness = 0                 -- sin sol ni luna
Lighting.Ambient = D.Ambient
Lighting.OutdoorAmbient = D.Ambient
Lighting.EnvironmentDiffuseScale = 0    -- el cielo no ilumina
Lighting.EnvironmentSpecularScale = 0
Lighting.ExposureCompensation = D.ExposureCompensation
Lighting.GlobalShadows = true
Lighting.FogColor = Color3.new(0, 0, 0)
Lighting.FogStart = 0
Lighting.FogEnd = D.FogEnd

-- Un Atmosphere anula la niebla y aclara el ambiente: se quita durante la partida
for _, child in ipairs(Lighting:GetChildren()) do
	if child:IsA("Atmosphere") or child:IsA("SunRaysEffect") then
		child:Destroy()
	end
end

local colorCorrection = Instance.new("ColorCorrectionEffect")
colorCorrection.Name = "HorrorColor"
colorCorrection.Contrast = D.Contrast
colorCorrection.Saturation = D.Saturation
colorCorrection.TintColor = D.TintColor
colorCorrection.Parent = Lighting

-- Sombras de las farolas del lobby (GameConfig.Darkness.LobbyLampShadows). El lobby lo puede
-- construir MatchServer al pulsar Play, así que se espera a que exista.
if D.LobbyLampShadows == false then
	task.spawn(function()
		local lobby = workspace:WaitForChild("Lobby", 60)
		local lamps = lobby and lobby:WaitForChild("Lamps", 10)
		if lamps then
			for _, light in ipairs(lamps:GetDescendants()) do
				if light:IsA("Light") then
					light.Shadows = false
				end
			end
		end
	end)
end
