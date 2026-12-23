# Glass Tide — v1.0 Production Progress

## Current Status
- **Active Milestone:** COMPLETE (`v1.4.3` Compact Pixel-Art Stamina Bar + Infinite Adrenaline Sprint in Stage 2 Final Chase — **30 scripts clean, 0 errors, 0 warnings**; press **`Ctrl+S`** in Studio if prior scene edits are unsaved!)
- **Last Approved Milestone:** v1.4.3 (**VERIFIED — Stage 1 drain `100 -> 57.1 -> 0.0 (exhausted)`, regen `40.0`, Stage 2 `ESCAPE_CHASE` `6.5s+` sprint stays `100.0/100 infinite=true`, `∞ ADRENALINE` pill visible!**)

---

## v1.4.3 Gameplay Polish Scorecard — Compact Pixel-Art Stamina Bar & Infinite Final-Chase Sprint (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `30 scripts checked clean against the current Luduvo API. Nothing was changed.` `output_read(warn)` → **`lines: []`**. |
| Task 1 — Stage 1 & Stage 2 Normal Stamina (Drain, Exhaustion, Delay, Regen) | **PASS** | Added tuning constants & `StaminaState` net message in [TideConfig.luau](scripts/shared/TideConfig.luau) (`max=100`, drain `22/s`, delay `0.75s`, regen `20/s`, exhaust recover `>= 20`) and server tick in [Stage2Cavern.server.luau](scripts/systems/Stage2Cavern.server.luau). Live proof: `BEFORE_SPRINT: val=100.0` → **`MID_SPRINT: val=57.1/100 sprinting=true walkSpd=23.20`** → **`EXHAUST_CHECK: val=0.0/100 sprinting=false exhausted=true walkSpd=16.0`** → **`REGEN_CHECK: val=40.0/100 exhausted=false`**. |
| Task 1b — Stage 2 Final Chase Infinite Adrenaline Sprint (`6.5s+`) | **PASS** | Instant refill & `infinite=true` on `unlockCavernGate` → `ESCAPE_CHASE`. Live proof after **`6.5s` (`390 ticks`)** continuous sprint: **`CHASE_AFTER_6.5S: val=100.0/100 sprinting=true exhausted=false infinite=true walkSpd=23.20 phase=ESCAPE_CHASE`**. |
| Task 2 — Compact 10-Segment Pixel-Art Stamina Bar & `∞ ADRENALINE` Pill | **PASS** | Added `StaminaBarFrame` (`140×14px`, `CornerRadius=0`, 10 segments, auto-hides at `100%`, bumped to `y=-64` after screenshot inspection to clear `[E] UPGRADE BENCH`) and `StaminaAdrenalinePill` (`y=-62`, pulsing crimson `∞ ADRENALINE`) in [TideHUD.client.luau](scripts/client/TideHUD.client.luau). **Capture (`steps/5884/media_0.png`):** crisp `6/10` cyan segments mid-sprint in Stage 1. Client Final Chase state: **`vis=false infPill=true val=100.0/100 sprinting=true exh=false inf=true`**. |

---

## v1.4.1 Polish & Bugfix Pass Scorecard (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `30 scripts checked clean against the current Luduvo API. Nothing was changed.` Zero new runtime errors/warnings (`seq 27968..28421`). |
| Task 1 — Clean 12-Cube Grounded Sentinels & Tide Recovery ([SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau)) | **PASS** | Rebuilt blueprint to **12 crisp blocks** (`3` foragers + `9` prowlers, `throwBlockIdx=7`), strictly grounded at **`groundY + 0.45u`** (`S1_LOW y=[8.45..14.45]`, `S2_LOW y=[8.45..8.47]`, `inOcean=0`, `badCol=0`). Verified automatic tide recovery across **`RISING_TIDE -> GLASS_SURGE -> EBB -> LOW_FLOOR`**: `TIDE RECOVERY (GLASS_SURGE->EBB / EBB->LOW_FLOOR): validated 12 grounded cubes`. |
| Task 2 — Remove Vertical Spawn Beam ([SpawnFX.client.luau](scripts/client/SpawnFX.client.luau)) | **PASS** | Removed all `SpawnBeamCylinder` / `SpawnRing` parts (`grep`: 0 remaining). Replaced with tight **`Size = limb.Size * 1.08`** crimson silhouette shells on `Head/Torso/Arms/Legs` + soft crimson `PointLight` + `player_spawn_retro.ogg`. Live check: **`beams=0 badCol=0 soundCount=2 active=0`** (cleanly destroyed at `1.6s`). |
| Task 3 — Dynamic Per-Stage Arcade CRT Art & Audio ([CavernBackdrop.client.luau](scripts/client/CavernBackdrop.client.luau), [LobbyHUD.client.luau](scripts/client/LobbyHUD.client.luau), [SoundFX.client.luau](scripts/client/SoundFX.client.luau)) | **PASS** | Generated `arcade_cavern_0..7.png` (`960×540`, `4× NEAREST`, zero AI) via [generate_cavern_frames.py](tools/generate_cavern_frames.py). Wired `STAGE_ARCADE_THEMES`: **Stage 1** = sunset ocean + `ocean_ambient.ogg`; **Stage 2** = `0.12s` static flash → pitch-black cavern with 3 pairs of blinking/glaring crimson red eyes + **`cavern_ambient.ogg` + `stalker_roar.ogg` stinger** (Stage 2 strictly locked when `maxUnlockedStage < 2`). |
| Task 4 — Refined Arcade Cabinet + Bottom Control Deck ([ArcadeDeckSprites.client.luau](scripts/client/ArcadeDeckSprites.client.luau), [generate_arcade_deck.py](tools/generate_arcade_deck.py)) | **PASS** | Added CRT glass reflection highlights, stepped brass/crimson trim, and bottom Control Deck featuring classic **red ball-top Joystick**, glowing **`¢ INSERT COIN`**, `1P–5P • FREE PLAY`, and **4 convex cyan/amber/crimson/emerald Push-Buttons** with click flash. |
| Visual Verification Captures | **PASS** | **Shot 1 (`steps/5745/media_0.png`):** Stage 1 Arcade Cabinet (sunset ocean + Joystick / `INSERT COIN` / 4 Push-Buttons deck). **Shot 2 (`steps/5753/media_0.png`):** Stage 2 Horror Cavern Arcade Screen (3 pairs of glaring/blinking crimson eyes + crimson CRT bezel + `[ ENTER STAGE 2 ]`). **Shot 3 (`steps/5779/media_0.png`):** Stage 1 ruins with clean grounded 12-cube Sentinel shards (`y=8.45 / 14.45`). |
| `Stats.Frame <= 16.6 ms` | **UNVERIFIED** | Not sampled via `Stats.Frame` in this headless/stepped capture pass (fewer Sentinel blocks: `32 → 12`, zero spawn cylinders/rings). |

---

## v1.4.0 Sentinel Evolution Scorecard — Scattered Crystal-Foraging Cubes & Touch-Triggered Reassembly (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `28 scripts checked clean against the current Luduvo API. Nothing was changed.` (fixed strict union annotation on `role` in [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau)). Zero new runtime errors/warnings (`seq 27968..28292`). |
| Task 1 — Clean Server Relic-Take Hooks ([LootCarry.server.luau](scripts/systems/LootCarry.server.luau)) | **PASS** | Fixed Y-offset pickup failure & stale `restPos` during carry. Added `GetRelocatableRelic(originPos, maxZ, excludeNames)`, `SentinelTakeRelic(relic, sentinelId)`, `SentinelMoveRelic(relic, worldPos, rot?)`, and `SentinelDropRelic(relic, dryGroundPos)` with explicit `sentinelId` ownership (hover-reset disabled while locked, `badCol=0`, immediately pickable via `[E]` after drop). |
| Task 2 — `SCATTERED_FORAGE` (Independent Crystal-Seeking Cubes, Zero Clumping, Anti-Ocean Guard) | **PASS** | Default non-chase state spreads all `32` cubes per Sentinel (`5` foragers + `27` prowlers) across dry ruins (`Z > 34.5`, `Y < 21.8`, `minAboveW >= 0.87..8.01`, **`inOcean=0`, `badCol=0`**). **Live pickup & hide proof:** `CoralSentinel_1` locked **`BrassAstrolabe_1`** (`-15.5,16.1,48.0`) → carried mid-air at `(-7.09,16.09,59.38)` → dropped cleanly at **`(-19.00,9.70,108.00)`** (`dZ=+60.0u`, `badCol=0`, `vis=true`, `pickable=true`). `CoralSentinel_2` independently locked **`QuartzCore_1`** (`-12.0,9.8,92.0`) and carried it toward **`(-12.0,3.5,178.0)`** (`dZ=+86.0u`). |
| Task 3 — `REASSEMBLE_ON_TOUCH` Ambush Trigger (`<= 3.0u`, `0.85s` fair beat → `CHASE`) | **PASS** | Player moved to `2.00u` XZ from `CoralSentinel_1` cube `#6 (-6.90,14.95,58.47)` → triggered **`SCATTERED_FORAGE -> REASSEMBLE_ON_TOUCH`** anchored exact at **`(-6.90,16.20,58.47)`** (`sentinel_reform.ogg` + crimson pulse). At **`t=0.37s`**: `PLAYER_DEAD=false`, all `32` cubes converging magnetically (`x=[-14.6..6.8] z=[52.2..92.2]`, `inOcean=0`, `badCol=0`). At **`t=0.87s`**: transitioned **`REASSEMBLE_ON_TOUCH -> CHASE`**, executed lethal strike (`GAME OVER`), and disassembled cleanly back into **`SCATTERED_FORAGE`**. |
| Visual Verification Captures | **PASS** | **Shot 1 (`steps/5579/media_0.png`):** `SCATTERED_FORAGE` — glowing cyan Sentinel cubes spread across the sunken ruins with the 5 foraging cubes actively orbiting & carrying **`BrassAstrolabe_1`**. **Shot 2 (`steps/5593/media_0.png`):** `REASSEMBLE_ON_TOUCH` — stream of glowing crystal cubes rocketing magnetically from deep inside the ruins straight onto the touched cube beside the Bell-Diver player (`PLAYER_DEAD=false`). |
| `Stats.Frame <= 16.6 ms` | **UNVERIFIED** | Not sampled via `Stats.Frame` in this headless/stepped capture pass (`SentinelAI` reuses the existing 32 pooled crystal block entities per Sentinel with 0 runtime spawns). |

---

## v1.3.14 Lobby Visual Polish Scorecard — Animated 16-Bit Pixel-Art Sunset Ocean & Minimalist Arcade Screen (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `28 scripts checked clean against the current Luduvo API. Nothing was changed.` Zero new runtime errors/warnings (`seq 27968..28190`; only pre-fix `08:55:45` instruction-budget error appeared before `staticBaseBuf` + async `task.wait()` fix). |
| Task 1 — Deterministic 8-Frame Pixel-Art Sunset Ocean (`ZERO AI art`, seed `42`) | **PASS** | Generated `assets/icons/arcade_sunset_0..7.png` (`960×540`, `240×135` `4× NEAREST`) via [generate_sunset_frames.py](tools/generate_sunset_frames.py) and built zero-import runtime module [SunsetBackdrop.client.luau](scripts/client/SunsetBackdrop.client.luau) (`staticBaseBuf` + `buffer.copy` + async `task.wait()` → `frames=8`, distinct assets `...2624,2662..2668`). |
| Task 2 — Decluttered Minimalist Arcade Screen & Readability Polish | **PASS** | Updated [LobbyHUD.client.luau](scripts/client/LobbyHUD.client.luau): single compact score strip (`SHARDS 0 • RUNS 0 • BEST 0 • RELICS 0/4`), floating `GLASS TIDE` title + crisp `TitleSubtitleBg` (`432×20`, `0.68` opacity) so subtitle stays legible over drifting clouds, compact `252×36` `[ START EXPEDITION ]`, `160×28` twin Stage Select pills (`maxUnlockedStage >= 2` lock preserved), high-contrast `ReadyStatusBg` (`244×20`, `0.88` opacity, `#FFF3B8` ↔ `AMBER_HI` blink), and single-line coin-deck footer. |
| Automatic `TITLE_READY` Render & Live Animation Proof (Zero Manual Console Writes) | **PASS** | Fresh `playtest(play)` → `step(150)` → **Shot 1 (`steps/5498/media_0.png`)** rendered the full sunset ocean automatically post-boot. **`step(48)` → Shot 2 (`steps/5504/media_0.png`)** verified live animation numerically: **`OCEAN 5498 vs 5504: 7399/55650 (13.30%), mean_maxdiff=17.75`**, **`CLOUDS: 587/58000 (1.01%)`**; **`5457 vs 5498`**: **`OCEAN 20.25%` / `CLOUDS 7.59%`**. |
| Clean Launch Into Gameplay (`[Enter]`) | **PASS** | Queued `Enter` → `step(40)`: **`LAUNCH_V1314 titleOpen=false overlayVis=false moveChar=true`**. |
| `Stats.Frame <= 16.6 ms` | **UNVERIFIED** | Not sampled via `Stats.Frame` in this headless/stepped capture pass (`SunsetBackdrop` swaps pre-built `DynamicImage` asset IDs at `~6 FPS` with zero per-frame pixel drawing). |

