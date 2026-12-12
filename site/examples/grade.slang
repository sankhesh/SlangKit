// output() is the last hook: it sees the finished color, so it suits effects
// that apply to every pixel, such as exposure or a color grade.

module grade;
import slangkit_hooks;

public struct Grade : IShaderHooks
{
    [Range(-2, 2)] [Label("Exposure")] float exposure;
    [Range(0, 2)] [Label("Saturation")] float saturation;
    [Label("Tint")] float3 tint;

    public override void output(inout FragmentContext f)
    {
        float3 c    = f.color.rgb * exp2(exposure) * tint;
        float  luma = dot(c, float3(0.2126f, 0.7152f, 0.0722f));
        f.color.rgb = lerp(float3(luma), c, saturation);
    }
};
