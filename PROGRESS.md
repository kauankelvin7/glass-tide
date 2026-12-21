# Glass Tide — v1.0 Production Progress

## Current Status
- **Active Milestone:** M0 — Baseline and API Audit (**COMPLETE**, awaiting owner `Ctrl+S` + baseline commit per D17)
- **Next Milestone:** M1 — Handheld Lantern and Lighting (do not start until owner updates spec header)

---

## M0 Baseline Metrics (`2026-12-21`)

| Metric | Value | Notes |
|---|---|---|
| Total place entities (`studio_state`) | `857` | `unsavedChanges = true` (needs owner `Ctrl+S`) |
| `GlassTideArena` descendants | `222` | `199` Shape parts (`59` in `OceanDecor`), `21` Lights, `2` Folders |
| **D10 Part Budget (`<= 450` parts)** | **`199 / 450`** | **Feasible** (`251` parts headroom remaining for M2 + M3) |
| Server frame time (`Profiler.Frame()`) | `Sim = 0.47 ms` (`Interval = 16.68 ms`) | `Physics = 0.28 ms`, `Script = 0.08 ms` (60 Hz) |
| Client frame time (`Profiler.Frame()`) | `Sim = 0.70 ms` (`Interval = 6.14 ms`) | Well within `<= 16.6 ms` hard limit |
| `api.validate` (13 scripts) | **1 problem in 1 of 13 scripts** | `scripts/autorun/TideController.server.luau:183` — strict indexer error on `TideConfig.PHASE_FOG[phase]` (pre-existing edit on disk; untouched in M0) |
| `badColliders` (relics, auras, beams, crystals, `OceanDecor`, lantern) | **`0`** | Verified live across all 6 relics, 59 `OceanDecor` parts, and aura/beam/crystal props. *(Note: 8 static `DockLanternPost_*`/`DockLanternBulb_*` dock lampposts still hold `Collider`.)* |
| Scripts (13 total) | `2` autorun, `3` client, `1` shared, `7` systems | Plus `2` Slang 2026 shaders (`vitreous_cel.slang`, `quartz_crystal.slang`) and `10` imported `.ogg` audio files |
| Lantern bug reproduction | **REPRODUCED** | `d(lantern, arm) = 3.99u` (server) / `10.47u` (client) after `MoveTo` + gravity fall; root cause = `Anchored = true` on child parts parented to dynamic `Right Arm` |
| D11 (`World.Override` vs server fog) | **VERIFIED** | Client `World.Override(Component.Fog.Start, 6)` survived active `0.2s` server `World.Fog` updates |
| D7 (Per-player Museum visibility) | **VERIFIED** | `Entity:Override(Entity.Visible, false)` works client-side on replicated entities |
| 2-Player playtest CLI (`luduvo-run`) | **AVAILABLE** | `/home/calvo/.local/share/Luduvo/bundle/usr/bin/luduvo-run` found on disk |

---

## Completed Milestones
- **M0:** Baseline metrics recorded, APIs audited in [docs/API_NOTES.md](docs/API_NOTES.md), lantern bug reproduced with live server/client logs, D7/D10/D11/D16 verified.
