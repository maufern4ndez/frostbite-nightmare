# Jumpscares · Dec 12, 2026

When The Stalker catches you, The Musguero sees you or you step on a trap, a face lunges at
you full screen:
- **Sound:** a distorted scream and a low thud.
- **Image:** it shakes and spins, splits into strips, separates into red and blue and
  flickers.
- **Screen:** white flashes and a pulsing red screen.
- **Ending:** the image vanishes abruptly and your view turns red, blurry and shaking.

Only the affected player sees it: in multiplayer the others see nothing.

**Already installed** in `NocheDeEscarcha_Pesadilla_fase5_optimizado.rbxlx` (repository
root). Copy of the place from before: `backups/2026-12-12_before_jumpscare/`.

| Where | Type | Name | Repository path | What it does |
|---|---|---|---|---|
| ReplicatedStorage | ModuleScript | `Jumpscare` | `shared/ReplicatedStorage/Jumpscare.lua` | Draws the jumpscare and sends it from the server (new) |
| ServerScriptService | Script | `JumpscareServer` | `backend/ServerScriptService/JumpscareServer.lua` | Creates the channel and handles traps (new) |
| StarterPlayer > StarterPlayerScripts | LocalScript | `JumpscareClient` | `frontend/StarterPlayer/StarterPlayerScripts/JumpscareClient.lua` | Receives jumpscares, preloads them and adds the J test key (new) |
| ReplicatedStorage | ModuleScript | `GameConfig` | `shared/ReplicatedStorage/GameConfig.lua` | New `GameConfig.Jumpscare` section at the end |
| StarterPlayerScripts | LocalScript | `CreatureClient` | `frontend/StarterPlayer/StarterPlayerScripts/CreatureClient.lua` | The catch uses the new jumpscare |
| StarterPlayerScripts | LocalScript | `MusgueroClient` | `frontend/StarterPlayer/StarterPlayerScripts/MusgueroClient.lua` | Uses the new jumpscare and is no longer silent |

If you remove the `Jumpscare` module or set `Enabled = false`, the old simple jumpscares
come back.

## Using your own image

1. Publish the game (**File → Publish to Roblox**). Images can only be uploaded to published
   games.
2. **Window → Asset Manager → Import**, pick your image (PNG or JPG). Roblox reviews it
   before approving it. Use your own image or one you have permission to use.
3. In **Asset Manager → Images**, right-click the image → **Copy ID to Clipboard**.
4. In `GameConfig`, set `ImageId = "rbxassetid://THE_NUMBER",` (in the `Jumpscare`
   section). With that, every jumpscare uses your image except the Musguero's, which keeps
   showing its 3D model. If you also want your image on the Musguero's, delete its
   `ImageId = "",` line.
- If you paste a **Decal** ID instead of the image ID, its thumbnail is shown, at lower
  quality, and an orange warning appears in Output.
- Without an image, the creature is shown in 3D or, if there is no creature, a fallback face
  made of parts.

## Settings (all in `GameConfig.Jumpscare`)

- **Sound:** `SoundId` (the scream), `Volume` (0 to 10), `SoundDuration` (seconds it
  plays), `SoundStart` (to skip silence at the start), `PlaybackSpeed` (the pitch) and
  `SoundDistortion`.
- **Image:** `Duration` (seconds it is shown), `Aftershock` (how long the red lasts
  afterwards) and `ImageScaleType`: `"Crop"` fills the screen and `"Fit"` shows it whole.
- **Effects:** `ShakeIntensity`, `CameraShake`, `Glitch`, `RedScreen` and `Flashes`. With
  `Flashes = false` there are no flashes or flickering, best for light-sensitive players.
- **Per jumpscare:** in `Profiles` (`Acechador`, `Musguero`, `Trampa`), each one can override
  any value. In `Text`, `{criatura}` is replaced with the creature's name.
- The default screams are free Creator Store audios, chosen because they load and are loud
  from the very start. Listen to them and replace them if you want others.

## Triggering a jumpscare

- **Trap without code:**
  1. Create a Part.
  2. Set `Transparency = 1`, `CanCollide` off and `Anchored` on.
  3. In **Properties → Tags**, add the `JumpscareTrigger` tag.
  4. Optional attributes: `Profile` (string), `Text` (string), `Once` (bool; by default it
     only fires once per player) and `Cooldown` (number).
  5. For it to appear in every match, the trap must go inside the map:
     - Take the map out as explained in "Placing the fuses wherever you want" in
       [phases/phase-3](../../phases/phase-3/README.md).
     - Put the Part inside the map.
     - Move the map back to `ServerStorage > Maps`.

     A loose trap in the lobby's Workspace also works.
- **From a Script:**
  `require(game.ReplicatedStorage.Jumpscare).Play(player, "Trampa", { Text = "NO MIRES" })`.
  `PlayAll("Trampa")` sends it to everyone.
- **From a LocalScript (only on that screen):**
  `require(game.ReplicatedStorage.Jumpscare).Play("Trampa")`.
- A jumpscare with a higher `Priority` cuts off the one being shown. If an equal or lower
  one arrives, it isn't repeated or stacked.

## Testing

- **Alone:** press Play and then **J** (the key only works in Studio).
- **From the server:** in the **Server** view, type in the Command Bar
  `require(game.ReplicatedStorage.Jumpscare).PlayAll("Trampa")`.
- **With 2 players:** **Server & Clients**, 2 clients. When the creature catches one, or on
  touching a trap, the jumpscare only appears in that player's window.
