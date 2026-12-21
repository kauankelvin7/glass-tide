#language slang 2026
import luduvo;

// Vitreous Twilight opaque cel-shading with crisp 3D dark ink outlines and subtle rim separation.
struct VitreousCel : IMaterial, IOutline
{
    [Color] [Group("Cel")] float3 shadeColor = float3(0.38, 0.44, 0.56);
    [Group("Cel")] [Range(1, 8)] float bands = 3.0;
    [Color] [Group("Rim")] float3 rimColor = float3(0.22, 0.68, 0.76);
    [Group("Rim")] [Range(0, 1)] float rimStrength = 0.16;
    [Group("Rim")] [Range(0.5, 8)] float rimSharpness = 3.0;
    [Group("Surface")] [Range(0, 1)] float roughnessVal = 0.34;
    [Group("Surface")] [Range(0, 1)] float metallicVal = 0.16;
    [Group("Surface")] [Range(0, 2)] float emissiveStrength = 0.0;
    [Color] [Group("Outline")] float3 inkColor = float3(0.04, 0.06, 0.09);
    [Group("Outline")] [Range(0, 12)] float inkWeight = 1.15;

    Surface surface(SurfaceInput i)
    {
        float ndl = saturate(dot(i.normal, i.sun.direction)) * i.sun.visibility;
        float level = ceil(ndl * bands) / bands;
        float rim = pow(1.0 - saturate(dot(i.normal, i.toCamera)), rimSharpness);

        Surface s = Surface(i);
        s.baseColor = i.baseColor.rgb * lerp(shadeColor, float3(1.0), level);
        s.roughness = roughnessVal;
        s.metallic = metallicVal;
        s.emission = rimColor * (rim * rimStrength) + i.baseColor.rgb * emissiveStrength;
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
