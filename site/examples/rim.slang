// lit() sees the shaded color, so it can add light the model does not have.
// Here: a rim that brightens where the surface turns away from the eye.

module rim;
import slangkit_hooks;

public struct Rim : IShaderHooks
{
    [Label("Rim color")] float3 rimColor;
    [Range(0.5, 8)] [Label("Sharpness")] float sharpness;
    [Range(0, 3)] [Label("Strength")] float strength;

    public override void lit(inout FragmentContext f)
    {
        float3 toEye = normalize(-f.positionVC.xyz);
        float  rim   = pow(1.f - saturate(dot(f.normalVC, toEye)), sharpness);
        f.color.rgb += strength * rim * rimColor;
    }
};
