# GLASS TIDE: v1.0 PRODUCTION SPEC

Project: `/home/calvo/Área de trabalho/Game/GlassTide` (Luduvo Studio MCP)

## 0. How to run this spec

**Execute ONE milestone per run.** Current milestone: **M1** ← (owner edits this line)

At the end of a milestone: run `api.validate`, playtest, update `PROGRESS.md`, report, and STOP (follow **D17** for `Ctrl+S` before committing `world.ldv`). Do not start the next milestone.

**Evidence rule.** Every acceptance item is reported as `PASS` (with a log line, measured value or capture), `FAIL`, or `UNVERIFIED` (with the reason). Never report `PASS` from reading code. If an engine feature does not exist, say so and propose an alternative. Never invent an API.

**Precedence:** guardrails (§1) > owner decisions (§2) > this spec > `.agents/LUDUVO_VISUAL_SKILL.md` > existing code. When this spec overrides the skill file (fog distances and light intensities currently do), update the skill file with the values you verified.

**Preserve what works.** This is an existing game. Extend it; do not rebuild a working system unless the milestone says so.

## 1. Guardrails (always active)

- At most **1 `luduvo` MCP call at a time**. Parallel calls crash Studio with `EOF`.
- **No AI-generated visual or audio assets.** Visuals are Studio primitives and Slang shaders. Audio is deterministic Python DSP (fixed random seed).
- All in-game text and entity names in **English**.
- Resolve positions through **`player.Avatar`**, never `player.Position`.
- `World.Exposure`: `MinEV = 1.5`, `MaxEV = 14.0`. Never set `MaxEV` below 10. `World.Flare.Intensity = 0`.
- **No solid collider** on relics, lantern parts, auras, beams, crystals or small decor. Only floors, stairs, walls and structural columns collide.
- **Never wipe player saves.** Store `GlassTide_PlayerData_v1` keeps its name; new fields get defaults in `sanitizeProfile`.
- Shaders: `#language slang 2026`, `import luduvo;`, no `half`, `int16_t`, `uint16_t`, `double`.

**Definition of `badColliders`:** the number of parts in the non-solid list above that still have a `Collider`. It must be 0.

## 2. Owner decisions (defaults below; owner may edit)

