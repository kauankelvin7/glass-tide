# Glass Tide — Luduvo API Notes (M0 Audit)

Verified against `luduvo.d.luau`, `luduvo.client.d.luau`, Luduvo engine shaders (`/home/calvo/.local/share/Luduvo/Client/content/versions/19/shaders/src/ldv/`), MCP schemas, and live Studio playtest on `2026-12-21`.

---

## 1. Following the Character's Right Arm (`Weld`, `Attachment`, `Animator`, Parenting)

- **Rig hierarchy (verified live on `player.Avatar`):** `player.Avatar` (`Character`) has direct child parts `Torso`, `Head`, `Left Arm`, `Right Arm`, `Left Leg`, `Right Leg`.
- **Parenting with `LocalPosition`:**
  - `Entity.Parent` (`luduvo.d.luau:3089`) and `Entity.LocalPosition` / `LocalRotation` (`luduvo.d.luau:3092–3093`).
  - **CRITICAL TRAP (reproduced in §9 below):** Setting `Anchored = true` on a child part parented to a moving `Character` / `Right Arm` breaks dynamic physics inheritance! The child freezes in world space during gravity/walk physics (`d(lantern, arm) = 3.99` on server after fall, `10.47` on client stuck at spawn Z, triggering `NETDIAG: idle drift 10.77 >= 3.0`).
  - **Working parent-child pattern:** Non-anchored child entities without `Body` or `Anchored` (and with `Component.Collider` removed so `badColliders = 0`) inherit their parent's world transform natively (verified live: `LanternSpotLight` parented to `av` kept `d(spot, av) = 1.25` on both server and client across `MoveTo` + gravity fall; `M0_ProbeNoAnchor` spawned with `Shape = "Box"` and no `Anchored` created `[Position, Rotation, Name, Size, Color, SurfaceMaterial, Shape, Collider]` with no `Body` and followed `Right Arm`).
- **`Weld` (`luduvo.d.luau:1238–1248`):**
  - `Weld = { Target: Entity?, BreakForce: number, BreakTorque: number, read Joined: boolean }` — joins rigid bodies, not needed for non-colliding cosmetic props (and adding a `Body` to a hand prop risks physics coupling).
- **`Attachment` (`luduvo.d.luau:2850–2857`):**
  - `Attachment = { Slot: AccessorySlot, IsRoot: boolean }` where `AccessorySlot = "Hat" | "Hair" | "Face" | "Back" | "LeftShoulder" | "RightShoulder" | "Waist" | "Front" | "Neck"` (`luduvo.client.d.luau:55`). Note there is **no `"RightHand"` slot** in `AccessorySlot`.
- **`Animator` (`luduvo.d.luau:2781–2791`, `Animation` at `4136–4140`):**
  - `Animator:Play(clip: string, fade: number?, speed: number?)` / `:Stop(fade?)` / `Layers: AnimLayers`.
  - `Animation.GetJoints()` and `Animation.Part` (`Head, Torso, LeftArm, RightArm, LeftLeg, RightLeg`) exist, but no built-in `"HoldLantern"` clip name is declared in `luduvo.d.luau`; custom clips require an animation asset.

---

## 2. Per-Frame Client & Server Signals

- **`RenderStepped` and `Heartbeat` DO NOT EXIST** in Luduvo (`grep` across `luduvo.client.d.luau` and `luduvo.d.luau` returns 0 matches).
- **Official per-frame hook:** Declare a global **`function Update(dt: number)`** before any top-level yield (`task.wait` / `WaitFor`). Confirmed via `api_docs`: called every frame after physics steps in both server and client scripts (`scripts/autorun/*.luau` included).
- **Pre-physics hook:** Global **`function PhysicsUpdate(dt: number)`** before first top-level yield.
- **ECS Systems:** `Query:System(name: string, fn: (q, dt: number) -> (), phase: SystemPhase?, after: string?)` (`luduvo.client.d.luau:30, 3558–3658`), where `SystemPhase = "PreUpdate" | "Update" | "PrePhysics" | "Physics" | "PostPhysics"`.

---

## 3. Direction Vectors

