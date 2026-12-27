# Frostbite Nightmare (Noche de Escarcha: Pesadilla)

A multiplayer horror game prototype for Roblox: a lobby with rooms, a battery-powered
flashlight, an abandoned hospital with a dark maze under it, a creature with AI (The Stalker),
closets to hide in, a jumpscare system, an escape sequence and a Game Pass shop (hidden until
`GameConfig.GamePass.ExtendedBatteryId` has a real ID).

> The in-game text (messages, signs, buttons, HUD) is in **Spanish**.

## Repository layout

| Folder | Contents |
|---|---|
| `backend/` | Server code: `ServerScriptService/` (Scripts) and `ServerStorage/` (BuildPrototype, BuildHospital) |
| `frontend/` | Client code: `StarterPlayer/StarterPlayerScripts/` (LocalScripts) |
| `shared/` | Code used by server and clients: `ReplicatedStorage/` (GameConfig, Jumpscare, CreatureModel, Sfx) |
| `phases/` | One folder per phase (1–5) with its place and its guide: [phases/README.md](phases/README.md) |
| `docs/` | Documentation: [hospital](docs/guides/hospital.md), [creature AI](docs/guides/creature-ai.md), [jumpscares](docs/guides/jumpscares.md) |
| `backups/` | Script and place copies taken before each big change |

**Latest place:** `NocheDeEscarcha_Pesadilla_fase6_hospital.rbxlx` (repository root). The one
before the hospital, `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx`, is kept next to it.

## Installing a script in Studio

Each `.lua` file goes into the object with the same name (without `.lua`) inside the
Roblox service named by its folder. For example
`backend/ServerScriptService/CreatureServer.lua` → **ServerScriptService > CreatureServer**.
The `backend/`, `frontend/` and `shared/` prefixes only group the files in the repository.

> **Don't paste `backend/ServerStorage/BuildPrototype.lua` into your place**: it is the base
> version, without the winter wings or the Musguero encounters.

## Setting everything up from scratch (without the places)

- ReplicatedStorage: `GameConfig`, `Jumpscare`, `CreatureModel`, `Sfx` (ModuleScripts).
- ServerScriptService: `DarknessSetup`, `FlashlightServer`, `MatchServer`, `FuseServer`,
  `CreatureServer`, `JumpscareServer`, `ShopServer`, `MusgueroServer`, `MissionServer` (Scripts).
- ServerStorage: `BuildPrototype`, `BuildHospital` (ModuleScripts).
- StarterPlayer > StarterPlayerScripts: `FlashlightClient`, `ObjectiveClient`,
  `CreatureClient`, `JumpscareClient`, `MusgueroClient`, `ShopClient`, `HospitalClient`,
  `MissionClient`, `EscapeClient` (LocalScripts).
- StarterPlayer > Properties: `CameraMode = LockFirstPerson`.
- Recommended: Workspace > Properties > uncheck `StreamingEnabled`.
- MatchServer builds the lobby and the map when Play is pressed if they are missing.

## Rules shared by all scripts

- Player: `InMatch` = alive inside a match; `MatchId` = their match (0 = none);
  `FusesCarried`; `Objective`; `CreatureDistance`, `Chased`, `Hidden`, `Hunted`; `Lives`,
  `Downed`, `Escaping`, `Glowsticks`.
- Map of each match (`Workspace > Matches > Match_<id>`): `MatchId`, `ExitOpen`,
  `State` (starting / running / ended), `StartedAt`, `EndsAt`, `FusesPlaced`,
  `FusesRequired`.
- To kill a player: `Humanoid.Health = 0`.
- Everything that belongs to a match goes **inside its map**: it is deleted with it.
- The flashlight, battery and fuse sounds are placeholders.
