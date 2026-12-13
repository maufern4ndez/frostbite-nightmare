# Phase 1: darkness and flashlight

**Place:** `NocheDeEscarcha_Pesadilla.rbxlx`

## What it added

- First-person camera (`StarterPlayer > CameraMode = LockFirstPerson`).
- A dark world: midnight, almost no ambient light, cold color correction and fog
  (`DarknessSetup`, `GameConfig.Darkness`). In edit mode the world stays lit so building is
  comfortable.
- A flashlight with a battery: 90 s of light (135 s with the extended battery Game Pass),
  only spent while it is on. Toggle with **F**, the touch button or **Y** on a gamepad.
- Free batteries: any Part tagged `BatteryPickup` recharges 45 s when picked up (hold E).
- The server is in charge: the client only asks to toggle the flashlight, and the server
  decides and drains the battery.

## Scripts

| Script | Type | Repository path |
|---|---|---|
| `GameConfig` | ModuleScript | `shared/ReplicatedStorage/GameConfig.lua` |
| `DarknessSetup` | Script | `backend/ServerScriptService/DarknessSetup.lua` |
| `FlashlightServer` | Script | `backend/ServerScriptService/FlashlightServer.lua` |
| `FlashlightClient` | LocalScript | `frontend/StarterPlayer/StarterPlayerScripts/FlashlightClient.lua` |

## Settings (GameConfig)

- `Flashlight.BaseBatterySeconds` (90), `Flashlight.ExtendedBatterySeconds` (135),
  `Flashlight.DrainPerSecond` (1), `Flashlight.Range` (50), `Flashlight.Angle` (50).
- `BatteryPickups.RechargeSeconds` (45), `BatteryPickups.RespawnSeconds` (60).
- `Darkness.Ambient`, `Darkness.FogEnd` (120), `Darkness.ExposureCompensation`.
