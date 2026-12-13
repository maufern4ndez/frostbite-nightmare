--[[
	GameConfig  ·  ModuleScript  ·  ReplicatedStorage  ·  Phase 5
	Every tunable value of the prototype is here.
	Both the server and the clients read it: don't put anything secret in it.
]]

local GameConfig = {}

GameConfig.Version = 4 -- scripts check that this file is from their phase (phase 5 changed nothing here)

---------------------------------------------------------------------------
-- FLASHLIGHT AND BATTERY
---------------------------------------------------------------------------
GameConfig.Flashlight = {
	-- Seconds of stored light (only spent with the flashlight on).
	-- Every match starts with a full battery.
	BaseBatterySeconds = 90,        -- all players
	ExtendedBatterySeconds = 135,   -- whoever owns the extended battery Game Pass
	DrainPerSecond = 1,             -- battery spent per second while on

	-- Controls
	ToggleKey = Enum.KeyCode.F,                  -- keyboard
	ToggleGamepadButton = Enum.KeyCode.ButtonY,  -- gamepad
	ToggleCooldown = 0.25,                       -- minimum seconds between presses

	-- Look of the light (SpotLight)
	Brightness = 2.2,
	Range = 50,                     -- distance the light reaches, in studs
	Angle = 50,                     -- cone angle, in degrees
	Color = Color3.fromRGB(255, 240, 210),
	Shadows = true,                 -- the flashlight casts shadows

	-- Where the light comes from
	LocalOffset = CFrame.new(0.35, -0.3, -0.3),    -- yours, relative to your camera
	RemoteOffset = CFrame.new(0.35, -0.1, -0.65),  -- the one others see, relative to your head
	AimSendRate = 12,               -- times per second where you look is sent

	-- Low battery
	LowBatteryFraction = 0.25,      -- below this fraction the bar turns red
	FlickerBelowFraction = 0.15,    -- below this fraction the light flickers

	-- Switch sound (placeholder). You can replace it with audio from the
	-- Creator Store, for example: ClickSoundId = "rbxassetid://123456789",
	ClickSoundId = "rbxasset://sounds/volume_slider.ogg",
}

---------------------------------------------------------------------------
-- EXTENDED BATTERY GAME PASS
---------------------------------------------------------------------------
GameConfig.GamePass = {
	ExtendedBatteryId = 0,          -- Game Pass ID once you create it (0 = none yet)
	StudioTestExtended = false,     -- true = in Studio everyone has the extended battery, without buying
}

