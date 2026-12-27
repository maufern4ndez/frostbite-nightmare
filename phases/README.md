# Game phases

The game was built in phases. Each folder holds the place (`.rbxlx`) saved at the end of
that phase and a guide to what it added.

| Phase | What it added | Place |
|---|---|---|
| [Phase 1](phase-1/README.md) | First person, darkness, flashlight with battery, battery pickups | `NocheDeEscarcha_Pesadilla.rbxlx` |
| [Phase 2](phase-2/README.md) | Lobby with 3 rooms, «Estoy listo» (I'm ready), one building copy per group | `NocheDeEscarcha_Pesadilla_fase2.rbxlx` |
| [Phase 3](phase-3/README.md) | Fuses and fuse box: the exit starts closed | `NocheDeEscarcha_Pesadilla_fase3.rbxlx` |
| [Phase 4](phase-4/README.md) | The creature (The Stalker) and closets to hide in | `NocheDeEscarcha_Pesadilla_fase4.rbxlx` |
| [Phase 5](phase-5/README.md) | Game Pass shop, plus the Dec 9 optimization pass | `NocheDeEscarcha_Pesadilla_fase5.rbxlx` |

After phase 5 the work continued on the **latest place**, which is kept in the repository
root (now `NocheDeEscarcha_Pesadilla_fase6_hospital.rbxlx`):

- Dec 12, 2026: new creature AI ([docs/guides/creature-ai.md](../docs/guides/creature-ai.md)).
- Dec 12, 2026: jumpscare system ([docs/guides/jumpscares.md](../docs/guides/jumpscares.md)).
- Dec 27, 2026: phase 6, the hospital, its maze, lives and the escape sequence
  ([docs/guides/hospital.md](../docs/guides/hospital.md)).

> The scripts in `backend/`, `frontend/` and `shared/` are always the **latest** version,
> not the version of each phase. The exact scripts of each phase live inside its place.
> Each phase builds on the previous place: opening an older phase's place and saving it
> discards anything you changed in your own place afterwards.