- `Entity:ToGlobalDirection(dir: Vector3): Vector3` (`luduvo.d.luau:3675`, `luduvo.client.d.luau:3521`) transforms local directions (`Vector3.new(0, 0, -1)` forward, `Vector3.new(1, 0, 0)` right) into world space.
- `Entity:ToGlobal(localPoint)` / `:ToLocal(worldPoint)` / `:ToLocalDirection(dir)` (`luduvo.d.luau:3673–3676`).
- `Rotation.lookAt(forward: Vector3, up: Vector3?): Rotation` (`luduvo.d.luau:4273`).

---

## 4. Does a Ceiling Block `World.Ambient`? (Decides D11)

- **NO — `World.Ambient` is global.**
- Verified in engine shader `ldv/world.slang:973–976`:
  ```slang
  float3 skyIrradiance = max(
      w.lightingEnv.shAmbient0.rgb + w.lightingEnv.shAmbientX.rgb * N.x +
      w.lightingEnv.shAmbientY.rgb * N.y + w.lightingEnv.shAmbientZ.rgb * N.z,
      0.0.xxx);
  ```
  There is no indoor sky-occlusion or voxel GI blocking `shAmbient` beneath a ceiling (only local screen-space ambient occlusion `s.occlusion`).
- **Implication (D11):** `ObsidianCavern` darkness MUST use a client-side zone override (`World.Override`).

---

## 5. Do Client Writes to `World.Fog` and `World.Ambient` Stay Local?

- Direct writes (`World.Fog = ...`, `World.Ambient = ...`) are **not allowed on the client** — `World.Ambient: AmbientData` and `World.Fog: FogData` are read-only (`luduvo.client.d.luau:601–636, 6753–6755`).
- **Official local mechanism:** `World.Override(target, value)` / `World.GetOverride(target)` / `World.ClearOverride(target)` (`luduvo.client.d.luau:590–592, 6793–6795`) using `PresentationSingletonField` handles:
  - `Component.Ambient.Intensity` (`luduvo.client.d.luau:4238`), `Component.Ambient.Contribution` (`4237`), `Component.Ambient.Source` (`4236`)
  - `Component.Fog.Start` (`4271`), `Component.Fog.End` (`4272`), `Component.Fog.Density` (`4270`), `Component.Fog.Mode` (`4269`)
- **Live proof against server fog rewrites (D11):**
  - Client called `World.Override(Component.Fog.Start, 6)`, `World.Override(Component.Fog.End, 28)`, `World.Override(Component.Ambient.Intensity, 0.08)`.
  - Stepped `30` ticks while server `TideController.server.luau` actively wrote `World.Fog = { Start = ..., End = ... }` every `0.2s` (replicated fog changed `22.00 -> 18.00` / `128.00 -> 100.01`).
  - Client `World.GetOverride` **remained intact** (`Start=6, End=28, Amb=0.08`) on top of replicated state. `World.ClearOverride(...)` cleanly restores the live server phase fog. **No need to move phase fog off the server.**

---

## 6. Client Camera & Local Visibility (Decides D7 & Title Camera)

- **Client Camera (`luduvo.client.d.luau:571–577, 2652–2672`):**
  - `World.Viewport.Camera = entity` switches the active rendered camera locally (requires `CameraLens` component; note FOV field is `FovY`, NOT `FieldOfView`). Setting `World.Viewport.Camera = nil` restores `World.Viewport.DefaultCamera`.
  - **Verified live:** Spawned client entity with `Position`, `Rotation`, `CameraLens = {}`, assigned `World.Viewport.Camera = cam` (`clientCamSwitch=true`), restored `nil`, destroyed cleanly.
- **Local Visibility (`luduvo.client.d.luau:3533, 3539`):**
  - `entity:Override(Entity.Visible, false)` / `:GetOverride(Entity.Visible)` / `:ClearOverride(Entity.Visible)` hides/shows replicated entities **per client** without touching server state.
  - **Verified live:** `QuartzCore_1:Override(Entity.Visible, false)` returned `localVisOverride=true`. **D7 (per-player Museum unlocks) is natively supported client-side.**

---

## 7. Audio Format & Asset Import (Decides D16)

