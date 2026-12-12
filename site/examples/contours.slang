// A scientific visualization staple: map a scalar through a color ramp and
// draw contour lines on it. The scalar here is the v texture coordinate.

module contours;
import slangkit_hooks;

public struct Contours : IShaderHooks
{
    [Label("Low color")] float3 low;
    [Label("High color")] float3 high;
    [Range(1, 30)] [Label("Contours")] float contours;
    [Range(0, 0.5)] [Label("Line width")] float lineWidth;

    public override void color(inout FragmentContext f)
    {
        float scalar = f.uv.y;
        float band   = abs(frac(scalar * contours) - 0.5f);
        float line   = step(0.5f - 0.5f * lineWidth, band);
        f.diffuseColor = lerp(lerp(low, high, scalar), float3(0.03f), line);
    }
};
