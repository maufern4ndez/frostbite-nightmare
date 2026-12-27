# The hospital · Dec 27, 2026

Matches take place in the abandoned **Hospital San Escarcha**: a building with eight rooms and
a dark basement, a maze that is different in every match.

**Place:** `DontRunOutOfLight_Hospital.rbxlx` (repository root). It already has
everything installed: open it and press Play.

**On Roblox:** published on Dec 27, 2026 as «🔦 NO TE QUEDES SIN LUZ [TERROR]» (experience
10795878578, place 138981227217778), public since that day (maturity: Moderate, ages 16+), 12
players per server. After changing the scripts, publish again from Studio over that same place.

## How a match goes

| Stage | What to do |
|---|---|
| 1 | No power. Find **4 fuses** around the rooms (2 at a time) and take them to the box in reception |
| 2 | The power comes back, badly, and the **basement gate** opens. In the maze there are **3 patient records**; each one tells part of the story and gives one digit of the code |
| 3 | Back to reception: enter the code on the **keypad** next to the exit (it only works once the 3 records are found). A wrong code rings a buzzer the creature hears |
| 4 | The shutter rolls up, the alarm goes off, the lights turn red. **Run** |

- **3 lives** per player. When you go down you come back in another part of the hospital with a
  full battery and without the fuses you were carrying.
- **8 glow sticks** (G, L1 or the «BARRA» (stick) button) to mark the way in the maze.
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
| `shared/ReplicatedStorage/GameConfig` | Every setting of the game |
| `shared/ReplicatedStorage/CreatureModel` | The creature's body and how it moves (server and clients) |
| `shared/ReplicatedStorage/Sfx` | Plays the sounds of `GameConfig.Sounds` on this player's screen |
| `backend/ServerStorage/BuildHospital` | Builds the hospital (`build`) and, for each match, its maze, records, closets and traps (`populate`) |
| `backend/ServerStorage/BuildPrototype` | Builds the lobby and its rooms |
| `backend/ServerScriptService/MatchServer` | Lobby rooms, each match's copy of the hospital, lives, exit door and escape |
| `backend/ServerScriptService/FuseServer` | The fuses and their box |
| `backend/ServerScriptService/MissionServer` | Stages, gate, records, keypad, hints, moving walls and glow sticks |
| `backend/ServerScriptService/CreatureServer` | The creature and the closets: see [creature AI](creature-ai.md) |
| `backend/ServerScriptService/MusgueroServer` | The Musguero, in the basement |
| `backend/ServerScriptService/DarknessSetup` | Darkness and lighting |
| `frontend/.../HospitalClient` | Lamps, darkness of the maze, ambient sound, P.A., small scares, «Te quedan N vidas» (N lives left) |
| `frontend/.../MissionClient` | Glow sticks, records, keypad and the lives counter |
| `frontend/.../CreatureClient` | The creature's limbs, the closet doors, your heartbeat, the scream |
| `frontend/.../ObjectiveClient` | The objective at the top of the screen |
| `frontend/.../EscapeClient` | The escape sequence |

The flashlight is in `FlashlightServer` and `FlashlightClient`, the extended battery shop in
`ShopServer` and `ShopClient`, and the full-screen scares in [jumpscares](jumpscares.md).

### Attributes

- Player: `Lives`, `Downed` (waiting to come back), `Escaping`, `Glowsticks`, `Hunted`.
- Match map: `Mission` ("Hospital"), `Stage` (1–4), `PowerOn`, `MazeOpen`, `RecordsFound`,
  `RecordsTotal`, `Clues`.
- Creature: `Mode` (how it moves). Closets: `Swing` (counter: the door swings).

## Lighting

Roblox replaced Voxel, ShadowMap and Future with Unified Lighting, so
`Lighting.Technology` no longer decides how the game looks. The place stores
`LightingStyle = Realistic` and `PrioritizeLightingQuality = true`; if `LightingStyle` were
ever reset, `DarknessSetup` says so in Output.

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

`MatchServer` builds the hospital when Play is pressed if `ServerStorage > Maps > Hospital`
doesn't exist, and copies it for every match. To edit it by hand, with the game stopped:

1. In the Command Bar, build it where you can see it:
   `require(game.ServerStorage.BuildHospital).build().Parent = workspace`
2. Change the `Hospital` model that appears in Workspace.
3. In ServerStorage, create a folder called `Maps` if there isn't one, and move `Hospital` into
   it. If you leave it in Workspace, the game doesn't use it and Output warns you.
4. Save. From then on that copy is used, and changes to `BuildHospital.build()` no longer show:
   delete the copy to go back to the one built by the script.

- Keep `PlayerSpawns`, `ExitDoor`, `ExitZone` and the marker folders (`FuseSpawns`,
  `RecordSpots`, `HidingSpots`, `PatrolPoints`…), even the empty ones: `BuildHospital.populate`
  fills those in every match.
- The basement's inner walls, records, closets and traps can't be edited by hand: `populate`
  draws them again in every match. Change `GameConfig.Maze` or `populate` instead.
- After changing `GameConfig.Maze.Cells`, reopen the place (Studio may keep the old value) and
  build the copy again: the outer walls of the basement are part of it.
