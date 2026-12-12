// normal() runs before lighting, so changing the normal changes how every
// light model shades the surface, without moving any geometry.

module ripple;
import slangkit_hooks;

public struct Ripple : IShaderHooks
{
    [Range(0, 0.6)] [Label("Depth")] float depth;
    [Range(2, 40)] [Label("Rings")] float rings;
    float time;

    public override void normal(inout FragmentContext f)
    {
        float  phase = 6.2831853f * rings * f.uv.y - 2.f * time;
        float3 bent  = f.normalVC + depth * float3(0.f, cos(phase), 0.f);
        f.normalVC = normalize(bent);
    }
};
