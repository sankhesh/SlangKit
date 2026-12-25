// A silhouette that glows past its own edge, the way an application marks what
// is selected. The page draws the mesh as many times as `instances` says.
// vertex() swells every copy but the first, and position() lays each one flat
// behind the object, a little in front of the one before. So a pixel gets a bit
// of light from every shell that covers it, and more the closer it is to the
// edge, without a second pass or an image filter.

module glow;
import slangkit_hooks;

public struct Glow : IShaderHooks
{
    float time;
    [Range(1, 48)] [Label("Instances")] uint instances;
    [Label("Glow color")] float3 glowColor;
    [Range(0, 0.4)] [Label("Spread")] float spread;
    [Range(0, 1)] [Label("Strength")] float strength;
    [Range(0, 1)] [Label("Pulse")] float pulse;
    [Range(0, 1)] [Label("Surface")] float surface;

    float beat() { return 1.f - pulse * (0.5f + 0.5f * sin(3.f * time)); }

    public override void vertex(inout VertexContext v)
    {
        v.positionMC.xyz += v.normalMC * spread * float(v.instanceId) / float(max(instances, 2u) - 1u);
    }

    // Shell by shell from the far plane, where only the background is. The divide by w gives every
    // point of a shell the very same depth, so where a shell overlaps itself it is drawn once.
    public override void position(inout VertexContext v)
    {
        if (v.instanceId > 0u)
            v.positionClip = float4(v.positionClip.xy / v.positionClip.w,
                                    0.9999f - 0.00001f * float(v.instanceId), 1.f);
    }

    public override void lit(inout FragmentContext f)
    {
        float facing = abs(dot(f.normalVC, normalize(-f.positionVC.xyz)));
        f.color.rgb  = surface * f.color.rgb + strength * beat() * pow(1.f - facing, 2.5f) * glowColor;
    }

    public override void output(inout FragmentContext f)
    {
        if (f.instanceId == 0u)
            return;
        // The outer shells add less, so the light falls off softly.
        float left = 1.f - float(f.instanceId) / float(instances);
        f.color    = float4(glowColor, saturate(4.f * strength * beat() * left / float(instances)));
    }
};
