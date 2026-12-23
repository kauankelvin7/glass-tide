#language slang 2026
import luduvo;

// Glass Tide (v1.2.2) — Pure Pitch-Black Void Shader for ShadowStalker_1..3.
// Zero specular, zero grey highlights, zero rim glow: pure #000000 void so ONLY
// their piercing crimson-red eyes glow in the dark cavern.

struct ShadowVoid : IMaterial
{
    Surface surface(SurfaceInput i)
    {
        Surface s = Surface(i);
        s.baseColor = float3(0.0, 0.0, 0.0);
        s.roughness = 1.0;
        s.metallic = 0.0;
        s.emission = float3(0.0, 0.0, 0.0);
        s.lit = false;
        return s;
    }
};

export struct Material : IMaterial = ShadowVoid;
