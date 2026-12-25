// All eight surface hooks in one module, in the order the renderer calls them.
// Each has one slider, and 0 turns its hook off, so you can see what each one
// adds. clip() opens the shape, and color() tells the inside from the outside
// by which way the fragment faces.

module everyhook;
import slangkit_hooks;

public struct EveryHook : IShaderHooks
{
    float time;
    [Range(0, 0.2)] [Label("vertex: swell")] float swell;
    [Range(0, 0.5)] [Label("position: magnify")] float magnify;
    [Range(0, 1)] [Label("clip: open")] float open;
    [Range(0, 1)] [Label("color: map")] float map;
    [Range(0, 0.6)] [Label("normal: bumps")] float bumps;
    [Range(0, 1)] [Label("shadow: bands")] float bands;
    [Range(0, 1.5)] [Label("lit: rim")] float rim;
    [Range(0, 1)] [Label("output: vignette")] float vignette;

    // Moves the point in model coordinates.
    public override void vertex(inout VertexContext v)
    {
        float wave = sin(5.f * v.positionMC.y + 2.f * time) * sin(4.f * v.positionMC.x);
        v.positionMC.xyz += swell * wave * v.normalMC;
    }

    // Moves the projected point, here away from the center of the view.
    public override void position(inout VertexContext v)
    {
        v.positionClip.xy *= 1.f + magnify;
    }

    // Decides whether there is a fragment at all.
    public override bool clip(inout FragmentContext f)
    {
        return open == 0.f || f.positionMC.z < 1.f - open || f.positionMC.x < 0.f;
    }

    // Changes the colors that are about to be lit.
    public override void color(inout FragmentContext f)
    {
        float  value   = 0.5f + 0.5f * sin(4.f * f.positionMC.x) * cos(5.f * f.positionMC.y);
        float3 outside = lerp(float3(0.1f, 0.35f, 0.65f), float3(0.98f, 0.8f, 0.4f), value);
        float3 mapped  = f.frontFacing ? outside : float3(0.75f, 0.25f, 0.2f);
        f.diffuseColor = lerp(f.diffuseColor, mapped, map);
        f.ambientColor = 1.2f * f.diffuseColor;
    }

    // Changes the normal the light sees, without moving the surface.
    public override void normal(inout FragmentContext f)
    {
        f.normalVC = normalize(f.normalVC + bumps * sin(28.f * f.positionMC));
    }

    // Changes how much of each light arrives.
    public override void shadow(inout ShadowContext s)
    {
        s.visibility *= 1.f - bands * smoothstep(-0.2f, 0.2f, sin(16.f * s.positionVC.y));
    }

    // Changes the lit color.
    public override void lit(inout FragmentContext f)
    {
        float facing = abs(dot(f.normalVC, normalize(-f.positionVC.xyz)));
        f.color.rgb += rim * pow(1.f - facing, 3.f) * float3(0.4f, 0.75f, 1.f);
    }

    // Has the last word on what is written.
    public override void output(inout FragmentContext f)
    {
        float2 fromCenter = 2.f * f.fragCoord.xy / f.viewport - 1.f;
        f.color.rgb *= 1.f - vignette * saturate(dot(fromCenter, fromCenter));
    }
};
