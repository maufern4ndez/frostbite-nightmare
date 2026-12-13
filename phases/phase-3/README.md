# Phase 3: fuses and exit

**Place:** `NocheDeEscarcha_Pesadilla_fase3.rbxlx`

## What it added

The exit starts **closed**. In every match 3 fuses appear around the building; they must be
taken to the **fuse box** next to the EXIT. When the last one is placed, the door opens and
you can escape.

## Scripts

| Script | Type | Repository path |
|---|---|---|
| `FuseServer` | Script | `backend/ServerScriptService/FuseServer.lua` |
| `ObjectiveClient` | LocalScript | `frontend/StarterPlayer/StarterPlayerScripts/ObjectiveClient.lua` |
| `GameConfig` | ModuleScript | `shared/ReplicatedStorage/GameConfig.lua` (new `Fuses` block) |

MatchServer, FlashlightServer, FlashlightClient, DarknessSetup, BuildPrototype and the
Musguero scripts **don't change**.

## Installing

**A. The easiest way:** in Studio, File > Open from File >
`NocheDeEscarcha_Pesadilla_fase3.rbxlx`, and save it with Ctrl+S. Note: it starts from the
phase 2 copy. If you changed your place after phase 2, use B so you don't lose those changes.

**B. By hand in your place:**
1. Open GameConfig, Ctrl+A and paste the new one.
2. In ServerScriptService: + > **Script**, name it `FuseServer`, delete its contents and
   paste `FuseServer.lua`.
3. In StarterPlayer > StarterPlayerScripts: + > **LocalScript**, name it `ObjectiveClient`,
   delete its contents and paste `ObjectiveClient.lua`.
4. Save (Ctrl+S).

## Testing alone (Play or F5)

1. Walk into a room and press «Estoy listo» (I'm ready).
2. Right after spawning you'll see «Fusibles colocados 0/3 · busca más por el edificio»
   (Fuses placed 0/3 · look for more around the building) at the top. On your map you spawn
   at the far end of the winter wings: the fuses are in the original building, on the other
   side of the three wings (and their Musgueros).
3. The fuses are amber cylinders with a faint glow. Hold **E** to pick them up.
4. The fuse box is a metal cabinet with three red indicator lights, next to the EXIT door
   (east room). Hold **E** to place what you carry.
5. With the third one you get «¡La salida está abierta!» (The exit is open!), the door turns
   green and you can escape.

If you go down carrying fuses, they stay on the floor where you fell. You need 2 players to
see it: if you play alone, going down ends the match.

For a quick test, with the game stopped open GameConfig and, inside the `GameConfig.Fuses`
block, change `Required = 3,` to `Required = 1,` (don't set 0). Set it back to 3 when done.

## Testing with 2 players

1. In Studio's test dropdown choose **Server & Clients**, set **2** clients and press
   **Play** (F7). In the classic UI: Test tab > Clients and Servers > Local Server,
   2 Players > Start.
2. Three windows open: the server, Player1 and Player2. First person locks the mouse: use
   **Alt+Tab** to switch windows (or Esc to release the mouse).
3. **First** put both players inside the same room's area (the sign must show `2/4`).
   **Then** press «Estoy listo» in each window.
4. Inside, when one picks up a fuse the other gets «X ha encontrado un fusible» (X found a
   fuse), and their objective changes if none are left on the floor. You can split up.
5. If one goes down carrying fuses, the other gets «X ha perdido un fusible» (X lost a fuse)
   and can go get it.
6. **End Session** closes the test (in the classic UI, **Cleanup**).

## If something doesn't work

- **«Fusibles colocados 0/3» doesn't appear at the top and the door never opens:**
  FuseServer isn't running. It must be a **Script** (not a LocalScript) inside
  ServerScriptService. Check the Output window (the server's if you test with 2 players).
- **The fuses work but the objective isn't shown:** ObjectiveClient is missing (LocalScript
  in StarterPlayerScripts). FuseServer warns about it in Output.
- MatchServer's setup warnings also appear in Output.

## Quick settings (GameConfig)

- `Fuses.Required` (3), `Fuses.MaxCarried` (3), `Fuses.HoldDuration` (0.5 s),
  `Fuses.MinSpawnDistance` (20), `Fuses.MinSeparation` (15).
- `Match.ExitOpenAtStart`: `true` to play without fuses, with the exit open.

## Placing the fuses wherever you want (for example, in the wings)

By default they appear in 8 spots of the original building and the box goes next to the
exit. To choose yourself:
1. With the game stopped, run `require(game.ServerStorage.BuildPrototype:Clone())()` in the
   Command Bar to get the map in `ServerStorage > Maps > TestBuilding` (MatchServer no
   longer rebuilds it if it exists).
2. Drag it into Workspace to edit it.
3. Inside the map, create a **FuseSpawns** folder with Parts resting on the floor: each one
   is a possible spot and the fuse rests on its bottom face. For the box, create a
   **FuseBoxSpot** Part: the box rests on its bottom face and faces its Front face. They
   become invisible when the match starts.
4. Move the map back to `ServerStorage > Maps` and save.

## Contract for the next phases

- Player: `FusesCarried`; `Objective` (the text ObjectiveClient shows).
- Map: `FusesPlaced`, `FusesRequired`; `ExitOpen` becomes true with the last fuse.
- To kill a player: `Humanoid.Health = 0` (MatchServer removes them from the match and
  FuseServer drops their fuses).
