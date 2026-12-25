// A 3D ultrasound of a heart valve, seen from in front of it. An echo has no
// tissue classes to color, so the machines color it by depth instead: tan near
// the probe and blue far from it, which shows at once that the opening is a way
// through and not a dark patch. clip() crops the volume, opacity() sets the
// gain and drops the noise in the blood, and lit() puts the depth on.

module ultrasound;
import slangkit_volume;

public struct Ultrasound : IVolumeShaderHooks
{
    [Range(0, 1)] [Label("Gain")] float gain;
    [Range(0, 0.9)] [Label("Threshold")] float threshold;
    [Range(-1, 1)] [Label("Crop from the front")] float front;
    [Range(-1, 1)] [Label("Crop from the side")] float side;
    [Label("Near color")] float3 nearColor;
    [Label("Far color")] float3 farColor;
    [Range(0, 4)] [Label("Color changes at")] float start;
    [Range(0.1, 2)] [Label("Over a depth of")] float range;
    [Range(0, 1)] [Label("Depth color")] float amount;

    public override bool clip(VolumeSample s)
    {
        return s.position.z < front && s.position.x < side;
    }

    public override void opacity(inout VolumeSample s)
    {
        s.opacity = gain * smoothstep(threshold, threshold + 0.15f, s.normalized);
    }

    public override void lit(inout VolumeSample s)
    {
        float  depth = saturate((s.t - start) / range);
        float3 tint  = lerp(nearColor, farColor, smoothstep(0.f, 1.f, depth));
        float  light = dot(s.color, float3(0.3f, 0.59f, 0.11f));
        // Far tissue is also dimmer, as less of the sound comes back from it.
        s.color = lerp(s.color, 1.7f * light * tint * (1.f - 0.45f * depth), amount);
    }
};
