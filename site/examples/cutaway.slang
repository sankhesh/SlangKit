// clip() and color() together: cut the object with a plane that stays fixed
// to the camera, and paint the inside so the cut reads as a section.

module cutaway;
import slangkit_hooks;

public struct Cutaway : IShaderHooks
{
    [Range(-1.2, 1.2)] [Label("Plane position")] float plane;
    [Label("Inside color")] float3 insideColor;

    public override bool clip(inout FragmentContext f)
    {
        return f.positionVC.x < plane;
    }

    public override void color(inout FragmentContext f)
    {
        if (!f.frontFacing)
            f.diffuseColor = insideColor;
    }
};
