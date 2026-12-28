// Copyright 2026 Kitware, Inc.
// SPDX-License-Identifier: BSD-3-Clause

module slangkit_shading;
import slangkit_core;
__exported import slangkit_attributes;

public static const int kShadingInterfaceVersion = 3;
public static const int kShadingInterfaceRevision = 2;

public struct HostMaterial
{
    public float3 baseColor     = float3(1.f);
    public float  opacity       = 1.f;
    public float  metallic      = 0.f;
    public float  roughness     = 1.f;
    public float3 emissive      = float3(0.f);
    public float3 ambientColor  = float3(0.f);
    public float3 specularColor = float3(0.f);
    public float  specularPower = 1.f;
    // The part of the environment's light that reaches the surface.
    public float  occlusion     = 1.f;
    // The reflectance of a dielectric, facing the surface and at grazing angles. A metal
    // reflects baseColor and metallicF90.
    public float3 specularF0    = float3(0.04f);
    public float3 specularF90   = float3(1.f);
    public float3 metallicF90   = float3(1.f);
    // How much the reflection stretches along SurfaceSample.tangent.
    public float  anisotropy    = 0.f;
    public float  coatStrength  = 0.f;
    public float  coatRoughness = 0.f;
    public float3 coatF0        = float3(0.04f);
    public float3 coatColor     = float3(1.f);
};

public struct CameraSample
{
    public float4x4 shadingToClip = float4x4(1.f, 0.f, 0.f, 0.f,
                                             0.f, 1.f, 0.f, 0.f,
                                             0.f, 0.f, 1.f, 0.f,
                                             0.f, 0.f, 0.f, 1.f);
    public bool     parallel      = false;
};

public struct SurfaceSample
{
    public float3       position    = float3(0.f);
    public float3       normal      = float3(0.f, 0.f, 1.f);
    public float3       tangent     = float3(0.f);
    public float3       viewDir     = float3(0.f, 0.f, 1.f);
    public float2       uv          = float2(0.f);
    public float        scalar      = 0.f;
    public float4       fragCoord   = float4(0.f);
    public uint         primitiveId = 0u;
    public uint         cellId      = 0u;
    public bool         frontFacing = true;
    public uint4        userData    = uint4(0u);
    public CameraSample camera;
    public HostMaterial host;
    public float3       bitangent   = float3(0.f);
    public float3       coatNormal  = float3(0.f, 0.f, 1.f);
};

public struct MaterialSample
{
    public float3 baseColor     = float3(1.f);
    public float  opacity       = 1.f;
    public float  metallic      = 0.f;
    public float  roughness     = 1.f;
    public float3 emissive      = float3(0.f);
    public float3 ambientColor  = float3(0.f);
    public float3 specularColor = float3(0.f);
    public float  specularPower = 1.f;
    // The part of the environment's light that reaches the surface.
    public float  occlusion     = 1.f;
    // The reflectance of a dielectric, facing the surface and at grazing angles. A metal
    // reflects baseColor and metallicF90.
    public float3 specularF0    = float3(0.04f);
    public float3 specularF90   = float3(1.f);
    public float3 metallicF90   = float3(1.f);
    // How much the reflection stretches along SurfaceSample.tangent.
    public float  anisotropy    = 0.f;
    public float  coatStrength  = 0.f;
    public float  coatRoughness = 0.f;
    public float3 coatF0        = float3(0.04f);
    public float3 coatColor     = float3(1.f);
};

public struct LightSample
{
    public float3 direction  = float3(0.f, 0.f, 1.f);
    public float3 irradiance = float3(PI);
};

// The light of the renderer's environment at a surface, before MaterialSample.occlusion.
public struct EnvironmentSample
{
    // Whether the renderer has an environment. The other fields mean nothing without one.
    public bool   present      = false;
    // On the surface, as LightSample.irradiance.
    public float3 irradiance   = float3(0.f);
    // Reflected by the surface toward the eye, averaged over the lobe of its roughness.
    public float3 radiance     = float3(0.f);
    // Scale and bias of the reflectance F0 in the split sum approximation.
    public float2 splitSum     = float2(1.f, 0.f);
    public float3 coatRadiance = float3(0.f);
    public float2 coatSplitSum = float2(1.f, 0.f);
};

public interface IMaterial
{
    MaterialSample evaluate(SurfaceSample s);
    bool isHostDriven() { return false; }
};

public interface ILightingModel
{
    float3 direct(MaterialSample m, SurfaceSample s, LightSample light);
    float3 ambient(MaterialSample m, SurfaceSample s, float3 ambientRadiance);
    float3 resolve(float3 radiance, MaterialSample m);
    bool isHostDriven() { return false; }
    float3 environment(MaterialSample m, SurfaceSample s, EnvironmentSample e) { return float3(0.f); }
};