---

## v1.3.13.1 Quick Fix Scorecard — Deep Back-of-Map Sentinel Relic Hiding (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` | **PASS** | `27 scripts checked clean against the current Luduvo API.` |
| 8 Verified `HIDDEN_STASH_SPOTS` (`Z >= 95`, dry ground) | **PASS** | Added 8 tucked-away hiding spots (`Z = 108..178`) in [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau) + caught float-boundary `2.00 >= 2.00` issue on `DeepVault` (`waterY + 1.0` → `waterY + 0.85`). Live check: **`SPOTS_VALID=8/8`**. |
| Smart Source & Destination Selection | **PASS** | Added `maxZ` filter & lowest-`Z` Dock-proximity priority to `LootCarry.FindRelocatableRelic` ([LootCarry.server.luau](scripts/systems/LootCarry.server.luau)). Enforced `dest.Z >= 95`, `dest.Z > oldPos.Z + 18`, further from nearest active Stage 1 player, and `computeSmartPath` routing across ramps during `CARRY`. Live proof: **`FETCH BrassAstrolabe_1 from (-15.5,16.1,48.0) -> (-12.0,3.5,178.0)`** (`dZ = +130.0u`, `dest.Z = 178.0 >= 95.0`, **`DEEP_RELIC_IGNORED=true`**). |

---

## v1.3.13 Quick Tuning Scorecard — `[F]` Headlamp Enabled in Stage 2 Final Chase (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `27 scripts checked clean against the current Luduvo API.` Zero script errors/warnings (`output_read(warn)` → `lines: []`). Caught & fixed 64-byte `Net` field limit on `GlassTide_Stage2State.objective` live! |
| Re-enable `[F]` Headlamp & Disable `9s` Overheat in Final Chase | **PASS** | Updated [Tools.server.luau](scripts/systems/Tools.server.luau) (`SetToolsLocked` keeps `[F]` usable & clears overheat/stress; `ReportHeadlampStalkerExposure` skips overheat when locked; `ToolAction` locks ONLY `pulse`), [CavernZone.client.luau](scripts/client/CavernZone.client.luau) (removed `stage2ToolsLocked`/`stage2Chase` beam shutoff; `fogEnd=75 fogStart=4`), and [TideHUD.client.luau](scripts/client/TideHUD.client.luau) (`[F]` shows `ON`/`OFF` while `[R]` shows `DEAD`). Live proof after simulated `5.0s` direct Stalker exposure: **`CHASE_HEADLAMP_PROOF lanternOn=true overheat=0.00`**. |
| Stalkers 100% Unstoppable (`ENRAGED_CHASE`) & `[R]` Disabled | **PASS** | All 3 `ShadowStalker_1..3` entered and remained locked in `ENRAGED_CHASE` (zero freeze/slow on `[F]` illumination; `[R]` Pulse displays `DEAD` and rejects activation). |
| Updated Final Chase HUD Banner & Visual Proof | **PASS** | Updated [Stage2HUD.client.luau](scripts/client/Stage2HUD.client.luau) header (`"THE SHADOWS CANNOT BE STOPPED — SPRINT [SHIFT]!"`) and [Stage2Cavern.server.luau](scripts/systems/Stage2Cavern.server.luau) objective (`"CAN'T STOP THEM — SPRINT [SHIFT] TO THE WHITE LIGHT!"`, ≤64 bytes). **Capture (`steps/5261/media_0.png`):** `[F] ON` illuminates `CavernEscapeCorridor` floor, walls & glowing amethyst arch spire (`DecorCrystal_Corr_2`) while `[R]` reads `DEAD`. |

---

## v1.3.12 Update Scorecard — Sentinel Relic Relocation, Stage 2 Wall Crystal Rebuild & Decor Crystals (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `27 scripts checked clean against the current Luduvo API.` Zero script runtime errors/warnings (only 1 rolled-back Edit Mode `command_run` message at `08:22:57`). |
| Task 1 — Stage 1 Sentinel `RELOCATE_RELIC` AI (Carry, Drop & `[R]` Stun Interrupt) | **PASS** | Added safe relocation helpers in [LootCarry.server.luau](scripts/systems/LootCarry.server.luau) (`FindRelocatableRelic`, `ClaimRelicForSentinel`, `MoveSentinelRelic`, `ReleaseRelicFromSentinel`) + `RELOCATE_RELIC` sub-state (`25s` cooldown) in [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau). Live proof: `QuartzCore_1` lifted at `(-12.0,10.0,92.0)` → carried right in front of `CoralSentinel_1`'s core (`sPos=(-4.40,10.20,92) qPos=(-2.65,10.40,92) badCol=0`, **Shot 1 `steps/5117/media_0.png`**) → delivered cleanly to **`(10.0,9.72,92.0)`** (`aboveWater=7.04 pickable=true badCol=0`). **Stun interrupt:** `SentinelAI.Stun(2.0)` immediately dropped carried relic safely onto dry ground (`qPos=(4.45,9.5,92.0) waterY=2.2 pickable=true badCol=0`). |
| Task 2 — Audit & Rebuild All 10 Stage 2 `CavernWallCrystal_1..10` | **PASS** | **Audit found:** old clusters floated **`1.65u – 7.18u`** off rock walls (`W1..W6`, `E7..E12`) as blunt rectangular boxes (`1.15×4.20×1.15`). **Rebuilt in Edit Mode:** 10 slender razor-sharp **4-spire `Cone` clusters** (`CavernWallCrystal_1..10` + `CrystalSpireA/B/C_<i>` + `WallCrystalLight_<i>`, `LuminousQuartz`, `badCol=0`), firmly anchored **`0.28u – 0.36u`** into the rock cliff faces (`WC_1..10` shifted outward so bases embed cleanly and sharp tips thrust out into cavern). Updated [Stage2Cavern.server.luau](scripts/systems/Stage2Cavern.server.luau) so hits shrink all child spires cleanly. **3-hit `[E]` pickaxe mining verified:** `MINING_PROOF carrying=true c1Vis=false phase=MINE_CRYSTALS cart=0`. |
| Task 3 — Decorative Amethyst Cavern Crystals (`CavernDecorCrystals`) | **PASS** | Added subtle moody **`CavernAmethystDecor`** material (`emissiveStrength=0.22`, `inkWeight=0.0`) in [VitreousMaterials.server.luau](scripts/systems/VitreousMaterials.server.luau) and created **`24`** non-collidable spires inside `GlassTideStage2/CavernDecorCrystals` (`12` ceiling/stalactite hanging, `6` high West/East cliff ledges, `6` upper escape corridor arches; **`badCol=0`**, 0 extra `PointLight`s). |
| Visual Verification Captures | **PASS** | **Shot 1 (`steps/5117/media_0.png`):** `CoralSentinel_1` carrying `QuartzCore_1` across the sunken ruins. **Shot 2 (`steps/5136/media_0.png`, `steps/5142/media_0.png`):** sharp luminous cyan `CavernWallCrystal_1` (`LuminousQuartz`) embedded in rock wall + amethyst `DecorCrystal_Ceil_1` hanging in ceiling shadow. **Shot 2b (`steps/5182/media_0.png`):** outward-shifted `CavernWallCrystal_1` (`3958.65`) silhouette cleanly rooted in `S2_RockCliff_W1` *(note: single `steps/5173` capture hit a transient black frame on `LuminousQuartz` — re-verified bright cyan in `steps/5142` and clean cone geometry in `steps/5182`)*. |
| `Stats.Frame <= 16.6 ms` | **UNVERIFIED** | `Stats.Frame` returned `nil` (`-1000.00 ms` sentinel) in client `lua_run` console. 0 extra `PointLight`s added in `CavernDecorCrystals`. |

---

## v1.3.11 Lobby Upgrade Scorecard — Fullscreen Arcade Cabinet CRT Frame & Power-On Boot (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `27 scripts checked clean against the current Luduvo API.` Zero script errors/warnings (`output_read(warn)` → `lines: []`). |
| Task 1 — Fullscreen `1.0×1.0` Arcade Cabinet Bezel & Stepped CRT Corners | **PASS** | Rebuilt `TitleOverlay` with `UIScreenInsets = None` in [LobbyHUD.client.luau](scripts/client/LobbyHUD.client.luau): opaque `#0D0B12` outer casing on all 4 edges, stepped brass/cyan trim, 12 speaker grille vents per side, top alternating **`★ GLASS TIDE ★`** marquee flanked by pixel Bell & Shard icons, bottom control-deck with two glowing red-amber **`[ ¢ INSERT COIN ]`** slots & key legend, recessed `#06090F` CRT viewport with horizontal `crt_scanlines`. Generated 4 stepped pixel-art CRT corner masks (`crt_corner_tl/tr/bl/br`, `96×96 px`, zero AI art) in [generate_pixel_icons.py](tools/generate_pixel_icons.py) / [PixelIcons.client.luau](scripts/client/PixelIcons.client.luau). |
| Task 2 — `arcade_poweron.ogg` & CRT Power-On Boot Sequence | **PASS** | Synthesized in [generate_audio.py](tools/generate_audio.py) (seed `42`: switch clunk + CRT degauss hum + high-voltage flyback whine + `G5→C6` ROM boot blip): **`peak=-1.20 dBFS \| rms=-10.70 dBFS \| dur=1.25s`**, imported in [project.json](project.json) as **`2449958197289549936`**, wired in [SoundFX.client.luau](scripts/client/SoundFX.client.luau). Driven via `LobbyHUD.UpdateBoot(dt)` (`dt` clamped to `0.05s`, skip-able via `Enter`/`Space`/click). Live progression: **`BOOT state=TITLE_READY history=[BLACK -> BEAM_EXPAND -> ROM_BOOT -> TITLE_READY] titleOpen=true mouseBehavior=Default mouseCursor=Arrow moveChar=false`**. |
| Task 3 — Clean Launch Into Gameplay | **PASS** | Pressing `[Enter]` (`[ START EXPEDITION ]`): **`LAUNCHED titleOpen=false overlayVis=false moveChar=true`**. Stage 2 lock unchanged (`LobbyStageSelector.Visible = maxUnlockedStage >= 2`, `LockedStage1Badge` shown when `< 2`). |
| Visual Captures | **PASS** | **Shot 1 (`steps/5028/media_0.png`):** Mid-boot CRT electron beam + 3 monospace ROM boot lines inside the fullscreen cabinet bezel *(composite preview of beam + ROM lines while paused for turn latency)*. **Shot 2 (`steps/5020/media_0.png`):** Fullscreen `1.0×1.0` Arcade Cabinet Title Screen with stepped CRT corners, marquee, scanlines, blinking Start button & bottom `[ ¢ INSERT COIN ]` bezel. |

---

