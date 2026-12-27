# The hospital (phase 6) · Dec 27, 2026

Matches now take place in the abandoned **Hospital San Escarcha**: a building with eight rooms
and, below it, a dark maze that is different in every match.

**Place:** `NocheDeEscarcha_Pesadilla_fase6_hospital.rbxlx` (repository root). It already has
everything installed: open it and press Play. The previous place
(`NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx`) was not touched, and the scripts as they
were before are in `backups/2026-12-27_before_hospital/`.

**On Roblox:** published on Dec 27, 2026 as «🔦 NO TE QUEDES SIN LUZ [TERROR]» (experience
10795878578, place 138981227217778), private, 12 players per server. After changing the scripts,
publish again from Studio over that same place.

## How a match goes

| Stage | What to do |
|---|---|
| 1 | No power. Find **4 fuses** around the rooms (2 at a time) and take them to the box in reception |
| 2 | The power comes back, badly, and the **basement gate** opens. In the maze there are **3 patient records**; each one tells part of the story and gives one digit of the code |
| 3 | Back to reception: enter the code on the **keypad** next to the exit (it only works once the 3 records are found). A wrong code rings a buzzer the creature hears |
| 4 | The shutter rolls up, the alarm goes off, the lights turn red. **Run** |

- **3 lives** per player. When you go down you come back in another part of the hospital with a
  full battery and without the fuses you were carrying.
- **8 glow sticks** (G, L1 or the «BARRA» button) to mark the way in the maze.
- Some walls of the maze **move** during the match.
- If nobody makes progress for a while, the P.A. gives a hint.

## Without battery

When your battery runs out the creature **screams at you** (its face flashes on your screen),
knows where you are and comes running. Until you find a battery it sees you from farther away
in the dark and chases you at 21 studs/s instead of 17 (you run at 16). Every 18 seconds it
finds out again where you are. Closets still work.

Settings: `GameConfig.Creature.NoBattery` (`ExtraSpeed`, `SightRange`, `SniffEvery`, `Scream`,
`ScreamFace`, or `Enabled = false` to remove it).

## The escape sequence

Whoever reaches the exit sees a sequence of about 14 seconds (it can be skipped after 2): the
run down the tunnel with the creature behind while the lamps die, the slide under the shutter,
the hand, the banging, and one last scare. It is drawn on the player's own screen, on a set far
from the map. Teammates see them run down the tunnel with the creature after them.

If a client never answers, the server sends the player back to the lobby after 22 seconds.
Settings: `GameConfig.Escape`.

## Scripts

| Script | What it does |
|---|---|
| `shared/ReplicatedStorage/CreatureModel` | The creature's body and how it moves (server and clients) |
| `shared/ReplicatedStorage/Sfx` | Plays the sounds of `GameConfig.Sounds` on this player's screen |
| `backend/ServerStorage/BuildHospital` | Builds the hospital (`build`) and, for each match, its maze, records, closets and traps (`populate`) |
| `backend/ServerScriptService/MissionServer` | Stages, gate, records, keypad, hints, moving walls and glow sticks |
| `frontend/.../HospitalClient` | Lamps, darkness of the maze, ambient sound, P.A., small scares, «Te quedan N vidas» |
| `frontend/.../MissionClient` | Glow sticks, records, keypad and the lives counter |
| `frontend/.../EscapeClient` | The escape sequence |

Changed: `GameConfig`, `MatchServer` (lives, exit door, escape), `FuseServer`, `CreatureServer`
(new body, out-of-battery hunt), `CreatureClient` (limbs, closet doors, the scream) and
`DarknessSetup` (Unified Lighting).

### Attributes added

- Player: `Lives`, `Downed` (waiting to come back), `Escaping`, `Glowsticks`, `Hunted`.
- Match map: `Mission` ("Hospital"), `Stage` (1–4), `PowerOn`, `MazeOpen`, `RecordsFound`,
  `RecordsTotal`, `Clues`.
- Creature: `Mode` (how it moves). Closets: `Swing` (counter: the door swings).

## Lighting

Roblox replaced Voxel, ShadowMap and Future with Unified Lighting, so
`Lighting.Technology` no longer decides how the game looks. The place stores
`LightingStyle = Realistic` and `PrioritizeLightingQuality = true`; if they were ever reset,
`DarknessSetup` says so in Output.

To make it darker or brighter: `Flashlight.Brightness`, `Darkness.Ambient`, `Maze.Ambient` and
`Maze.FogEnd` in `GameConfig`.

## What was tested

- **Alone in Studio:** the whole match from the lobby to the exit, the escape sequence (watched
  and skipped), going down and coming back, the out-of-battery hunt, and the creature walking
  around the hospital and the maze.
- **Two simulated players** (`StudioTestService`): joining a room, going down while the other
  plays, sharing the records, two keypads open at once, and escaping or leaving the game in the
  middle of the escape.
- **Simulated phone** (Galaxy A06): the texts and buttons don't cover each other.

**Not tested:** real players over the internet, a real phone and a gamepad.

## Changing the map

The map is built when Play is pressed if `ServerStorage > Maps > Hospital` doesn't exist. To
edit it by hand, build it once in the command bar with
`require(game.ServerStorage.BuildHospital).build()`, change it and save: from then on that
copy is used. Keep the marker folders (`FuseSpawns`, `RecordSpots`, `PatrolPoints`…).
To go back to the old building: `GameConfig.Match.MapName = "TestBuilding"`.
