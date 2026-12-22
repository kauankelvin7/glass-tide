#language slang 2026
import luduvo;

// Glass Tide (v1.0 M2) — Translucent luminous quartz & coral-glass energy shader:
// crystalline facet shimmer, Fresnel rim, rising resonance veins, and soft depth-contact glow.

float crystalHash(float2 p)
{
    p = frac(p * float2(127.1, 311.7));
    p += dot(p, p + 19.19);
    return frac(p.x * p.y);
}

struct QuartzCrystal : IMaterial
{
    [Color] float3 glowColor = float3(0.22, 0.85, 0.78);
    [Range(0, 3)] float glowStrength = 1.12;
    [Range(0, 1)] float faceAlpha = 0.28;
    [Range(0.5, 8)] float rimSharpness = 2.4;
    [Range(0.25, 16)] float bandSpacing = 1.5;
    [Range(0, 8)] float bandSpeed = 0.9;
    [Range(0.05, 4)] float fadeDistance = 0.75;

    Surface surface(SurfaceInput i)
    {
        float ndv = saturate(dot(i.normal, i.toCamera));
        float rim = pow(1.0 - ndv, rimSharpness);

        // Object-space crystalline facet shimmer (stable on moving relics & Sentinels)
        float2 facetCell = floor(i.objectPosition.xy * 5.2 + i.objectPosition.zy * 4.1);
        float facetRand = crystalHash(facetCell);
        float shimmer = pow(saturate(sin(facetRand * 6.28318 + ndv * 5.2 + i.time * 1.35) * 0.5 + 0.5), 4.0);

        // Rising diagonal + vertical resonance veins
        float veinPhase = (i.objectPosition.y + 0.35 * sin(i.objectPosition.x * 2.8 + i.objectPosition.z * 2.8) - i.time * bandSpeed);
        float wave = sin(veinPhase * 3.14159265 / bandSpacing);
        float band = pow(abs(wave), 16.0);

        // Soft scene-depth contact glow where crystal meets stone or water
        float contact = 1.0 - saturate((i.sceneDepth - i.pixelDepth) / fadeDistance);
        float glow = saturate(rim * 0.95 + 0.42 * band + 0.28 * shimmer + 0.62 * contact);

        float3 coreTint = lerp(glowColor, float3(0.74, 0.98, 0.96), shimmer * 0.35 + band * 0.25);

        Surface s = Surface(i);
        s.baseColor = coreTint;
        s.lit = false;
        s.alpha *= lerp(faceAlpha, 0.92, glow);
        s.emission = coreTint * (glowStrength * glow);
        return s;
    }
};

export struct Material : IMaterial = QuartzCrystal;
