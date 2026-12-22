# Glass Tide — v1.0 Production Progress

## Current Status
- **Active Milestone:** COMPLETE (M1–M5 APPROVED; awaiting owner `Ctrl+S` + `v1.0` commit/tag per D17)
- **Last Approved Milestone:** M5 — Audio, Full Verification, Release (**APPROVED** by Reviewer Gate)

---

## M5 Scorecard (`2026-12-22` — APPROVED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| Title / Start Screen Fix (Mouse Unlock + `[ENTER]`/`[SPACE]` + Hover/ZIndex) | **PASS** | Root cause: `Input.MouseBehavior` started as `LockCenter` (`(640,360)`), preventing cursor from reaching `StartExpeditionBtn` (`Y=430..478`). Fixed via `syncModalInputState()` (forces `Default`/`Arrow`/`MoveCharacter=false` while Title, Report, or Shop modal is open, guarded every `0.1s`), `UIOrder=43/45`, `UICursor=Pointer`, hover feedback, and `[Enter]`/`[Space]` shortcuts. Verified: `JOIN_STATE: titleOpen=true MouseBehavior=Default MouseCursor=Arrow MoveChar=false`, click `(640,454)` -> `titleOpen=false`, `[Enter]` -> `titleOpen=false`, `SHOP_OPEN/CLOSE` unlock/restore clean, 2-player ready (`task-1702`) -> `EXPEDITION #1 started`. Capture: `steps/1678/media_0.png` |
| `api.validate` (0 errors, 0 warnings) | **PASS** | `16 scripts checked clean against the current Luduvo API` |
| Procedural DSP Audio (`tools/generate_audio.py`, seed `42`, peaks `<= -1.0 dBFS`, `[M]` mute) | **PASS** | `17` `.ogg` files generated and imported in `project.json` (max peak `-1.20 dBFS`, `0` clipping); `SoundFX.client.luau` wired with `[M]` mute HUD indicator, underwater `-10 dB` ducking (`0.95 -> 0.30`), and positional `Audio.PlayAt` for Resonance Pulse |
| `DEBUG_FAST_CYCLE = false` (360s full cycle) & Multi-Cycle Modifiers (`task-1586`) | **PASS** | 6 full 360s cycles clean (`0` errors): `CalmEbb`/`MurkyTide` `GLASS_SURGE` at `t=315s (Y=19.0)`, `FlashSurge` early 3rd Bell at `t=296s (Y=19.0)`; fixed `GlassTide_Alert` 64-byte cap |
| Full Loop (`LOBBY -> AbyssalCore_1 Pickup -> +100 Delivery -> REPORT -> Next Cycle`) | **PASS** | `task-1613`: `Pickup SUCCESS: AbyssalCore_1 (+100 shards)`, `DELIVERY: +100 shards, total=100, extractions=1`; `task-1586`: clean `REPORT` transitions |
| D10 Part Budget (`<= 450`), `badColliders = 0`, Frame Time (`<= 16.6 ms`) | **PASS** | `M5_SERVER_AUDIT: shapes=356/450 badColliders=0 () serverSim=0.37ms`, `M5_CLIENT_FRAME: Sim=3.20ms Interval=7.05ms` |
| M5 Visual Captures (5 shots) | **PASS** | Verified on `llvmpipe` (`s1_dock.png`, `s2_ruins_lantern.png`, `s3_arches.png`, `s4_cavern.png`, `s5_hud_delivery.png`) + Studio `steps/1678/media_0.png` (Title Overlay clear of Chat panel) |

---

