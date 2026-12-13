--[[
	GameConfig  ·  ModuleScript  ·  ReplicatedStorage  ·  Fase 4
	Todos los valores ajustables del prototipo están aquí.
	Lo leen el servidor y los clientes: no pongas nada secreto.
]]

local GameConfig = {}

GameConfig.Version = 4 -- los scripts comprueban que este archivo sea de su fase

---------------------------------------------------------------------------
-- LINTERNA Y BATERÍA
---------------------------------------------------------------------------
GameConfig.Flashlight = {
	-- Segundos de luz acumulada (solo se gastan con la linterna encendida).
	-- Cada partida empieza con la batería llena.
	BaseBatterySeconds = 90,        -- todos los jugadores
	ExtendedBatterySeconds = 135,   -- quien tenga el Game Pass de batería extendida
	DrainPerSecond = 1,             -- batería que se gasta por cada segundo encendida

	-- Controles
	ToggleKey = Enum.KeyCode.F,                  -- teclado
	ToggleGamepadButton = Enum.KeyCode.ButtonY,  -- mando
	ToggleCooldown = 0.25,                       -- segundos mínimos entre pulsaciones

	-- Aspecto de la luz (SpotLight)
	Brightness = 2.2,
	Range = 50,                     -- distancia que alcanza la luz, en studs
	Angle = 50,                     -- apertura del cono, en grados
	Color = Color3.fromRGB(255, 240, 210),
	Shadows = true,                 -- la linterna proyecta sombras

	-- Dónde nace la luz
	LocalOffset = CFrame.new(0.35, -0.3, -0.3),    -- la tuya, respecto a tu cámara
	RemoteOffset = CFrame.new(0.35, -0.1, -0.65),  -- la que ven los demás, respecto a tu cabeza
	AimSendRate = 12,               -- veces por segundo que se envía hacia dónde miras

	-- Batería baja
	LowBatteryFraction = 0.25,      -- por debajo de este porcentaje la barra se pone roja
	FlickerBelowFraction = 0.15,    -- por debajo de este porcentaje la luz parpadea

	-- Sonido del interruptor (provisional). Puedes cambiarlo por un audio de la
	-- Creator Store, por ejemplo: ClickSoundId = "rbxassetid://123456789",
	ClickSoundId = "rbxasset://sounds/volume_slider.ogg",
}

---------------------------------------------------------------------------
-- GAME PASS DE BATERÍA EXTENDIDA
---------------------------------------------------------------------------
GameConfig.GamePass = {
	ExtendedBatteryId = 0,          -- ID del Game Pass cuando lo crees (0 = todavía no hay)
	StudioTestExtended = false,     -- true = en Studio todos tienen batería extendida, sin comprar
}

---------------------------------------------------------------------------
-- PILAS (recargas gratis repartidas por el mapa)
---------------------------------------------------------------------------
GameConfig.BatteryPickups = {
	Tag = "BatteryPickup",          -- etiqueta (Tag) que convierte una Part en pila
	RechargeSeconds = 45,           -- segundos de luz que da cada pila
	RespawnSeconds = 60,            -- segundos hasta que reaparece (0 = no reaparece)
	HoldDuration = 0.4,             -- segundos manteniendo E (o el dedo) para recogerla
	MaxDistance = 8,                -- distancia máxima para recogerla
	SoundId = "rbxasset://sounds/volume_slider.ogg", -- provisional
	SoundPlaybackSpeed = 1.5,       -- pon 1 si cambias el sonido por otro
}

---------------------------------------------------------------------------
-- LOBBY Y SALAS
---------------------------------------------------------------------------
GameConfig.Lobby = {
	RoomCapacity = 4,               -- jugadores por sala
	CountdownSeconds = 20,          -- cuenta atrás desde que alguien pulsa «Estoy listo»
	ReadyCountdownSeconds = 3,      -- si todos están listos, la partida empieza en estos segundos
	LateJoinSeconds = 5,            -- si alguien entra tarde, quedan al menos estos segundos
}

---------------------------------------------------------------------------
-- PARTIDA
---------------------------------------------------------------------------
GameConfig.Match = {
	MapName = "TestBuilding",       -- modelo dentro de ServerStorage > Maps
	TimeLimitSeconds = 600,         -- 0 = sin límite de tiempo
	ExitOpenAtStart = false,        -- false = la salida empieza cerrada y la abren los fusibles
	SlotOrigin = Vector3.new(2000, 0, 0), -- dónde se colocan las copias del mapa
	SlotSpacing = 300,              -- distancia entre copias (una por cada partida a la vez)
}

---------------------------------------------------------------------------
-- FUSIBLES (abren la salida)
---------------------------------------------------------------------------
GameConfig.Fuses = {
	Required = 3,                   -- fusibles que hay que colocar para abrir la salida (mínimo 1)
	MaxCarried = 3,                 -- cuántos puede llevar cada jugador a la vez
	HoldDuration = 0.5,             -- segundos manteniendo E (o el dedo) para recoger o colocar
	MinSpawnDistance = 20,          -- distancia mínima entre un fusible y los puntos de aparición
	MinSeparation = 15,             -- distancia mínima entre fusibles
	SoundId = "rbxasset://sounds/volume_slider.ogg", -- provisional (recoger, colocar, abrir)
}

---------------------------------------------------------------------------
-- CRIATURA (patrulla el edificio y persigue)
---------------------------------------------------------------------------
GameConfig.Creature = {
	Enabled = true,                 -- false = partidas sin criatura
	DisplayName = "El Acechador",   -- nombre provisional
	SpawnDelay = 20,                -- segundos desde que empieza la partida hasta que despierta
	PatrolSpeed = 9,                -- paseando (los jugadores andan a 16)
	SearchSpeed = 12,               -- buscando por donde te perdió
	ChaseSpeed = 17,                -- persiguiendo: algo más rápida que tú
	SightRange = 16,                -- te ve a esta distancia si vas a oscuras...
	SightRangeLit = 40,             -- ...y a esta si llevas la linterna encendida
	FieldOfView = 100,              -- grados que abarca su vista
	HearRange = 7,                  -- te oye aunque no te vea (salvo si estás escondido)
	LoseTime = 4,                   -- segundos sin verte hasta que pierde el rastro
	SearchTime = 8,                 -- segundos que busca por donde te perdió
	CatchDistance = 4,              -- distancia a la que te atrapa
	-- Sonidos provisionales (cámbialos por audios de la Creator Store)
	FootstepsSoundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
	AlertSoundId = "rbxasset://sounds/impact_explosion_03.mp3",
	HeartbeatSoundId = "rbxasset://sounds/action_jump_land.mp3",
}

---------------------------------------------------------------------------
-- ESCONDITES (armarios)
---------------------------------------------------------------------------
GameConfig.Hiding = {
	HoldDuration = 0.3,             -- segundos manteniendo E para esconderse o salir
}

---------------------------------------------------------------------------
-- OSCURIDAD
---------------------------------------------------------------------------
GameConfig.Darkness = {
	ClockTime = 0,                         -- medianoche
	Ambient = Color3.fromRGB(7, 7, 10),    -- luz mínima del mundo (0, 0, 0 = negro total)
	ExposureCompensation = 0,              -- más negativo = más oscuro
	FogEnd = 120,                          -- a partir de esta distancia todo es negro
	-- Corrección de color: tono frío y apagado
	Contrast = 0.12,
	Saturation = -0.35,
	TintColor = Color3.fromRGB(220, 226, 255),
}

return GameConfig
