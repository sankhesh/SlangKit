# SlangKit

SlangKit brings typed shader customization to WebGPU renderers. Write a
material, a lighting model or a shader hook in
[Slang](https://shader-slang.org); SlangKit compiles the program to WGSL or
SPIR-V and reflects the layouts a renderer needs to bind its resources.

This package carries the SlangKit SDK and a small Python API:

- the SlangKit shared library with the Slang runtime it needs, its headers
  and its CMake package, so a C++ project can build against it;
- `skc`, the command line compiler;
- `slangkit.compile_source()`, `compile_file()` and `parameter_schema()`,
  which run `skc` and return its results as Python objects.

## Compile and reflect

```python
import slangkit

artifact = slangkit.compile_source(
    program,
    entry_points=["fragmentMain"],
    modules=[dim_module],
    specializations={"IShaderHooks": "Dim"},
)

print(artifact.wgsl)
for binding in artifact.bindings:
    print(binding.group, binding.binding, binding.name, binding.kind)
    for field in binding.fields:
        print("  ", field.name, field.type, field.offset, field.size)
```

A compile error raises `slangkit.CompileError`, whose `diagnostics` hold
Slang's message. Pass `target="spirv"` for SPIR-V, which comes back as
`artifact.spirv`.

## Build a C++ project against it

```sh
pip install slangkit
cmake -S . -B build -DCMAKE_PREFIX_PATH="$(python -m slangkit --prefix)"
```

```cmake
find_package(SlangKit 0.1 REQUIRED)
target_link_libraries(my_renderer PRIVATE SlangKit::SlangKit)
```

Projects built with scikit-build-core find the package without the
`CMAKE_PREFIX_PATH` argument once `slangkit` is in their build requirements.

At run time the renderer has to find `libSlangKit` and the Slang libraries
next to it, in `slangkit.library_dir()` (`bin` under `slangkit.root()` on
Windows).

## More

The [repository](https://github.com/sankhesh/SlangKit) has the full
documentation: the C++ API, the shared Slang modules, `skc`, and the
compatibility policy.

SlangKit is distributed under the BSD 3-Clause license. The wheels also
contain Slang's runtime libraries, under the Apache 2.0 license with LLVM
exceptions; both license texts are in `slangkit/share/SlangKit/licenses`.