## M4 Scorecard (`2026-12-21` — APPROVED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `16 scripts checked clean against the current Luduvo API` |
| `MatchFlow` (`LOBBY -> EXPEDITION -> REPORT -> EXPEDITION`), D1 lobby tide standby, D12 Flash Surge math | **PASS** | `M4_LOBBY_D1: state=LOBBY waterTopY=20.0 canInput=false`; `M4_D12_FLASH_MATH: t=99s FlashSurge=(GLASS_SURGE, Y=19.0, rem=21.0s) vs CalmEbb=(RISING_TIDE, Y=16.3)` |
| Title Overlay (scenic camera, zero `ShiftLock` errors), Modifier Banner, 6s Report Modal | **PASS** | Visually verified in `steps/1530/media_0.png` (Title Overlay + saved stats `180`) and `steps/1547/media_0.png` (`CALM EBB · STANDARD TIDE` banner + auto-transition into Expedition #2) |
| Solo start, 2-player co-op & D13 50% Crew Share (`luduvo-run --players 2`) | **PASS** | Solo instant start; 2-player `COOP_D13_SHARE: carrierTotal=25 \| P1 +25 \| P2 +12`; `COOP_REPORT: P1_runs=1 P1_best=25 P2_runs=1 P2_best=12` |
| D7 Per-Player Museum Display (`DockMuseumDisplay`) | **PASS** | Visually verified in `steps/1547/media_0.png`: only unlocked `MuseumTrophy_QuartzCore` visible on shelf; undiscovered tiers hidden via client `Entity:Override(Entity.Visible, false)` |
| Persistence (`GlassTide_PlayerData_v1` preserved), D10 Budget, `badColliders = 0`, Frame Time | **PASS** | `M4_REJOIN_PERSIST: shards=180 H=1 \| shapes=356/450 badTrophies=0 sim=0.42ms` |

---

## M3 Scorecard (`2026-12-21` — APPROVED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `14 scripts checked clean against the current Luduvo API` |
| `SentinelAI` per-instance refactor (`CoralSentinel_1` & `CoralSentinel_2` stun independently, `GetNearest`, D14 shared grace & dock boundary) | **PASS** | `M3_SENTINELS: before=(PATROL,PATROL) afterStun1=(STUNNED,PATROL) afterStun2=STUNNED nearestToCavern=CoralSentinel_2(33.1u)` |
| `ObsidianCavern` enclosed sea-cave + D11 darkness override | **PASS** | `Z=167..208`, overlapping arches, stalactites, ceiling; `M3_CAVERN_D11: inCavern=true blend=1.00 overrides=(Amb=0.08, FogS=6, FogE=28)` & verified in `steps/1443/media_0.png` |
| `AbyssalCore_1` (`+100` shards, `0.56x` base speed, D9 lantern simultaneous) | **PASS** | `Speed penalty: 16.0 -> 10.24 (64% w/ Harness Lv1)`; `M3_DELIVERY_CHECK: carrying=false shards=180 (80+100)`; Lantern held simultaneously |
| Escape Chimney grapple while carrying `AbyssalCore_1` | **PASS** | `Brass Grapple -> (0.0, 21.8, 187.2) [dist=18.5, carrying=true]` → `M3_CHIMNEY_FINAL: pos=(-0.08, 24.45, 179.27) carrying=true` (above `RISING_TIDE` `Y=19`!) |
| D10 Part Budget (`<= 450`), `badColliders = 0`, Frame Time (`<= 16.6 ms`) | **PASS** | `M3_REVERIFY: shapes=352/450 badColliders=0 () serverSim=0.71ms`, `clientSim=1.21ms` (pre-existing `CoralSentinel_1` 12 colliders fixed in Edit Mode + `SentinelAI.Init()`) |

---

## M2 Scorecard (`2026-12-21` — APPROVED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `13 scripts checked clean against the current Luduvo API` |
| `vitreous_cel.slang` (5 archetypes, `#081116` 1.0–1.25px ink, object-space for moving parts) & `quartz_crystal.slang` | **PASS** | Zero Slang compile errors/warnings in fresh `luduvo-run` (`task-1355`, `m2_dock_lvp.png`); `WeatheredBrassMoving`, `QuartzCoreSolid`, `SentinelCoreCel`, `AmberLantern` use `useObjectSpace = 1.0` |
| Ocean `1800×44×1800` & Seabed `2000×8×2000` (no visible edge) | **PASS** | `M2_OCEAN: waterSz=1800,44,1800 col=(0.14,0.56,0.66) mat=GlassTideOcean \| seabedSz=2000,8,2000 pos=(0,-7,74) mat=AbyssalSeabed`; verified in `steps/1373` & `steps/1376` |
| Dock, Ruins, Beacons, Deep Vault & `OceanDecor` upgrades | **PASS** | Spaced planks, beams, pilings, 6 lanterns, awning `DockUpgradeBench`, `DockMuseumDisplay`, rune pylons, barrels/ropes, ramp curbs, plinth-shaft-cap columns, voussoirs, Vault Gate Arch, buried gears, 4 grapple rings, Beacon tripods + 54u cyan shafts (visible through fog at `~115u` from Dock in `steps/1373`), Vault monolith chamber + astrolabe arcs |
| D10 Part Budget (`<= 450`) & Frame Time (`<= 16.6 ms`) | **PASS** | Before: `199/450` (S `0.43 ms`, C `0.73 ms`) → After: **`301/450`** (`149` headroom), Server `Sim = 1.49 ms`, Client `Sim = 0.42 ms` |
| `badColliders = 0` & Gameplay Regression | **PASS** | `badColliders = 0 ()`; `QuartzCore_1` pickup `vel=(0.00,0.00,0.00)`, delivery on Dock, `Beacon_Mid` ignited (`litCount=1`), `CoralSentinel_1` patrolled cleanly `(1.01,11.74,93.64) -> (-1.38,6.39,131.16)` |

---

## M1 Scorecard (`2026-12-21` — APPROVED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `13 scripts checked clean against the current Luduvo API` (`TideController.server.luau:183` fixed via `TideConfig.GetPhaseFog`) |
| 9-part handheld lantern (`~0.35×0.60×0.35`, non-anchored, no collider) | **PASS** | `Tools.server.luau` (`HandheldLantern_*`, 9 parts attached to `Right Arm`); visible in hand in `m1_upper_on.png` & `steps/1176` |
| 30s walk + jump drift `<= 0.3u` (with & without relic, D9) | **PASS** | Server `maxLanternDrift = 0.0000u` (60 samples solo + 60 samples carrying `QuartzCore_1`), client `0.0004u` delta, 0 `NETDIAG` warnings |
| `[F]` ON/OFF lighting difference + forward `SpotLight` (`+84°` X pitch) | **PASS** | Fixed Luduvo `SpotLight` local `-Y` axis (`Rotation.fromEuler(84, 0, 0)`); `m1_upper_off.png` vs `m1_upper_on.png` on `llvmpipe` proves clear warm amber beam on walkway/ramp/arch; `M1_AFTER_OFF_CHECK: root=false spot=false fill=false` |
| M1 Atmosphere & `PHASE_FOG` + Dock readability | **PASS** | `Sun(el=12.0, int=0.50)`, `Ambient(Color, int=0.40, contrib=0.45)`, `Fog(Linear, 24/110, 18/95, 15/80, 12/65)`, `Exposure(1.5..14.0)`, `Flare(0.00)`; dock amber pools verified in `m1_dock.png` |
| `badColliders = 0`, `DockLanternPost_*` solid (`4/4`), `DockLanternBulb_*` non-solid | **PASS** | `M1_AUDIT_SERVER: badColliders=0 () dockPostsSolid=4/4` |
| Frame time `<= 16.6 ms` | **PASS** | Server `Sim = 0.43 ms`, Client `Sim = 0.73 ms` |
| Sentinel detection scaling (`20u` OFF; `+6/4.5/3/1.5` ON) | **PASS** | `M1_LANTERN_SCALE: spotRanges=38/44/50/56 aggroBonuses=6.0/4.5/3.0/1.5` |

*(Hardware note documented in `docs/API_NOTES.md` and `.agents/LUDUVO_VISUAL_SKILL.md`: Mesa Intel TGL GT2 ANV Vulkan omits clustered local lights in Studio's viewport; `llvmpipe` (`lvp_icd.json`) verifies true clustered forward local lighting.)*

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
