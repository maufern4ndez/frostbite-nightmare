# Creature AI (The Stalker) · Dec 12, 2026

Only **one script** changes: `backend/ServerScriptService/CreatureServer.lua`. Everything else
stays the same, including the jumpscare system (`CreatureClient`, `Jumpscare`,
`JumpscareServer`, `JumpscareClient`, `MusgueroClient`) and `GameConfig`.

## How to install

1. In Studio, open **ServerScriptService > CreatureServer**, press Ctrl+A and paste the
   contents of `backend/ServerScriptService/CreatureServer.lua`. Save (Ctrl+S).
2. **Don't paste the whole GameConfig**: the jumpscare work added a `GameConfig.Jumpscare`
   block to it and you would lose it. The AI works without touching GameConfig.
3. Copy of the previous script: `backups/2026-12-12_before_creature_ai/ServerScriptService/CreatureServer.lua`
   (to roll back, paste it the same way).

## What it does now

| Before | Now |
|---|---|
| Sees you and chases you instantly | Gets **suspicious** first: stops, turns its head toward you and comes to look. If it keeps seeing you, it **confirms** you and screams (faster up close, with the flashlight on or if you move). Pointing the flashlight at its face still makes it see you instantly |
| Only hears you within 7 studs | Within 7 studs it always hears you. **If you walk, it hears you from 18** (11 through walls). **If you stand still, it doesn't hear you** |
| Ignores what happens on the map | **Investigates noises**: toggling the flashlight, picking up batteries or fuses, placing fuses, opening or closing closets and, at the end, the crash of the exit opening (heard across the whole building) |
| Chases in a straight line to where it saw you | **Predicts**: if you turn a corner, it goes where it calculates you went. If it hears you running, it knows which way you're going. It starts a bit slower for 1.2 s so you have a moment to react |
| After losing you, sniffs around at random for 8 s | **Searches for you**: goes where it thinks you fled, **checks nearby closets** (stops in front and growls) and searches in widening circles. Sometimes it **pretends to leave and comes back** silently |
| Closet = always safe | If it **sees you get in** (it saw you less than 1 s before), it **pulls you out of the closet**. If you break line of sight first, you're safe, although it may stop right in front of it… |
| Random patrol | **Director**: avoids repeating areas and prefers where it saw someone. After 45 s without encounters it moves toward your area and is sometimes heard growling in the distance. After catching someone or after a long chase, it **backs off for a while** (a breather) |
| Always the same | **Unpredictable**: sometimes it stalks silently, with its eyes dimmed and its footsteps almost mute; random pauses and glances; irregular walking pace; it isn't exact about where a distant noise came from |

**Multiplayer:** each creature only perceives the players in its own match, casts at most
one ray per player per decision, and noises are logged at no cost. There is also a
**path budget shared by the whole server** (10 per second), so many simultaneous matches
don't spike the load. With several players it doesn't jump from one to another unless
another one is clearly closer. After catching one, it backs off before going for the next.

## Settings (optional)

To tweak the AI, add a block like this **inside** `GameConfig.Creature = { ... }` (for
example, below `DirectChaseRange = 24,`), with only the keys you want to change:

```lua
	AI = {
		DetectTime = 0.6,          -- seconds seeing you up close until it confirms you (more = more forgiving)
		MoveHearRange = 18,        -- it hears you walking from here
		StalkChance = 0.5,         -- chance of stalking silently, with its eyes dimmed
		CatchHiddenIfSeen = true,  -- false = closets always save you
		SeenHideWindow = 1,        -- «it saw you get in» if it saw you less than this long before
		DoubleBackChance = 0.35,   -- chance of pretending to leave and coming back
		CalmTime = 45,             -- seconds without encounters until it moves closer
		RetreatTime = 10,          -- seconds it backs off after catching someone
		PathBudgetPerSecond = 10,  -- paths per second on the whole server
	},
```

All keys and their defaults are in `AI_DEFAULTS`, at the top of CreatureServer. A value of
the wrong type (for example, with quotes) is ignored.
`GameConfig.Creature.GrowlSoundId = "rbxassetid://…"` (optional) changes the growl; if you
don't set it, the slowed-down scream is used.

To make noise from another (server) script:
`game.ServerStorage.CreatureNoise:Fire(position, radius)`.

## Testing in Studio

With the game stopped, set `SpawnDelay = 3,` in `GameConfig.Creature` (set it back to 20
afterwards). Press Play, walk into a room, press «Estoy listo» (I'm ready), and go to the
original building.

1. **Suspicion:** in the dark, stand about 14 studs in front of it. It should stop, turn
   toward you and approach before screaming. If you move away quickly, it doesn't confirm
   you.
2. **Flashlight:** point it at its face: it screams instantly.
3. **Hearing:** behind a wall, walk nearby: it comes to look. Standing still, it walks past
   (unless you're within 7 studs).
4. **Noise:** toggle the flashlight about 10 studs away, out of its sight: it comes.
5. **Chase:** let it see you, turn a corner and keep running: it should take the same
   direction, not stay at the corner.
6. **Search:** break line of sight, wait a second and get into a nearby closet. It should
   arrive, stop in front (the heartbeat spikes), growl and leave.
7. **Seen getting in:** get into a closet while it's looking at you: it should open it and
   catch you (jumpscare from the jumpscare system and back to the lobby).
8. **2 players** (Server & Clients, 2): after catching one, it backs off for a while and
   then goes after the other. No red `[CreatureServer]` errors should appear in Output.

If something fails, Output (server window) shows `[CreatureServer] …` with the line.
