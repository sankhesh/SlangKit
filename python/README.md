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

## Depend on it from another wheel

A package that ships a library linked against SlangKit, such as a VTK
wheel, can use the SlangKit in this package instead of carrying its own copy.
Both packages then share one SlangKit and one Slang, and an update to
`slangkit` reaches every package that uses it.

1. **Pin the minor version.** Until SlangKit 1.0, a minor release may change
   the ABI, so require `slangkit==0.1.*` and build against that same version.
2. **Point the library at the sibling package.** Packages install side by side
   in `site-packages`, so a library in `site-packages/<package>/` finds SlangKit
   through a relative rpath:

   ```cmake
   if(APPLE)
     set_target_properties(my_module PROPERTIES INSTALL_RPATH "@loader_path/../slangkit/lib")
   elseif(UNIX)
     set_target_properties(my_module PROPERTIES INSTALL_RPATH "$ORIGIN/../slangkit/lib")
   endif()
   ```

   Windows has no rpath. Instead, `import slangkit` adds the package's `bin`
   directory to the DLL search path, so import it before the module that
   needs SlangKit.
3. **Keep the repair tool from copying SlangKit into your wheel.** List the
   libraries with `auditwheel show`, `delocate-listdeps` or `delvewheel show`,
   then exclude them:
   - `auditwheel repair --exclude libSlangKit.so.0 --exclude 'libslang-compiler.so.*'`
   - `delocate-wheel --exclude libSlangKit --exclude libslang-compiler`
   - `delvewheel repair --no-dll "SlangKit.dll;<the slang DLLs in slangkit/bin>"`

`python/tests/test_dependent.py` builds a library this way and loads it.

The macOS wheels need macOS 26, the minimum that Slang's prebuilt macOS
libraries declare. A package that supports older macOS releases, as VTK's
wheels do, needs wheels built against a Slang compiled for those releases.
`tools/slang/build-slang.sh macos-aarch64` builds one for macOS 11.0, and
`macos-x86_64` for 10.15; build the wheel with
`MACOSX_DEPLOYMENT_TARGET` set to match and
`SKBUILD_CMAKE_DEFINE=FETCHCONTENT_SOURCE_DIR_SLANG_DIST=<that build>`.

## More

The [repository](https://github.com/sankhesh/SlangKit) has the full
documentation: the C++ API, the shared Slang modules, `skc`, and the
compatibility policy.

SlangKit is distributed under the BSD 3-Clause license. The wheels also
contain Slang's runtime libraries, under the Apache 2.0 license with LLVM
exceptions; both license texts are in `slangkit/share/SlangKit/licenses`.
