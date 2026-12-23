#language slang 2026
import luduvo;

// Glass Tide (v1.0 M2) — Vitreous Twilight cel-shaded procedural surface shader
// with crisp #081116 1.0-1.25px 3D ink outlines and 5 material archetypes:
//   0 = Wet basalt masonry (offset ashlar mortar, chips, waterline wetness, top moss)
//   1 = Dock timber (plank seams, directional grain, nail streaks, salt bleaching)
//   2 = Weathered brass (brushed metal streaks, verdigris in crevices)
//   3 = Kelp / barnacle (ridged organic mottling, salt-crust speckles)
//   4 = Amber glass (warm flickering lantern glow)
// Supports world-space triplanar (useObjectSpace = 0) for static architecture and
// object-space triplanar (useObjectSpace = 1) for moving parts (relics, Sentinels, lantern).

float hash21(float2 p)
{
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

float valueNoise(float2 p)
{
    float2 i = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

float fbm2(float2 p)
{
    return valueNoise(p) * 0.65 + valueNoise(p * 2.13 + float2(17.3, 9.1)) * 0.35;
}

float triplanarFbm(float3 pos, float3 w, float scale)
{
    float nx = fbm2(pos.zy * scale);
    float ny = fbm2(pos.xz * scale);
    float nz = fbm2(pos.xy * scale);
    return nx * w.x + ny * w.y + nz * w.z;
}

float ashlarPattern(float2 uv)
{
    float2 st = uv * float2(0.42, 0.72);
    float row = floor(st.y);
    st.x += frac(row * 0.5) * 1.0;
    float2 cell = frac(st);
    float chip = (valueNoise(uv * 3.2) - 0.5) * 0.035;
    float edgeX = min(cell.x, 1.0 - cell.x) + chip;
    float edgeY = min(cell.y, 1.0 - cell.y) + chip;
    float mortar = smoothstep(0.025, 0.075, min(edgeX, edgeY));
    return mortar;
}

struct VitreousCel : IMaterial, IOutline
{
    [Color] [Group("Cel")] float3 shadeColor = float3(0.44, 0.50, 0.62);
    [Group("Cel")] [Range(1, 8)] float bands = 3.0;
    [Color] [Group("Rim")] float3 rimColor = float3(0.20, 0.64, 0.72);
    [Group("Rim")] [Range(0, 1)] float rimStrength = 0.14;
    [Group("Rim")] [Range(0.5, 8)] float rimSharpness = 3.0;
    [Group("Surface")] [Range(0, 1)] float roughnessVal = 0.34;
    [Group("Surface")] [Range(0, 1)] float metallicVal = 0.14;
    [Group("Surface")] [Range(0, 2)] float emissiveStrength = 0.0;
    [Group("Detail")] [Range(0, 4)] float archetype = 0.0;
    [Group("Detail")] [Range(0, 1)] float useObjectSpace = 0.0;
    [Group("Detail")] [Range(0, 1)] float detailStrength = 0.55;
    [Color] [Group("Outline")] float3 inkColor = float3(0.031, 0.067, 0.086);
    [Group("Outline")] [Range(0, 12)] float inkWeight = 1.1;
    [Group("Headlamp")] [Range(0, 1)] float headlampOn = 0.0;
    [Group("Headlamp")] float3 headlampPos = float3(0.0, 0.0, 0.0);
    [Group("Headlamp")] float3 headlampDir = float3(0.0, 0.0, -1.0);
    [Group("Headlamp")] [Range(1, 120)] float headlampRange = 46.0;
    [Group("Headlamp")] [Range(0, 100)] float headlampIntensity = 1.0;

    Surface surface(SurfaceInput i)
    {
        float3 samplePos = (useObjectSpace > 0.5) ? i.objectPosition : i.position;
        float3 sampleN = (useObjectSpace > 0.5) ? i.objectNormal : i.normal;
        float3 triW = pow(abs(sampleN), 4.0);
        triW /= max(triW.x + triW.y + triW.z, 0.0001);

        float3 albedo = i.baseColor.rgb;
        float rough = roughnessVal;
        float metal = metallicVal;
        float3 extraEmit = float3(0.0, 0.0, 0.0);

        if (archetype < 0.5)
        {
            // Archetype 0: Wet basalt masonry (ashlar mortar, chipped edges, waterline wetness, top moss)
            float mX = ashlarPattern(samplePos.zy);
            float mY = ashlarPattern(samplePos.xz * 0.85);
            float mZ = ashlarPattern(samplePos.xy);
            float mortar = mX * triW.x + mY * triW.y + mZ * triW.z;
            float grain = triplanarFbm(samplePos, triW, 1.35);
            float stoneVar = lerp(0.72, 1.14, grain);

            albedo *= lerp(0.56, stoneVar, lerp(1.0, mortar, detailStrength));
            rough = saturate(rough + (1.0 - mortar) * 0.24 + (grain - 0.5) * 0.14);

            // Waterline wetness darkening + wet specular sheen below Y=22 (static world only)
            if (useObjectSpace < 0.5)
            {
                float wet = 1.0 - smoothstep(10.0, 22.5, i.position.y);
                albedo *= lerp(1.0, 0.78, wet * 0.65);
                rough = lerp(rough, max(0.12, rough * 0.55), wet * 0.75);

                // Subtle sea-moss patches on upward-facing stone surfaces
                float upMask = saturate((i.normal.y - 0.65) * 3.5);
                float mossNoise = smoothstep(0.52, 0.78, fbm2(i.position.xz * 0.32));
                float moss = upMask * mossNoise * detailStrength * 0.75;
                albedo = lerp(albedo, float3(0.11, 0.24, 0.20), moss);
                rough = lerp(rough, 0.52, moss);
            }
        }
        else if (archetype < 1.5)
        {
            // Archetype 1: Dock timber (plank seams, directional grain, nail streaks, salt bleaching)
            float2 plankUv = (triW.y > 0.5) ? samplePos.xz : float2(samplePos.x + samplePos.z, samplePos.y);
            float plankIdx = floor(plankUv.x * 1.15);
            float plankFrac = frac(plankUv.x * 1.15);
            float seam = smoothstep(0.025, 0.08, min(plankFrac, 1.0 - plankFrac));
            float grain = fbm2(float2(plankUv.x * 3.8 + plankIdx * 1.7, plankUv.y * 0.55));
            float fineWood = valueNoise(float2(plankUv.x * 14.0, plankUv.y * 1.2));

            // Nail dots along cross-joist intervals
            float joint = abs(frac(plankUv.y * 0.22) - 0.5);
            float nailMask = (1.0 - smoothstep(0.01, 0.035, joint)) *
                             (1.0 - smoothstep(0.08, 0.16, abs(plankFrac - 0.5)));

            float3 plankTone = albedo * lerp(0.78, 1.15, hash21(float2(plankIdx, 3.7)));
            plankTone *= lerp(0.84, 1.12, grain * 0.65 + fineWood * 0.35);
            plankTone = lerp(plankTone * 0.35, plankTone, seam);
            plankTone = lerp(plankTone, plankTone * 0.42, nailMask * 0.7);

            // Salt bleaching along edges and upward deck faces
            float salt = smoothstep(0.60, 0.88, fbm2(plankUv * 0.45 + float2(4.2, 8.1))) * saturate(i.normal.y);
            albedo = lerp(plankTone, float3(0.46, 0.50, 0.50), salt * 0.24 * detailStrength);
            rough = saturate(rough + (1.0 - seam) * 0.25 + salt * 0.12);
        }
        else if (archetype < 2.5)
        {
            // Archetype 2: Weathered brass (brushed metal streaks + turquoise verdigris in crevices)
            float brushed = valueNoise(float2(samplePos.x * 9.0 + samplePos.z * 9.0, samplePos.y * 2.2));
            float tarnish = triplanarFbm(samplePos, triW, 0.95);
            float verdigris = smoothstep(0.56, 0.80, tarnish) * detailStrength;
            if (useObjectSpace < 0.5)
            {
                float damp = 1.0 - smoothstep(8.0, 24.0, i.position.y);
                verdigris = saturate(verdigris * (0.55 + 0.65 * damp));
            }
            albedo *= lerp(0.86, 1.14, brushed);
            albedo = lerp(albedo, float3(0.17, 0.46, 0.43), verdigris * 0.62);
            rough = lerp(rough, 0.64, verdigris * 0.75);
            metal = lerp(metal, 0.12, verdigris * 0.85);
        }
        else if (archetype < 3.5)
        {
            // Archetype 3: Kelp / barnacle (ridged organic mottling + pale salt-crust speckles)
            float n1 = triplanarFbm(samplePos, triW, 2.2);
            float ridge = 1.0 - abs(n1 * 2.0 - 1.0);
            float speck = smoothstep(0.76, 0.92, triplanarFbm(samplePos + float3(5.1, 2.7, 8.3), triW, 5.5));
            albedo *= lerp(0.70, 1.18, ridge);
            albedo = lerp(albedo, float3(0.56, 0.64, 0.62), speck * 0.28 * detailStrength);
            rough = saturate(rough + speck * 0.22 - ridge * 0.08);
        }
        else
        {
            // Archetype 4: Amber glass (warm inner glow with subtle slow flicker)
            float flicker = 0.91 + 0.09 * sin(i.time * 2.6 + i.position.x * 0.7) * sin(i.time * 1.7 + i.position.z * 0.5);
            float inner = 0.75 + 0.25 * saturate(dot(i.normal, i.toCamera));
            albedo *= inner;
            extraEmit = albedo * (emissiveStrength * flicker);
        }

        float ndl = saturate(dot(i.normal, i.sun.direction)) * i.sun.visibility;
        float level = ceil(ndl * bands) / bands;
        float rim = pow(1.0 - saturate(dot(i.normal, i.toCamera)), rimSharpness);
        float rimMask = saturate(i.sun.visibility);

        float3 lampEmit = float3(0.0, 0.0, 0.0);
        if (headlampOn > 0.5)
        {
            float3 toLamp = headlampPos - i.position;
            float dist = length(toLamp);
            float3 L = toLamp / max(dist, 0.0001);
            float ndlLamp = saturate(dot(i.normal, L)) * 0.72 + 0.28;
            float dirLen = max(length(headlampDir), 0.0001);
            float coneCos = dot(headlampDir / dirLen, -L);
            float cone = smoothstep(0.55, 0.90, coneCos);
            float spotFade = saturate(1.0 - dist / max(headlampRange, 1.0));
            float spot = cone * (spotFade * spotFade * 0.85 + spotFade * 0.15);
            float fillFade = saturate(1.0 - dist / 24.0);
            float fill = (fillFade * fillFade) * 0.50;
            // Preserve ashlar mortar/grain detail while lifting near-black obsidian albedo under the headlamp beam
            float detailLuma = max(dot(albedo, float3(0.299, 0.587, 0.114)), 0.02);
            float3 lampTint = albedo / detailLuma;
            float3 rockDetail = clamp(lampTint * 0.36, float3(0.16, 0.18, 0.20), float3(0.75, 0.78, 0.82));
            float3 lampAlbedo = lerp(albedo, rockDetail, 0.80);
            // Calibrated warm diving headlamp energy against MinEV=7.6 blackout auto-exposure
            float beamEnergy = headlampIntensity * 1.45 * (spot * 1.85 + fill * 0.80) * ndlLamp * headlampOn;
            lampEmit = lampAlbedo * float3(1.0, 0.85, 0.56) * beamEnergy;
        }

        Surface s = Surface(i);
        s.baseColor = albedo * lerp(shadeColor, float3(1.0, 1.0, 1.0), level);
        s.roughness = rough;
        s.metallic = metal;
        float3 baseEmit = (archetype < 3.5) ? (albedo * emissiveStrength) : extraEmit;
        s.emission = rimColor * (rim * rimStrength * rimMask) + baseEmit + lampEmit;
        s.lit = true;
        return s;
    }

    Outline outline(OutlineInput i)
    {
        Outline o = Outline(i);
        o.color = inkColor;
        o.width = inkWeight;
        return o;
    }
};

export struct Material : IMaterial = VitreousCel;