public interface INormalModifier
{
    float3 normal(SurfaceSample s);
};

public interface ISurfaceOutput
{
    bool   keep(SurfaceSample s);
    float4 finish(float4 color, MaterialSample m, SurfaceSample s);
    float  depth(float depth, SurfaceSample s);
};

public struct VertexSample
{
    public float3   position = float3(0.f);
    public float3   normal   = float3(0.f, 0.f, 1.f);
    public float3   tangent  = float3(0.f);
    public float2   uv       = float2(0.f);
    public float4   color    = float4(1.f);
    public uint     pointId  = 0u;
    public uint     cellId   = 0u;
    public uint     primitiveId = 0u;
    public float4x4 modelToClip = float4x4(1.f, 0.f, 0.f, 0.f,
                                           0.f, 1.f, 0.f, 0.f,
                                           0.f, 0.f, 1.f, 0.f,
                                           0.f, 0.f, 0.f, 1.f);
};

public interface IVertexModifier
{
    VertexSample modify(VertexSample v);
};

public struct Shading<TM : IMaterial, TL : ILightingModel, TN : INormalModifier,
                      TO : ISurfaceOutput, TV : IVertexModifier>
{
    public TM material;
    public TL lighting;
    public TN normal;
    public TO output;
    public TV vertex;
};

// The part of an environment's reflection that an ambient occlusion lets through, from "Moving
// Frostbite to Physically Based Rendering", Lagarde and de Rousiers 2014. 1 without occlusion.
public float specularOcclusion(float NdotV, float occlusion, float roughness)
{
    float e = exp2(-16.f * roughness * roughness - 1.f);
    return clamp(pow(max(NdotV, 1e-5f) + occlusion, e) - 1.f + occlusion, 0.f, 1.f);
}

public struct GeometricNormal : INormalModifier
{
    public float3 normal(SurfaceSample s) { return s.normal; }
};

public struct StandardOutput : ISurfaceOutput
{
    public bool   keep(SurfaceSample s) { return true; }
    public float4 finish(float4 color, MaterialSample m, SurfaceSample s) { return color; }
    public float  depth(float depth, SurfaceSample s) { return depth; }
};

public struct IdentityVertex : IVertexModifier
{
    public VertexSample modify(VertexSample v) { return v; }
};

public struct HostDrivenMaterial : IMaterial
{
    public MaterialSample evaluate(SurfaceSample s)
    {
        MaterialSample m = MaterialSample();
        m.baseColor = s.host.baseColor;
        m.opacity   = s.host.opacity;
        m.metallic  = s.host.metallic;
        m.roughness = s.host.roughness;
        m.emissive  = s.host.emissive;
        m.ambientColor  = s.host.ambientColor;
        m.specularColor = s.host.specularColor;
        m.specularPower = s.host.specularPower;
        m.occlusion     = s.host.occlusion;
        m.specularF0    = s.host.specularF0;
        m.specularF90   = s.host.specularF90;
        m.metallicF90   = s.host.metallicF90;
        m.anisotropy    = s.host.anisotropy;
        m.coatStrength  = s.host.coatStrength;
        m.coatRoughness = s.host.coatRoughness;
        m.coatF0        = s.host.coatF0;
        m.coatColor     = s.host.coatColor;
        return m;
    }
    public override bool isHostDriven() { return true; }
};

// The renderer computes the lighting itself, so these methods return no light.
public struct HostDrivenLighting : ILightingModel
{
    public float3 direct(MaterialSample m, SurfaceSample s, LightSample light) { return float3(0.f); }
    public float3 ambient(MaterialSample m, SurfaceSample s, float3 ambientRadiance) { return float3(0.f); }
    public float3 resolve(float3 radiance, MaterialSample m) { return radiance; }
    public override bool isHostDriven() { return true; }
};

public struct PhongLighting : ILightingModel
{
    public float3 direct(MaterialSample m, SurfaceSample s, LightSample light)
    {
        float  df = max(dot(s.normal, light.direction), 0.f);
        float3 r  = reflect(-light.direction, s.normal);
        float  sf = pow(max(dot(s.viewDir, r), 0.f), m.specularPower);
        return (df * m.baseColor + sf * m.specularColor) * light.irradiance / PI;
    }
    public float3 ambient(MaterialSample m, SurfaceSample s, float3 ambientRadiance)
    {
        return m.ambientColor * ambientRadiance;
    }
    public float3 resolve(float3 radiance, MaterialSample m)
    {
        return radiance;
    }
};

public struct LambertLighting : ILightingModel
{
    public float3 direct(MaterialSample m, SurfaceSample s, LightSample light)
    {
        return m.baseColor / PI * light.irradiance * max(dot(s.normal, light.direction), 0.f);
    }
    public float3 ambient(MaterialSample m, SurfaceSample s, float3 ambientRadiance)
    {
        return m.baseColor * ambientRadiance;
    }
    public float3 resolve(float3 radiance, MaterialSample m)
    {
        return min(radiance, m.baseColor);
    }
    public override float3 environment(MaterialSample m, SurfaceSample s, EnvironmentSample e)
    {
        return m.baseColor / PI * e.irradiance * m.occlusion;
    }
};

