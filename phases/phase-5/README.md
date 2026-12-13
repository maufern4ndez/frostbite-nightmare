# Phase 5: Game Pass shop

**Place:** `NocheDeEscarcha_Pesadilla_fase5.rbxlx` (the optimized version,
`NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx`, is the latest place and lives in the
repository root).

## What it added

- **Lobby shop:** a counter with a green battery to the right of the spawn point (when you
  spawn, turn right). Hold E on «Comprar» (Buy) and Roblox's purchase window appears. After
  buying you get «¡Gracias! Batería extendida activada» (Thanks! Extended battery enabled)
  and the HUD shows LINTERNA+ with 135 s. The game can still be completed for free with the
  batteries on the map.
- New scripts: `ShopServer` (Script) and `ShopClient` (LocalScript: releases the mouse while
  you buy and puts each player's price on the sign). No other script changes.

| Script | Type | Repository path |
|---|---|---|
| `ShopServer` | Script | `backend/ServerScriptService/ShopServer.lua` |
| `ShopClient` | LocalScript | `frontend/StarterPlayer/StarterPlayerScripts/ShopClient.lua` |

**To install:** open `NocheDeEscarcha_Pesadilla_fase5.rbxlx` and save it (it starts from the
phase 4 copy: if you changed your place afterwards, do it by hand). By hand: create the
**Script** `ShopServer` in ServerScriptService and the **LocalScript** `ShopClient` in
StarterPlayerScripts; save.

## Creating the Game Pass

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

## Testing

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

## Optimization pass (Dec 9, 2026)

The game works the same; these are internal fixes and optimizations. Result:
`NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx` (repository root). Previous scripts:
`backups/2026-12-09_before_optimization/`.

- Changed scripts: `GameConfig`, `DarknessSetup`, `FlashlightServer`, `CreatureServer`,
  `MusgueroServer`, `FlashlightClient` and `CreatureClient`.
- Buying the pass raises the battery immediately even if the ID has quotes; a stray error
  no longer shuts down the Musguero for the rest of the server; the creature reuses its
  raycast params and releases its path when done; the flashlight HUD and the creature
  effects do less work every frame.
- **Cheaper chase:** if the creature has you in sight, close (24 studs) and with nothing in
  between, it walks straight at you instead of recomputing its path every 0.4 s. To restore
  the old behavior: `Creature.DirectChaseRange = 0,`.
- **New settings in `GameConfig.Darkness`** (by default everything looks the same):
  `PrioritizeLightingQuality = false,` and `LobbyLampShadows = false,` make the game
  smoother on mobile at the cost of worse lighting.
