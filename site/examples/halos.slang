// Depth halos: a dark margin around whatever is in front, which separates the
// strands of a tangle that shading alone runs together. The page draws the
// mesh as many times as `instances` says. The first is the surface; vertex()
// swells the others into shells, clip() keeps only their far sides, so a shell
// shows just outside the silhouette, and depth testing lets it cover only what
// is behind.

module halos;
import slangkit_hooks;

public struct Halos : IShaderHooks
{
    [Range(1, 24)] [Label("Instances")] uint instances;
    [Range(0, 0.2)] [Label("Halo width")] float width;
    [Range(0, 1)] [Label("Halo opacity")] float opacity;
    [Label("Halo color")] float3 haloColor;
    [Range(0, 1)] [Label("Fade with depth")] float fade;

    public override void vertex(inout VertexContext v)
    {
        v.positionMC.xyz += v.normalMC * width * float(v.instanceId) / float(max(instances, 2u) - 1u);
    }

    public override bool clip(inout FragmentContext f)
    {
        return f.instanceId == 0u || !f.frontFacing;
    }

    // More ambient light, so what a halo separates is not dark already.
    public override void color(inout FragmentContext f)
    {
        f.ambientColor = 0.6f * f.diffuseColor;
    }

    public override void output(inout FragmentContext f)
    {
        if (f.instanceId > 0u) {
            float away = float(f.instanceId) / float(instances);
            f.color    = float4(haloColor, opacity * (1.f - away * away));
            return;
        }
        // How far the fragment is behind the middle of the object, from the eye.
        float middle = mul(f.modelToClip, float4(0.f, 0.f, 0.f, 1.f)).w;
        float behind = smoothstep(-0.6f, 1.f, -f.positionVC.z - middle);
        f.color.rgb  = lerp(f.color.rgb, float3(0.3f, 0.36f, 0.45f), fade * behind);
    }
};
