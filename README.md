# Frostbite Nightmare (Noche de Escarcha: Pesadilla)

A multiplayer horror game prototype for Roblox: a lobby with rooms, a battery-powered
flashlight, fuses that open the exit, a creature with AI (The Stalker), closets to hide in,
a jumpscare system and a Game Pass shop.

> The in-game text (messages, signs, buttons, HUD) is in **Spanish**. Quoted Spanish text
> in this guide is what you see on screen, with its English meaning in parentheses.

- **Creature AI:** [CREATURE_AI.md](CREATURE_AI.md)
- **Jumpscares (Dec 12, 2026):** for now in [LEEME.md](LEEME.md) (Spanish). That section
  is still being worked on and will be translated when it is finished.
- **Latest place:** `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx`

Each `.lua` file in the folders is pasted into the object with the same name (without
`.lua`) inside the service of its folder in the Roblox Studio Explorer.

---

## Optimization pass (Dec 9, 2026)

The game works the same; these are internal fixes and optimizations (the chase may feel
somewhat more direct, see below).

- **To install:** open `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx` and save it (it
  starts from the phase 5 copy). By hand: paste the seven changed scripts into your place:
  `GameConfig`, `DarknessSetup`, `FlashlightServer`, `CreatureServer`, `MusgueroServer`,
  `FlashlightClient` and `CreatureClient`.
- `MusgueroServer.lua` is now also available as a loose file in `ServerScriptService/`.
- Copy of what was there before: folder `_backup_2026-12-09_antes_de_optimizar/`.
- Changes: buying the pass raises the battery immediately even if the ID has quotes; a
  stray error no longer shuts down the Musguero for the rest of the server; the creature
  reuses its raycast params and releases its path when done; the flashlight HUD and the
  creature effects do less work every frame.
- **Cheaper chase:** if the creature has you in sight, close (24 studs) and with nothing in
  between, it walks straight at you instead of recomputing its path every 0.4 s. If it gets
  stuck that way, it goes back to computing paths. To restore the old behavior:
  `Creature.DirectChaseRange = 0,`.
- **New settings in `GameConfig.Darkness`** (by default everything looks the same as
  before): `PrioritizeLightingQuality = false,` and `LobbyLampShadows = false,` make the
  game smoother on mobile at the cost of worse lighting.

## Phase 5: Game Pass shop

- **Lobby shop:** a counter with a green battery to the right of the spawn point (when you
  spawn, turn right). Hold E on «Comprar» (Buy) and Roblox's purchase window appears. After
  buying you get «¡Gracias! Batería extendida activada» (Thanks! Extended battery enabled)
  and the HUD shows LINTERNA+ with 135 s. The game can still be completed for free with the
  batteries on the map.
- New scripts: `ShopServer` (Script) and `ShopClient` (LocalScript: releases the mouse while
  you buy and puts each player's price on the sign). No other script changes.

**To install:** open `NocheDeEscarcha_Pesadilla_fase5.rbxlx` and save it (it starts from the
phase 4 copy: if you changed your place afterwards, do it by hand). By hand: create the
**Script** `ShopServer` in ServerScriptService and the **LocalScript** `ShopClient` in
StarterPlayerScripts; save.

**Creating the Game Pass:**
1. Publish the game (File > Publish to Roblox). If you already published it, choose that
   same experience. From then on open it from Roblox (Studio home > your experiences), not
   from the `.rbxlx`: the pass must belong to the same experience.
2. On create.roblox.com > Creations, open that experience > Monetization > Passes >
   **Create a Pass**: upload an image (max. 512x512, .png or .jpg), type the name (for
   example «Batería extendida», Extended battery) and the description, pick any category
   and click **Create Pass**.
3. Open the pass > Sales: turn on «Item for Sale», set the price and click
   **Save Changes**.
4. In Monetization > Passes, hover over the pass, click ⋯ and choose **Copy Asset ID**.
5. With the game stopped, open GameConfig and, inside `GameConfig.GamePass`, change
   `ExtendedBatteryId = 0,` to `ExtendedBatteryId = 123456789,` (your number, **without
   quotes**, and keep the comma). Leave `StudioTestExtended = false,`. Save (Ctrl+S) and
   publish again.

**Testing:**
- When you press Play, the sign should read «R$ <price> · pulsa «Comprar»» (press Buy). If
  it says «Ahora mismo no está a la venta» (Not for sale right now), go back to Sales and
  save. If no price appears, check the ID.
- **If the game belongs to your account, Roblox gives you your own pass:** when you press
  Play you'll already see LINTERNA+ with 135 s and the shop will say «Ya tienes la batería
  extendida» (You already have the extended battery). That confirms the ID works. Players
  who don't own it see the purchase window (test it with another account in the published
  game).
