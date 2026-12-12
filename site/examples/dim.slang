// The smallest useful hook: one parameter, one insertion point.
// lit() runs after lighting, so this scales the shaded color.

module dim;
import slangkit_hooks;

public struct Dim : IShaderHooks
{
    [Range(0, 1)] [Label("Amount")] float amount;

    public override void lit(inout FragmentContext f)
    {
        f.color.rgb *= amount;
    }
};
