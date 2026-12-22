# Luduvo Visual, Lighting & Slang 2026 Shader Skill

Permanent visual reference for **Glass Tide** on **Luduvo**. Always follow these rules when configuring lighting, fog, exposure, water, or custom shaders.

---

## 1. Lighting & Exposure Calibration (Preventing Whiteout)

### `World.Exposure` (EV100 Scale!)
- Luduvo uses **photographic EV100 auto-exposure** (`MinEV` default `0`, `MaxEV` default `16`, range `-6..20`).
- **Higher EV = darker / stops down bright sunlight.** **Lower EV = brighter / boosts dark scenes.**
- **NEVER clamp `MaxEV` to a low number (e.g. `1.8`)** — doing so prevents auto-exposure from stopping down daylight/twilight sunlight and blows the entire 3D viewport into solid `#FFFFFF` whiteout!
- **Safe twilight bounds:** `World.Exposure = { MinEV = 1.5, MaxEV = 14.0 }` (keeps dark obsidian vaults dark and readable without washing out highlights).

### `World.Fog`
- Fog in Luduvo is lit by the sun and sky. High `Exponential` / `ExponentialSquared` density + bright sky/fog color causes whiteout.
- **M1 Verified Rule (Glass Tide):** Use `Mode = "Linear"` with dark coastal tint `Color.new(0.04, 0.08, 0.12)` and per-phase `PHASE_FOG`:
  - `EBB`: `Start = 24, End = 110`
  - `LOW_FLOOR` (baseline): `Start = 18, End = 95`
  - `RISING_TIDE`: `Start = 15, End = 80`
  - `GLASS_SURGE`: `Start = 12, End = 65`

### `World.Sun`, `World.Ambient` & `World.Flare`
- **`World.Sun`:** M1 overcast twilight — `Azimuth = 218`, `Elevation = 12`, muted slate-amber `Tint = Color.new(0.84, 0.75, 0.66)`, `Intensity = 0.50`.
- **`World.Ambient`:** `Source = "Color"`, `Tint = Color.new(0.08, 0.14, 0.20)`, `Intensity = 0.40`, `Contribution = 0.45`. Never use bright white ambient.
- **`World.Flare`:** Disabled (`Intensity = 0.0`).
- **Local `PointLight`s & `SpotLight`s (EV100-calibrated):**
  - **CRITICAL AXIS RULE:** Luduvo `SpotLight` (`Light` + `SpotCone`) emits along **local `-Y`** (straight down at `Rotation.Identity`). To aim forward along `-Z` tilted `6°` down, set `LocalRotation = Rotation.fromEuler(Vector3.new(84, 0, 0))`. `SpotCone.InnerAngle` / `OuterAngle` are in **radians** (`<= 1.57`).
  - **M1 Calibrated Intensities (with `Exposure MinEV = 1.5, MaxEV = 14.0`):**
    - Handheld Lantern `SpotLight`: `Intensity = 140.0` (warm amber `Color.new(1.0, 0.74, 0.36)`, ranges `38 / 44 / 50 / 56` by upgrade level).
    - Handheld Lantern `PointLight` fill: `Intensity = 36.0` (warm amber `Color.new(1.0, 0.70, 0.34)`, range `16–22`).
    - Keeper's Dock lanterns (`DockLanternLight_*`): `Intensity = 14.0`, `Range = 34`, `LightColor = Color.new(1.0, 0.72, 0.34)`.
    - Shader `glowStrength`: `0.8–1.2` to avoid nuclear bloom.
  - **Hardware note (Intel TGL GT2 Linux ANV):** On Mesa Intel ANV Vulkan (`intel_icd.json`), clustered forward local lights do not shade in Studio's viewport; verify local light calibration via `VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.json luduvo-run --offscreen`.

---

## 2. Luduvo Slang 2026 Shader Reference

Place `.slang` files inside `shaders/<name>.slang` and reference them via `Shader = "<name>"` in `Materials.DefineMaterial(...)` (which is **server-only** and replicates automatically to clients).

### Mandatory Structure
```slang
#language slang 2026
import luduvo;

struct MyMaterial : IMaterial, IOutline
{
    [Color] [Group("Cel")] float3 shadeColor = float3(0.38, 0.44, 0.56);
    [Group("Outline")] [Range(0, 12)] float inkWeight = 2.5;

    Surface surface(SurfaceInput i)
    {
        Surface s = Surface(i);
        // ... modify s.baseColor, s.roughness, s.metallic, s.emission, s.alpha, s.lit ...
        return s;
    }

    Outline outline(OutlineInput i)
    {
        Outline o = Outline(i);
        o.color = float3(0.03, 0.04, 0.06);
        o.width = inkWeight;
        return o;
    }
};

export struct Material : IMaterial = MyMaterial;
```

### Strict Engine Constraints
- **Forbidden scalar types:** NEVER use `half`, `int16_t`, `uint16_t`, or `double` (rejected by Vulkan capability checks). Use `float`, `int`, `uint`.
- **Export line:** Always end with `export struct Material : IMaterial = <StructName>;` (names `IMaterial` alone even when conforming to `IOutline`).
- **`IOutline` is OPAQUE-ONLY:** Real 3D pixel-width outlines draw ONLY on `Pipeline = "Opaque"` materials applied to parts with `Transparency = 0`.
- **Transparent / Energy Shaders:** Use `Pipeline = "Transparent"`, `Shader = "<name>"`, `Blend = "Alpha" | "Additive"`, `Faces = "Both"`. Note: `Blend` is ONLY valid when `Shader` is set.
- **Useful `SurfaceInput` fields:** `position`, `normal`, `toCamera`, `uv`, `objectPosition`, `objectNormal`, `objectSize`, `color`, `baseColor`, `sun.direction`, `sun.color`, `sun.visibility`, `time`, `frontFacing`, `pixelDepth`, `sceneDepth`.
- **Always include a `Surface` fallback table** in `Materials.DefineMaterial` for devices without custom shader support.

---

## 3. Optical Water (`Pipeline = "Water"`)
- Define via `Materials.DefineMaterial({ Name = "...", Pipeline = "Water", Model = "UV", Water = { Absorption = Vector3.new(...), DepthScale = ..., Refraction = ..., FoamScale = ..., FoamDepth = ..., FlowSpeed = ..., FlowScale = ..., WaveAmplitude = ..., WaveScale = ..., WaveSpeed = ... } })`.
- Setting `WaveAmplitude > 0` displaces the top face of box water parts and casts caustics.