public struct CookTorranceLighting : ILightingModel
{
    static float D_GGX(float NdotH, float alpha)
    {
        float a2 = alpha * alpha;
        float d  = NdotH * NdotH * (a2 - 1.f) + 1.f;
        return a2 / (PI * d * d + 1e-4f);
    }
    static float G_SchlickGGX(float NdotX, float roughness)
    {
        float r = roughness + 1.f;
        float k = (r * r) / 8.f;
        return NdotX / (NdotX * (1.f - k) + k + 1e-4f);
    }
    static float3 F_Schlick(float cosTheta, float3 F0)
    {
        float t  = clamp(1.f - cosTheta, 0.f, 1.f);
        float t5 = t * t * t * t * t;
        return F0 + (float3(1.f) - F0) * t5;
    }

    public float3 direct(MaterialSample m, SurfaceSample s, LightSample light)
    {
        float3 N = s.normal;
        float3 V = s.viewDir;
        float3 L = light.direction;
        float3 H = normalize(V + L);
        float NdotL = max(dot(N, L), 0.f);
        float NdotV = max(dot(N, V), 1e-4f);
        float NdotH = max(dot(N, H), 0.f);
        float HdotV = max(dot(H, V), 0.f);

        float3 F0       = lerp(float3(0.04f), m.baseColor, m.metallic);
        float  alpha    = m.roughness * m.roughness;
        float  D        = D_GGX(NdotH, alpha);
        float  G        = G_SchlickGGX(NdotV, m.roughness) * G_SchlickGGX(NdotL, m.roughness);
        float3 F        = F_Schlick(HdotV, F0);
        float3 specular = (D * G * F) / (4.f * NdotV * NdotL + 1e-4f);
        float3 kD       = (float3(1.f) - F) * (1.f - m.metallic);
        float3 diffuse  = kD * m.baseColor / PI;
        return (diffuse + specular) * light.irradiance * NdotL;
    }
    public float3 ambient(MaterialSample m, SurfaceSample s, float3 ambientRadiance)
    {
        return ambientRadiance * m.baseColor;
    }
    public float3 resolve(float3 radiance, MaterialSample m)
    {
        return tonemapAndGamma(radiance);
    }
    public override float3 environment(MaterialSample m, SurfaceSample s, EnvironmentSample e)
    {
        float3 F0       = lerp(float3(0.04f), m.baseColor, m.metallic);
        float3 F        = F0 * e.splitSum.x + e.splitSum.y;
        float3 diffuse  = (float3(1.f) - F) * (1.f - m.metallic) * m.baseColor / PI * e.irradiance;
        float  NdotV    = dot(s.normal, s.viewDir);
        return diffuse * m.occlusion +
            F * e.radiance * specularOcclusion(NdotV, m.occlusion, m.roughness);
    }
};

// The metallic and roughness model of glTF, with anisotropy, a clear coat, and an environment
// compensated for multiple scattering (https://bruop.github.io/ibl/). resolve() returns linear
// radiance: the renderer or a wrapping model maps it to the display.
public struct PhysicallyBasedLighting : ILightingModel
{
    static float cosine(float3 a, float3 b) { return clamp(dot(a, b), 1e-5f, 1.f); }
    static float distribution(float NdotH, float roughness)
    {
        float a  = roughness * roughness;
        float a2 = a * a;
        float d  = (NdotH * a2 - NdotH) * NdotH + 1.f;
        return a2 / max(PI * d * d, 1e-8f);
    }
    static float visibility(float NdotV, float NdotL, float roughness)
    {
        float a2   = roughness * roughness;
        float ggxV = NdotL * sqrt(a2 + NdotV * (NdotV - a2 * NdotV));
        float ggxL = NdotV * sqrt(a2 + NdotL * (NdotL - a2 * NdotL));
        return 0.5f / (ggxV + ggxL);
    }
    static float3 fresnel(float3 F0, float3 F90, float cosTheta)
    {
        return F0 + (F90 - F0) * pow(clamp(1.f - cosTheta, 0.f, 1.f), 5.f);
    }
    // The specular lobe without its Fresnel term. at and ab are the roughness along the tangent
    // and the bitangent.
    static float anisotropicLobe(SurfaceSample s, float3 L, float3 H, float NdotV, float NdotL,
                                 float NdotH, float at, float ab)
    {
        float  a2 = at * ab;
        float3 d  = float3(ab * dot(s.tangent, H), at * dot(s.bitangent, H), a2 * NdotH);
        float  b2 = a2 / dot(d, d);
        float  D  = a2 * b2 * b2 / PI;
        float  lambdaV = NdotL * length(float3(at * dot(s.tangent, s.viewDir),
                                               ab * dot(s.bitangent, s.viewDir), NdotV));
        float  lambdaL = NdotV * length(float3(at * dot(s.tangent, L), ab * dot(s.bitangent, L), NdotL));
        return D * 0.5f / (lambdaV + lambdaL);
    }

