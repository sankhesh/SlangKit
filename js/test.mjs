// Copyright 2026 Sankhesh Jhaveri
// SPDX-License-Identifier: BSD-3-Clause

import { pathToFileURL } from "node:url";

const { default: createSlangKit } = await import(pathToFileURL(process.argv[2]).href);
const sk = await createSlangKit();

let failures = 0;
function check(condition, what) {
  if (!condition) {
    console.error(`FAILED: ${what}`);
    ++failures;
  }
}

const program = `
import slangkit_hooks;

type_param H : IShaderHooks;
typealias Default_IShaderHooks = DefaultHooks;

struct Scene { float4x4 modelToClip; };
[vk::binding(0, 0)] ConstantBuffer<Scene> scene;
[vk::binding(0, 1)] ConstantBuffer<HookBlock<H>> hookBlock;

[shader("fragment")]
float4 fragmentMain(float2 uv : UV) : SV_Target
{
  FragmentContext f = FragmentContext();
  f.uv = uv;
  hookBlock.hooks.color(f);
  f.color = float4(f.diffuseColor, f.opacity) * scene.modelToClip[0][0];
  hookBlock.hooks.lit(f);
  hookBlock.hooks.output(f);
  return f.color;
}
`;

const tint = `
module tint;
import slangkit_hooks;

public struct Tint : IShaderHooks
{
  [Range(0, 1)] [Label("Amount")] float amount;
  float3 color;
  public override void lit(inout FragmentContext f) { f.color.rgb *= amount * color; }
};
`;

const request = {
  source: program,
  entryPoints: ["fragmentMain"],
  modules: [tint],
  specializations: { IShaderHooks: "Tint" },
  hostOwned: ["scene"],
};

check(/^\d+\.\d+\.\d+$/.test(sk.version()), "version");
check(/^\d+\.\d+/.test(sk.slangVersion()), "slangVersion");
check(sk.libraryModules().includes("slangkit_hooks"), "libraryModules");
check(sk.librarySource("slangkit_hooks").includes("IShaderHooks"), "librarySource");

const compiler = new sk.Compiler();

const wgsl = compiler.compile(request);
check(wgsl.ok && wgsl.wgsl.includes("fn fragmentMain"), "WGSL");
check(wgsl.spirv.length === 0, "a WGSL result holds no SPIR-V");
check(wgsl.bindings.some((b) => b.name === "scene" && b.kind === "uniform"), "bindings");
check(wgsl.schema.blocks.length === 1 && wgsl.schema.blocks[0].name === "hookBlock",
  "host-owned bindings stay out of the schema");

const block = wgsl.schema.blocks[0];
const amount = block.fields.find((f) => f.name === "hooks.amount");
const color = block.fields.find((f) => f.name === "hooks.color");
check(amount && amount.attributes[0].name === "Range" && amount.attributes[1].arguments[0] === "Amount",
  "attributes");

const packed = sk.packBlock(block, { "hooks.amount": 0.5, "hooks.color": [1, 0.25, 0], "hooks.missing": 1 });
const view = new DataView(packed.bytes.buffer, packed.bytes.byteOffset, packed.bytes.byteLength);
check(packed.bytes.length === block.sizeBytes, "the packed block has the reflected size");
check(view.getFloat32(amount.offset, true) === 0.5, "a scalar is packed at its offset");
check(view.getFloat32(color.offset + 4, true) === 0.25, "a vector is packed at its offset");
check(packed.problems.length === 1 && packed.problems[0].name === "hooks.missing" &&
  packed.problems[0].status === "no-field", "an unknown name is reported");
check(sk.packBlock(block, { "hooks.amount": [1, 2, 3, 4, 5] }).problems[0].status === "shape-mismatch",
  "a value wider than its field is reported");

const spirv = compiler.compile({ ...request, target: "spirv" });
check(spirv.ok && spirv.wgsl === "" && spirv.spirv.length % 4 === 0, "SPIR-V");
check(new DataView(spirv.spirv.buffer, spirv.spirv.byteOffset).getUint32(0, true) === 0x07230203,
  "the SPIR-V magic number");

const broken = compiler.compile({ ...request, modules: [tint.replace("f.color.rgb", "f.colour.rgb")] });
check(!broken.ok && broken.diagnostics.includes("colour"), "a broken module fails with diagnostics");

check(!compiler.compile({ ...request, target: "glsl" }).ok, "an unknown target is rejected");
check(compiler.compile({ source: program, entryPoints: ["fragmentMain"] }).ok,
  "the default implementation needs no module");

compiler.delete();

if (failures) {
  process.exit(1);
}
console.log("slangkit.mjs: all checks passed");