| # | Question | Default |
|---|---|---|
| D1 | Does the tide run while players are on the title screen? | No. The cycle starts with the first expedition. |
| D2 | Co-op start | 5s countdown when all are ready, or 20s after the first ready. Solo starts at once. |
| D3 | Late joiner | Skips the gate, spawns on the dock, joins the running cycle. |
| D4 | Modifier vs. phase fog | Modifiers multiply the phase fog (Murky: distances × 0.7). |
| D5 | Drowning | 3s submerged returns the player to the dock and drops the relic. No health or oxygen system. |
| D6 | Payout bonus | Applies to relic deliveries only, rounded down. |
| D7 | Museum | Each player sees their own unlocks (client-side). If client-only visibility is not possible, show the team's combined unlocks and report it. |
| D8 | Cycle length | `DEBUG_FAST_CYCLE = true` (120s) during development; `false` (360s) in M5 before tagging. |
| D9 | Lantern while carrying a relic | Allowed simultaneously. The right-hand lantern stays lit while carrying so players are not blind inside the cavern carrying `AbyssalCore_1`. |
| D10 | Part budget & performance target | Max **450 total parts** in `GlassTideArena` (including `OceanDecor` and `ObsidianCavern`). Frame time **≤ 16.6 ms** (60 FPS) in playtest is a **hard limit**. M0 reports the current part count and warns if the baseline already makes 450 unfeasible. Favor clean architectural silhouettes and Slang shaders over tiny scattered parts. |
| D11 | Cavern darkness fallback | If M0 proves `World.Ambient` is global (ceiling cannot block it), apply a smooth client-side zone override inside `ObsidianCavern` bounds (`Ambient.Intensity = 0.08`, `Fog Start = 6 / End = 28`), restoring exterior values on exit. The server must not overwrite the local override; if it does (per-phase fog rewrites `World.Fog` every 0.2s), move phase fog to the client. Verify in M0. |
| D12 | Modifier weights & Flash Surge values | First expedition after server start is always **Calm Ebb**. Later cycles roll **50% Calm Ebb / 25% Murky Tide (+20% payout) / 25% Flash Surge (+35% payout, Sentinel chase speed × 1.20)**, never the same modifier 3 times in a row. In Flash Surge, total cycle length and phase boundaries do **not** change: water rises × 1.35 faster inside `RISING TIDE`, and `GLASS SURGE` (3rd Bell) starts as soon as the water reaches `Y = 19`, with no waiting plateau. That is about 82.2% of the cycle instead of 87.5% (≈ 98.6s instead of 105s at 120s; ≈ 296s instead of 315s at 360s), so the Surge lasts longer. HUD timers must use the shifted boundary. |
| D13 | Co-op payout & dropped relics | Carrier receives **100%** of relic shards (+ modifier bonus). Every other player past the title screen and in `EXPEDITION` (including those on the dock and late joiners) receives a **50% crew share** of the carrier's total, rounded down. Dropped relics stay in-world until cycle reset; if an **undelivered, uncarried** relic falls below `Y < -10`, return it to its spawn pedestal. In playtest, watch for AFK players on the dock collecting the share; if it is a problem, report it. The owner's fallback is to pay only players who entered the ruins in that cycle (do not apply without approval). |
| D14 | Multi-Sentinel grace & dock boundary | Post-strike `3.5s` escape grace is per player and blocks strikes from **all** Sentinels. Sentinels disengage and return to `PATROL` if the target enters the dock safe zone (`Z <= 32` or `Y >= 23.5`). |
| D15 | Upgrade bench access | `DockUpgradeBench` is usable during the expedition and the Report, whenever the player is on the dock. Lock tool and movement inputs only while the shop modal is open. |
| D16 | Audio format, mix & mute | `tools/generate_audio.py` uses fixed seed `42` and peaks ≤ `-1 dBFS`. If M0 confirms Luduvo requires `.ogg`, convert the generated `.wav` to `.ogg` via `ffmpeg`. Keep `ocean_ambient` around `-14 dBFS` (ducks `-10 dB` underwater) and add a `[M]` mute toggle on the HUD. |
| D17 | Studio save vs. Git commit | MCP cannot save `world.ldv`, so do **not** run `git commit` when a milestone edits scene entities in Studio. Update `PROGRESS.md`, stop, and tell the owner to press **Ctrl+S** before running the provided `git add && git commit` command. Code-only milestones like M0 may commit directly. |

## 3. Vision

1–4 player co-op extraction and survival. Players are **Bell-Divers** who descend from **The Keeper's Dock** into the sunken clockwork ruins of **The Horologists** when **The Glass Tide** recedes, and haul heavy relics back before it floods the basin.

Art direction (locked): moody, foggy oceanic twilight over the ruins, so the lantern matters; a warm amber dock as the safe haven; stylized realism with procedural surface detail and thin ink outlines. No bare single-box structures.

---

## M0: Baseline and API audit (no gameplay changes)

1. Ask the owner to press **Ctrl+S** in Studio, then commit the current working tree as the baseline. Check `.studio.lock` and confirm how disk scripts sync with Studio before editing any file.
2. Read `luduvo.d.luau` and the skill file. Write `docs/API_NOTES.md` answering, with line references:
   - How can a part follow the character's right arm? Check `Weld`, `Attachment`, `Animation`/`Animator`, parenting with `LocalPosition`.
   - Is there a per-frame client signal? Do not assume `RenderStepped` or `Heartbeat` exist.
   - Direction vectors: the project uses `ToGlobalDirection`.
   - Can a ceiling block `World.Ambient`, or is ambient global? This decides how the cavern gets dark (D11).
   - Do client writes to `World.Fog` and `World.Ambient` stay local?
   - Can client code move the camera and change visibility locally?
   - Does `Audio` accept `.wav` or require `.ogg`? How are asset IDs imported (D16)?
   - Does `viewport_capture` include the HUD? Can a 2-player playtest be run?
