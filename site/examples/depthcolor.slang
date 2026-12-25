// Depth as color: near is warm and far is cool, in the order the eye tends to
// see them anyway. The lighting is kept as brightness, so the shape survives,
// and lines at even steps of depth let you read distances off the surface.

module depthcolor;
import slangkit_hooks;

public struct DepthColor : IShaderHooks
{
    [Label("Near color")] float3 nearColor;
    [Label("Middle color")] float3 middleColor;
    [Label("Far color")] float3 farColor;
    [Range(0.2, 2)] [Label("Depth range")] float range;
    [Range(0, 1)] [Label("Amount")] float amount;
    [Range(0, 20)] [Label("Depth lines")] float lines;

    // 0 at the front of the range and 1 at the back, centered on the object, so
    // that zooming does not change it.
    float depthOf(FragmentContext f)
    {
        float middle = mul(f.modelToClip, float4(0.f, 0.f, 0.f, 1.f)).w;
        return saturate((-f.positionVC.z - middle) / range + 0.5f);
    }

    public override void color(inout FragmentContext f)
    {
        float  d       = depthOf(f);
        float3 byDepth = d < 0.5f ? lerp(nearColor, middleColor, 2.f * d)
                                  : lerp(middleColor, farColor, 2.f * d - 1.f);
        f.diffuseColor = lerp(f.diffuseColor, byDepth, amount);
        f.ambientColor = 0.9f * f.diffuseColor;
    }

    public override void lit(inout FragmentContext f)
    {
        float d    = depthOf(f);
        float band = abs(frac(d * lines) - 0.5f);
        float line = lines > 0.f && d > 0.f && d < 1.f ? smoothstep(0.42f, 0.47f, band) : 0.f;
        f.color.rgb = lerp(f.color.rgb, 0.25f * f.color.rgb, line);
    }
};
