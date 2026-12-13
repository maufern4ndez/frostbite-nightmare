# Phase 4: creature and hiding spots

**Place:** `NocheDeEscarcha_Pesadilla_fase4.rbxlx`

## What it added

- **The Stalker** («El Acechador», placeholder name) wakes up 20 s after the match starts
  and roams the original building. In this phase: with your flashlight on it sees you from
  far away (instantly if you point it at it); in the dark, only up close. If it sees you, it
  chases you a bit faster than you walk: break its line of sight or hide.
  The AI was rewritten on Dec 12, 2026: see
  [docs/guides/creature-ai.md](../../docs/guides/creature-ai.md).
- **Slatted closets** (four, against the walls of the original building): hold E to hide
  and again to get out.
- **Effects:** dark screen edges and a heartbeat when it is close, a red border when it is
  chasing you, and your flashlight flickers when it is very close. If it catches you:
  jumpscare and you respawn in the lobby.

## Scripts

| Script | Type | Repository path |
|---|---|---|
| `CreatureServer` | Script | `backend/ServerScriptService/CreatureServer.lua` |
| `CreatureClient` | LocalScript | `frontend/StarterPlayer/StarterPlayerScripts/CreatureClient.lua` |
| `FuseServer` | Script | `backend/ServerScriptService/FuseServer.lua` (no pickups from inside a closet) |
| `GameConfig` | ModuleScript | `shared/ReplicatedStorage/GameConfig.lua` (new `Creature` and `Hiding` blocks) |

## Installing

Open `NocheDeEscarcha_Pesadilla_fase4.rbxlx` (it starts from the phase 3 copy) and save it.
By hand (with phase 3 already installed): paste the new `GameConfig` and the new
`FuseServer`; create the **Script** `CreatureServer` in ServerScriptService and the
**LocalScript** `CreatureClient` in StarterPlayerScripts; save.

## Testing

**Quick test:** with the game stopped, in `GameConfig.Creature` change `SpawnDelay = 20,` to
`SpawnDelay = 3,` (keep the comma). On your map, the Stalker and the closets are in the
original building, on the other side of the three wings.

**If something doesn't work:** if «Algo se ha despertado en el edificio...» (Something has
woken up in the building...) doesn't appear after 20 s, check Output: CreatureServer must be
a Script in ServerScriptService and GameConfig must be the phase 4 one. Without
CreatureClient there are no effects or jumpscare (CreatureServer warns about it in Output).

**On your map:** destroying WallSouth leaves its wood paneling (a 2-stud step at the
entrance to wing 1). The creature crosses it, but you can remove it in your BuildPrototype.

## Contract for the next phases

- Player attributes set by CreatureServer: `CreatureDistance` (studs to the creature),
  `Chased` (it is chasing you), `Hidden` (inside a closet).
- On catch: `CreatureRemotes > CreatureCaught` is fired to the player with the creature
  model, and 0.6 s later `Humanoid.Health = 0`.
