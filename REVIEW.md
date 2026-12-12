# Review guide

What to check when reviewing a change to SlangKit. Automated reviewers read
this file too. [CONTRIBUTING.md](CONTRIBUTING.md) has the build and test
instructions; this page lists what a review should catch.

## Scope

- SlangKit is shared by VTK's WebGPU backend and anari-webgpu. Flag anything
  that encodes one renderer's bind group numbering, uniform layout, pipeline
  setup or naming.
- The library makes no WebGPU calls and needs no WebGPU headers. Only the
  header-only `SlangKitWebGPU.h` may refer to WebGPU.
- A change should remove code from more than one renderer or add a
  capability no single renderer would build alone. Question additions that
  serve one renderer.

## Compatibility

- A change to an installed header that alters the layout or signature of
  anything exported must increment `SLANGKIT_ABI_VERSION` in
  `CMakeLists.txt`.
- A change to a shared Slang interface or context struct that can break an
  existing implementation, or change what it computes, must increment that
  module's `k*InterfaceVersion`. Adding a method with a default
  implementation does not.
- Removed or renamed API, `skc` options, environment variables, schema fields
  and installed files need a line in `CHANGELOG.md`.
- No public header may include `slang.h` or expose a Slang type. Slang stays
  behind the pImpl and is linked privately.
- New public symbols need `SLANGKIT_EXPORT`. Nothing else should be exported.

## Correctness

- Uniform packing must follow the reflected offsets, sizes and strides. Check
  bounds on every write into a block, and check matrix and array strides.
- Cache keys must include every input that can change the output: source,
  target, defines, modules, specializations, entry points, whether
  reflection is on, the Slang version and the shared module sources. A new
  `CompileOptions` field that affects output must be added to the key, or
  the request must bypass the cache, as requests with search paths do.
- A change to the disk cache format must change the cache magic so older
  entries are ignored.
- The disk cache reader and the reproducer bundle reader parse files that may
  be truncated or corrupt. They must fail cleanly, without reading out of
  bounds. `tests/fuzz` has a libFuzzer target for each; a new reader needs
  one too.
- Diagnostics are returned in the `Artifact`. The library does not print.
- The build without Slang (`SLANGKIT_USE_SLANG=OFF`) and the
  `SLANGKIT_DISABLE_SLANG=1` path must keep working: precompiled programs are
  returned and everything else fails with a diagnostic.

## Shaders

- Shared modules must compile to both WGSL and SPIR-V.
- WGSL requires derivatives and implicit-level texture sampling to be in
  uniform control flow. tint reports violations; CI does not run tint yet, so
  ask whether the change was validated with tint locally.
- `import core` resolves to Slang's built-in module, not `slangkit_core`.
- `LightSample.irradiance` is irradiance in W/m² on a surface facing the
  light. A lighting model multiplies it by a BRDF.

## Build

- The C++ build must not require Python or any tool beyond CMake and a
  compiler.
- A new download needs a pinned version and a `URL_HASH`.
- The library must keep building with Emscripten, where it is a static
  library in a single-threaded module: no threads, no child processes and no
  dynamic loading in the library itself.
- Workflow changes pin actions by commit, set `persist-credentials: false`
  on checkout, and request the least `permissions` that work.

## Style

- Formatting is checked by CI with clang-format 18; do not comment on it.
- Comments are kept to a minimum. Flag comments that restate the code.
- US English spelling.
- Every change in behavior comes with a test.
