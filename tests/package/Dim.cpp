// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

#include <SlangKit.h>

#include <cstdint>
#include <iostream>
#include <vector>

int main()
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
  f.uv = uv;
  hookBlock.hooks.color(f);
  f.color = float4(f.diffuseColor, f.opacity);
  hookBlock.hooks.lit(f);
  hookBlock.hooks.output(f);
  return f.color;
}
)";

  const char* userModule = R"(
module dim;
import slangkit_hooks;

public struct Dim : IShaderHooks
{
  [Range(0, 1)] [Label("Amount")] float amount;
  public override void lit(inout FragmentContext f) { f.color.rgb *= amount; }
};
)";

  slangkit::Compiler compiler;
  if (!slangkit::Compiler::slangAvailable())
  {
    std::cout << "Slang is not available; nothing to compile\n";
    return 0;
  }

  slangkit::CompileOptions options;
  options.modules = { userModule };
  options.specializations = { { "IShaderHooks", "Dim" } };
  options.reflect = true;

  slangkit::Artifact artifact = compiler.compileSource(program, { "fragmentMain" }, options);
  if (!artifact)
  {
    std::cerr << artifact.diagnostics;
    return 1;
  }

  slangkit::BindingPlan plan =
    slangkit::planBindings(artifact, [](const slangkit::ReflectedBinding&) { return false; });

  bool packed = false;
  for (const auto& block : plan.blocks)
  {
    if (const slangkit::UniformField* field = slangkit::findField(block, "hooks.amount"))
    {
      float amount = 0.5f;
      std::vector<uint8_t> bytes = slangkit::blockBytes(block);
      packed = slangkit::pack(*field, { slangkit::ScalarType::Float32, 1, 1, &amount }, bytes) ==
        slangkit::PackStatus::Packed;
    }
  }
  if (!packed || artifact.wgsl.empty())
  {
    std::cerr << "hooks.amount was not packed or no WGSL came back\n";
    return 1;
  }
  return 0;
}