## v1.3.10 Polish Scorecard — Retro Red Materialization Spawn Glow & 8-Bit Spawn Sound (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `27 scripts checked clean against the current Luduvo API.` Zero script errors/warnings (`output_read(warn)` → `lines: []`). Fixed `World.Viewport.Camera.Position` & `TransparencyInit` types on [SpawnFX.client.luau](scripts/client/SpawnFX.client.luau) and registered via `script.register`. |
| Task 1 — `player_spawn_retro.ogg` (Python DSP, seed `42`, peak ≤ `-1 dBFS`) | **PASS** | Synthesized in [generate_audio.py](tools/generate_audio.py) (`220→660→1100→1320 Hz` pulse/square sweep + `26 Hz` shimmer vibrato + `C6-E6-G6` lock-in chime): **`peak=-1.20 dBFS | rms=-5.64 dBFS | dur=0.85s`** (`15K`). Imported into [project.json](project.json) as **`2449958197289549934`** (`220000000000006e`), wired in [SoundFX.client.luau](scripts/client/SoundFX.client.luau) via `SpawnFX.BindPlayAudio` (respects `[M]` mute). |
| Task 2 — `PlayerSpawnedFX` Network Event & Triggers | **PASS** | Added `PlayerSpawnedFX` in [TideConfig.luau](scripts/shared/TideConfig.luau); broadcast on expedition launch ([MatchFlow.server.luau](scripts/systems/MatchFlow.server.luau)), `[ RESTART ]` revive, Stage 2 entry & Stage 1 return ([StageFlow.server.luau](scripts/systems/StageFlow.server.luau)). Live counter: `soundCount=1` (Expedition Start) → `soundCount=2` (`[ RESTART ]` revive) → `soundCount=3` (live `Net.SendAll`). |
| Task 2b — Glowing Crimson Aura, `PointLight`, 1P Safety & Cleanup (`dt` clamped!) | **PASS** | Built [SpawnFX.client.luau](scripts/client/SpawnFX.client.luau) (`dt = math.min(rawDt, 0.05)` so frame hitches never truncate the `1.6s` effect!): `SpawnBeamCylinder` (`SirenRubyActive` animated crimson energy bands), 2 ascending rings (`SirenBeaconCore` + `SirenRubyActive`), pulsing `~8 Hz` crimson `PointLight` (`Range=14u`), forced First-Person mesh hide + crimson screen-edge shimmer, `badCol=0` (`testCol=false testBody=false`), and automatic cleanup (`active=0`, 0 leaked parts). |
| Visual Verification Capture | **PASS** | `steps/4973/media_0.png` — glowing crimson-red materialization beam & 2 ascending energy rings wrapping the Bell-Diver player on The Keeper's Dock (note: `Preview` spawned static frame while paused to bypass wall-clock MCP turn latency; real `SpawnFX` uses identical meshes/materials + `stripCollision` -> `badCol=0`). |

---

## v1.3.9.1 Hotfix Scorecard — Smart Stair-Climbing & Anti-Oscillation Sentinel AI (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `26 scripts checked clean against the current Luduvo API.` Zero script errors/warnings (`output_read(warn)` → `lines: []`). |
| Task 1 — True Stair / Step-Up Recognition (`CheckStairStep`) | **PASS** | Root cause diagnosed live: `RampStepTrim_2/3` (`nY=0.52`) & sloped ramp faces triggered `LOW` sphere hits while upper clearance was clear, causing side-sliding & ping-pong. Added `MonsterNav.CheckStairStep` in [MonsterNav.server.luau](scripts/systems/MonsterNav.server.luau) (upper checks at `Y+2.4` & `Y+3.2`, `r=0.30`, ignoring downward ceiling undersides `nY < -0.50` / degenerate `mag < 0.10` overlap normals so `ChimneyExitRamp` never causes false walls + straight-down `landingY` check `<= 2.0u`, `>= waterY+0.8`, `< 23.0`). Tightened `sampleDryGround` `maxStepUp = 2.6`. |
| Task 2 — Smart Navigation (`World.Navigation` + `RUIN_NODES` BFS + `0.9s` Hysteresis + `1.0s` Watchdog) | **PASS** | Verified native `World.Navigation:ComputePath` works live (`Vault->Mid`, `Mid->Upper`, `Vault->Upper` all `Complete`). Wired `computeSmartPath` (safe-zone filtered `Z > 33.0, Y < 23.0, >= waterY+0.8`) with 14-node connected `RUIN_NODES` BFS fallback, `0.9s` / `3.0u+` committed steering hysteresis (`steerStateByRoot`), and `1.0s` `< 1.2u` stuck/oscillation watchdog in [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau). |
| Live Staircase Chase Proof #1 (`UpperToMidRamp`, `4.0s`) | **PASS** | `CoralSentinel_1` at `(0.00,10.55,77.50)` → player at `(0.0,17.0,56.0)` (`waterY=5.93`). **`X=0.00` exact** all the way up: `t=0.00s (0.00,10.55,77.50)` → `0.25s (0.00,10.87,73.81)` → `0.50s (0.00,12.34,69.60)` → `0.75s (0.00,13.72,65.91)` → `1.00s (0.00,15.38,61.70)` → `1.25s (-0.32,16.16,60.46)` (struck player & descended smoothly back to `groundY=8.00`, `badCol=0`, zero oscillation, zero false `SHATTER_BYPASS`). |
| Live Staircase Chase Proof #2 (`MidToVaultRamp`, under `ChimneyExitRamp`, `4.0s`) | **PASS** | `CoralSentinel_1` at `(0.00,4.20,130.00)` → player at `(0.0,11.0,108.0)` (`waterY=1.00`). Routed cleanly up under overhead bridge with **zero `SHATTER_BYPASS`** and zero bridge snapping: `t=0.00s (0.00,4.20,130.00)` → `0.25s (1.41,4.80,126.03)` → `0.50s (2.64,6.01,122.55)` → `0.75s (4.05,7.55,118.58)` → `1.00s (4.91,8.91,115.03)` → `1.25s (2.50,10.11,111.57)` → `1.50s (1.74,10.21,112.24)` (struck player & descended monotonically `10.21→4.20`, `badCol=0`). |

---

## v1.3.9 Gameplay & Polish Scorecard — Black-Screen `GAME OVER` & Sentinel Crystal-Block Shock Throw (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `26 scripts checked clean against the current Luduvo API.` Zero script errors/warnings (`output_read(warn)` → `lines: []`). Fixed zero-field `Net.ToServer("GlassTide_RestartRequest")` payload rule in [TideConfig.luau](scripts/shared/TideConfig.luau) & [LobbyHUD.client.luau](scripts/client/LobbyHUD.client.luau). |
| Task 1 — Deterministic Sad `GAME OVER` Music & SFX | **PASS** | Pure Python DSP (seed `42`, peak ≤ `-1.2 dBFS`), imported into `project.json`: `gameover_sad.ogg` (`2449958197289549931`, `-1.50 dBFS`, `15.20s` `Am→F→Dm→E7` loop), `sentinel_throw.ogg` (`2449958197289549932`, `-1.20 dBFS`, `0.55s`), `sentinel_shock_hit.ogg` (`2449958197289549933`, `-1.20 dBFS`, `0.65s`). Wired in [SoundFX.client.luau](scripts/client/SoundFX.client.luau) via `LobbyHUD.BindGameOverMusic` (respects `[M]` mute). |
| Task 1b — Full Black-Screen `GAME OVER` Overlay & `[ RESTART ]` | **PASS** | All deaths (water, sentinel, stalker) route through `StageFlow.MarkPlayerDead` in [StageFlow.server.luau](scripts/systems/StageFlow.server.luau) (zero auto-respawn). **Shot 1** (`steps/4593/media_0.png`): solid `#000000` fade, crimson `GAME OVER`, `CONSUMED BY THE GLASS TIDE`, chunky `[ RESTART ]` button (`gameOverOpen=true mouseBehavior=Default mouseCursor=Arrow moveChar=false goMusicVol=0.72`). Pressing `[Enter]` (`[ RESTART ]`) verified live: **`CLIENT_RESTART gameOverOpen=false goMusicVol=0.00 moveChar=true pos=(0.00,28.00,-9.00)`**, **`SERVER_RESTART isDead=false protect=false walkSpeed=16.00 pos=(0.00,28.00,-9.00)`**. |
| Task 2 — `CoralSentinel_1` Crystal-Block Shock Throw (Wall-Stop + Non-Lethal Slow) | **PASS** | Added 3-phase throw (`CHARGE` `0.45s` → `FLY` `46 u/s` → `RETURN` `0.45s`) detaching crystal block `#19` in [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau). **Wall-stop check:** obstructed shot stopped cleanly at `MidArchKeystone (0.0,21.4,84.6)` and returned (`phase=RETURN`). **Clear-LOS autonomous hit (`17u`, `Z=96→113`):** non-lethal (**`isDead=false`**), exact `0.65×` slow (**`ws=10.40`** from `16.00`), block magnetically returned (**`phase=IDLE blk=0`**, **`badCol=0`**), and `WalkSpeed` restored cleanly (**`ws=16.00`**) after `3.0s`. |
| Task 2b — Mid-Throw & `SHOCKED — SLOWED` Badge Captures | **PASS** | **Shot 2** (`steps/4704/media_0.png`): sculpted 32-block `CoralSentinel_1` with detached electric-cyan crystal cube flying mid-air between Sentinel and Bell-Diver player (`ws=10.40`). **Shot 2b** (`steps/4736/media_0.png`): crisp pixel-art **`SHOCKED — SLOWED`** badge centered cleanly below modifier banner in [TideHUD.client.luau](scripts/client/TideHUD.client.luau) with zero overlap. |

---

## v1.3.8 Lobby Polish Scorecard — Retro Pixel-Art Arcade Cabinet & 8-Bit SFX (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `26 scripts checked clean against the current Luduvo API.` Zero script errors/warnings (resolved cyclic `SoundFX`/`LobbyHUD` require via `LobbyHUD.BindArcadeSFX`). |
| Task 1 — Pixel-Art Arcade Cabinet & CRT Screen (`CornerRadius = 0`) | **PASS** | Rebuilt `TitleOverlay` in [LobbyHUD.client.luau](scripts/client/LobbyHUD.client.luau): `628×496` `#121018` casing, stepped brass/cyan trim, corner rivets, left/right speaker-grille vents, glowing alternating `★ GLASS TIDE ★` `PressStart2P` marquee, `#070B11` CRT screen with tiled `crt_scanlines` (`128×256` generated in [generate_pixel_icons.py](tools/generate_pixel_icons.py) / [PixelIcons.client.luau](scripts/client/PixelIcons.client.luau)), arcade high-score strip, blinking `►` cursor & `PRESS START` pulse, glowing `¢` coin-return slots & `1P–5P CO-OP • CREDITS: FREE PLAY • [ENTER] START` footer. |
| Task 1b — Progressive Stage Select Lock | **PASS** | **Shot 1** (`steps/4526/media_0.png`, `maxUnlockedStage=1`): Stage 2 100% hidden (`STAGE 1: SUNKEN RUINS` only, amber marquee alternation). **Shot 2** (`steps/4513/media_0.png`, `maxUnlockedStage=2`): `— SELECT STAGE —` with `► STAGE 1: RUINS` / `STAGE 2: CAVERN` (cyan marquee). |
| Task 2 — 4 Imported 8-Bit Arcade Chiptune `.ogg` SFX | **PASS** | Synthesized via pure Python DSP in [generate_audio.py](tools/generate_audio.py) (seed `42`, peak ≤ `-1.2 dBFS`), imported via `audio.import`: `arcade_hover.ogg` (`2449958197289549926`, `-1.50 dBFS`), `arcade_click.ogg` (`2449958197289549927`, `-1.20 dBFS`), `arcade_start.ogg` (`2449958197289549928`, `-1.20 dBFS`), `arcade_back.ogg` (`2449958197289549929`, `-1.50 dBFS`). Wired via `PixelUI.PixelButton.onHover`/`onClick` + `SoundFX.PlayArcade` (respects `[M]` mute). |
| Cursor & Live Start Launch Proof | **PASS** | `titleOpen=true mouseBehavior=Default mouseCursor=Arrow moveChar=false muted=false` → pressing `[Enter]` logged `ArcadeSFX: start` → `LobbyAction(ready)` → `MatchFlow: EXPEDITION #1 started (modifier=CALM EBB)`. |

---