- **Studio import command (`command_run.json`):** `audio.import <relpath>` explicitly accepts **`.ogg` only** (`"adds an .ogg audio file inside the project folder to the project"`).
- **Import workflow:** Generate `.wav` via `tools/generate_audio.py`, convert to `.ogg` (Vorbis) via `/usr/bin/ffmpeg`, import via `audio.import <relpath>`. Studio registers each file in `project.json` with a 64-bit hex asset ID (e.g., `"220000000000000e"` -> decimal string `"2449958197289549838"`).
- **Playback APIs:**
  - One-shot 2D: `Audio.Play(assetId: string, { Volume?, PlaybackSpeed?, Bus? })` (`luduvo.client.d.luau:3984, 449–454`).
  - One-shot 3D positional: `Audio.PlayAt(assetId: string, pos: Vector3, { Volume?, PlaybackSpeed?, Bus?, RollOffMinDistance?, RollOffMaxDistance?, RollOffScale? })` (`luduvo.client.d.luau:3985, 455–463`).
  - Looping entity: `World.Spawn({ Sound = { SoundId = assetId, Volume = ..., PlaybackSpeed = ..., Looped = true } })` + `ent.Sound:Play()` (`luduvo.client.d.luau:2305–2322`).

---

## 8. `viewport_capture`, 2-Player Playtest & Disk Sync

- **`viewport_capture` (`viewport_capture.json`):** Includes HUD (`ScreenGui`, chat, player list) by default (`gui: true`, pass `gui: false` to omit UI).
- **2-Player Playtest:**
  - Studio MCP `playtest` spawns **1** play client.
  - **2-player automated playtest IS available on this machine** via `/home/calvo/.local/share/Luduvo/bundle/usr/bin/luduvo-run <project-dir> --ticks 1200 --players 2 --offscreen [--capture=...] [--input=...]` (confirmed binary exists on disk and documented in `api_docs`).
- **SpotLight Orientation & Hardware Notes (verified in M1):**
  - `SpotCone` angles (`InnerAngle`, `OuterAngle`) are in **radians** (`<= 1.57`).
  - `SpotLight` (`Light` + `SpotCone`) emits along **local `-Y`** at `Rotation.Identity` (proven via RGB directional probe on `llvmpipe`). To aim forward along local `-Z` tilted `6°` down, use `Rotation.fromEuler(Vector3.new(84, 0, 0))`.
  - **Intel TGL GT2 Linux ANV Vulkan note:** On this workstation's integrated Intel UHD Graphics (`intel_icd.json`), Luduvo's clustered forward local lights (`PointLight` / `SpotLight`) shade `0` in Studio's viewport; running `luduvo-run --offscreen` with `VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.json` renders full clustered local lighting identically to NVIDIA/AMD GPUs.
- **Disk Script Sync & `.studio.lock`:**
  - `.studio.lock` holds PID `2927` (`LuduvoEditor`, user `Calvo`).
  - Per `instructions.md` and `api_docs`: Studio watches `scripts/` on disk, adds new files to `project.json`, sends changes to the server, and every playtest started after a disk write runs the files on disk (`scripts/autorun/*.server.luau` and `*.client.luau` run automatically). `world.ldv` scene edits made via `command_run` remain in memory (`unsavedChanges: true`) until the owner presses **Ctrl+S** in Studio.

---

## 9. Lantern Bug Reproduction & Root Cause (M0 Step 4)

**Code location:** `scripts/systems/Tools.server.luau:129–181` (`buildHandheldLantern`) and lines `490–502` (tick loop).

**Live reproduction logs (`fork` playtest, `[F]` pressed ON at `t=0.0s`, then `av:MoveTo(0, 33, 1)` + gravity fall to `Y=28.01`):**
- `t=0.0s` (server): `av=(0.00,29.00,-9.00) arm=(1.50,29.00,-8.95) lantern=(1.50,27.96,-9.22) spot=(0.95,29.30,-9.75) | d(l,arm)=1.08 d(spot,av)=1.25 parent=Right Arm anchored=true`
- `t=2.0s` (idle): `arm` shifted `-0.05` to `(1.50,29.00,-9.00)` while `lantern` stayed frozen at `(1.50,27.96,-9.22)`.
- After `MoveTo(0, 33, 1)` + gravity fall to dock:
  - **Server:** `av=(0.00,28.01,1.00) arm=(1.50,28.01,0.99) lantern=(1.50,31.98,0.66) spot=(0.95,28.31,0.25) | d(l,arm)=3.99 d(spot,av)=1.25`
  - **Client:** `av=(0.00,28.00,1.00) arm=(1.50,28.00,1.04) lantern=(1.50,28.00,-9.43) spot=(0.95,28.30,0.25) | d(l,arm)=10.47 d(spot,av)=1.25`
  - Engine warning flooded Output: `NETDIAG: idle drift 10.770329 >= 3.000000`.

