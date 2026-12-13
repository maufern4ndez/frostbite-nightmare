--[[
	GameConfig  ·  ModuleScript  ·  ReplicatedStorage  ·  Fase 5
	Todos los valores ajustables del prototipo están aquí.
	Lo leen el servidor y los clientes: no pongas nada secreto.
]]

local GameConfig = {}

GameConfig.Version = 4 -- los scripts comprueban que este archivo sea de su fase (la fase 5 no cambió nada aquí)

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
	DirectChaseRange = 24,          -- persiguiendo: si te ve a menos de esto y sin nada en medio, va recto
	                                -- sin calcular camino (ahorra servidor). 0 = siempre calcula camino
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
	-- Rendimiento (sobre todo en móviles). Los valores de ahora son los de siempre.
	PrioritizeLightingQuality = true,      -- false = Roblox puede bajar la calidad de luz para ir más fluido
	LobbyLampShadows = true,               -- false = las farolas del lobby no proyectan sombras
}

---------------------------------------------------------------------------
-- JUMPSCARES (sustos a pantalla completa). Los dibuja ReplicatedStorage > Jumpscare.
---------------------------------------------------------------------------
GameConfig.Jumpscare = {
	Enabled = true,                 -- false = vuelven los sustos sencillos de antes

	-- IMAGEN: ID de una imagen subida a Roblox: "rbxassetid://123456" o solo el número.
	-- "" = sin imagen: se ve la criatura en 3D o, si no hay, una cara de reserva.
	-- Ojo: tiene que ser el ID de la IMAGEN (Asset Manager > Images > Copy ID), no el del Decal.
	ImageId = "",
	ImageScaleType = "Crop",        -- "Crop" = llena la pantalla (recorta bordes) · "Fit" = se ve entera

	-- GRITO
	SoundId = "rbxassetid://116969678101231",
	Volume = 1.6,                   -- 0 a 10
	PlaybackSpeed = 1,              -- tono: menos de 1 = más grave y lento
	SoundStart = 0,                 -- segundo del audio en el que empieza (para saltar un silencio inicial)
	SoundDuration = 2,              -- segundos que suena; al final se apaga rápido (0 = entero)
	SoundDistortion = 0.3,          -- 0 a 1: lo ensucia y lo hace más áspero

	-- GOLPE GRAVE que suena a la vez que el grito ("" = ninguno)
	StingSoundId = "rbxasset://sounds/impact_explosion_03.mp3",
	StingVolume = 1.2,
	StingPlaybackSpeed = 0.55,

	-- DURACIÓN Y EFECTOS
	Duration = 1.3,                 -- segundos que se ve la imagen; luego desaparece de golpe
	Aftershock = 0.7,               -- segundos de pantalla roja, borrosa y temblando después
	ShakeIntensity = 1,             -- sacudida de la imagen (0 = quieta)
	CameraShake = true,             -- también tiembla tu cámara
	Glitch = 0.6,                   -- 0 a 1: cortes, rayas y desdoblamiento de color
	RedScreen = true,               -- pantalla roja que late
	Flashes = true,                 -- false = sin destellos blancos ni parpadeos (personas sensibles a la luz)
	Text = "",                      -- texto en pantalla. {criatura} = el nombre de la criatura

	-- REGLAS
	Priority = 1,                   -- un susto con más prioridad corta al que se esté viendo
	ServerCooldown = 2,             -- segundos mínimos entre dos sustos del servidor al mismo jugador
	ClientCooldown = 0.5,           -- y entre dos sustos seguidos en la misma pantalla

	-- PRUEBA EN STUDIO: con el juego en marcha, pulsa esta tecla (solo funciona en Studio)
	StudioTestKey = Enum.KeyCode.J,
	StudioTestProfile = "Acechador",

	-- CADA SUSTO puede cambiar cualquiera de los valores de arriba; lo que no ponga,
	-- lo toma de arriba. Para usar uno nuevo desde un script: Jumpscare.Play(jugador, "Nombre").
	Profiles = {
		Acechador = {               -- cuando te atrapa la criatura
			Text = "{criatura} TE HA ATRAPADO",
			SoundId = "rbxassetid://111964193492156",
			Priority = 3,
		},
		Musguero = {                -- El Musguero al verlo con la linterna
			ImageId = "",           -- "" = nunca imagen: siempre su modelo en 3D
			Text = "EL MUSGUERO TE ATRAPÓ",
			SoundId = "rbxassetid://113309977574893",
			SoundStart = 0.45,
			Priority = 3,
		},
		Trampa = {                  -- Parts con la etiqueta JumpscareTrigger
			Duration = 1.1,
		},
	},
}

return GameConfig
