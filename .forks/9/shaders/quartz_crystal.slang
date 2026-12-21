#language slang 2026
import luduvo;

// Translucent luminous crystal / coral energy shader with Fresnel rim,
// upward pulsing energy bands, and soft scene-depth contact glow.
struct QuartzCrystal : IMaterial
{
    [Color] float3 glowColor = float3(0.22, 0.85, 0.78);
    [Range(0, 3)] float glowStrength = 1.1;
    [Range(0, 1)] float faceAlpha = 0.28;
    [Range(0.5, 8)] float rimSharpness = 2.5;
    [Range(0.25, 16)] float bandSpacing = 1.6;
    [Range(0, 8)] float bandSpeed = 0.85;
    [Range(0.05, 4)] float fadeDistance = 0.7;

    Surface surface(SurfaceInput i)
    {
        float rim = pow(1.0 - saturate(dot(i.normal, i.toCamera)), rimSharpness);

        float wave = sin((i.objectPosition.y - i.time * bandSpeed) * 3.14159265 / bandSpacing);
        float band = pow(abs(wave), 18.0);

        float contact = 1.0 - saturate((i.sceneDepth - i.pixelDepth) / fadeDistance);
        float glow = saturate(rim + 0.45 * band + 0.65 * contact);

        Surface s = Surface(i);
        s.baseColor = glowColor;
        s.lit = false;
        s.alpha *= lerp(faceAlpha, 0.92, glow);
        s.emission = glowColor * (glowStrength * glow);
        return s;
    }
};

export struct Material : IMaterial = QuartzCrystal;