- No pass yet (ID 0): the sign says «Sin configurar» (Not configured). With
  `StudioTestExtended = true` the shop says «Ya tienes la batería extendida» and the
  flashlight has 135 s.
- Output warns you if ShopClient is missing or if the ID has quotes.

---

## Phase 4: creature and hiding spots

- **The Stalker** («El Acechador», placeholder name) wakes up 20 s after the match starts
  and roams the original building. Since Dec 12, 2026 it has a new AI: see
  [CREATURE_AI.md](CREATURE_AI.md).
- **Slatted closets** (four, against the walls of the original building): hold E to hide
  and again to get out.
- **Effects:** dark screen edges and a heartbeat when it is close, a red border when it is
  chasing you, and your flashlight flickers when it is very close. If it catches you:
  jumpscare and you respawn in the lobby.

**To install:** open `NocheDeEscarcha_Pesadilla_fase4.rbxlx` (it starts from the phase 3
copy) and save it. By hand (with phase 3 already installed): paste the new `GameConfig` and
the new `FuseServer` (it no longer lets you pick up fuses from inside a closet); create the
**Script** `CreatureServer` in ServerScriptService and the **LocalScript** `CreatureClient`
in StarterPlayerScripts; save.

**Quick test:** with the game stopped, in `GameConfig.Creature` change `SpawnDelay = 20,` to
`SpawnDelay = 3,` (keep the comma). On your map, the Stalker and the closets are in the
original building, on the other side of the three wings.

**If something doesn't work:** if «Algo se ha despertado en el edificio...» (Something has
woken up in the building...) doesn't appear after 20 s, check Output: CreatureServer must be
a Script in ServerScriptService and GameConfig must be the phase 4 one. Without
CreatureClient there are no effects or jumpscare (CreatureServer warns about it in Output).

**On your map:** destroying WallSouth leaves its wood paneling (a 2-stud step at the
entrance to wing 1). The creature crosses it, but you can remove it in your BuildPrototype.

---

## Phase 3: fuses and exit

### What exists so far

- **Phase 1:** first person, darkness, flashlight with battery (90 s, 135 s with the Game
  Pass), batteries to recharge.