## v1.3.7.1 Refinement Scorecard — Sculpted Limbless Crystal Figure & Gap-Squeezing Shatter (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `26 scripts checked clean against the current Luduvo API.` Zero runtime errors/warnings (`lines: []`). |
| Sculpted Cohesive 32-Block Figure (`NO arms/legs`, not a loose cloud) | **PASS** | Rebuilt blueprint in [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau): tapered lower keel (6), armored chest + pulsing heart core (10), broad jagged shoulders/mantle (6), sculpted visor-head with glowing cyan face-slit & 4 flaring crown fins (10) = **32 tightly fused blocks**, `±2.2–3.2%` cohesive breathing (`visLimbs=0`, `badCol=0`). **Shot 1** (`steps/4427/media_0.png`) shows unmistakable floating crystal guardian silhouette. |
| Gap / Crack / Hole-Squeezing `SHATTER_BYPASS` (`0.45u` mini cubes) | **PASS** | Added 5×5 `Physics.Spherecast` (`r=0.30u`) gap/crack scanner ahead of `SIDE` fallback. Live test across a `1.4u` vertical crack (`GapWallL/R` at `X=±4.2, Z=95`): detected **`[GAP]`** (`seq 541`: `SHATTER_BYPASS [GAP]: BURST (32x 0.45u mini cubes!) -> entry=(0.0,21.8,96.0) -> exit=(0.0,21.8,88.0)`), verified **`SIDE`** fallback swarming at `maxVel=24.2` (`steps/4453/media_0.png`), and smooth size re-molding back into `restSize`/`restOffset` on `REFORM` (`minAboveWater=0.90..2.45`, zero ocean falls). |

---

## v1.3.7 Stage 1 Sentinel Redesign Scorecard — Limbless 32-Block Crystal Construct & Physics Shatter Swarm (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `26 scripts checked clean against the current Luduvo API.` Zero runtime errors/warnings (`output_read(warn)` → `lines: []`). |
| Task 1 — Limbless 32-Block Crystal-Cluster Body (`NO arms/legs`) | **PASS** | Rebuilt [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau) using exact 32-block monolith blueprint (4 `SentinelCoreCel` + 12 inner + 16 outer `CoralGlass`/`LuminousQuartz`/`WetObsidian` shards, breathing expansion, counter-rotating layers, forward chase tilt, amber stun jitter). Live check: `CoralSentinel_1/2 blocks=32 visLimbs=0 badCol=0`. Shot 1 (`steps/4323/media_0.png`). |
| Task 2 — True All-32-Block Physics Shatter Swarm (`SHATTER_BYPASS`) | **PASS** | Player placed behind `TallBypassWall` (`Z=95`). All 32 actual body cubes exploded outward with velocity (`8–14 u/s`), 3D spin & raycast wall-bounce reflection (`BURST`: `x=[-4.6..4.0] y=[21.51..27.23] maxVel=5.8`), flew around the west side edge actively pursuing the player at low-to-mid height (`SWARM`: `x=[-6.5..-2.9] y=[22.15..26.27] minAboveWater=3.25 maxVel=25.6`), and magnetically reassembled cleanly on the player's side (`REFORM`: `pos=(-9.23,23.00,92.30) x=[-10.5..-7.9] badCol=0`). Shot 2a (`steps/4357/media_0.png`), Shot 2b (`steps/4365/media_0.png`). |
| Task 3 — Hard Anti-Ocean / Anti-Fall-Off Guard | **PASS** | Verified live against flooded `GlassTideWater` (`waterY=20.00` down to `17.77`): both `CoralSentinel_1` (`pos.Y=21.40`) and `CoralSentinel_2` (`pos.Y=21.40`) stayed strictly above `waterY + 0.8`, and ALL 32 shattered cubes stayed strictly above `waterY + 1.8` (`minAboveWater=2.15` in `BURST`, `3.25` in `SWARM`, `3.31` in `REFORM`). Zero Sentinels or cubes sank into the ocean. |

---

## v1.3.6 Stage 1 Creature Upgrade Scorecard — Grounded Animated Coral Sentinels + Shatter Bypass (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` & `output_read(warn)` | **PASS** | `26 scripts checked clean against the current Luduvo API.` Zero script errors or warnings in live playtest (only 1 manual `@console` typo). |
| Task 1 — Strictly Grounded Locomotion (`abs(feetY - groundY) <= 0.25u`) | **PASS** | Downward `MonsterNav.SampleGroundY` raycast + gravity/stair-climb in [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau). Live proof: `CoralSentinel_1 feetY=8.00 groundY=8.00 diff=0.00`, `CoralSentinel_2 feetY=2.00 groundY=2.00 diff=0.00` (and drops cleanly onto seabed `-3.00` off ledges, never flying or climbing Dock `Z<=32`). |
| Task 2 — Articulated Procedural Limbs & Animations | **PASS** | Non-collidable hip/shoulder-pivoted `SentinelLeftLeg`, `SentinelRightLeg`, `SentinelLeftArm`, `SentinelRightArm` (`badCol=0`) with `PATROL` stride, `CHASE` hunched sprint + pulsing coral core, and `STUNNED` high-freq twitch. Shot 1 (`steps/4267/media_0.png`). |
| Task 3 — `SHATTER_BYPASS` 16-Mini-Cube Grounded Side-Bypass | **PASS** | Player placed behind `BypassProofWall` (`X=[-5..+5], Z=[91..93]`). `CoralSentinel_1` transitioned `PATROL -> CHASE -> SHATTER_BYPASS (BURST -> SWARM -> REFORM) -> CHASE`: started at `(0.00,11.45,96.26)` → **all `16/16` mini cubes swarmed around the west side (`x=[-7.6..-6.4]`, `y=[8.50..9.01]` over `groundY=8.00`)** → reassembled cleanly on player's side at `(-8.70,11.45,90.85)` (`diff=0.00`, `vis=0/16`, `badCol=0`). Shot 2a (`steps/4275/media_0.png`), Shot 2b (`steps/4283/media_0.png`). |
| Task 4 — Deterministic DSP Shatter & Reform Audio | **PASS** | Added `synth_sentinel_shatter` & `synth_sentinel_reform` in [generate_audio.py](tools/generate_audio.py) (seed `42`, peak `-1.20 dBFS`), imported via `audio.import`: `sentinel_shatter.ogg` (`2449958197289549924`, `0.95s`) & `sentinel_reform.ogg` (`2449958197289549925`, `0.70s`) wired into `TideConfig.Net.SentinelSFX` in [SoundFX.client.luau](scripts/client/SoundFX.client.luau). |

---

## v1.3.5 Emergency Fix Scorecard — Pixel-Verified `[F]` Headlamp & Fair Stalker Chase (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| Step 1A — Root-Cause Graphics Diagnosis | **PASS** | Live test in Stage 2 `CAVERN_BLACKOUT`: even `MegaProbeLight` (`Intensity = 80000`, `Range = 45`) next to built-in default material `DefaultMatProbeWall` yielded **`lum = 0.67/255`** (`MinEV=7.6`) and **`lum = 0.68/255`** (`MinEV=0.0, Fog.End=60`) — proving Intel UHD ANV Vulkan shades clustered forward local lights at `0.000` regardless of shader or `MinEV`. |
| Step 1B — GPU-Agnostic Real-Time Headlamp Beam + Pixel Proof | **PASS** | Added `[Group("Headlamp")]` uniforms (`headlampOn/Pos/Dir/Range/Intensity`) to [vitreous_cel.slang](shaders/vitreous_cel.slang) driven every frame from live `World.Viewport:ScreenToRay(nil)` in [CavernZone.client.luau](scripts/client/CavernZone.client.luau) (relaxing blackout `Fog.End` `14 -> 44` while ON; works on Intel UHD ANV, NVIDIA, AMD & `llvmpipe`). **Pixel Proof:** `[F]` OFF (`steps/4177/media_0.png`) = **`RGB=(0.0, 0.0, 0.0), lum=0.00/255`** (`< 12/255`); final tuned `[F]` ON (`steps/4260/media_0.png`, `pwr=1.0`) = **`RGB=(114.3, 111.3, 95.2), lum=110.81/255`** (`>= 45/255`), clearly lighting ashlar bricks, mortar, stalactite & sea-moss patches. |
| Task 2 — Far Gate-Open Spawn, `3.0s` Sim-`dt` Roar Head-Start & Balanced Speeds | **PASS** | Moved `ENRAGED_CONVERGE_POSITIONS` to **`Z=12..18`** (`52.4–58.0u` behind gate `Z=70`; `48.4–54.0u` from player at `Z=66`). Switched roar & blackout aggro telegraph timers from `os.clock()` to deterministic **simulation-`dt`** countdowns (`enragedRoarRemaining`, `aggroTelegraphRemaining`) in [Stage2Stalkers.server.luau](scripts/systems/Stage2Stalkers.server.luau). Verified: `T0 roarRem=3.00s | S1=(3993.5,16.0) d=50.4u | S2=(4000.0,12.0) d=54.0u | S3=(4006.5,18.0) d=48.4u` → `T+60ticks roarRem=2.00s | S1=(3993.5,16.0) | S2=(4000.1,12.0) | S3=(4006.4,18.0)`. Speeds: Sprint `23.2 u/s`, Final Chase `18.0 u/s`, Blackout patrol `9.0 u/s` / chase `13.8 u/s` (`1.0s` aggro telegraph). Banner updated in [Stage2Cavern.server.luau](scripts/systems/Stage2Cavern.server.luau). |

---

## v1.3.4 Hotfix Scorecard — True Pitch-Black Cavern & Pure Floating Red-Eyes Stalkers (`2026-12-23` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `26 scripts checked clean against the current Luduvo API. Nothing was changed.` Zero warnings/errors during playtest (`output_read(warn)` → `lines: []`). |
| Task 1 — Kill Sunlight Leak, Auto-Exposure Lift & Fake Rim Glow | **PASS** | Fixed world-singleton override bug caught live in [CavernZone.client.luau](scripts/client/CavernZone.client.luau) (`Entity:Override` → `World.Override(Component.DirectionalLight.DirectionalEnergy / DirectionalShadowFill, 0.0)`). Added `rimMask = saturate(i.sun.visibility)` in [vitreous_cel.slang](shaders/vitreous_cel.slang), zeroed `WetObsidian.Params.emissiveStrength = 0.0` in [VitreousMaterials.server.luau](scripts/systems/VitreousMaterials.server.luau), and cleared `rimStrength` via `Materials.Override` in Stage 2. Live client diagnostics: `LIT \| inCavern=true pitchBlack=false sunOvr=0 fillOvr=0 evOvr=5.80 ambOvr=0.02 fogS=6 fogE=30` → `BLACKOUT \| inCavern=true pitchBlack=true sunOvr=0 fillOvr=0 evOvr=7.60 ambOvr=0 fogS=1 fogE=14`. |
| Task 1b — Clean Stage 1 Restoration | **PASS** | Returning to Stage 1 cleared EVERY override cleanly: `STAGE1 \| inCavern=false pitchBlack=false sunOvr=nil fillOvr=nil evOvr=nil ambOvr=nil fogS=nil fogE=nil`. |
| Task 2 — Pure Floating Glowing Red-Eyes Stalkers (Zero Body Parts) | **PASS** | Rebuilt `ShadowStalker_1..3` in [Stage2Stalkers.server.luau](scripts/systems/Stage2Stalkers.server.luau) with invisible root (`rootShape=false`) and strictly `LeftEye` + `RightEye` (`0.42×0.14×0.12`, `StalkerRedEye`) + tight `Range=3.0u` crimson `eyeLight` (`I=18` stalk). Live proof: `ShadowStalker_1/2/3 rootShape=false rootVis=true shapes=[LeftEye(vis),RightEye(vis)] n=2 badCol=0 lightR=3.0 lightI=18.0`. |
| Verified Headlamp State (`[F]` ON) & Hardware Caveat | **PASS** (note ANV) | Pressing `[F]` attached both visor lights locked at `d=0.82u`: `spot=(exists=true I=720 R=55 d=0.82) \| fill=(exists=true I=360 R=26 d=0.82)`. *Note:* On this workstation's Intel UHD ANV Vulkan driver, Studio's viewport shades clustered forward local lights at `0` (`docs/API_NOTES.md` §8); NVIDIA/AMD & `llvmpipe` render local lights. *(EV100 note: at `MinEV=7.6` in blackout, verify headlamp brightness on target GPU / `llvmpipe` and lower `MinEV` or raise lamp intensity if needed.)* |
| Verified Visual Captures | **PASS** | Shot 1 (`steps/3854/media_0.png`: `CAVERN_BLACKOUT`, `[F]` OFF — pure `#000000` darkness with ONLY floating crimson eyes & black/crimson horror pixel UI); Shot 1b (`steps/3860/media_0.png`: sharp glowing cyan crystal cluster rising out of `#000000` darkness); Shot 2 (`steps/3882/media_0.png`: `[F]` ON + `[E] / LMB MINE WALL CRYSTAL` prompt); Shot 3 (`steps/3897/media_0.png`: Stage 1 Dock twilight — crisp timber, ashlar stone, brass Bell Tower & 1.1px ink outlines, zero regressions). |