**Root Cause:**
1. `buildHandheldLantern` spawns the lantern parts (`HandheldLantern_*`, `LanternCore`, `LanternBottomCap`, `LanternHandle`) with **`Anchored = true`** while parenting them to `Right Arm`.
2. In Luduvo, an `Anchored = true` part does **not** follow dynamic parent physics motion (gravity fall, walking, jumping) and stays stranded in world space on both server (`Y = 31.98`, `3.99u` above hand) and client (`Z = -9.43`, `10.47u` behind hand at spawn!).
3. By contrast, `LanternSpotLight` and `LanternFillLight` (parented to `av` with **no `Anchored`**) stayed locked at `d(spot, av) = 1.25` on both server and client.
4. **M1 Fix Strategy:** Remove `Anchored = true` (and `Collider`) from lantern child parts when parenting to `Right Arm` (and test across walk/run/jump on both server and client), OR drive the lantern root transform every frame in `Update(dt)` from `Right Arm` / `Avatar` (fallback).

---

## 10. Image Assets, `UIImage`, `UIImageScale` & Pixel-Art Rendering (v1.0.1 Step 0 Audit)

- **`UIImage` (`luduvo.client.d.luau:1312–1323`):**
  - `UIImage = { Asset: string, Color: Color, Rotation: number, Opacity: number }`
- **`UIImageScale` (`luduvo.client.d.luau:37–38, 1833–1837`):**
  - `ResampleMode: "Default" | "Pixelated"` — **native nearest-neighbor pixel-art filtering IS supported!**
  - `ScaleType: "Stretch" | "Slice" | "Tile" | "Fit" | "Crop"`
  - `RectOffset: Vector2`, `RectSize: Vector2` (sprite sheet slicing supported).
- **Texture / `.png` Import via MCP:**
  - `command_run.json` exposes `audio.import <relpath>` for `.ogg` files ONLY; **`file.import` / `image.import` / `texture.import` are NOT exposed in MCP `command_run`.**
  - Although `LuduvoEditor` internally contains `file.import <path> [<dest>]`, scripts running on the client have a **zero-import native texture API**:
    - **`DynamicImage.new(size: Vector2)` (`luduvo.client.d.luau:237–250, 4097–4099`)**: creates a client-only runtime RGBA texture exposing `.Asset: string?`, `:SetPixel(pos, color)`, `:FillRect(pos, size, color, opts)`, `:Blit(src, opts)`, `:WritePixels(buf, region?)`.
  - **v1.0.1 Strategy:** `tools/generate_pixel_icons.py` is the single deterministic source of truth (zero AI art). It writes BOTH:
    1. `assets/icons/*.png` (`8×` `NEAREST`-upscaled transparent PNGs, `128×128` / `192×192`, ready for manual `file.import` if desired).
    2. `scripts/client/PixelIcons.client.luau` (exact pixel grids + palette rendered directly into `DynamicImage` textures with `UIImageScale = { ResampleMode = "Pixelated", ScaleType = "Fit" }` — zero CDN dependency, razor-sharp pixels in Studio, `luduvo-run`, and exported builds).
- **`Color.fromRGB(r, g, b, a)` Alpha Scale (v1.0.1 bugfix):**
  - `a` in `Color.fromRGB(r, g, b, a)` is **`0..255`**, NOT `0..1`! Verified via `DynamicImage:ReadPixels()`: `Color.fromRGB(255,0,0,1)` stores alpha byte `1` (`0.004`, effectively invisible), whereas `Color.fromRGB(255,0,0,255)` stores `255` (`1.000`). Use `Color.new(r, g, b, 1)` for normalized `0..1` colors.