3. Record the current state: scripts, entities, current part count in `GlassTideArena` (warn if it makes the D10 cap unfeasible), frame time, `api.validate` output, `badColliders`.
4. **Reproduce the lantern bug** (drops to the floor or detaches while walking or jumping). Log the lantern's world position against the right arm over time and state the root cause. The current code is `buildHandheldLantern` in `Tools.server.luau`, which parents anchored parts to `Right Arm` while the lights are parented to the Avatar.

**Done when:** `docs/API_NOTES.md` answers every question, and the bug is reproduced or reported as not reproducible with the log.

## Current code facts (verify in M0)

- Server systems are started from `scripts/autorun/TideController.server.luau`; client modules are required by `scripts/autorun/GlassTideHUD.client.luau`. New modules must be wired there.
- Beacons are named `Beacon_Mid` and `Beacon_Vault`. **Keep these names.**
- `SentinelAI` is a single-instance module (one set of state variables). `Tools` calls `SentinelAI.GetPosition()` and `Stun()`.
- Relic specs live in `TideConfig.RELIC_SPECS`; the `tier` type is a closed union.
- Audio is currently `.ogg`, with asset IDs hardcoded in `SoundFX.client.luau` and listed in `project.json`.
- If present, keep: lantern flicker near a Sentinel (`LANTERN_WARNING_RADIUS`), per-phase fog (`PHASE_FOG`), underwater and "Sentinel sees you" warnings, distant bells.

---

## M1: Handheld lantern and lighting

**Lantern model** (about 0.35 × 0.60 × 0.35): brass carry ring, stepped cap, 4 thin cage ribs, warm quartz core, brass base.

**Attachment**, using the method proven in M0 (must stay lit while carrying a relic, D9):
1. Preferred: follows the right hand or forearm through walk, run and jump, with a forward hold pose if the rig supports it.
2. Fallback: every part is anchored and driven from the Avatar transform, offset right 0.72, forward 0.68, up 0.35, with a light walk bob.

**`[F]` ON:** model visible; warm amber-gold `SpotLight` forward from the lantern plus a small local `PointLight`. Spot range per upgrade level: 38 / 44 / 50 / 56. Start from the current intensities (spot 95, fill 26) and calibrate by capture.
**`[F]` OFF:** model hidden or stowed, both lights off.

**Sentinel detection:** 20u off; on = 20 + bonus by level (6 / 4.5 / 3 / 1.5).

**Atmosphere:**
- Sun: elevation 11–13, muted slate-amber, intensity 0.45–0.55.
- Ambient: `Source = "Color"`, tint `(0.08, 0.14, 0.20)`, intensity 0.35–0.45, contribution 0.45.
- Fog: `Linear`, color `(0.04, 0.08, 0.12)`, baseline Start 18 / End 95. If `PHASE_FOG` exists, use EBB 24/110, LOW_FLOOR 18/95, RISING 15/80, SURGE 12/65.
- Dock: 4–6 hanging lanterns, warm `PointLight`s. The dock must read clearly at every phase.

**Done when:** walking and jumping for 30s (with and without a relic), lantern-to-hand distance stays within 0.3u of its resting offset (log it); ON/OFF captures show a visible difference; `badColliders = 0`.

## M2: Surfaces and world

**Shaders** (`vitreous_cel.slang`): outline 1.0–1.25px, color `#081116`. Procedural detail by archetype, using world-space/triplanar for static parts and **object-space for moving parts** (relics, Sentinels, lantern) so textures do not swim:

| Archetype | Detail |
|---|---|
| Wet basalt masonry | offset ashlar mortar grid, chipped edges, waterline wetness, moss on upward faces |
| Dock timber | directional grain, plank seams, nail streaks, salt bleaching |
| Weathered brass | brushed streaks, verdigris in crevices |
| Kelp, barnacle | ridged organic mottling |
| Amber glass | warm glow with subtle slow flicker |