- **Phase 2:** lobby with 3 rooms (1 to 4 players), «Estoy listo» (I'm ready), each group
  plays in its own copy of the building, and escaping, going down or running out of time
  sends you back to the lobby.
- **Phase 3:** the exit starts **closed**. In every match 3 fuses appear around the
  building; they must be taken to the **fuse box** next to the EXIT. When the last one is
  placed, the door opens and you can escape.

### Files

| File | Type | Where | Last change |
|---|---|---|---|
| `ReplicatedStorage/GameConfig.lua` | ModuleScript | ReplicatedStorage | jumpscares |
| `ReplicatedStorage/Jumpscare.lua` | ModuleScript | ReplicatedStorage | jumpscares |
| `ServerScriptService/DarknessSetup.lua` | Script | ServerScriptService | optimization |
| `ServerScriptService/FlashlightServer.lua` | Script | ServerScriptService | optimization |
| `ServerScriptService/MatchServer.lua` | Script | ServerScriptService | phase 2 |
| `ServerScriptService/FuseServer.lua` | Script | ServerScriptService | phase 4 |
| `ServerScriptService/CreatureServer.lua` | Script | ServerScriptService | creature AI |
| `ServerScriptService/JumpscareServer.lua` | Script | ServerScriptService | jumpscares |
| `ServerScriptService/ShopServer.lua` | Script | ServerScriptService | phase 5 |
| `ServerScriptService/MusgueroServer.lua` | Script | ServerScriptService | optimization |
| `ServerStorage/BuildPrototype.lua` | ModuleScript | ServerStorage | base version (don't paste it) |
| `StarterPlayer/StarterPlayerScripts/FlashlightClient.lua` | LocalScript | StarterPlayerScripts | optimization |
| `StarterPlayer/StarterPlayerScripts/ObjectiveClient.lua` | LocalScript | StarterPlayerScripts | phase 3 |
| `StarterPlayer/StarterPlayerScripts/CreatureClient.lua` | LocalScript | StarterPlayerScripts | jumpscares |
| `StarterPlayer/StarterPlayerScripts/JumpscareClient.lua` | LocalScript | StarterPlayerScripts | jumpscares |
| `StarterPlayer/StarterPlayerScripts/MusgueroClient.lua` | LocalScript | StarterPlayerScripts | jumpscares |
| `StarterPlayer/StarterPlayerScripts/ShopClient.lua` | LocalScript | StarterPlayerScripts | phase 5 |
| `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx` | place | — | the most recent |
| `NocheDeEscarcha_Pesadilla_fase2..5.rbxlx` | place | — | copies of each phase |

The places keep your BuildPrototype (the winter wings and the decorated lobby),
MusgueroServer and MusgueroClient.

> **Don't paste `ServerStorage/BuildPrototype.lua` into your place**: it is the base
> version, without the winter wings or the Musguero encounters.

### Installing phase 3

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

MatchServer, FlashlightServer, FlashlightClient, DarknessSetup, BuildPrototype and the
Musguero scripts **don't change**.

### Testing alone (Play or F5)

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

### Testing with 2 players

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

### If something doesn't work

- **«Fusibles colocados 0/3» doesn't appear at the top and the door never opens:**
  FuseServer isn't running. It must be a **Script** (not a LocalScript) inside
  ServerScriptService. Check the Output window (the server's if you test with 2 players).
- **The fuses work but the objective isn't shown:** ObjectiveClient is missing (LocalScript
  in StarterPlayerScripts). FuseServer warns about it in Output.
- MatchServer's setup warnings also appear in Output.

### Quick settings (GameConfig)

- `Fuses.Required` (3), `Fuses.MaxCarried` (3), `Fuses.HoldDuration` (0.5 s),
  `Fuses.MinSpawnDistance` (20), `Fuses.MinSeparation` (15).
- `Match.ExitOpenAtStart`: `true` to play without fuses, with the exit open.
- `Lobby.CountdownSeconds` (20), `Lobby.ReadyCountdownSeconds` (3),
  `Match.TimeLimitSeconds` (600).

### Placing the fuses wherever you want (for example, in the wings)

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

### Setting everything up from scratch (without the places)

- ReplicatedStorage: `GameConfig`, `Jumpscare` (ModuleScripts).
- ServerScriptService: `DarknessSetup`, `FlashlightServer`, `MatchServer`, `FuseServer`,
  `CreatureServer`, `JumpscareServer`, `ShopServer`, `MusgueroServer` (Scripts).
- ServerStorage: `BuildPrototype` (ModuleScript).
- StarterPlayer > StarterPlayerScripts: `FlashlightClient`, `ObjectiveClient`,
  `CreatureClient`, `JumpscareClient`, `MusgueroClient`, `ShopClient` (LocalScripts).
- StarterPlayer > Properties: `CameraMode = LockFirstPerson`.
- Recommended: Workspace > Properties > uncheck `StreamingEnabled`.
- MatchServer builds the lobby and the map when Play is pressed if they are missing.

### Rules for the next phases

- Player: `InMatch` = alive inside a match; `MatchId` = their match (0 = none);
  `FusesCarried`; `Objective` (the text ObjectiveClient shows).
- Map of each match (`Workspace > Matches > Match_<id>`): `MatchId`, `ExitOpen`,
  `State` (starting / running / ended), `StartedAt`, `EndsAt`, `FusesPlaced`,
  `FusesRequired`.
- To kill a player: `Humanoid.Health = 0` (MatchServer removes them from the match and
  FuseServer drops their fuses).
- Everything that belongs to a match goes **inside its map**: it is deleted with it.

### Notes

- The flashlight, battery and fuse sounds are placeholders.
