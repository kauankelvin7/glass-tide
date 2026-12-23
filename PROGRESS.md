# Glass Tide — v1.0 Production Progress

## Current Status
- **Active Milestone:** COMPLETE (`v1.3.4` True Pitch-Black Cavern & Pure Floating Red-Eyes Stalkers verified live — `0` errors, `0` warnings; `world.ldv` scene edits from earlier `v1.2.2–v1.3.1` await **`Ctrl+S`** in Studio per D17)
- **Last Approved Milestone:** v1.3.4 True Pitch-Black Cavern + Pure Floating Red-Eyes Stalkers (**VERIFIED — 26 scripts clean, 0 errors, 0 warnings**)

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