`quartz_crystal.slang` (Transparent, Alpha, Both faces): facet shimmer, Fresnel edge, rising resonance veins, depth contact glow, emissive 1.0–1.15.

**Ocean:** `GlassTideWater` 1800 × 44 × 1800, anchored, `ShadowOff`, `Trigger = false`, collider kept, Water pipeline, color `(0.14, 0.56, 0.66)`, `WaveAmplitude 0.28`, `Refraction 0.28`, `FoamDepth 1.4`, top surface at `surfaceY` (`Position.Y = surfaceY - 22`). Seabed `Baseplate` 2000 × 8 × 2000, dark abyssal material. No slab or ocean edge visible from any playable spot.

**Architecture** (multi-part within the **D10** budget; upgrade existing parts in place when scripts reference them by name):
- **Dock** (above Y 22): spaced planks, cross-beams, barnacled pilings, rails, bollards, rope, barrels; bell arch with `DockBell` and `DockBellLight`; layered brass `DockDeliveryPad` with rune pylons; awning-covered `DockUpgradeBench`; `DockMuseumDisplay` shelf.
- **Ruins:** stepped stairs, segmented arches, plinth–shaft–capital columns, half-buried gears, retaining walls, brass grapple rings.
- **Beacons:** brass tripods with a dark crystal that lights a cyan shaft on `[E]` (+15 shards to the player who lights it). Check they guide from a useful distance through the fog; report how far they are visible.
- **Deep Vault:** circular chamber with tilted monoliths and astrolabe rings.
- **`OceanDecor`:** hanging kelp, barnacle and rock clusters at column and wall bases, rubble, drums, chains, gears. All non-colliding except large structural pieces.

Measure total part count and `Stats.Frame` before and after, and report both.

**Done when:** grapple, pickup, delivery and Sentinel patrol still work; `badColliders = 0`; within the D10 budget; captures of dock and ruins.

## M3: Obsidian Cavern and second Sentinel

- First refactor `SentinelAI` into per-instance state with `GetNearest(position)` and `Stun` by instance. Confirm `CoralSentinel_1` behaves as before.
- **`ObsidianCavern`:** enclosed sea-cave in the far wall, overlapping basalt arches, stalactites, ceiling, dark enough (method proven in M0, or the D11 fallback) that the lantern is needed. It must sit inside the Sentinel arena (`Z > 32`, `Y < 23.5`).
- **`AbyssalCore_1`:** +100 shards, `baseSpeedMult` 0.56.
- **Escape chimney:** overhead brass grapple anchor and cyan skylight shaft, reachable within grapple range while carrying.
- **`CoralSentinel_2`:** patrols the cavern approach.

Sentinel rules: PATROL → CHASE → STRIKE (knockback, relic drop, 3.5s grace per D14); Pulse causes STUNNED for the upgrade duration with dim amber glow; faster during Rising Tide and Surge; never enters the dock (`Z <= 32` or `Y >= 23.5`, D14).

**Done when:** both Sentinels stun independently; the Core can be delivered; the chimney escape works during Rising Tide; cavern darkness verified by capture.

## M4: Match flow, tools, shop, museum

New files: `scripts/systems/MatchFlow.server.luau`, `scripts/client/LobbyHUD.client.luau`. States: `LOBBY → EXPEDITION → REPORT → EXPEDITION`. The server owns the state.

**Title overlay** (on join, scenic camera over the archipelago): Montserrat 800 and RobotoMono 700, frosted obsidian `#0D1014`, cyan `#38D9C8`, amber `#F5B041`.
- **GLASS TIDE** / *Descend on the Ebb. Return before the Third Bell.*
- Saved stats: shards, runs, best haul, relics discovered.
- `[ START EXPEDITION ]` or `[ READY ]` (D2).
- How to dive: `[E]` carry and light beacons · `[F]` lantern, reveals and attracts · `[R]` pulse and `[G]` grapple.
- Gameplay input is ignored while the overlay is open.