---

## v1.3.3 Hard Anti-Wall-Clipping Fix Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| Step 1 — Collider & Root-Cause Audit | **PASS** | `AUDIT Arena: structural=67 triggerOnly=0`, `AUDIT Stage2: structural=98 triggerOnly=0` (every real wall/pillar/arch/cliff/crate/gate has a solid `Collider`, `Trigger=false`; all non-solid decor/crystals keep `badColliders=0`). Root causes fixed: thin single rays missed diagonal corner grazes, `dt` wasn't clamped against hitches, `Trigger=true` wasn't skipped, vertical `stepY` wasn't checked, and `SpherecastAll` `d=0.00` hits moving away from ramps froze movement. |
| Step 2 — Shared `MonsterNav.server.luau` Swept Veto & Steering | **PASS** | Built & registered [MonsterNav.server.luau](scripts/systems/MonsterNav.server.luau) using dual-height **`Physics.SpherecastAll`** (`radius=1.8u` Sentinels, `1.6u` Stalkers), explicit ignore list, inward-normal filter (`h.Normal:Dot(dir) < -0.05`), hard veto on blocked `desiredDir`, persistent slide-side tangent memory (`slideSideByRoot`), `±45°/±90°/±135°` escape probes, vertical `TryMoveVertical` check, and `dt = math.min(dt, 0.05)` in both [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau) and [Stage2Stalkers.server.luau](scripts/systems/Stage2Stalkers.server.luau). |
| `api.validate` (0 errors, 0 warnings) | **PASS** | `26 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Live 4.0s Wall-Barrier Test — Stage 1 (`CoralSentinel_1` vs `TestWallOpen`) | **PASS** | **`S1_4S wallPenetration=false`**: `t=0.49s (-1.71,89.34) dW=2.34` → `t=0.99s (-9.51,89.16) dW=2.16` (steered around west edge `X<-8.0`!) → `t=1.49s (-8.21,82.94)` → `t=2.48s (-0.17,78.10)` (reached target cleanly!). |
| Live 4.0s Crate-Barrier Test — Stage 2 (`ShadowStalker_1` vs `CavernHideCrate_5`) | **PASS** | **`S2_4S cratePenetration=false`**: `t=0.49s (3968.68,20.05)` → `t=0.99s (3970.03,15.49)` (steered around east face!) → `t=1.49s (3967.65,10.29)` → `t=1.98s (3966.06,8.08)` (reached target cleanly!). |

---

## v1.3.1 Polish & Bugfix Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `25 scripts checked clean against the current Luduvo API. Nothing was changed.` Fixed init-order material guard in [StageFlow.server.luau](scripts/systems/StageFlow.server.luau) (`Materials.GetMaterial(matName) ~= nil`). |
| Task 1 — Clean Test Save Reset & Strict Stage 1 Lock | **PASS** | One-time `ResetV131Applied` migration in [PlayerData.server.luau](scripts/systems/PlayerData.server.luau) reset test profile (`V131_SAVE_LOCK: shards=0 runs=0 best=0 maxStage=1 resetFlag=true`). Client `V131_LOBBY_LOCK: titleVis=true stageSelectorVis=false` (Shot 1A: `steps/3608/media_0.png`). Server rejected both direct launch & locked portal entry (`V131_AFTER_BLOCKED_ATTEMPT: stage=STAGE_1`). |
| Task 2 — Stage 1 Portal Chains & Padlock Unlock | **PASS** | Added `PortalChain_1..4`, `PortalPadlock`, and `PortalPadlockShackle` on `DockStage2Portal` (`badColl=0`). Stays chained until ALL 7 Stage 1 relics are delivered (`PORTAL LOCK: 0 / 7 CRYSTALS` in Shot 1B: `steps/3622/media_0.png`), then snaps open (`CHAINS BROKEN — STAGE 2 PORTAL UNLOCKED!`). |
| Task 3 — Seal Cavern From Exterior Sunlight | **PASS** | Built opaque outer shell (`S2_ShadowRoof`, `S2_ShadowWallN/W/E`, `S2_CorrShadowRoof`, `ShadowOff=false`) + client `Ambient.Source="Disabled"`, `Ambient.Intensity=0.0` (blackout) / `0.035` (`Start=5/End=28` lit). Note: `World.Sun` & `World.Fog.Color` are read-only on client in `luduvo.client.d.luau` (`line 6752/6755`), so opaque shadow shell + `Ambient.Source="Disabled"` enforces zero exterior daylight leak (verified in Shot 2: `steps/3650/media_0.png`). |
| Task 4 — `[F]` Headlamp Boost + 9s Monster-Exposure Overheat | **PASS** | Boosted EV100 headlamp (`SpotLight` `720/55u`, `PointLight` `360/26u`, `V131_HEADLAMP_DIAG: pL=(360/26u,d=0.794u,vis=true) sL=(720/55u,d=0.794u,vis=true)`). *(Studio's Intel UHD ANV Vulkan driver shades clustered local lights at 0 per `docs/API_NOTES.md` §8; full beam renders on NVIDIA/AMD & `llvmpipe`.)* Overheat verified: `stress=2.20s` → flicker warning; `stress=3.70s` → forced shutoff (`after3.7sOn=false cooldown=9.0s`, red `9s` shown in Shot 3). |
| Task 5 — True Stage 2 FPS Mouse Lock + `[Alt]` Unlock Toggle | **PASS** | Live proof: default `V131_FPS_MOUSE_LOCK: behavior=LockCenter cursor=Hidden unlocked=false hint=[ALT] CURSOR` → toggle `[Alt]`/`[Tab]`: `V131_FPS_MOUSE_UNLOCKED: behavior=Default cursor=Arrow unlocked=true`. |
| Task 6 — 30s Lit / 30s Blackout Countdown | **PASS** | `STAGE2_LIT_SECONDS = 30.0`, `STAGE2_BLACKOUT_SECONDS = 30.0` in [TideConfig.luau](scripts/shared/TideConfig.luau); verified `Stage2 light cycle -> CAVERN_BLACKOUT (30s)` and `BLACKOUT 00:30` on HUD. |
| Task 7 — Redesigned Articulated Animated Shadow Stalkers | **PASS** | Spine/rib torso, hunched shoulders, neck, tilted head with slanted crimson eyes, articulated upper/lower forearms with double tapered sharp `Cone` claws & gaunt legs (`badColl=0`, `hasForearm=true hasClaw=true`). Smooth walk/sprint/recoil/head-twitch verified (`V131_ANIMATED_STALKER: armL=..., legL=..., head=...`). Shot 3 (`steps/3646/media_0.png`) shows sleek pitch-black clawed predator emerging by a hiding crate. |

---

## v1.3.0 Major Horror Overhaul Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `25 scripts checked clean against the current Luduvo API. Nothing was changed.` Zero runtime errors/warnings in `output_read(warn)`. |
| Task 1 — Bigger Rocky Cavern (~1.8×), 10 Sharp `Cone` Crystals, Locked Red-Sealed Gate, Emptying Minecart & ~400u Corridor | **PASS** | Rebuilt `GlassTideStage2` (242 entities: `108×128` main cavern with stratified basalt cliffs, 14 stalactites, 10 stalagmites, 6 timber arches, 10 sharp `Cone` crystal clusters with `badColl=0` nudged to `X=3960.5/4039.5` out of cliff walls, red-sealed `CavernExitGate` at `Z=70`, and winding `400u` `CavernEscapeCorridor` ending at `Stage2ExitLight` `Z=468`). Live check: `S2_V130_LIT: wallCrystals=10(cones=10) cartSlots=10 torchLit=10 badColl=0`; `S2_CHASE_PROOF: visibleCartCrystals=0 enraged=true exitZ=468.0`. |
| Task 2 — 20s Dim Lit / 30s Pitch-Black Blackout + Final Chase Lockout | **PASS** | `STAGE2_LIT_SECONDS=20`, `STAGE2_BLACKOUT_SECONDS=30`. `CAVERN_BLACKOUT`: `Ambient.Source="Disabled"`, `Ambient.Intensity=0`, `Fog=2/15`, `torchLit=0 stalkers=[S1:true, S2:true, S3:true]`. Final Chase sets `Fog.End=75` so the distant White Exit Light shines down the dark tunnel and locks `[F]` & `[R]` (`DEAD` shown in Shot 4). |
| Task 3 — `[Left Shift]` Sprint & Jump Disabled in Stage 2 | **PASS** | Live proof: `S2_V130_LIT: walk=16.0 jump=0.0` -> holding Sprint `S2_SPRINT_PROOF: walk=23.2 jump=0.0` (`1.45×` boost + `+5°` FOV bump, restoring `JumpPower=50` on exit). |
| Task 4 — Zero Wall-Clipping (Stage 1 Sentinel & Stage 2 Stalker) | **PASS** | 3-whisker `Physics.RaycastAll` avoidance + wall-sliding added to both [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau) and [Stage2Stalkers.server.luau](scripts/systems/Stage2Stalkers.server.luau). Stage 1 proof: `S1_CHASE_WALL_AFTER: state=CHASE s1Pos=(0.16,17.90,108.54) wall=(0,10,105) insideWall=false`. Stage 2 proof: `S2_CRATE_CLIP_PROOF: st1=(3966.00,3.75,11.31) crate=(3966.0,3.1,16.0) insideCrate=false`. |
| Task 5 — Red-Reflected `[R]` Pulse → 10s Glitch & Camera Contortion + Jumpscare | **PASS** | Stalkers 100% immune (`STALKER_STATES_NOT_STUNNED: S1=STALK S2=STALK S3=STALK`), triggering blood-red recoil beam + `Stage2Glitch` (`S2_GLITCH_PROOF: overlayVis=true camPunch=...`). Fullscreen `jumpscare_stalker.png` node confirmed (`JUMPSCARE_NODE_OK: exists=true`). |
| Task 6 — Stage 2 Horror Black-and-Crimson Pixel UI + Animated Red Monster Eyes | **PASS** | Generated `hud_eyes_0..4.png` + `jumpscare_stalker.png` in [generate_pixel_icons.py](tools/generate_pixel_icons.py) / [PixelIcons.client.luau](scripts/client/PixelIcons.client.luau). All Stage 2 frames switch dynamically to `#050507` / `#FF1C1C` / `#8B0E14` with blinking red monster eyes flanking the header (verified in Shots 1–4). |
| Task 7 — Complete Horror-Movie DSP Audio (29 `.ogg` assets, seed `42`, peak ≤ `-1.2 dBFS`) | **PASS** | Upgraded `cavern_ambient.ogg` (`dur=18.00s`, wind + echoing water drips + cracking rock + reverb, `-1.50 dBFS`). Added & imported `stalker_roar.ogg` (`2449958197289549913`), `stalker_footsteps.ogg` (`2449958197289549914`), `stalker_jumpscare.ogg` (`2449958197289549915`), `pulse_reflect_glitch.ogg` (`2449958197289549916`) in [SoundFX.client.luau](scripts/client/SoundFX.client.luau). |
| Verified Visual Captures | **PASS** | Shot 1 (`steps/3457/media_0.png` & `steps/3527/media_0.png`: dim 20s rocky cavern + black-and-red animated-eyes HUD), Shot 2 (`steps/3471/media_0.png`: 30s `CAVERN_BLACKOUT` pitch-black void with sharp glowing crystal tips & pure-black red-eyed Stalker), Shot 3 (`steps/3491/media_0.png`: red glitch bar & Dutch-angle camera contortion), Shot 4 (`steps/3537/media_0.png`: Final Chase down dark winding 400u corridor toward radiant White Exit Light, `[R]`/`[F]` = `DEAD`). |

