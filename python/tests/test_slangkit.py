# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

import struct
import subprocess
import sys
import unittest

import slangkit

PROGRAM = """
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
"""

DIM = """
module dim;
import slangkit_hooks;

public struct Dim : IShaderHooks
{
  [Range(0, 1)] [Label("Amount")] float amount;
  public override void lit(inout FragmentContext f) { f.color.rgb *= amount; }
};
"""

OPTIONS = dict(entry_points=["fragmentMain"], modules=[DIM], specializations={"IShaderHooks": "Dim"})


class SdkLayout(unittest.TestCase):
    def test_the_sdk_is_where_the_package_says(self):
        self.assertTrue(slangkit.skc().is_file())
        self.assertTrue((slangkit.cmake_dir() / "SlangKitConfig.cmake").is_file())
        self.assertTrue((slangkit.include_dir() / "SlangKit.h").is_file())
        self.assertTrue((slangkit.shader_dir() / "slangkit_hooks.slang").is_file())
        self.assertTrue(slangkit.library_dir().is_dir())
        self.assertTrue((slangkit.root() / "share" / "SlangKit" / "SlangKit.spdx.json").is_file())

    def test_the_module_prints_the_prefix(self):
        output = subprocess.run(
            [sys.executable, "-m", "slangkit", "--prefix"], capture_output=True, text=True, check=True
        ).stdout
        self.assertEqual(output.strip(), str(slangkit.root()))

    def test_slang_is_bundled(self):
        self.assertRegex(slangkit.slang_version(), r"^\d+\.\d+")


class Compile(unittest.TestCase):
    def test_wgsl_with_reflection(self):
        artifact = slangkit.compile_source(PROGRAM, **OPTIONS)
        self.assertEqual(artifact.target, "wgsl")
        self.assertIn("fn fragmentMain", artifact.wgsl)
        self.assertEqual(artifact.spirv, b"")
        block = next(b for b in artifact.bindings if b.name == "hookBlock")
        self.assertEqual((block.group, block.binding, block.kind, block.size_bytes), (0, 0, "uniform", 16))
        amount = next(f for f in block.fields if f.name == "hooks.amount")
        self.assertEqual((amount.scalar, amount.width, amount.runs, amount.offset, amount.size), ("float", 1, 1, 0, 4))
        self.assertEqual(
            [(a.name, a.arguments) for a in amount.attributes],
            [("Range", ["0", "1"]), ("Label", ["Amount"])],
        )

    def test_spirv(self):
        artifact = slangkit.compile_source(PROGRAM, target="spirv", **OPTIONS)
        self.assertEqual(artifact.wgsl, "")
        self.assertEqual(len(artifact.spirv) % 4, 0)
        self.assertEqual(struct.unpack("<I", artifact.spirv[:4])[0], 0x07230203)

    def test_the_default_implementation_needs_no_module(self):
        artifact = slangkit.compile_source(PROGRAM, entry_points=["fragmentMain"])
        self.assertIn("fn fragmentMain", artifact.wgsl)

    def test_a_broken_module_raises_with_diagnostics(self):
        broken = DIM.replace("f.color.rgb", "f.colour.rgb")
        with self.assertRaises(slangkit.CompileError) as raised:
            slangkit.compile_source(PROGRAM, **dict(OPTIONS, modules=[broken]))
        self.assertIn("colour", raised.exception.diagnostics)

    def test_an_unknown_target_is_rejected(self):
        with self.assertRaises(ValueError):
            slangkit.compile_source(PROGRAM, target="glsl")

    def test_parameter_schema(self):
        schema = slangkit.parameter_schema(PROGRAM, **OPTIONS)
        field = schema["blocks"][0]["fields"][0]
        self.assertEqual(field["name"], "hooks.amount")
        self.assertEqual(field["attributes"][0], {"name": "Range", "arguments": ["0", "1"]})


if __name__ == "__main__":
    unittest.main()
