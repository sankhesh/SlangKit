// Cell picking: move the pointer over the surface. The renderer writes the id
// of the cell at every pixel to a second target, as VTK's hardware selector
// does, and the page reads the one under the pointer into `pickedCell`. The ids
// come from what was drawn, so they stay right on a surface that vertex() moves
// and clip() cuts, where a ray cast against the original mesh would miss.

module pickcell;
import slangkit_hooks;

public struct PickCell : IShaderHooks
{
    float time;
    uint  pickedCell; // the cell's id plus one, or 0
    [Label("Picked color")] float3 pickedColor;
    [Range(0, 0.25)] [Label("Wave")] float wave;
    [Range(0, 1)] [Label("Cut")] float cut;
    [Range(0, 1)] [Label("Facets")] float facets;

    bool picked(FragmentContext f)
    {
        return pickedCell > 0u && f.instanceId == 0u && f.cellId == pickedCell - 1u;
    }

    public override void vertex(inout VertexContext v)
    {
        float3 p = v.positionMC.xyz;
        v.positionMC.xyz += wave * sin(4.f * p.y + 1.5f * time) * v.normalMC;
    }

    public override bool clip(inout FragmentContext f)
    {
        return f.positionMC.z < 1.2f - 1.2f * cut || f.positionMC.y < 0.f;
    }

    public override void color(inout FragmentContext f)
    {
        if (!f.frontFacing)
            f.diffuseColor = float3(0.35f, 0.42f, 0.55f);
        if (picked(f))
            f.diffuseColor = pickedColor;
        f.ambientColor = 0.5f * f.diffuseColor;
    }

    // One normal for the whole cell, so you can see the cells.
    public override void normal(inout FragmentContext f)
    {
        float3 flat = normalize(cross(ddx(f.positionVC.xyz), ddy(f.positionVC.xyz)));
        flat *= dot(flat, f.normalVC) < 0.f ? -1.f : 1.f;
        f.normalVC = normalize(lerp(f.normalVC, flat, facets));
    }

    public override void lit(inout FragmentContext f)
    {
        if (picked(f))
            f.color.rgb = max(f.color.rgb, 0.85f * pickedColor);
    }
};
