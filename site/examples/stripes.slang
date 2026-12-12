// clip() decides whether a fragment is drawn at all, and color() runs before
// lighting, so the stripes are lit like any other surface.
// The page drives a field named `time` with the clock.

module stripes;
import slangkit_hooks;

public struct Stripes : IShaderHooks
{
    [Range(2, 40)] [Label("Count")] float count;
    [Range(0, 0.9)] [Label("Gap")] float gap;
    [Label("Stripe color")] float3 stripeColor;
    [Label("Inside color")] float3 insideColor;
    float time;

    public override bool clip(inout FragmentContext f)
    {
        return frac(f.uv.y * count + 0.15f * time) >= gap;
    }

    public override void color(inout FragmentContext f)
    {
        f.diffuseColor = f.frontFacing ? stripeColor : insideColor;
    }
};