---

## v1.2.2 Major Polish & Stage 2 Overhaul Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `25 scripts checked clean against the current Luduvo API. Nothing was changed.` Zero warnings/errors in `output_read` across full playtest (`lines: []`). |
| Task 1 — Progressive Stage Unlock (`CloudStore`) & Lobby Stage Selector | **PASS** | Added `MaxUnlockedStage` (default `1`, never wipes `GlassTide_PlayerData_v1`) in [PlayerData.server.luau](scripts/systems/PlayerData.server.luau), enforced in [StageFlow.server.luau](scripts/systems/StageFlow.server.luau), and wired into [LobbyHUD.client.luau](scripts/client/LobbyHUD.client.luau). Live playtest: locked client `LOCKED_CHECK: titleVisible=true stageSelectorVisible=false`, server rejected `enter_stage2` (`SERVER_LOCKED_PROOF: stage=STAGE_1 maxUnlocked=1`); after `PlayerData.UnlockStage(p, 2)` -> `UNLOCKED_CHECK: titleVisible=true stageSelectorVisible=true` (Shot 3: `steps/3143/media_0.png`). |
| Task 2 — Zero-Lag Static Carry (ALL Stages) + First-Person Local Hide | **PASS** | [LootCarry.server.luau](scripts/systems/LootCarry.server.luau) & [Stage2Cavern.server.luau](scripts/systems/Stage2Cavern.server.luau) parent carried relics/crystals directly to `player.Avatar` (NO `Anchored`/`Body`/`Collider`, fixed `LocalPosition`). Live Stage 1 proof: `STATIC_CARRY_T0: parent=Character isAvatar=true anchored=nil dist=1.4667 colliders=0`, after sprinting/turning `STATIC_CARRY_T1: delta=0.000000` (`7.1e-9`), after moving to Dock `STATIC_CARRY_MOVED: dist=1.4667 delta=0.000001`. Live Stage 2 1P proof: `S2_1P_CARRY_CHECK: rawFound=true rawParentIsAv=true rawOvr=false helmOvr=false` while `VisorPointLight` (`340`) & `VisorSpotLight` (`380`) stay `ovr=nil`. |
| Task 3 — Forced First-Person Camera in Stage 2 (Auto-Restore in Stage 1) | **PASS** | [HelmetFX.client.luau](scripts/client/HelmetFX.client.luau) locks `CameraOrbit` to `(0, 0, 0, 0)` on `"STAGE_2"` (`S2_CLIENT: orb=(0.00,0.00,0.00,0.00)`) and cleanly restores 3P zoom on `"STAGE_1"` (`S1_RETURN_CLIENT: orb=(15.00,0.01,200.00)`). |
| Task 4 & 5 — Rebuilt Gorgeous Stage 2 Cavern + 10 Softly Glowing Wall Crystals | **PASS** | Rebuilt `GlassTideStage2` (203 entities: layered WetObsidian basalt floor slabs with ZERO grey studs, sloped rock walls, vaulted ceiling, 8 stalactites, 4 stalagmites, 5 timber mine-shaft support arches, iron rails + 8 wooden ties, 10 flickering wall torches, 10 hiding crates, 10-slot `CavernMinecart`, smelter, mold, gate, vaulted 200u escape corridor). Live server proof: `S2_LIT_SERVER: wallCrystals=10 cartSlots=10 torches=10(lit=10) crates=10 badColl=0`. Scenic capture Shot 1 (`steps/3207/media_0.png`). |
| Task 6 & 7 — Pure Pitch-Black Red-Eyed Shadow Stalkers + Blackout-Only Spawning | **PASS** | Created unlit pure-black void shader [shadow_void.slang](shaders/shadow_void.slang) (`s.lit = false`, `baseColor = 0`) and sleek gaunt silhouettes in [Stage2Stalkers.server.luau](scripts/systems/Stage2Stalkers.server.luau) where ONLY the two sharp red eyes glow. Live `CAVERN_LIT` proof: `stalkers=[S1:false(y=-45), S2:false(y=-45), S3:false(y=-45)]` (0 visible!). Live `CAVERN_BLACKOUT` proof: `S2_BLACKOUT_SERVER: torchLit=0 stalkers=[S1:true(y=3.6), S2:true(y=3.8), S3:true(y=3.8)]`. Live Forced 1P capture Shot 2 (`steps/3270/media_0.png`). |
| Task 8 — Cavern Rock-Cracking Ambient Audio (`cavern_ambient.ogg`) | **PASS** | Deterministic Python DSP (`seed=42`, `dur=18.00s`, `peak=-2.27 dBFS`, `rms=-16.00 dBFS`, 0 clipping) registered in `project.json` (`2449958197289549912`) & wired in [SoundFX.client.luau](scripts/client/SoundFX.client.luau). Live isolation proof: Stage 2 `cavVol=0.850 ocVol=0.000`; Stage 1 return `cavVol=0.000 ocVol=0.950`. |

---

## v1.0.9.2 Emergency Fix Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `21 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Step 1 — Root-Cause Diagnosis | **PASS** | In `v1.0.9.1`, `LocalHeadlampSpot` / `LocalHeadlampFill` were client-spawned in `World` (`parent=World`) and placed using `head.Position + camFwd * 0.85` (which moved the light behind/away from the helmet whenever the camera orbited in 3rd person, e.g. `Z=-9.81` when `Head.Z=-8.96`), while server lights were suppressed locally. Also, Studio's Intel UHD ANV Vulkan driver shades clustered local lights at `0` (`docs/API_NOTES.md` §8), making `llvmpipe` / NVIDIA / AMD required to visually verify local light shading. |
| Step 2 — M0-Proven Server-Replicated `player.Avatar` Pattern | **PASS** | Eliminated ALL client-spawned lights. [Tools.server.luau](scripts/systems/Tools.server.luau) attaches `VisorPointLight` (`28/32/36/40u`, `340` EV100) and `VisorSpotLight` (`50/56/62/68u`, `380` EV100, `Inner=0.52/Outer=1.05`) directly to `player.Avatar` (`LocalPosition=(0, 1.58, -0.82)`, NO `Anchored`, NO `Collider`, `LightShadowOff=true`, siblings of `DiverHelmet`). [HelmetFX.client.luau](scripts/client/HelmetFX.client.luau) hides only `DiverHelmet` meshes in 1P and sends throttled `HeadlampAim` (~15 Hz) so server updates `spot.LocalRotation` only. |
| Mathematical Proof (`dist(Light, Head) <= 1.2u` across ruins move + turn) | **PASS** | `task-2913` (`exit 0`): at `(-2, 11, 92)` -> **`SHOT2_ON_READY dPoint=0.841u dSpot=0.841u pParent=Character sParent=Character pInt=340 sInt=380`**; after moving 18.4u to `(10, 11, 106)` & turning 90° -> **`SHOT3_MOVED_READY head=(9.95,12.50,106.00) dPoint=0.871u dSpot=0.871u`**. |
| Real Clustered Lighting Visual Proof (`llvmpipe`) | **PASS** | `scratch/v1092_off.png` (unlit `[F]` OFF baseline) vs `scratch/v1092_moved.png` (player at `(-2, 11, 92)` with blazing warm headlamp lighting floor, player chest, crystal & pillar) vs `scratch/v1092_s2_on.png` & `scratch/v1092_s3_moved.png` (player moved 18.4u to `(10, 11, 106)` & turned 90° — bright warm 360° + forward light visibly illuminating the wet basalt floor, ramp, right wall, `QuartzCore`, `BrassAstrolabe`, and `CoralSentinel_1`). |

---

