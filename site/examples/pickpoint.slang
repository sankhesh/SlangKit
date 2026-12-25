// Point picking: move the pointer over the surface to probe it. The page reads
// back the id of the mesh point nearest to the pointer and fills in its
// position. The module marks the point, draws rings at even distances from it
// as a ruler, and lights up everything within reach, as a tool that measures or
// paints on a surface would.

module pickpoint;
import slangkit_hooks;

public struct PickPoint : IShaderHooks
{
    uint   pickedPoint; // the point's id plus one, or 0
    float3 pickedPosition;
    [Range(0.005, 0.1)] [Label("Marker size")] float marker;
    [Label("Marker color")] float3 markerColor;
    [Range(0.05, 1.5)] [Label("Reach")] float reach;
    [Label("Reach color")] float3 reachColor;
    [Range(0.02, 0.5)] [Label("Ring spacing")] float spacing;

    public override void color(inout FragmentContext f)
    {
        if (pickedPoint == 0u)
            return;
        float away   = distance(f.positionMC, pickedPosition);
        float inside = 1.f - smoothstep(reach - 0.01f, reach, away);
        float ring   = 1.f - smoothstep(0.02f, 0.05f, abs(away - spacing * round(away / spacing)) / spacing);
        float3 tint  = lerp(reachColor, f.diffuseColor, 0.75f * away / reach);
        f.diffuseColor = lerp(f.diffuseColor, tint, inside);
        f.diffuseColor = lerp(f.diffuseColor, float3(0.05f), 0.8f * ring * inside);
        f.ambientColor = 0.4f * f.diffuseColor;
    }

    public override void output(inout FragmentContext f)
    {
        if (pickedPoint == 0u)
            return;
        float away = distance(f.positionMC, pickedPosition);
        float dot  = 1.f - smoothstep(0.85f * marker, marker, away);
        float edge = 1.f - smoothstep(1.25f * marker, 1.4f * marker, away);
        f.color.rgb = lerp(lerp(f.color.rgb, float3(1.f), edge), markerColor, dot);
    }
};
