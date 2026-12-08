module volume_hooks;
import slangkit_volume;
public struct Fade : IVolumeShaderHooks {
  [Range(0, 1)] [Label("Depth")] float depth;
  float3 tint;
  public override bool clip(VolumeSample s) { return s.texCoord.z < depth; }
  public override void opacity(inout VolumeSample s) { s.opacity *= 1.f - s.texCoord.z; }
  public override void color(inout VolumeSample s) { s.color *= tint; }
  public override void lit(inout VolumeSample s) { s.color += 0.1f * abs(s.gradient); }
  public override void output(inout VolumeResult r) { r.color.rgb = min(r.color.rgb, float3(r.color.a)); }
};
