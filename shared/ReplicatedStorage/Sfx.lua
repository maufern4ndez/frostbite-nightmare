--[[
	Sfx  ·  ModuleScript  ·  ReplicatedStorage  ·  Phase 6 (used from LocalScripts)
	Small helpers to play the sounds of GameConfig.Sounds on this player's screen.
	  · Sfx.play("Slam", { Volume = 1, Speed = 1, Start = 0, Duration = 3, Loop = false, FadeIn = 0 })
	    Everywhere at once (not from a place). Returns an object with :Stop(fadeSeconds)
	    and :SetVolume(volume, seconds).
	  · Sfx.at(part or Vector3, "Growl", { Volume = 1, Speed = 1, Start = 0, Duration = 3, Range = 80 })
	    From a place in the world. Returns the Sound.
	The name can also be an ID ("rbxassetid://...").
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("GameConfig"))
local SOUNDS = Config.Sounds or {}

local Sfx = {}

local output = nil
local function getOutput()
	if not output or not output.Parent then
		output = Instance.new("AudioDeviceOutput")
		output.Name = "SfxOutput"
		output.Parent = SoundService
	end
	return output
end

local function wire(source, target)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = target
	return w
end

local function idOf(name)
	return SOUNDS[name] or name or ""
end

function Sfx.play(name, options)
	options = options or {}
	local handle = { stopped = false }
	local player = Instance.new("AudioPlayer")
	player.Name = "Sfx_" .. tostring(name)
	player.Asset = idOf(name)
	player.Looping = options.Loop == true
	player.PlaybackSpeed = options.Speed or 1
	-- The fader amplifies (up to 3x): many of these recordings are quiet
	local fader = Instance.new("AudioFader")
	local volume = options.Volume or 1
	fader.Volume = (options.FadeIn or 0) > 0 and 0 or volume
	fader.Parent = player
	player.Parent = SoundService
	wire(player, fader)
	local last = wire(fader, getOutput())
	last.Parent = player
	if (options.Start or 0) > 0 then
		player.TimePosition = options.Start
	end
	player:Play()

	function handle:SetVolume(value, seconds)
		if not self.stopped then
			TweenService:Create(fader, TweenInfo.new(seconds or 0.5), { Volume = value }):Play()
		end
	end
	function handle:Stop(fade)
		if self.stopped then
			return
		end
		self:SetVolume(0, fade or 0.1)
		self.stopped = true
		task.delay((fade or 0.1) + 0.05, function()
			player:Destroy()
		end)
	end
	if (options.FadeIn or 0) > 0 then
		handle:SetVolume(volume, options.FadeIn)
	end
	if not options.Loop then
		player.Ended:Once(function()
			handle:Stop(0)
		end)
		task.delay(options.Duration or 40, function()
			handle:Stop(options.Duration and 0.35 or 0)
		end)
	end
	return handle
end

function Sfx.at(where, name, options)
	options = options or {}
	local holder = where
	if typeof(where) == "Vector3" then
		holder = Instance.new("Part")
		holder.Name = "SfxPoint"
		holder.Size = Vector3.new(0.2, 0.2, 0.2)
		holder.Anchored = true
		holder.CanCollide = false
		holder.CanQuery = false
		holder.CanTouch = false
		holder.Transparency = 1
		holder.Position = where
		holder.Parent = workspace
	end
	local sound = Instance.new("Sound")
	sound.Name = "Sfx_" .. tostring(name)
	sound.SoundId = idOf(name)
	sound.Volume = options.Volume or 1
	sound.PlaybackSpeed = options.Speed or 1
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = options.Near or 8
	sound.RollOffMaxDistance = options.Range or 90
	sound.Parent = holder
	sound.TimePosition = options.Start or 0
	sound:Play()
	local life = options.Duration or 12
	task.delay(life, function()
		if sound.Parent then
			TweenService:Create(sound, TweenInfo.new(0.4), { Volume = 0 }):Play()
		end
	end)
	Debris:AddItem(holder ~= where and holder or sound, life + 0.5)
	return sound
end

return Sfx
