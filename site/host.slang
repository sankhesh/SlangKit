// The renderer's program. It owns the scene and the pipeline, and leaves seven
// places for a user's module to change what is drawn: the IShaderHooks methods.
// The lighting model is an interface too, chosen by name at compile time.

import slangkit_surface;

type_param M : IMaterial;
type_param L : ILightingModel;
type_param N : INormalModifier;
type_param O : ISurfaceOutput;
type_param V : IVertexModifier;
type_param H : IShaderHooks;
typealias Default_IMaterial       = HostDrivenMaterial;
typealias Default_ILightingModel  = PhongLighting;
typealias Default_INormalModifier = GeometricNormal;
typealias Default_ISurfaceOutput  = StandardOutput;
typealias Default_IVertexModifier = IdentityVertex;
typealias Default_IShaderHooks    = DefaultHooks;

struct Scene
{
    float4x4 modelToClip;
    float4x4 modelToView;
    float4   lightDirection;
    float4   baseColor;
    float4   specular;
};

[vk::binding(0, 0)] ConstantBuffer<Scene> scene;
[vk::binding(0, 1)] ConstantBuffer<Shading<M, L, N, O, V>> shading;
[vk::binding(0, 2)] ConstantBuffer<HookBlock<H>> hookBlock;

struct VertexOutput
{
    float4 position   : SV_Position;
    float3 positionVC : POSITIONVC;
    float3 normalVC   : NORMALVC;
    float2 uv         : UV;
};

struct SceneSource : ISurfaceSource
{
    void colors(inout FragmentContext f)
    {
        f.diffuseColor  = scene.baseColor.rgb;
        f.opacity       = scene.baseColor.a;
        f.ambientColor  = 0.08f * scene.baseColor.rgb;
        f.specularColor = scene.specular.rgb;
        f.specularPower = scene.specular.a;
    }
    SurfaceSample sample(FragmentContext f)
    {
        SurfaceSample s = surfaceSample(f);
        s.host.roughness = 0.35f;
        return s;
    }
    uint lightCount(SurfaceSample s) { return 1u; }
    LightSample light(uint i, SurfaceSample s)
    {
        LightSample l = LightSample();
        l.direction = normalize(scene.lightDirection.xyz);
        return l;
    }
    float3 ambientRadiance(SurfaceSample s) { return float3(0.25f); }
};

[shader("vertex")]
VertexOutput vertexMain(float3 position : POSITION, float3 normal : NORMAL, float2 uv : TEXCOORD0)
{
    VertexSample v = VertexSample();
    v.position    = position;
    v.normal      = normal;
    v.uv          = uv;
    v.modelToClip = scene.modelToClip;
    VertexContext c;
    v = shadeVertex(shading, hookBlock.hooks, v, c);

    VertexOutput o;
    o.position   = projectVertex(hookBlock.hooks, c, mul(scene.modelToClip, float4(v.position, 1.f)));
    o.positionVC = mul(scene.modelToView, float4(v.position, 1.f)).xyz;
    o.normalVC   = mul(scene.modelToView, float4(v.normal, 0.f)).xyz;
    o.uv         = v.uv;
    return o;
}

[shader("fragment")]
float4 fragmentMain(VertexOutput input, bool frontFacing : SV_IsFrontFace) : SV_Target
{
    SceneSource source;
    FragmentContext f = FragmentContext();
    f.positionVC  = float4(input.positionVC, 1.f);
    f.normalVC    = normalize(input.normalVC) * (frontFacing ? 1.f : -1.f);
    f.uv          = input.uv;
    f.fragCoord   = input.position;
    f.frontFacing = frontFacing;
    if (!shadeSurface(shading, hookBlock.hooks, source, f))
        discard;
    return f.color;
}