---------------------------------------------------------------------------
-- BATTERIES (free recharges spread around the map)
---------------------------------------------------------------------------
GameConfig.BatteryPickups = {
	Tag = "BatteryPickup",          -- tag that turns a Part into a battery
	RechargeSeconds = 45,           -- seconds of light each battery gives
	RespawnSeconds = 60,            -- seconds until it respawns (0 = it doesn't respawn)
	HoldDuration = 0.4,             -- seconds holding E (or your finger) to pick it up
	MaxDistance = 8,                -- maximum distance to pick it up
	SoundId = "rbxasset://sounds/volume_slider.ogg", -- placeholder
	SoundPlaybackSpeed = 1.5,       -- set to 1 if you replace the sound with another one
}

---------------------------------------------------------------------------
-- LOBBY AND ROOMS
---------------------------------------------------------------------------
GameConfig.Lobby = {
	RoomCapacity = 4,               -- players per room
	CountdownSeconds = 20,          -- countdown from when someone presses «Estoy listo» (I'm ready)
	ReadyCountdownSeconds = 3,      -- if everyone is ready, the match starts in this many seconds
	LateJoinSeconds = 5,            -- if someone joins late, at least this many seconds remain
}

---------------------------------------------------------------------------
-- MATCH
---------------------------------------------------------------------------
GameConfig.Match = {
	MapName = "TestBuilding",       -- model inside ServerStorage > Maps
	TimeLimitSeconds = 600,         -- 0 = no time limit
	ExitOpenAtStart = false,        -- false = the exit starts closed and the fuses open it
	SlotOrigin = Vector3.new(2000, 0, 0), -- where the map copies are placed
	SlotSpacing = 300,              -- distance between copies (one per simultaneous match)
}

---------------------------------------------------------------------------
-- FUSES (they open the exit)
---------------------------------------------------------------------------
GameConfig.Fuses = {
	Required = 3,                   -- fuses that must be placed to open the exit (minimum 1)
	MaxCarried = 3,                 -- how many each player can carry at once
	HoldDuration = 0.5,             -- seconds holding E (or your finger) to pick up or place
	MinSpawnDistance = 20,          -- minimum distance between a fuse and the spawn points
	MinSeparation = 15,             -- minimum distance between fuses
	SoundId = "rbxasset://sounds/volume_slider.ogg", -- placeholder (pick up, place, open)
}

---------------------------------------------------------------------------
-- CREATURE (patrols the building and chases)
---------------------------------------------------------------------------
GameConfig.Creature = {
	Enabled = true,                 -- false = matches without the creature
	DisplayName = "El Acechador",   -- placeholder name
	SpawnDelay = 20,                -- seconds from the start of the match until it wakes up
	PatrolSpeed = 9,                -- walking (players walk at 16)
	SearchSpeed = 12,               -- searching where it lost you
	ChaseSpeed = 17,                -- chasing: somewhat faster than you
	SightRange = 16,                -- it sees you at this distance if you are in the dark...
	SightRangeLit = 40,             -- ...and at this one if your flashlight is on
	FieldOfView = 100,              -- degrees its sight covers
	HearRange = 7,                  -- it hears you even without seeing you (unless you are hidden)
	LoseTime = 4,                   -- seconds without seeing you until it loses the trail
	SearchTime = 8,                 -- seconds it searches where it lost you
	CatchDistance = 4,              -- distance at which it catches you
	DirectChaseRange = 24,          -- chasing: if it sees you closer than this with nothing in between, it goes straight
	                                -- without computing a path (saves server work). 0 = always computes a path
	-- Placeholder sounds (replace them with audio from the Creator Store)
	FootstepsSoundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
	AlertSoundId = "rbxasset://sounds/impact_explosion_03.mp3",
	HeartbeatSoundId = "rbxasset://sounds/action_jump_land.mp3",
}

---------------------------------------------------------------------------
-- HIDING SPOTS (closets)
---------------------------------------------------------------------------
GameConfig.Hiding = {
	HoldDuration = 0.3,             -- seconds holding E to hide or get out
}

---------------------------------------------------------------------------
-- DARKNESS
---------------------------------------------------------------------------
GameConfig.Darkness = {
	ClockTime = 0,                         -- midnight
	Ambient = Color3.fromRGB(7, 7, 10),    -- minimum world light (0, 0, 0 = pitch black)
	ExposureCompensation = 0,              -- more negative = darker
	FogEnd = 120,                          -- beyond this distance everything is black
	-- Color correction: cold, muted tone
	Contrast = 0.12,
	Saturation = -0.35,
	TintColor = Color3.fromRGB(220, 226, 255),
	-- Performance (especially on mobile). The current values are the usual ones.
	PrioritizeLightingQuality = true,      -- false = Roblox may lower lighting quality to run smoother
	LobbyLampShadows = true,               -- false = the lobby lamps cast no shadows
}

---------------------------------------------------------------------------
-- JUMPSCARES (full-screen scares). Drawn by ReplicatedStorage > Jumpscare.
---------------------------------------------------------------------------
GameConfig.Jumpscare = {
	Enabled = true,                 -- false = the old simple jumpscares come back

	-- IMAGE: ID of an image uploaded to Roblox: "rbxassetid://123456" or just the number.
	-- "" = no image: the creature is shown in 3D or, if there is none, a fallback face.
	-- Note: it must be the IMAGE ID (Asset Manager > Images > Copy ID), not the Decal's.
	ImageId = "",
	ImageScaleType = "Crop",        -- "Crop" = fills the screen (crops the edges) · "Fit" = shown whole

	-- SCREAM
	SoundId = "rbxassetid://116969678101231",
	Volume = 1.6,                   -- 0 to 10
	PlaybackSpeed = 1,              -- pitch: below 1 = deeper and slower
	SoundStart = 0,                 -- second of the audio where it starts (to skip initial silence)
	SoundDuration = 2,              -- seconds it plays; at the end it fades out quickly (0 = whole)
	SoundDistortion = 0.3,          -- 0 to 1: makes it dirtier and harsher

	-- LOW THUD played together with the scream ("" = none)
	StingSoundId = "rbxasset://sounds/impact_explosion_03.mp3",
	StingVolume = 1.2,
	StingPlaybackSpeed = 0.55,

	-- DURATION AND EFFECTS
	Duration = 1.3,                 -- seconds the image is shown; then it vanishes abruptly
	Aftershock = 0.7,               -- seconds of red, blurry, shaking screen afterwards
	ShakeIntensity = 1,             -- image shake (0 = still)
	CameraShake = true,             -- your camera shakes too
	Glitch = 0.6,                   -- 0 to 1: glitches, lines and color split
	RedScreen = true,               -- pulsing red screen
	Flashes = true,                 -- false = no white flashes or flickering (for light-sensitive people)
	Text = "",                      -- on-screen text. {criatura} = the creature's name

	-- RULES
	Priority = 1,                   -- a higher-priority jumpscare cuts off the one being shown
	ServerCooldown = 2,             -- minimum seconds between two server jumpscares to the same player
	ClientCooldown = 0.5,           -- and between two consecutive jumpscares on the same screen

	-- STUDIO TEST: with the game running, press this key (only works in Studio)
	StudioTestKey = Enum.KeyCode.J,
	StudioTestProfile = "Acechador",

	-- EACH JUMPSCARE can override any of the values above; whatever it doesn't set,
	-- it takes from above. To use a new one from a script: Jumpscare.Play(player, "Name").
	Profiles = {
		Acechador = {               -- when the creature catches you
			Text = "{criatura} TE HA ATRAPADO",
			SoundId = "rbxassetid://111964193492156",
			Priority = 3,
		},
		Musguero = {                -- The Musguero when you see it with the flashlight
			ImageId = "",           -- "" = never an image: always its 3D model
			Text = "EL MUSGUERO TE ATRAPÓ",
			SoundId = "rbxassetid://113309977574893",
			SoundStart = 0.45,
			Priority = 3,
		},
		Trampa = {                  -- Parts with the JumpscareTrigger tag
			Duration = 1.1,
		},
	},
}

return GameConfig