**Start:** bell rings, a modifier is rolled per **D12** and shown in a top banner: *Calm Ebb* (standard) · *Murky Tide* (fog distances × 0.7, +20%) · *Flash Surge* (water rises × 1.35 and the 3rd Bell comes early per D12, Sentinel chase × 1.20, +35%).

**Cycle:** EBB → LOW FLOOR → RISING TIDE (1st Bell, amber flash) → GLASS SURGE (3rd Bell, urgent flash). Drowning follows D5 with the toast *Swept Back to the Dock*.

**Relics:** 3 Quartz Core +25 · 2 Brass Astrolabe +40 · 1 Horologist Heart +75 · 1 Abyssal Core +100. Heavier is slower. `[E]` pick up, `[Q]` drop, carry offset ≥ 2.4. Payouts and out-of-bounds rescue follow **D6** and **D13**.

**Tools:** `[R]` pulse, 8s cooldown, 16u ring, 3.5s stun. `[G]` grapple, 6s cooldown, 32u, ignores water and own Avatar, arced pull, heavier while carrying. `[F]` as M1.

**Upgrades** (levels 0–3, keep current costs and tables, access per **D15**): Harness, Grapple, Pulse (add radius to the table), Lantern.

**Report** (6s, `[ CONTINUE ON DOCK ]`, per player): relics, beacons, modifier bonus, shards earned, total. Then reset relics and beacons. Upgrades, shards and unlocks persist.

**Profile fields to add:** runs completed, best haul, relics discovered. An existing save must load with its values intact.

**Done when** each of these is tested: solo start; 2-player ready; late join; disconnect while carrying (relic returns to the world); cycle ends while carrying; rejoin keeps shards and upgrades. Items needing a second player may be `UNVERIFIED` if Studio cannot run one.

## M5: Audio, full verification, release

`tools/generate_audio.py` (stdlib `math`, `wave`, `struct`, `random` only, fixed seed `42`). Follow **D16** for format, mixing and the `[M]` mute toggle.

| Sound | Character |
|---|---|
| `pulse_blast` | sub-5ms punch, 140→32 Hz sub drop, metallic crackle tail; a shockwave, not a beep |
| `ocean_ambient` | 12–16s seamless loop of filtered pink/brown surf; ducks underwater (-10 dB) |
| `bell_1st`, `bell_3rd` | deep inharmonic bronze; single toll, urgent triple |
| `lantern_toggle` | brass latch and soft quartz hum |
| `grapple_fire` | spring, cable zip, anchor clink |
| `relic_pickup`, `relic_drop`, `relic_deliver` | chime, thud, harmonic chord |
| `beacon_ignite` | rising crystal swell |
| `sentinel_alert`, `sentinel_stun` | coral-gear screech, crystalline power-down |
| `ui_click`, `upgrade_buy` | subtle brass |

Positional sounds (Sentinel, beacons, pulse) use play-at-position. No clipping: peak ≤ -1 dBFS, checked by the script.

**Final checks:** `api.validate` 0 errors and 0 warnings · `badColliders = 0` · no velocity spike while carrying each relic type · full loop lobby → delivery → report → next cycle · set the 360s cycle (D8) and play one full cycle.

**Captures:** (1) dock with bell, bench, museum and fog below; (2) lantern in hand inside the ruins; (3) arches and `OceanDecor` with ocean; (4) cavern with Abyssal Core and chimney; (5) HUD with modifier banner and a delivery or pulse.

---

## Report format (every milestone)

1. Changed files.
2. Acceptance table: item · PASS/FAIL/UNVERIFIED · evidence.
3. What is broken or uncertain.
4. Decisions the owner must make before the next milestone.
5. Per **D17**, remind the owner to press **Ctrl+S** in Luduvo Studio to persist `world.ldv` before running the commit command. Tag `v1.0` only after M5 has no `FAIL`.
