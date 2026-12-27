# 🔦 Don't Run Out of Light

### ▶️ Play it on Roblox: [roblox.com/games/138981227217778](https://www.roblox.com/games/138981227217778)

A co-op horror game for Roblox, for 1 to 4 players, set in the abandoned **Hospital San
Escarcha**. There is no power, your flashlight's battery keeps draining and something walks the
corridors. Bring the power back, find the exit code in the hospital's dark basement and run.

On Roblox it is published in Spanish, as «🔦 NO TE QUEDES SIN LUZ [TERROR]» (maturity: Moderate,
ages 16+).

> The in-game text (messages, signs, buttons, HUD) is in **Spanish**. Here it is quoted
> «like this», with its meaning in English.

## How a match goes

In the lobby, walk into a room with up to 3 other players and press «Estoy listo» (I'm ready).
Then, in the hospital:

1. **Fuses.** Find 4 around the rooms and take them to the box in reception.
2. **Patient records.** The power comes back, badly, and the basement gate opens. Down there, in
   a dark maze that is different in every match and has walls that move, 3 records hold the
   digits of the exit code.
3. **Keypad.** Go back to reception and enter the code next to the exit.
4. **Escape.** The alarm goes off and the shutter rolls up: run.

- You have **3 lives**, **8 glow sticks** to mark the way and 30 minutes.
- A full battery gives 90 seconds of light. The green batteries around the map recharge it.
- **The Stalker** («El Acechador») roams the building: it sees, hears and searches for you. If
  your battery runs out, it screams, knows where you are and comes running.
- Closets hide you, unless it saw you get in.
- **The Musguero** («El Musguero») waits in the basement. Light it up once and it scares you;
  the second one costs you a life.

Everything in detail: [the hospital](docs/guides/hospital.md).

## Controls

The game is first person. Moving and looking around use Roblox's own controls.

| Action | Keyboard and mouse | Gamepad | Touch |
|---|---|---|---|
| Flashlight on / off | F | Y | «LUZ» (light) button |
| Drop a glow stick | G | L1 | «BARRA» (stick) button |
| Pick up, place, read, hide, get out | hold E | hold X | hold the on-screen prompt |
| Keypad | number keys or mouse; Backspace erases, X closes | choose the keys; B closes | tap the keys |
| Skip the escape sequence (after 2 s) | Space | B | «Saltar» (skip) |

## Repository layout

| Folder | Contents |
|---|---|
| `backend/` | Server code: `ServerScriptService/` (Scripts) and `ServerStorage/` (`BuildHospital` builds the hospital, `BuildPrototype` builds the lobby) |
| `frontend/` | Client code: `StarterPlayer/StarterPlayerScripts/` (LocalScripts) |
| `shared/` | Code used by server and clients: `ReplicatedStorage/` (GameConfig, Jumpscare, CreatureModel, Sfx) |
| `docs/` | Documentation: [hospital](docs/guides/hospital.md), [creature AI](docs/guides/creature-ai.md), [jumpscares](docs/guides/jumpscares.md) |

Almost every setting is in `shared/ReplicatedStorage/GameConfig.lua`.

## Opening the game

Open `DontRunOutOfLight_Hospital.rbxlx` (repository root) in Roblox Studio and
press Play: it has every script installed. While it is stopped the place looks empty, because
MatchServer builds the lobby and the hospital when Play is pressed.

## Installing a script in Studio

Each `.lua` file goes into the object with the same name (without `.lua`) inside the
Roblox service named by its folder. For example
`backend/ServerScriptService/CreatureServer.lua` → **ServerScriptService > CreatureServer**.
The `backend/`, `frontend/` and `shared/` prefixes only group the files in the repository.

> **Don't paste `backend/ServerStorage/BuildPrototype.lua` over the one in the place**: the
> repository copy builds a plain lobby, without the walls, roof and decoration of the place's.

## Setting everything up from scratch (without the place)

- ReplicatedStorage: `GameConfig`, `Jumpscare`, `CreatureModel`, `Sfx` (ModuleScripts).
- ServerScriptService: `DarknessSetup`, `FlashlightServer`, `MatchServer`, `FuseServer`,
  `CreatureServer`, `JumpscareServer`, `ShopServer`, `MusgueroServer`, `MissionServer` (Scripts).
- ServerStorage: `BuildPrototype`, `BuildHospital` (ModuleScripts).
- StarterPlayer > StarterPlayerScripts: `FlashlightClient`, `ObjectiveClient`,
  `CreatureClient`, `JumpscareClient`, `MusgueroClient`, `ShopClient`, `HospitalClient`,
  `MissionClient`, `EscapeClient` (LocalScripts).
- Lighting > Properties: `LightingStyle = Realistic` and `PrioritizeLightingQuality` checked.
- Recommended: Workspace > Properties > uncheck `StreamingEnabled`.

## Rules shared by all scripts

- Player: `InMatch` = alive inside a match; `MatchId` = their match (0 = none);
  `FusesCarried`; `Objective`; `CreatureDistance`, `Chased`, `Hidden`, `Hunted`; `Lives`,
  `Downed`, `Escaping`, `Glowsticks`.
- Map of each match (`Workspace > Matches > Match_<id>`): `MatchId`, `ExitOpen`,
  `State` (starting / running / ended), `StartedAt`, `EndsAt`, `FusesPlaced`,
  `FusesRequired`. The ones of the hospital's stages are in
  [the hospital](docs/guides/hospital.md#attributes).
- To kill a player: `Humanoid.Health = 0`. It costs them one life.
- Everything that belongs to a match goes **inside its map**: it is deleted with it.
- The flashlight, battery and fuse sounds are placeholders.
- The extended battery shop in the lobby stays hidden until
  `GameConfig.GamePass.ExtendedBatteryId` has a real ID.
