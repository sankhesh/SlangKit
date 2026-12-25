// Hooks built from other hooks. Chain<A, B> is itself an IShaderHooks that runs
// A and then B at every insertion point, so it nests: Composed is three small
// modules in a row, none of which knows about the others. Slang checks each one
// against the interface and compiles the chain away, and reflection still finds
// the parameters inside it.

module compose;
import slangkit_hooks;

public struct Composed : IShaderHooks
{
    Chain<Cut, Chain<Isolines, Rim>> all;

    public override void vertex(inout VertexContext v) { all.vertex(v); }
    public override bool clip(inout FragmentContext f) { return all.clip(f); }
    public override void color(inout FragmentContext f) { all.color(f); }
    public override void lit(inout FragmentContext f) { all.lit(f); }
};

public struct Chain<A : IShaderHooks, B : IShaderHooks> : IShaderHooks
{
    A first;
    B second;

    public override void vertex(inout VertexContext v)
    {
        first.vertex(v);
        second.vertex(v);
    }
    public override bool clip(inout FragmentContext f)
    {
        bool kept = first.clip(f);
        return second.clip(f) && kept;
    }
    public override void color(inout FragmentContext f)
    {
        first.color(f);
        second.color(f);
    }
    public override void lit(inout FragmentContext f)
    {
        first.lit(f);
        second.lit(f);
    }
};

public struct Cut : IShaderHooks
{
    [Range(-1, 1)] [Label("Cut height")] float height;

    public override bool clip(inout FragmentContext f) { return f.positionMC.y < height; }
};

public struct Isolines : IShaderHooks
{
    [Range(2, 30)] [Label("Lines")] float count;
    [Label("Line color")] float3 lineColor;

    public override void color(inout FragmentContext f)
    {
        float band     = abs(frac(length(f.positionMC.xz) * count) - 0.5f);
        f.diffuseColor = lerp(f.diffuseColor, lineColor, smoothstep(0.34f, 0.42f, band));
        f.ambientColor = 0.5f * f.diffuseColor;
    }
};

public struct Rim : IShaderHooks
{
    [Range(0, 2)] [Label("Rim")] float strength;
    [Label("Rim color")] float3 rimColor;

    public override void lit(inout FragmentContext f)
    {
        float facing = abs(dot(f.normalVC, normalize(-f.positionVC.xyz)));
        f.color.rgb += strength * pow(1.f - facing, 3.f) * rimColor;
    }
};
