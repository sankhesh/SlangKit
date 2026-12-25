// The renderer's program. It owns the scene and the pipeline, and leaves eight
// places for a user's module to change what is drawn: the IShaderHooks methods.
// The material, the lighting model and the other shading stages are interfaces too, chosen by name
// at compile time.
//
// Besides the color, it writes the ids of what it drew, as VTK does for its hardware selector: the
// cell and its point nearest to the fragment, each plus one, so 0 is nothing. The page reads them
// back under the pointer. It draws as many instances of the mesh as the module asks for; a module
// tells them apart by instanceId.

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
    float2   viewport;
};

[vk::binding(0, 0)] ConstantBuffer<Scene> scene;
[vk::binding(0, 1)] ConstantBuffer<Shading<M, L, N, O, V>> shading;
[vk::binding(0, 2)] ConstantBuffer<HookBlock<H>> hookBlock;

struct VertexOutput
{
    float4 position   : SV_Position;
    float3 positionVC : POSITIONVC;
    float3 positionMC : POSITIONMC;
    float3 normalVC   : NORMALVC;
    float2 uv         : UV;
    float2 corner     : CORNER;
    nointerpolation uint4 cellPoints : CELLPOINTS;
    nointerpolation uint  cellId     : CELLID;
    nointerpolation uint  instanceId : INSTANCEID;
};

struct FragmentOutput
{
    float4 color : SV_Target0;
    uint4  ids   : SV_Target1;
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
VertexOutput vertexMain(float3 position : POSITION, float3 normal : NORMAL, float2 uv : UV,
                        float2 corner : CORNER, uint4 cellPoints : CELLPOINTS,
                        uint cellId : CELLID, uint instance : SV_InstanceID)
{
    VertexSample v = VertexSample();
    v.position    = position;
    v.normal      = normal;
    v.uv          = uv;
    v.modelToClip = scene.modelToClip;
    v.pointId     = cellPoints[uint(corner.x) + 2u * uint(corner.y)];
    v.cellId      = cellId;
    v = shading.vertex.modify(v);
    VertexContext c = vertexContext(v);
    c.instanceId    = instance;
    hookBlock.hooks.vertex(c);
    v = vertexSample(c, v);

    VertexOutput o;
    o.position   = projectVertex(hookBlock.hooks, c, mul(scene.modelToClip, float4(v.position, 1.f)));
    o.positionVC = mul(scene.modelToView, float4(v.position, 1.f)).xyz;
    o.positionMC = v.position;
    o.normalVC   = mul(scene.modelToView, float4(v.normal, 0.f)).xyz;
    o.uv         = v.uv;
    o.corner     = corner;
    o.cellPoints = cellPoints;
    o.cellId     = cellId;
    o.instanceId = instance;
    return o;
}

[shader("fragment")]
FragmentOutput fragmentMain(VertexOutput input, bool frontFacing : SV_IsFrontFace)
{
    SceneSource source;
    FragmentContext f = FragmentContext();
    f.positionVC  = float4(input.positionVC, 1.f);
    f.normalVC    = normalize(input.normalVC) * (frontFacing ? 1.f : -1.f);
    f.uv          = input.uv;
    f.fragCoord   = input.position;
    f.frontFacing = frontFacing;
    f.positionMC  = input.positionMC;
    f.modelToClip = scene.modelToClip;
    f.viewport    = scene.viewport;
    f.cellId      = input.cellId;
    f.instanceId  = input.instanceId;
    uint nearest  = (input.corner.x > 0.5f ? 1u : 0u) + (input.corner.y > 0.5f ? 2u : 0u);
    // Only the first instance is the surface itself, so only it can be picked.
    if (input.instanceId == 0u)
        f.ids = uint4(input.cellId + 1u, input.cellPoints[nearest] + 1u, 0u, 0u);
    if (!shadeSurface(shading, hookBlock.hooks, source, f))
        discard;
    FragmentOutput o;
    o.color = f.color;
    o.ids   = f.ids;
    return o;
}