---

## 11. Character `LimbPose`, `PoseWeight` & EV100 Light Falloff (v1.0.2 Step 0 Audit)

- **Native Character Rig (`player.Avatar`):**
  - `CharacterAnimation = true`, `Animator = true` (built-in clips: `idle`, `walk`, `jump`, `tread`, `swim`, `sit`, `climb`, `hang`), `FloorInfo.OnGround: boolean`, `CharacterMoveIntent.VelocityY: number`.
  - 6 body-part children: `Head`, `Torso`, `Left Arm`, `Right Arm`, `Left Leg`, `Right Leg`.
- **`LimbPose` & `PoseWeight` (`luduvo.d.luau:1384–1395`):**
  - `Rotation.fromEuler(Vector3.new(pitchDeg, yawDeg, rollDeg))`: **positive pitch swings a limb forward** (`90°` = straight ahead).
  - **Live client vs server proof (`steps/1973`, `steps/1979`, `steps/1987`):**
    - `client:Override(Component.LimbPose, ...)` raises `'LimbPose' is not a presentation target`.
    - `client:Add(Component.LimbPose)` + `client.LimbPose = ...` succeeded silently in Lua but did **NOT** render on screen (`Left Arm` and `Left Leg` remained hanging straight down).
    - **Server** `limb:Add(Component.LimbPose)` + `av:Add(Component.PoseWeight)` (`Weight = 1.0`) **rendered visibly on screen** (`Right Arm` raised forward) and replicates automatically to all 1–4 co-op players!
  - **v1.0.2 Strategy:** `scripts/autorun/CharacterAnim.server.luau` drives all 6 limbs smoothly every tick in `Update(dt)` using exponential blending, combining `IDLE` / `WALK` / `JUMP` / `FALL` with **Glass Carry** and **D9 Lantern+Carry** poses.
- **EV100 Point & Spot Light Falloff (`shaders/src/ldv/world.slang:764–771`):**
  - `attenuation = saturate(1 - dist / range)^2 * min(1 / dist^2, 1)`
  - `pointRadiance = color * intensity * kAuthoredUnitScale * attenuation * localShadow`
  - Under `MinEV = 1.5, MaxEV = 14.0`, the old `PointLight (Intensity = 36, Range = 16)` dropped to `0.39` radiance at `6u` and `0.05` at `10u` (nearly pitch black). Raising `PointLight` to `Intensity = 200` at `Range = 22/26/30/34` centered at `LanternCore` (`ShadowOff = true`, `LightShadowOff = true`) multiplies surrounding brightness by **~7.5×–12×**!

---

## 12. Built-In Shift-Lock System (`v1.4.0.1` Audit)

- **`Settings.ShiftLock` (`luduvo.client.d.luau:4194`):** **read-only** boolean on the client (`read ShiftLock: boolean`). Per `api_docs("ShiftLock")`, the engine itself does not lock the cursor; a control script/input context handles Shift-Lock.
- **Live Core Prefab entities (`ShiftLock`, `nid: "446"`, Prefab `892067228`):**
  - `ShiftLockToggle` (`nid: "2097"`, parent `"446"`): `InputContext.Enabled = "on"`
  - `Toggle` (`nid: "2101"`, parent `"2097"`): `InputAction.Enabled = "on"`
  - `CameraZoom` (`nid: "2096"`, sibling under `"446"`): **keep enabled** so zoom continues working!
- **Official disable strategy:**
  1. In Edit Mode (`world.ldv`): `edit.set InputContext.Enabled=off` on `2097` (`ShiftLockToggle`) and `edit.set InputAction.Enabled=off` on `2101` (`Toggle`).
  2. At client startup ([GlassTideHUD.client.luau](scripts/autorun/GlassTideHUD.client.luau)): find `ShiftLockToggle`, force `InputContext = { Enabled = false }` and descendant `InputAction = { Enabled = false }`, and enforce `Input.RotationType = "MovementRelative"`.
- **Note:** `Input.MouseBehavior = "LockCenter"` for Stage 2's First-Person mouse look + `[Alt]` cursor unlock toggle stays completely separate and unaffected.
