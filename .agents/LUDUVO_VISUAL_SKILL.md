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
- **Safe rule:** Use `Mode = "Linear"` with generous distances (`Start >= 65`, `End >= 240`) and a **dark coastal tint** (e.g. `Color.new(0.06, 0.11, 0.16)`).

### `World.Sun`, `World.Ambient` & `World.Flare`
- **`World.Sun`:** Keep `Intensity` moderate (`0.9–1.25`) with warm low-angle twilight tint (`Color.new(1.0, 0.82, 0.62)`, `Elevation` `14–18`).
- **`World.Ambient`:** Keep `Source = "Color"` with a **low-intensity dark shadow fill** (e.g. `Color.new(0.10, 0.17, 0.24)`, `Intensity = 0.35–0.45`, `Contribution = 0.4–0.5`). Never use bright white ambient.
- **`World.Flare`:** Disable (`Intensity = 0`) or keep barely visible (`<= 0.08`) so lens flare never washes out the viewport.
- **Local `PointLight`s & Emission:** Keep point light `Intensity` around `1.2–2.2` and shader `glowStrength` around `0.8–1.4` to avoid nuclear bloom.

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
