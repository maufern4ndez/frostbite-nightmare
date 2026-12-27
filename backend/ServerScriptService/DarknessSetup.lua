--[[
	DarknessSetup  ·  Script  ·  ServerScriptService
	Darkens the world when you press Play. In edit mode you still see with light
	so building is comfortable; these changes disappear when the test stops.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local D = Config.Darkness

-- Realistic lighting (Unified Lighting): the flashlights cast real shadows. Places migrated from
-- the old voxel lighting stay on LightingStyle = Soft, and a game script may not be allowed to
-- change it: that is why it is stored in the place file and here it is only a second attempt.
pcall(function()
	Lighting.LightingStyle = Enum.LightingStyle.Realistic
end)
pcall(function()
	-- true = lighting quality over view distance (GameConfig.Darkness)
	Lighting.PrioritizeLightingQuality = D.PrioritizeLightingQuality ~= false
end)
local styleOk, style = pcall(function()
	return Lighting.LightingStyle
end)
if not styleOk or style ~= Enum.LightingStyle.Realistic then
	warn("[DarknessSetup] Para ver las sombras de las linternas pon a mano, en Studio: Lighting > LightingStyle = Realistic y PrioritizeLightingQuality activado.")
end

Lighting.ClockTime = D.ClockTime
Lighting.Brightness = 0                 -- no sun or moon
Lighting.Ambient = D.Ambient
Lighting.OutdoorAmbient = D.Ambient
Lighting.EnvironmentDiffuseScale = 0    -- the sky gives no light
Lighting.EnvironmentSpecularScale = 0
Lighting.ExposureCompensation = D.ExposureCompensation
Lighting.GlobalShadows = true
Lighting.FogColor = Color3.new(0, 0, 0)
Lighting.FogStart = 0
Lighting.FogEnd = D.FogEnd

-- An Atmosphere overrides the fog and brightens the ambient: it is removed during the match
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

-- Shadows of the lobby lamps (GameConfig.Darkness.LobbyLampShadows). The lobby may be
-- built by MatchServer when Play is pressed, so it waits until it exists.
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