    public float3 direct(MaterialSample m, SurfaceSample s, LightSample light)
    {
        float3 L     = light.direction;
        float3 sum   = s.viewDir + L;
        float3 H     = sum * rsqrt(max(dot(sum, sum), 1e-12f));
        float  NdotV = cosine(s.normal, s.viewDir);
        float  NdotL = cosine(s.normal, L);
        float  NdotH = cosine(s.normal, H);
        float  HdotL = cosine(H, L);
        float3 F     = fresnel(lerp(m.specularF0, m.baseColor, m.metallic),
                               lerp(m.specularF90, m.metallicF90, m.metallic), HdotL);
        float  lobe;
        if (m.anisotropy != 0.f) {
            float alpha  = m.roughness * m.roughness;
            float aspect = sqrt(1.f - 0.9f * m.anisotropy);
            lobe = anisotropicLobe(s, L, H, NdotV, NdotL, NdotH, max(alpha / aspect, 0.001f),
                                   max(alpha * aspect, 0.001f));
        } else {
            lobe = distribution(NdotH, m.roughness) * visibility(NdotV, NdotL, m.roughness);
        }
        float3 specular   = lobe * F;
        float3 diffuse    = (1.f - m.metallic) * (float3(1.f) - F) * m.baseColor / PI;
        float3 irradiance = light.irradiance;
        float3 radiance   = float3(0.f);
        if (m.coatStrength > 0.f) {
            float  coatNdotL = cosine(s.coatNormal, L);
            float  coatLobe  = distribution(cosine(s.coatNormal, H), m.coatRoughness) *
                visibility(cosine(s.coatNormal, s.viewDir), coatNdotL, m.coatRoughness);
            float3 coatF     = fresnel(m.coatF0, float3(1.f), HdotL) * m.coatStrength;
            radiance   += coatLobe * coatF * irradiance * coatNdotL;
            specular   *= (float3(1.f) - coatF) * (float3(1.f) - coatF);
            diffuse    *= float3(1.f) - coatF;
            irradiance *= lerp(float3(1.f), m.coatColor, m.coatStrength);
        }
        return radiance + irradiance * (diffuse + specular) * NdotL;
    }
    public float3 ambient(MaterialSample m, SurfaceSample s, float3 ambientRadiance)
    {
        return ambientRadiance * m.baseColor * m.occlusion;
    }
    public float3 resolve(float3 radiance, MaterialSample m)
    {
        return radiance;
    }
    public override float3 environment(MaterialSample m, SurfaceSample s, EnvironmentSample e)
    {
        float  NdotV    = cosine(s.normal, s.viewDir);
        float3 F0       = lerp(m.specularF0, m.baseColor, m.metallic);
        float3 F90      = lerp(m.specularF90, m.metallicF90, m.metallic);
        float3 Fmax     = lerp(m.specularF90, float3(1.f), m.metallic);
        float3 Fr       = max(Fmax * (1.f - m.roughness), F0) - F0;
        float3 single   = (F0 + Fr * pow(1.f - NdotV, 5.f)) * e.splitSum.x + F90 * e.splitSum.y;
        float  missing  = 1.f - (e.splitSum.x + e.splitSum.y);
        float3 average  = F0 + (Fmax - F0) / 21.f;
        float3 multiple = missing * single * average / max(1.f - average * missing, float3(1e-5f));
        float3 diffuse  = (1.f - m.metallic) * (float3(1.f) - F0) * m.baseColor *
            (float3(1.f) - single - multiple);
        float3 specular = single * e.radiance * specularOcclusion(NdotV, m.occlusion, m.roughness);
        diffuse = (multiple + diffuse) * e.irradiance / PI * m.occlusion;
        if (m.coatStrength <= 0.f)
            return diffuse + specular;
        // The base layer sees the light that the coat lets through.
        float  coatNdotV = cosine(s.coatNormal, s.viewDir);
        float3 through   = float3(1.f) - fresnel(m.coatF0, float3(1.f), coatNdotV) * m.coatStrength;
        float3 base      = (diffuse * through + specular) * through *
            lerp(float3(1.f), m.coatColor, m.coatStrength);
        return base + e.coatRadiance * (m.coatF0 * e.coatSplitSum.x + e.coatSplitSum.y) *
            m.coatStrength * specularOcclusion(coatNdotV, m.occlusion, m.coatRoughness);
    }
};
