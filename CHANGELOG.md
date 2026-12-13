# Changelog

Changes that a renderer using SlangKit could notice. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
the policy in [COMPATIBILITY.md](COMPATIBILITY.md).

SlangKit has no tagged release yet. Changes made before this file was started
are in the Git history.

## Unreleased

### Added

- `planBindings()` plans read-only storage buffers (`StructuredBuffer`) as
  resources. `VertexContext` and `FragmentContext` carry the draw's
  `instanceId`, and `FragmentContext` the fragment's model position, the
  model-to-clip transform and the viewport size.
- Prebuilt Slang is downloaded for Linux aarch64 and Windows arm64 as well as
  the platforms supported before.
- An install includes the SlangKit and Slang licenses under
  `share/SlangKit/licenses`.
- An install includes `share/SlangKit/SlangKit.spdx.json`, an SPDX 2.3 SBOM
  that names the Slang release SlangKit was built with and its SHA-256 hash.
- A release workflow that builds an archive for each platform, with
  checksums and build provenance.
- `reflectionJson()` returns every reflected binding of an artifact as JSON.
- `skc --target spirv` writes SPIR-V, `skc --reflect-json` writes the
  bindings as JSON, and `skc --version` prints the SlangKit and Slang
  versions.
- A Python package, `slangkit`: one wheel per platform with the SDK, `skc`
  and a Python API to compile, reflect and read the parameter schema. Other
  wheels can link against the SlangKit it carries; see `python/README.md`.
- Emscripten builds include the Slang compiler, linked from Slang's released
  WebAssembly libraries, so a WebAssembly renderer can compile user modules
  at run time. Link such a renderer with `-sALLOW_MEMORY_GROWTH=1` and
  `-sSTACK_SIZE=1MB`. `SLANGKIT_USE_SLANG=OFF` keeps the earlier behavior.
- `slangkit.mjs`, a WebAssembly module with a JavaScript API to compile,
  reflect and pack parameters in a browser or in node.
- `tools/slang/build-slang.sh` and a Slang builds workflow compile Slang
  from source for 64-bit WebAssembly and for macOS 11.0 (arm64) and 10.15
  (x86_64), which Slang's releases do not cover.
- A playground page, published with GitHub Pages, where a WebGPU renderer
  compiles hooks in the browser and draws controls from their parameters.
- `tests/package` builds a consumer against an installed SlangKit.
- Contributor, security and compatibility documentation.
- A `shadow()` hook in `IShaderHooks`, which `shadeSurface()` runs on each
  light's `ShadowContext` from `ISurfaceSource::shadow()`.
  `kHooksInterfaceVersion` and `kSurfaceInterfaceVersion` are now 2.

### Changed

- The shared library exports only the `SLANGKIT_EXPORT` API. Symbols that
  were visible by accident are now hidden.
- The library has a `SOVERSION`, so its installed name changes to
  `libSlangKit.so.0` and `libSlangKit.0.dylib`. Consumers that copy the
  library by file name need the versioned name.
- `find_package(SlangKit 0.1)` accepts only 0.1.x while SlangKit is below
  1.0.
- The Slang download is verified against a SHA-256 hash.
- On Linux, SlangKit downloads Slang's glibc 2.28 builds, which also run on
  older distributions.
- An install no longer includes Slang's unversioned library names
  (`libslang.so`, `libslang-compiler.so` and their macOS counterparts).
  SlangKit loads Slang by its versioned name, and Slang is not part of
  SlangKit's interface.
- `skc --replay` of a SPIR-V bundle writes the SPIR-V to `-o`. It used to
  write an empty file.
- Sources are formatted with VTK's clang-format configuration.
