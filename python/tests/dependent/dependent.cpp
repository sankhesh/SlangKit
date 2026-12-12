// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

#include <SlangKit.h>

#if defined(_WIN32)
#define DEPENDENT_EXPORT extern "C" __declspec(dllexport)
#else
#define DEPENDENT_EXPORT extern "C" __attribute__((visibility("default")))
#endif

DEPENDENT_EXPORT int compileDim()
{
  const char* program = R"(
import slangkit_hooks;

type_param H : IShaderHooks;
typealias Default_IShaderHooks = DefaultHooks;

[vk::binding(0, 0)] ConstantBuffer<HookBlock<H>> hookBlock;

[shader("fragment")]
float4 fragmentMain(float2 uv : UV) : SV_Target
{
  FragmentContext f = FragmentContext();
  hookBlock.hooks.lit(f);
  return f.color;
}
)";

  const char* dim = R"(
module dim;
import slangkit_hooks;

public struct Dim : IShaderHooks
{
  float amount;
  public override void lit(inout FragmentContext f) { f.color.rgb *= amount; }
};
)";

  slangkit::CompileOptions options;
  options.modules = { dim };
  options.specializations = { { "IShaderHooks", "Dim" } };
  slangkit::Compiler compiler;
  const slangkit::Artifact artifact = compiler.compileSource(program, { "fragmentMain" }, options);
  return artifact && !artifact.wgsl.empty() ? 0 : 1;
}
