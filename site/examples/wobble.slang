// vertex() runs in the vertex shader on the model's coordinates, before the
// renderer projects them. One module can hold vertex and fragment hooks, and
// both see the same parameters.

module wobble;
import slangkit_hooks;

public struct Wobble : IShaderHooks
{
    [Range(0, 0.25)] [Label("Amplitude")] float amplitude;
    [Range(1, 8)] [Label("Waves")] float waves;
    [Range(0, 6)] [Label("Speed")] float speed;
    [Label("Crest color")] float3 crestColor;
    float time;

    float wave(float v) { return sin(6.2831853f * waves * v + speed * time); }

    public override void vertex(inout VertexContext v)
    {
        v.positionMC.xyz += amplitude * wave(v.uv.y) * v.normalMC;
    }

    public override void color(inout FragmentContext f)
    {
        float crest = saturate(wave(f.uv.y));
        f.diffuseColor = lerp(f.diffuseColor, crestColor, crest * crest);
    }
};
