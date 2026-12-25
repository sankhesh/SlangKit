// A module can replace several stages at once. This one gives the renderer a
// lighting model, Gooch's for technical illustration, and hooks that draw the
// outline over it. Cool to warm light keeps the form readable where Phong goes
// black. The page selects each type for the interface it implements, as VTK
// does with SetSlangSpecialization(), and both sets of parameters are reflected.

module illustration;
import slangkit_shading;
import slangkit_hooks;

public struct Gooch : ILightingModel
{
    [Label("Cool color")] float3 coolColor;
    [Label("Warm color")] float3 warmColor;
    [Range(0, 1)] [Label("Surface color")] float surface;
    [Range(0, 1)] [Label("Highlight")] float highlight;

    public float3 direct(MaterialSample m, SurfaceSample s, LightSample light)
    {
        float  toward = 0.5f + 0.5f * dot(s.normal, light.direction);
        float3 tone   = lerp(coolColor, warmColor, toward);
        float3 bounce = reflect(-light.direction, s.normal);
        float  shine  = pow(max(dot(bounce, s.viewDir), 0.f), m.specularPower);
        return lerp(tone, tone * m.baseColor * 1.3f, surface) + highlight * shine;
    }
    public float3 ambient(MaterialSample m, SurfaceSample s, float3 ambientRadiance) { return float3(0.f); }
    public float3 resolve(float3 radiance, MaterialSample m) { return radiance; }
};

public struct Outline : IShaderHooks
{
    [Range(0, 0.8)] [Label("Outline")] float width;

    public override void lit(inout FragmentContext f)
    {
        float facing = abs(dot(f.normalVC, normalize(-f.positionVC.xyz)));
        f.color.rgb *= smoothstep(width - 0.06f, width + 0.06f, facing + 0.06f * step(width, 0.f));
    }
};
