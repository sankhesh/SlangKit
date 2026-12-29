# Changelog

Changes that a renderer using SlangKit could notice. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
the policy in [COMPATIBILITY.md](COMPATIBILITY.md).

SlangKit has no tagged release yet. Changes made before this file was started
are in the Git history.

## Unreleased

Module interfaces: shading 3.2, hooks 2.0, surface 2.1, volume 3.1, intersect 1.0.

### Added

- Physically based materials: `HostMaterial` and `MaterialSample` carry the
  occlusion, the reflectance of a dielectric (`specularF0`, `specularF90`)
  and of a metal at grazing angles (`metallicF90`), the anisotropy and a clear
  coat. `SurfaceSample` has the bitangent and the normal of the coat.
  `PhysicallyBasedLighting` shades them with the metallic and roughness model
  of glTF.
- `ILightingModel::environment()` shades with the light of the renderer's
  environment, an `EnvironmentSample` that `ISurfaceSource::environment()`
  gives. `LambertLighting` and `CookTorranceLighting` use it. By default, a
  source has no environment and a lighting model ignores it, so existing
  renderers and modules compute what they did. `specularOcclusion()` turns an
  ambient occlusion into one for reflections.
- `IMaterial::isHostDriven()` and `ILightingModel::isHostDriven()`, with
  defaults that return false. `HostDrivenMaterial` and the new
  `HostDrivenLighting` return true, so a renderer can keep its own material
  and lighting code for them. A renderer's own lighting type can return true
  too.
- `CompileOptions::moduleSources` supplies modules as source text by name.
  Unlike `modules`, a module is compiled only when the program imports it.
- Reflection reports the stages that use each binding (`stages`, a mask of
  `Stage` bits), the texel type and multisampling of textures, each binding's
  user attributes, the length of an array field (`count`) and whether a
  matrix is column-major (`columnMajor`). `Artifact::constants` lists the
  specialization constants with their ids.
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
  checksums and build provenance. The WebAssembly archives, for 32-bit and
  for 64-bit memory, are built with Emscripten 6.0.13 and need 6.0.6 or newer.
- The release workflow can keep the archives of one commit as a snapshot
  release, `snapshot-<date>-<commit>`, for a renderer's CI to download.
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
  Emscripten 6.0.6 and newer work too, although their runtime no longer has a
  function that Slang's libraries call. `find_package()` finds a 64-bit
  package from a renderer that sets `-m64` for C as well as C++.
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
- A `scatter()` hook in `IVolumeShaderHooks`, for the light a volume sample
  scatters toward the eye. A renderer builds a `VolumeScatter` for each light
  with `volumeScatter()` and calls `scatterLight()`, which runs the hook on
  the phase function's value and the light's transmittance.
  `henyeyGreenstein()` is the default phase function.
  `marchVolume()` shades through `IVolumeHooks::shadeSample()`, which is
  handed the `VolumeSample` and by default calls `shade()` as before.
  `kVolumeInterfaceRevision` is now 1, so a renderer that calls
  `scatterLight()` can require a module that has it. Both additions have
  defaults: existing modules and renderers compile and compute what they did,
  and `kVolumeInterfaceVersion` stays 3.
- Each interface module exports a revision next to its version, such as
  `kVolumeInterfaceRevision`. The version now counts only changes that can
  break existing code, and the revision counts additions. A shader requires
  the version it was written for and at least the revision it needs.
- `slangkit_version`, a module with the SlangKit version
  (`kSlangKitVersionMajor`, `kSlangKitVersionMinor`, `kSlangKitVersionPatch`)
  for a shader to report.
- Each section of this file records the interface version and revision of
  every module, and the `SlangKit.InterfaceVersions` test checks that line
  and that a release's version number follows it.
- The playground page has a second renderer, a volume ray caster, with
  examples for `IVolumeShaderHooks`.
- The playground has an example for every surface and volume hook, and
  examples for science (a field on a surface, uncertainty, an isosurface
  colored by height) and medicine (an x-ray look, focus and context, and a
  window, tissue classes and a cutaway on a head phantom). Its volume
  renderer has the phantom as a second dataset, and its surface renderer
  fills the fragment's model position, model-to-clip transform and viewport.
- Advanced playground examples: every surface hook in one module, hooks
  composed with a generic type, a lighting model with hooks, depth halos,
  depth color, a silhouette glow, cell and point picking, an ultrasound
  colored by depth and a surgical approach. A module on the page can also
  replace the other shading stages, such as `ILightingModel`. The surface
  renderer writes cell and point ids to a second target, draws instances and
  has a knot shape; the volume renderer has a heart valve echo as a third
  dataset.

### Changed

- The disk cache format is `SLANGKIT-CACHE-6`. Entries written by earlier
  versions are ignored and compiled again.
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
- On macOS, SlangKit downloads its own build of the pinned Slang release,
  for macOS 11.0 on arm64 and 10.15 on x86_64. Slang's macOS builds require
  macOS 26.
- A WebAssembly build with 64-bit memory (`-m64` or `-sMEMORY64`) downloads
  SlangKit's 64-bit build of the pinned Slang release, which Slang does not
  publish. It used to stop with an error unless given a Slang built from
  source.
- An install no longer includes Slang's unversioned library names
  (`libslang.so`, `libslang-compiler.so` and their macOS counterparts).
  SlangKit loads Slang by its versioned name, and Slang is not part of
  SlangKit's interface.
- `skc --replay` of a SPIR-V bundle writes the SPIR-V to `-o`. It used to
  write an empty file.
- Sources are formatted with VTK's clang-format configuration.
