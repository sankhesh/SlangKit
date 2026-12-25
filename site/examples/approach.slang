// Planning a way in. A corridor runs from an entry point on the head to a
// target inside it, and four hooks work on it together: clip() opens it,
// opacity() makes each tissue as visible as it needs to be and brings out the
// tissue within a safety margin of the corridor, color() paints that margin,
// and lit() marks the target. Move the entry and see what the path would cross.

module approach;
import slangkit_volume;

public struct Approach : IVolumeShaderHooks
{
    [Range(-1, 1)] [Label("Entry")] float3 entry;
    [Range(-0.6, 0.6)] [Label("Target")] float3 target;
    [Range(0.02, 0.4)] [Label("Corridor radius")] float radius;
    [Range(0, 0.3)] [Label("Safety margin")] float margin;
    [Label("Margin color")] float3 marginColor;
    [Range(0, 1)] [Label("Bone")] float bone;
    [Range(0, 0.2)] [Label("Brain")] float brain;
    [Range(0, 1)] [Label("Lesions")] float lesions;

    // How far a point is from the corridor's axis, which stops short of the target and goes on past
    // the entry.
    float fromAxis(float3 p)
    {
        float3 along = normalize(entry - target);
        float3 end   = target + 2.3f * radius * along;
        return length(p - end - max(dot(p - end, along), 0.f) * along);
    }

    public override bool clip(VolumeSample s)
    {
        return fromAxis(s.position) > radius;
    }

    public override void opacity(inout VolumeSample s)
    {
        float v   = s.normalized;
        s.opacity = v > 0.6f ? bone : v > 0.25f ? lesions : v > 0.1f ? brain : 0.f;
        if (v > 0.1f && fromAxis(s.position) < radius + margin)
            s.opacity = max(s.opacity, 0.25f);
    }

    public override void color(inout VolumeSample s)
    {
        float v = s.normalized;
        s.color = v > 0.6f    ? float3(0.93f, 0.89f, 0.8f)
                  : v > 0.25f ? float3(0.95f, 0.3f, 0.22f)
                              : float3(0.8f, 0.58f, 0.56f);
        if (fromAxis(s.position) < radius + margin)
            s.color = lerp(s.color, marginColor, 0.8f);
    }

    public override void lit(inout VolumeSample s)
    {
        bool lesion = s.normalized > 0.25f && s.normalized < 0.6f;
        if (lesion && distance(s.position, target) < radius)
            s.color = lerp(s.color, float3(1.f, 0.9f, 0.2f), 0.8f);
    }
};
