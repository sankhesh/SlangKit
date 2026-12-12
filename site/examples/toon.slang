// A whole look in one hook: lit() quantizes the shaded color into bands and
// darkens the silhouette.

module toon;
import slangkit_hooks;

public struct Toon : IShaderHooks
{
    [Range(2, 8)] [Label("Bands")] float bands;
    [Range(0, 0.6)] [Label("Outline")] float outline;
    [Label("Outline color")] float3 outlineColor;

    public override void lit(inout FragmentContext f)
    {
        float level  = max(f.color.r, max(f.color.g, f.color.b));
        float banded = ceil(level * bands) / bands;
        f.color.rgb *= level > 0.f ? banded / level : 0.f;

        float facing = dot(f.normalVC, normalize(-f.positionVC.xyz));
        if (facing < outline)
            f.color.rgb = outlineColor;
    }
};
