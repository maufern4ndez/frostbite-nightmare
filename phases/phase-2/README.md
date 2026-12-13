# Phase 2: lobby, rooms and matches

**Place:** `NocheDeEscarcha_Pesadilla_fase2.rbxlx`

## What it added

- **Lobby** with 3 rooms (1 to 4 players each). Walk into a room's colored area to join and
  walk out to leave.
- **«Estoy listo»** (I'm ready) appears in the middle of the room (E, tap, or X on a
  gamepad). When someone is ready a 20 s countdown starts; if everyone is ready, 3 s.
- Each group plays in **its own copy of the building** (`Workspace > Matches > Match_<id>`),
  so several matches can run at the same time.
- Escaping through the exit, going down or running out of time (10 minutes) sends you back
  to the lobby. Every match starts with a full battery and the flashlight off.
- If the lobby or the map is missing when Play is pressed, `MatchServer` runs
  `BuildPrototype` itself.

## Scripts

| Script | Type | Repository path |
|---|---|---|
| `MatchServer` | Script | `backend/ServerScriptService/MatchServer.lua` |
| `BuildPrototype` | ModuleScript | `backend/ServerStorage/BuildPrototype.lua` |

> **Don't paste `BuildPrototype.lua` into your place**: it is the base version, without the
> winter wings or the Musguero encounters that your place has.

## Settings (GameConfig)

- `Lobby.RoomCapacity` (4), `Lobby.CountdownSeconds` (20),
  `Lobby.ReadyCountdownSeconds` (3), `Lobby.LateJoinSeconds` (5).
- `Match.TimeLimitSeconds` (600), `Match.SlotOrigin`, `Match.SlotSpacing` (300).

## Contract for the next phases

- Player: `InMatch` (true = alive inside a match), `MatchId` (0 = none), `RoomId`
  ("" = none), `Ready`.
- Map of each match: `MatchId`, `ExitOpen`, `State` (starting / running / ended),
  `StartedAt`, `EndsAt`.
- Everything that belongs to a match goes **inside its map**: it is deleted with it.