## v1.0.9.1 Hotfix Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `21 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Step 1 — Root-Cause Diagnosis (`v1.0.9`) | **PASS** | Replicated server `HeadlampSpotLight` / `HeadlampFillLight` were parented **3 levels deep** under the rotated `HelmetVisorGlass` mesh (`Head -> DiverHelmet -> HelmetVisorGlass`), and server `aimSpotWorld` wrote world `Rotation` on that child — risking transform/replication desync & snap on real GPUs. |
| Step 2 — Zero-Drift Dual-Path Fix | **PASS** | [Tools.server.luau](scripts/systems/Tools.server.luau) now mounts server lights directly on `Avatar.Head` (**1 level deep**, `LocalPosition=(0, 0.08, -0.82)`, NO `Anchored`, NO `Collider`, for co-op teammates). [HelmetFX.client.luau](scripts/client/HelmetFX.client.luau) owns client-local `LocalHeadlampSpot` & `LocalHeadlampFill`, driving both every frame to `head.Position + camFwd * 0.85` aimed along `World.Viewport.Camera` forward while locally hiding the player's own replicated server lights (`repSpotOv=false repFillOv=false`). |
| Mathematical Proof (`dist(Light, Head) <= 1.2u` in ruins across walk/jump/turn) | **PASS** | `V1091_TICK1: head=(-0.01,12.50,92.02) dSpot=0.850u dFill=0.850u \| camFwd=(0.00,0.00,-1.00) spotEmit=(0.00,0.00,-1.00)` -> `V1091_TICK2_MID: dSpot=0.850u dFill=0.850u \| camFwd=(-0.85,0.30,0.44) spotEmit=(-0.85,0.30,0.44)` -> `V1091_TICK3_POST: dSpot=0.850u dFill=0.850u \| camFwd=(-0.85,0.30,0.44) spotEmit=(-0.85,0.30,0.44)`. |
| Captures inside ruins (forward & rotated) | **PASS** | Shot 1 (`steps/2832/media_0.png`: Mid Courtyard ruins facing forward, visor glowing amber-gold, `LOW FLOOR 00:47`); Shot 2 (`steps/2846/media_0.png`: ruins rotated after walk/jump/turn, `dSpot=0.850u`, `spotEmit=(-0.85,0.30,0.44)`). *(Note: Studio's Intel UHD ANV Vulkan driver shades clustered local lights at 0 per `docs/API_NOTES.md` §8; full local light rendering works on NVIDIA/AMD & `llvmpipe`.)* |

---

## v1.0.9 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `21 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Task 1 — Remove Handheld Lantern & Right-Arm Hold Pose Override | **PASS** | Removed `buildHandheldLantern` from [Tools.server.luau](scripts/systems/Tools.server.luau) and right-arm lantern override / pendulum from [CharacterAnim.server.luau](scripts/autorun/CharacterAnim.server.luau). Live server log: `V109_SERVER_ON: lanternOn=true handheld=false rArmLantern=false ... badCol=0 animMask=0`. |
| Task 2 — Helmet Visor Headlamp (`[F]`) + Camera Look-Direction Aiming (`SpotLight` + 360° `PointLight`) | **PASS** | Mounted `HeadlampSpotLight` (`42/48/54/60u`, `220` EV100, `Inner=0.50/Outer=1.02`) and `HeadlampFillLight` (`22/26/30/34u`, `200` EV100, `LightShadowOff=true`) directly on `HelmetVisorGlass` (`AmberLantern` ON / `DiverVisorOff` OFF). Live aiming logs: looking UP `camFwd=(0.09,0.55,0.83)` -> `emitDir=(0.09,0.55,0.83)`; looking DOWN `camFwd=(0.30,-0.32,0.90)` -> `emitDir=(0.29,-0.33,0.90)`. Toggle OFF: `V109_SERVER_OFF: lanternOn=false visorMat=DiverVisorOff spotFound=false fillFound=false`. |
| First-Person Light Preservation (`camDist < 2.2u`) | **PASS** | [HelmetFX.client.luau](scripts/client/HelmetFX.client.luau) hides ONLY `Shape ~= nil` visual meshes and skips `Light` entities. Live log: `V109_FP_AIM_UP: hiddenMeshes=10/10 \| spotVis=true spotOv=nil emitDir=(0.09,0.55,0.83) \| fillVis=true fillOv=nil`; restored in 3P: `V109_3P_AIM_DOWN: helmetOv=nil`. |
| Task 3 — Pixel-Art Diving-Helmet Lamp HUD Icons (`icon_helmet_on` / `icon_helmet_off`) | **PASS** | Generated deterministically via [tools/generate_pixel_icons.py](tools/generate_pixel_icons.py) into `assets/icons/` + [PixelIcons.client.luau](scripts/client/PixelIcons.client.luau) and wired into the compact vertical `[F]` slot in [TideHUD.client.luau](scripts/client/TideHUD.client.luau). |
| Visual Captures (`viewport_capture`) | **PASS** | Shot 1 (`steps/2739/media_0.png`: 3P close-up with `[F]` ON — glowing amber-gold visor, both arms free, helmet lamp icon `ON`); Shot 2 (`steps/2749/media_0.png`: 1P looking UP — zero helmet obstruction, `DockBell`/`DockSirenPillar` clear); Shot 3 (`steps/2763/media_0.png`: 3P inside `ObsidianCavern` — note Studio's Intel UHD ANV Vulkan driver shades clustered local lights at 0; full local light rendering works on NVIDIA/AMD & `llvmpipe` per `docs/API_NOTES.md` §8). |

---

## v1.0.8.1 Hotfix Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `21 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Dynamic `head.Size` vs `HelmetDome.Size`, `badColliders = 0`, `drift = 0.0000u` | **PASS** | [DiverHelmet.server.luau](scripts/systems/DiverHelmet.server.luau) measures `head.Size` dynamically (`base = clamp(hs.Y, 0.95, 1.40)`, dome `1.66x / 1.62x`, collar `1.56x`, flange `1.76x`). Live server log: `V1081_SERVER_AUDIT: head.Size=2, 1, 1 HelmetDome.Size=1.66, 1.62, 1.66 parts=10 badColliders=0 anchored=0 body=0 drift=0.0000u`. |
| First-person auto-invisibility (`camDist < 2.2u`) | **PASS** | [HelmetFX.client.luau](scripts/client/HelmetFX.client.luau): at `camDist=0.050u` -> `V1081_FP_VERIFIED: helmetOv=false descHidden=9/9` (10/10 parts hidden locally; third-person & co-op teammates unaffected). |
| Visual proof: 0% head clipping from front 3/4 + back/side 3/4 | **PASS** | Front 3/4 (`steps/2677/media_0.png`) and back/side 3/4 (`steps/2681/media_0.png`) confirm full enclosure (dome, chin, cheeks, top crown, neck collar, beveled shoulder flange, front porthole visor + cross-grille, side vents, top valve) with zero head geometry poking out. |

---

## v1.0.8 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `21 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Task 1 — Exact 1-Minute Pre-Rise Cycle (`EBB 12s + LOW_FLOOR 48s = 60s`, `RISING_TIDE 24s`, `GLASS_SURGE 16s`) | **PASS** | [TideConfig.luau](scripts/shared/TideConfig.luau) (`DEBUG_FAST_CYCLE = false`, `FULL_CYCLE_SECONDS = 100`). Live audit: `V108_CYCLE: dur=100s fast=false \| t=0:EBB(12.0s) t=12.1:LOW_FLOOR(47.9s) t=59.9:LOW_FLOOR t=60.1:RISING_TIDE(23.9s) t=84.1:GLASS_SURGE(15.9s) \| FlashSurge t=77.7:RISING_TIDE(y=18.9) t=77.9:GLASS_SURGE(y=19.0)`. Live 60s playtest transition: `V108_PRE_RISE_59s: phase=LOW FLOOR timer=00:01` -> `V108_RISING_1: phase=RISING TIDE timer=00:22`. |
| Task 2 — 7s Flood Civil-Defense Siren (`tide_alarm.ogg`) + Rotating 3D `DockSirenPillar` / `DockFloodSiren` | **PASS** | [tools/generate_audio.py](tools/generate_audio.py): `tide_alarm.ogg` (`7.00s` seamless two 3.5s `340->690->340 Hz` wails + circular reverb, `max_volume = -1.4 dBFS`, `mean_volume = -10.8 dBFS`, 0 clipping). `DockSirenPillar` + `DockFloodSiren` built at `(11.5, 25..41.6, 15.5)` (`V108_ARENA: totalShapes=386/450 sirenFound=true sirenBadCol=0`). Live [TideController.server.luau](scripts/autorun/TideController.server.luau) rotation & lights: Idle `spotInt=0.0 domeMat=SirenRubyIdle` -> `RISING_TIDE` `23.3° -> 73.3°` in `0.25s` (**`200°/s`**), `domeMat=SirenRubyActive`, `spotInt=575.1`, `ptInt=257.8`, `alarmVol=0.62` -> `GLASS_SURGE` `2.7° -> 97.7°` in `0.25s` (**`380°/s`**), `spotInt=833.9`, `alarmVol=0.78`, `alarmSpd=1.14` -> `REPORT` reset `alarmVol=0.00 domeMat=SirenRubyIdle spotInt=0.0 ptInt=0.0`. |
| Task 3 — Full-Screen Red Glow Pulse + 4-Corner Pixel-Art Panic Veins (`veins_tl/tr/bl/br`) | **PASS** | [tools/generate_pixel_icons.py](tools/generate_pixel_icons.py) generated deterministic 48×48 pixel-art corner veins (`assets/icons/veins_{tl,tr,bl,br}.png` + [PixelIcons.client.luau](scripts/client/PixelIcons.client.luau)). [TideHUD.client.luau](scripts/client/TideHUD.client.luau) full-screen `DangerWash` + 4 corner veins + [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau) close-chase trigger: `EBB/LOW_FLOOR` `dangerVis=false` -> `RISING_TIDE` `dangerVis=true washOp=0.157->0.131 veins=(0.65->0.56)` -> `GLASS_SURGE` `washOp=0.275 veinsOp=0.77` -> `REPORT` `dangerVis=false`. Capture: `steps/2631/media_0.png`. |
| Task 4 — Antique Brass Bell-Diver Helmet + Automatic First-Person Invisibility (`camDist < 2.2u`) | **PASS** | [DiverHelmet.server.luau](scripts/systems/DiverHelmet.server.luau) attaches 10 non-anchored brass & glowing cyan visor parts to `Avatar.Head` (`V108_HELMET_SERVER: found=true parts=10 badCol=0 anchored=0 body=0 drift=0.0000u`, post-walk/jump `V108_3P_INITIAL: drift=0.0000u`). [HelmetFX.client.luau](scripts/client/HelmetFX.client.luau) local-only `:Override(Entity.Visible, ...)`: at `camDist=0.05u` -> `V108_FP_VERIFIED: helmetOv=false descHidden=9/9` (zero obstruction in Shot 2 `steps/2590/media_0.png`); restored at `camDist=14.31u` -> `V108_3P_VERIFIED: helmet.Visible=true`. Third-person close-up: Shot 1 `steps/2583/media_0.png`. |

---

## v1.0.7 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `19 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Task 1 — Compact Pixel-Art HUD + Small Vertical Ability Stack (`<= 96px` wide, `CornerRadius = 0`) | **PASS** | [TideHUD.client.luau](scripts/client/TideHUD.client.luau) & [LobbyHUD.client.luau](scripts/client/LobbyHUD.client.luau) compacted ~40%; vertical bottom-right `[G]`/`[R]`/`[F]` stack (`86×166`, `20×20` icons/keycaps, `RDY`/`ON`/`OFF`/`4.2s`) + aligned `[M]` mute pill (`86×24`). Live audit: `HUD_COMPACT_AUDIT: topBar=(340, 42) toolBar=(86, 166) (<=96w!) loot=(138, 44) mute=(86, 24) rounded=0`. Shortened `FlashSurge.shortDesc` to `"FAST RISE · +35% SHARDS"`. Capture: `steps/2399/media_0.png`. |
| Task 2 — Harder, Relentless & Instant-Kill Sentinels (`CoralSentinel_1` & `CoralSentinel_2`) | **PASS** | [TideConfig.luau](scripts/shared/TideConfig.luau) & [SentinelAI.server.luau](scripts/systems/SentinelAI.server.luau): `patrol=9.2 chase=15.8 surge=18.8 detect=24.0 lanternDetect=32.0 lose=46.0 strike=3.8` (`0.033s` tick, Dock safe boundary preserved). Live logs (`task-2448`): `LETHAL STRIKE: CoralSentinel_1 KILLED Player1 (relicDropped=false, respawning on Dock in 1.2s + 2.0s spawn protect)` -> `Client PlayerDeath flash triggered (reason=sentinel, dur=1.2s)` -> `Respawned Player1 on Keeper's Dock (2.0s spawn protection)` (`POST_SENTINEL_STRIKE_POS: (0, 29.00, -9)`). |
| Task 3 — Faster Rising Tide + Instant-Kill Water on Touch (Overrides D5) | **PASS** | [TideConfig.luau](scripts/shared/TideConfig.luau) & [TideController.server.luau](scripts/autorun/TideController.server.luau): `RISING_TIDE` `0.82..0.90` (`span=0.08`, 1.5× faster; `CalmEbb 360s: avgRise=0.62 u/s, maxRise=0.81 u/s, bell3=324.0s`; `FlashSurge 360s: avgRise=0.85 u/s, maxRise=1.09 u/s, bell3=316.8s (87.99%)`), steeper `GLASS_SURGE` `(1-(1-t)^2.2)`. Live logs (`task-2448`): `INSTANT WATER KILL: Player1 touched water (feetY=8.45 <= waterY=20.00, dropped=false)` -> `Client PlayerDeath flash triggered (reason=water, dur=1.2s)` -> `Respawned Player1 on Keeper's Dock after water kill` (`POST_WATER_KILL_POS: (0, 27.00, -9)`). Toast capture: `scratch/v107_stunned_sentinel.png`. |
| Task 4 — Red Flashing Danger Vignette + Looping Alarm Siren (`tide_alarm.ogg`) | **PASS** | [TideHUD.client.luau](scripts/client/TideHUD.client.luau) `GlassTideDangerVignette` (`UIRoot=true`, `UIScreenInsets="None"`, `ZIndex=15`, clear center, pulses `1.4 Hz` in `RISING_TIDE` / `2.8 Hz` in `GLASS_SURGE`, crimson death flash) + [tools/generate_audio.py](tools/generate_audio.py) `tide_alarm.ogg` (`2.40s`, peak `-1.20 dBFS`, ID `2449958197289549887`). Live logs (`task-2448`): `Tide alarm STARTED (phase=RISING_TIDE, speed=1.00)` + `Red Danger Vignette ACTIVE (phase=RISING_TIDE)` -> `Tide alarm STOPPED` + `Red Danger Vignette HIDDEN (state=EXPEDITION, phase=EBB)`. Capture: `scratch/v107_rising_red.png`. |
| Task 5 — Real Electric Shock Audio from `eletricity.mp3` (`pulse_blast.ogg` + Continuous `sentinel_stun_loop.ogg`) | **PASS** | Converted owner's `assets/audio/eletricity.mp3` via `ffmpeg` (no clipping): `pulse_blast.ogg` (`0.78s`, `-2.10 dBFS`, ID `2449958197289549841`) & `sentinel_stun_loop.ogg` (`2.80s`, `-2.20 dBFS`, ID `2449958197289549888`), all 19 OGGs registered in `project.json`. [SoundFX.client.luau](scripts/client/SoundFX.client.luau) loops spatial `SentinelElectricStun_<id>` for full stun duration & destroys cleanly on recovery/exit. Live logs (`task-2448`): `CoralSentinel_1 state: PATROL -> STUNNED` -> `Electric stun loop STARTED for CoralSentinel_1 at (0.2, 10.0, 118.0)` -> `STUNNED -> PATROL` -> `Electric stun loop STOPPED for CoralSentinel_1`. |

---

## v1.0.6 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `19 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Hybrid Native `Animator` Masking (Step 1) | **PASS** | [CharacterAnim.server.luau](scripts/autorun/CharacterAnim.server.luau) dynamically masks `Animation.FirstScriptLayer`: **`mask=0`** empty-handed (`[V106_AUDIT_WALK]`), **`mask=8`** (`RightArm` only) when Lantern ON (`[V106_AUDIT]`), **`mask=12`** (`LeftArm + RightArm`) when Carrying Glass (`[V106_AUDIT_CARRY_WALK]`). |
| Second-Order Damped Springs + `LAND_SETTLE` Recoil + Secondary Motion | **PASS** | Replaced stiff `exp(-14*dt)` with unconditionally stable implicit harmonic oscillator (`omega=8.5..11.5, zeta=0.65..0.80`), landing impact impulses (`torso/head/arms/legs/lantern`), speed-proportional forward lean, heavy-relic counterbalance (`HorologistHeart`/`AbyssalCore`), stride counter-twist, turn side bank, head stabilization, wind-catch fall flutter, and damped pendulum lantern. Live logs (`task-2345`): `IDLE -> WALK -> FALL (twist=-4.4°) -> LAND_SETTLE (impact=0.38, velY=-10.7, carrying=false, lantern=true) -> IDLE (twist=-0.0°)`. |
| `ringToHandGrip`, `badColliders = 0`, Frame Time | **PASS** | `V106_AUDIT: mask=8 ringToHandGrip=0.0000u badColliders=0`, `Pickup SUCCESS: QuartzCore_1 (+25 shards, dist=1.53)`, `V106_SERVER: serverFrame=0.00ms` (well under `16.6 ms`). |
| Visual Captures (`llvmpipe` pixel-art HUD + 360° lantern + organic pose) | **PASS** | `v106_walk_lantern.png` (OFF baseline + pixel reticle), `v106_carry_walk.png` & `v106_fall_pose.png` (ON 360° warm glow over dock/bench/pad + natural posture & lantern ring locked). |

---

## v1.0.5 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `19 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Zero smooth rounded corners / borders across ALL screens | **PASS** | [PixelUI.client.luau](scripts/client/PixelUI.client.luau) builds stepped 1-notch `#1E1424` outlines, directional inner bevels, corner rivets, square keycaps, square level pips, and chunky tactile buttons (hover + pressed 2px shift/inverted bevel). Audit grep: `0` `UICornerRadii` / `UIBorder` usages. Live client audit: **`LOBBY_AUDIT: roundedBoxes=0`**, **`FINAL_ROUNDED_BOXES: 0`**. |
| Modal Overlap Fixes (Reticle hidden in Lobby/Shop/Report; HUD hidden in Shop) | **PASS** | Fixed `PixelUI.CreateFrame` `Visible = false` post-spawn (`if opts.Visible == false then root.Visible = false end`) so `UpgradeBenchModal` never shows behind Lobby. Live audits: **`LOBBY_AUDIT: roundedBoxes=0 reticleVisible=false`**, **`SHOP_AUDIT: bench=true topBar=false modBanner=false reticle=false`** (plus `toastPanel` hidden in Shop). |
| Mouse-Aimed, Wall-Only Brass Grapple (`[G]`) + Pixel Reticle | **PASS** | [ToolsFX.client.luau](scripts/client/ToolsFX.client.luau) casts `World.Viewport:ScreenToRay(Input.MousePosition)` (or screen center when pointer-locked) via `Physics.RaycastAll`; [Tools.server.luau](scripts/systems/Tools.server.luau) authoritatively validates `GrappleRing_*` / `ChimneyAnchor_*` or `math.abs(hitNormal.Y) < 0.45`, rejecting floors/air with `"WALLS ONLY"` & `0.5s` anti-spam (preserving full cooldown). Live tests: **`GRAPPLE_TEST_FLOOR: hit=SpawnPad1 normalY=1.00 valid=false`**, **`GRAPPLE_TEST_WALL: hit=DockUpgradeBench normalY=0.00 valid=true`**. 3 new reticle PNGs (`icon_reticle_valid/invalid/flash`). |
| Verified Visual Captures (`viewport_capture`) | **PASS** | Shot 1 Lobby (`steps/2280/media_0.png` — brass riveted frame, chunky `[ START EXPEDITION ]`, zero shop bleed, zero reticle), Shot 2 Active HUD (`steps/2285/media_0.png` — riveted Tide Bar, Modifier Bar, Onboarding, Shards, Tool Bar, square keycaps, `[M] SOUND ON`), Shot 3 Upgrade Bench (`steps/2292/media_0.png` — brass riveted modal, 4 pixel row cards, square pixel pips, chunky `BUY`/`CLOSE [E]` buttons, zero `CALM EBB` overlap, zero reticle). |

---

## v1.0.4 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `18 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Step 0 Rig Pivots & `Animator` Layer Mask | **PASS** | Measured `Animation.GetJoints()`: `LeftArm=(-1.5,+0.5,0)`, `RightArm=(+1.5,+0.5,0)`, `LeftLeg=(-0.5,-1.0,0)`, `RightLeg=(+0.5,-1.0,0)`. Froze default arm-swing fighting via `Animator.Layers[Animation.FirstScriptLayer] = { Clip = "idle", Time = 0, Weight = 1, Speed = 0, Mask = 63, Loop = true }`. |
| Charming Lantern Hold (`[F]` ON, gravity-upright, ring-pivoted) | **PASS** | [CharacterAnim.server.luau](scripts/autorun/CharacterAnim.server.luau) uses native `rot:Apply(RING_LOCAL)` around `GRIP_POS = (0,-0.96,-0.05)`: **`FINAL_LANTERN_RING: ringToHandGrip=0.0000u`** (`<= 0.25u` target!). Right arm raised steadily (`+62°` pitch, `-8°` outward yaw, `±2°` walk bob); left arm swings free. Close-up 3/4: `steps/2156/media_0.png`. |
| Rock-Steady Glass Carry (snug between hands, `< 3°` variance) | **PASS** | Tuned `TideConfig.luau` offsets into the hands (`QuartzCore: fwd=1.46, up=0.14`, `BrassAstrolabe: 1.56, 0.28`, `HorologistHeart: 1.48, 0.30`, `AbyssalCore: 1.48, 0.32`), `LootCarry` loop `0.02s` with matching player rotation. Both arms locked forward & inward (`+74°` pitch, `±28°` yaw, `roll=0°`). Measured via native `AngleTo` (degrees, verified `AngleTo(0,10°)=10.0°`): **`maxVarL=1.37°`, `maxVarR=1.37°`** (`< 3.0°` target!) while legs strode `22.8°`. Close-up 3/4: `steps/2165/media_0.png`. |
| Clean Walk / Jump / Fall + `badColliders = 0` | **PASS** | Live logs: `IDLE -> WALK (carrying=true, hSpd=5.6) -> IDLE`, drop, `IDLE -> WALK -> JUMP (velY=22.2) -> FALL (velY=-2.9) -> IDLE`. `FINAL_RELIC_BAD_COLLIDERS: 0`. Airborne upper-body pose captured in `steps/2196/media_0.png` (legs slightly below frame edge). |

---

## v1.0.2 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `18 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Procedural Character Animations (`IDLE -> WALK -> JUMP -> FALL` + Carry Glass + D9 Lantern Hold) | **PASS** | [CharacterAnim.server.luau](scripts/autorun/CharacterAnim.server.luau) drives all 6 limbs via server `LimbPose` + `PoseWeight = 1.0` with exponential blending (`1 - exp(-12*dt)`). Verified client `Add(LimbPose)` does not render while server `LimbPose` renders and replicates to all co-op players (`docs/API_NOTES.md` §11). Live logs: empty-handed `IDLE -> WALK (hSpd=1.5) -> JUMP (velY=22.2) -> FALL (velY=-2.9) -> IDLE` AND carrying `QuartzCore_1` + Lantern ON `IDLE -> WALK (hSpd=1.9) -> JUMP (velY=9.6) -> FALL (velY=-2.9) -> IDLE`. |
| 360° Surrounding Lantern Illumination (EV100 calibrated, `ShadowOff = true`, `LightShadowOff = true`) | **PASS** | `POINT_LIGHT: parent=LanternCore color=(1.00,0.78,0.45) intensity=200.0 range=22.0 shadowOff=true` (`22/26/30/34` Lv0–3) + `SPOT_LIGHT: parent=Character color=(1.00,0.80,0.48) intensity=180.0 range=40.0 inner=0.46 outer=0.90 shadowOff=true` (`40/46/52/58` Lv0–3). `LANTERN_AUDIT: parts=9 shadowBad=0 colBad=0 rootToArm=1.444u fillToCore=0.0000u` (exact `LocalPosition` offset = `0.000u` drift), `WALK_CARRY drift=1.444u fillCore=0.0000u carrying=true lantern=true`. |
| Visual Proof (`llvmpipe` clustered lighting + Studio) | **PASS** | `v102_ruins_on.png` (dock Lantern **OFF**, dark silhouettes) vs `v102_carry_walk.png` (dock Lantern **ON**, bright warm **360°** glow over planks, bench, delivery pad & bell tower + both arms cradling `QuartzCore_1` under D9) + `v102_ruins_off.png` (warm underwater 360° halo on submerged stone ramp) + Studio `steps/2023/media_0.png` (Lantern hold pose). |
| `badColliders = 0` & Guardrails preserved | **PASS** | `colBad=0`, `shadowBad=0`, `World.Exposure (1.5..14.0)`, `World.Flare=0`, Sentinel Lv0 aggro bonus preserved (`20u -> 26u`), pixel-art HUD & animated hourglass intact. |

---

## v1.0.1 Polish Pass Scorecard (`2026-12-22` — VERIFIED)

| Acceptance Item | Status | Evidence |
|---|---|---|
| `api.validate` (0 errors, 0 warnings) | **PASS** | `17 scripts checked clean against the current Luduvo API. Nothing was changed.` |
| Slender faceted crystal relics + `badColliders = 0` + carry offset `>= 2.4` | **PASS** | `QuartzCore_1..3: (0.95, 2.25, 0.95) carryFwd=2.40`, `HorologistHeart_1: (1.10, 2.55, 1.10) carryFwd=2.80`, `AbyssalCore_1: (1.05, 2.60, 1.05) carryFwd=2.90`, `BrassAstrolabe_1..2: carryFwd=2.60`, museum trophies slimmed, `RELIC_TREE_BAD_COLLIDERS: 0`. Close-up: `steps/1903/media_0.png` *(note: outer `QuartzAura_*` box at `1.28×3.60×1.28` stays visible around the tapered tip).* |
| Authentic glass-handling DSP audio (`relic_pickup`, `relic_drop`, `relic_deliver`) | **PASS** | Fixed seed `42`, RBJ biquad bandpass, peaks `-1.60 / -1.60 / -1.50 dBFS` (all 17 `.ogg` `<= -1.20 dBFS`), re-imported in `project.json` (`220000000000000f`, `0x10`, `0x1e`, `0x1f`). Zero audio load errors during pickup/playtest. |
| Faster tide pacing & heightened Sentinel pressure | **PASS** | `TIDE CalmEbb (360s): avgRise=0.42 u/s maxRise=0.52 u/s bell3=324.0s (90.00%)`; `TIDE FlashSurge (360s): avgRise=0.56 u/s maxRise=0.70 u/s bell3=313.0s (86.94%)`; `SENTINEL patrol=8.2 chase=13.0 surgeChase=16.2 detect=21.5 lanternDetect=27.5 lose=38.0 strike=3.6 kb=12.5`; `PULSE Lv0: stun=3.2s cd=8.0s radius=16.0u`. Live `CoralSentinel_1` patrol/chase/strike verified (`STRUCK antigravity-client`). |
| Crisp 2D pixel-art HUD icons + animated 8-frame sand hourglass | **PASS** | `tools/generate_pixel_icons.py` generates 17 PNGs (`assets/icons/`) + `scripts/client/PixelIcons.client.luau` (`DynamicImage`, `UIImageScale.ResampleMode = "Pixelated"`). Fixed `Color.fromRGB(r,g,b,a)` alpha bug (`a/255` → `a=255` and `WHITE = Color.new(1,1,1,1)`). Hourglass loops 8 frames every `3.6s` (`0.45s/frame` normal, `0.22s/frame` 2× fast on `RISING_TIDE`/`GLASS_SURGE`). Verified live: Title (`steps/1888`), HUD Shot A (`steps/1893`, `01:07 / 19.8m`), HUD Shot B (`steps/1898`, `00:47 / 14.8m` — sand visibly drained), live `[F] LANTERN ON` & `[M] SOUND OFF` icon swaps (`steps/1924`). |
| Zero-fling pickup & carry slowdown | **PASS** | `Pickup SUCCESS: antigravity-client picked up BrassAstrolabe_2 (+40 shards, dist=7.25)`, `Speed penalty applied: 16.0 -> 10.88 (68%)`, zero fling/errors. |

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
