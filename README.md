# SlangKit

[![CI](https://github.com/sankhesh/SlangKit/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/sankhesh/SlangKit/actions/workflows/ci.yml)
[![CodeQL](https://github.com/sankhesh/SlangKit/actions/workflows/codeql.yml/badge.svg?branch=main)](https://github.com/sankhesh/SlangKit/actions/workflows/codeql.yml)
[![License](https://img.shields.io/badge/license-BSD--3--Clause-blue.svg)](LICENSE)

SlangKit brings typed shader customization to WebGPU renderers. Write a
material, try a new lighting model, or add a shader hook in
[Slang](https://shader-slang.org); SlangKit compiles the program to WGSL or
SPIR-V and reflects the layouts your renderer needs to bind its resources.

Materials, lighting models, normal and vertex modifiers, and shader hooks
share explicit interfaces. The compiler checks your implementation, while
reflection exposes its parameters for uniform packing and application
controls. Start with a color adjustment, then explore your own materials
and lighting models.

The [playground](https://sankhesh.github.io/SlangKit/) runs SlangKit and the
Slang compiler in the browser: edit a hook and watch a WebGPU renderer pick
it up, with controls drawn from the hook's reflected parameters. It has a
surface renderer and a volume ray caster, an example for every hook of each,
examples for scientific and medical visualization, such as isosurfaces,
uncertainty, and a radiologist's window on a head phantom, and advanced ones
that combine hooks for depth halos, a glowing silhouette, cell and point
picking, and ultrasound colored by depth.

Two renderers use it:

- VTK's WebGPU backend. The integration is under review as a series of merge
  requests; [ARCHITECTURE.md](ARCHITECTURE.md) describes it.
- [anari-webgpu](https://github.com/sankhesh/anari-webgpu), an ANARI device on
  WebGPU.

VTK and anari-webgpu share these interfaces and the same surface shading
sequence, so compatible materials and hooks can move between renderers. Each
renderer keeps control of its own pipelines and GPU resources.

The compiled library makes no WebGPU calls and needs no WebGPU headers.
Your renderer creates shader modules, bind groups and pipelines through its
own WebGPU implementation, making SlangKit easy to fit into an existing
rendering backend.

> **Note:** SlangKit is at version 0.1.0, and its API may change before 1.0.
> [COMPATIBILITY.md](COMPATIBILITY.md) describes what is versioned and how.
> Slang's WGSL target is
> [marked experimental](https://github.com/shader-slang/slang#readme) upstream.

## What it provides

Go from a user-defined shader type to compiled code, reflected parameters
and packed uniform data with one library:

| Piece | API | What it does |
| --- | --- | --- |
| Compile | `Compiler::compileSource()`, `compileProgram()` | Slang to WGSL or SPIR-V, with defines, search paths and user modules. `modules` links every module given, `moduleSources` supplies a module by name only when the program imports it (the key is the module name, without `-`). Diagnostics come back as text in the `Artifact`, never printed |
| Specialize | `CompileOptions::specializations` | Interface name to type name. An interface left out uses the program's `Default_<Interface>` typealias |
| Reflect | `CompileOptions::reflect`, `Artifact::bindings`, `Artifact::constants` | Every binding with its group, kind, size, attributes and the stages that use it; uniform fields with offsets, scalar types, shapes, array lengths, matrix layout and `[Range]`/`[Label]` attributes; texture view dimensions, texel types and multisampling; specialization constants with their ids |
| Plan and pack | `planBindings()`, `findField()`, `blockBytes()`, `pack()`, `unmatched()`, `parameterSchema()`, `reflectionJson()` | The blocks and resources the renderer doesn't own, packed from reflection, a JSON schema a UI can build controls from, and every reflected binding as JSON for other tools. The JSON leaves out stages, texel types, multisampling, array lengths, matrix layout, the attributes of a binding and specialization constants, which are in the `Artifact` |
| Precompile | `Program::precompiled` | A matching artifact returned without starting Slang when defines, user modules, specializations and search paths are empty and reflection is disabled |
| Cache | `setCacheDirectory()` | Memory and optional disk caches for eligible requests, keyed on compilation inputs, the Slang version and shared-module source hash. Requests with search paths bypass both caches |
| Reproduce | `setDumpDirectory()`, `SLANGKIT_DUMP_DIR`, `skc` | Capture compiler requests, including cache hits and failures on the dump path, for replay outside the renderer. Precompiled returns bypass dumping |
| WebGPU helper | `SlangKitWebGPU.h` | Header-only `createShaderModule()` for renderers that link WebGPU directly |

Slang sits behind a pImpl: no header includes `slang.h`, and the library links
Slang privately.

## The shared Slang modules

The shared modules give you the building blocks for custom shading, from a
single hook to a complete material or lighting model. They are embedded in
the library and available by import name. Their sources are also installed
under `share/SlangKit/shaders`, and `Compiler::writeLibraryModules()` writes
them to a directory for editors and other tools.

| Module | Contents |
| --- | --- |
| `slangkit_shading` | `IMaterial`, `ILightingModel`, `INormalModifier`, `ISurfaceOutput`, `IVertexModifier`, their sample structs, and defaults: `HostDrivenMaterial`, `HostDrivenLighting`, `PhongLighting`, `LambertLighting`, `CookTorranceLighting`, `GeometricNormal`, `StandardOutput`, `IdentityVertex`. `isHostDriven()` on a material or lighting model tells a renderer to keep its own code for that stage |
| `slangkit_hooks` | `IShaderHooks` (`vertex`, `position`, `clip`, `color`, `normal`, `shadow`, `lit`, `output`, each a no-op unless overridden), `VertexContext`, `FragmentContext`, `ShadowContext`, `DefaultHooks`, `HookBlock<H>` |
| `slangkit_surface` | `ISurfaceSource` and the shading sequence both renderers share: `shadeVertex()`, `shadeSurface()` |
| `slangkit_volume` | `IVolumeSampler`, `ITransferFunction`, `IMacrocells`, `IVolumeHooks` and `marchVolume()`, a single volume ray march with every blend mode, empty-space skipping and intensity projection pruning; `IVolumeShaderHooks` (`clip`, `opacity`, `color`, `scatter`, `lit`, `output`, each a no-op unless overridden), `VolumeSample`, `VolumeScatter`, `DefaultVolumeShaderHooks` and `VolumeHookBlock<H>`, with which a user's module changes the samples of the march; `henyeyGreenstein()`, `volumeScatter()` and `scatterLight()` for the light a sample scatters toward the eye; plus ray setup, opacity correction, VTK's volume lighting and `classifyCell()` for macrocell classification |
| `slangkit_intersect` | `Ray`, `Hit`, `pixelToNdc()` and `unprojectRay()`, which builds a ray through a pixel from the near to the far plane; closest-hit `intersectSphere()`, `intersectCone()`, `intersectDisc()`, `intersectCappedCone()` and `intersectCurveSegment()` for ray-cast spheres, cylinders, cones and tubes |
| `slangkit_attributes` | `[Range]` and `[Label]`, which reach the parameter schema without changing the shader |
| `slangkit_core` | `PI`, Reinhard tone mapping and gamma helpers |
| `slangkit_version` | `kSlangKitVersionMajor`, `kSlangKitVersionMinor` and `kSlangKitVersionPatch`, the SlangKit that compiles the shader |

`IVolumeHooks` is the renderer's side of a volume march: what it hides, how it
lights a sample and its isosurface values. `IVolumeShaderHooks` is the user's
side, the volume counterpart of `IShaderHooks`. `marchVolume()` takes one of
each and calls the user's hooks on a `VolumeSample`:

| Method | Runs | Changes |
| --- | --- | --- |
| `clip()` | Before a sample is read, in every blend mode; `false` skips it | — |
| `opacity()` | After the opacity transfer function, before the opacity is corrected for the step | `opacity` |
| `color()` | After the color transfer function, on samples that are not transparent | `color` |
| `scatter()` | For each light on a sample, in a renderer that lights with `scatterLight()` | `VolumeScatter.phase` and `transmittance` |
| `lit()` | After lighting | `color` |
| `output()` | Once per ray that the volume covers | `VolumeResult.color` |

`opacity()`, `color()` and `lit()` run on the samples of a composite march and
on the crossings of an isosurface. A march that skips empty space leaves out the
cells its transfer function empties before any hook runs, so `opacity()` cannot
make those visible. With `VolumeMarch.skipEmpty`, a maximum or minimum intensity
projection steps over the cells that cannot move the value its ray is sure to
reach; a `clip()` can hide the samples that value counts on, so leave
`skipEmpty` off for a projection whose hooks clip. An isosurface is found
between two samples that `clip()` both keeps, so none is drawn across the
samples it rejects. `color()` and `lit()` change
the color only: what they write to `opacity` is not used.
`VolumeSample.gradient` is the scalar gradient when the
march computed one for lighting or for gradient opacity, and zero otherwise.

`marchVolume()` leaves the lighting of a sample to the renderer's
`IVolumeHooks`, so `scatter()` is the one hook the renderer calls itself. The
march calls `IVolumeHooks::shadeSample()` with the `VolumeSample` as `color()`
left it and the gradient to light it by. Its default calls `shade()` with the
color, the texture coordinate and that gradient, which is all that gradient
shading needs; a renderer that scatters overrides `shadeSample()` to have the
sample itself. There it builds a
`VolumeScatter` for each light with `volumeScatter()`: the sample, the unit
directions from it to the light and to the eye, and the anisotropy of the
renderer's own phase function. `cosine` is the cosine of the angle the light
turns through to reach the eye, 1 where it carries straight on. `phase` is how
much of the light the sample sends that way, relative to a medium that scatters
evenly in all directions. It starts as `henyeyGreenstein()` of the two, which
is the Henyey-Greenstein phase function times 4π, so it is 1 at an anisotropy
of 0. The renderer sets `transmittance`, the fraction of the light that reaches
the sample, and calls `scatterLight()`. That runs the hook and returns `phase`
times `transmittance`, with `phase` kept at 0 or above and `transmittance`
between 0 and 1. A user's module can replace the phase function, or deepen,
lift or drop the shadows inside the volume. A renderer that stands in for light
scattered more than once calls `scatterLight()` again with `order` 1 and up,
which tells a module those apart from light that comes straight from the
source.

A light reaches a lighting model as `LightSample.irradiance`, the
irradiance in W/m² on a surface facing it. A lighting model multiplies it by
a BRDF, so a Lambertian model divides it by π, as `LambertLighting` does;
`PI` comes from `slangkit_core`.

`shadeSurface()` asks the renderer for the shadow of each light with
`ISurfaceSource::shadow()`, which returns a `ShadowContext`: the shaded point,
the light, and `visibility`, the fraction of the light that reaches the point.
A renderer with shadow maps sets `mapped`, `shadowCoord` and `visibility`; the
default leaves the light unshadowed. The `shadow()` hook then runs on that
context, before the lighting model sees the light, so a user's module can
soften, tint by strength, or drop the shadows of the renderer.

Each interface module exports two constants, such as
`kVolumeInterfaceVersion` and `kVolumeInterfaceRevision`. The version is
incremented when a change can break existing code or change what it computes,
and the revision when a module only gains something. A shader requires the
version it was written for and at least the revision it needs;
[COMPATIBILITY.md](COMPATIBILITY.md) has the rules. `slangkit_version` exports
the version of SlangKit itself, for a shader to report.

The intersection functions take a ray with a unit direction and keep the
closest hit: each one updates `Hit` only when it finds a hit nearer than both
`Hit.t` and `Ray.tMax`, and returns whether it did. `unprojectRay()` expects
WebGPU's clip space, with depth from 0 at the near plane to 1 at the far
plane.

## Build and try it

SlangKit needs CMake 3.21 or newer and a C++17 compiler. It looks for Slang
with `find_package(Slang)`; if that fails, CMake downloads the Slang 2026.13.1
release and verifies its SHA-256 hash. On macOS it downloads SlangKit's own
build of that release, which runs on macOS 11.0 (arm64) and 10.15 (x86_64),
where Slang's requires macOS 26. Prebuilt Slang is available for the
platforms CI builds and tests on every pull request:

| Platform | Architectures | Compiler in CI |
| --- | --- | --- |
| Linux | x86_64, aarch64 | GCC, and Clang with sanitizers |
| macOS | arm64, x86_64 | Apple Clang |
| Windows | x86_64, arm64 | MSVC |

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
ctest --test-dir build
cmake --install build --prefix /path/to/install
```

The install holds the headers, the shared library with the Slang runtime it
needs, `skc`, the CMake package, the shared module sources, both licenses
under `share/SlangKit/licenses`, and an SPDX SBOM,
`share/SlangKit/SlangKit.spdx.json`, that names the Slang release it was
built with.

| Option | Default | Effect |
| --- | --- | --- |
| `SLANGKIT_USE_SLANG` | `ON` | `OFF` builds the library without the Slang compiler, so only precompiled programs are available |
| `SLANGKIT_BUILD_TOOLS` | `ON` when top level | Builds `skc` (needs Slang) |
| `SLANGKIT_BUILD_TESTING` | `ON` when top level | Builds the tests |
| `SLANGKIT_TINT_EXECUTABLE` | `tint` on `PATH` | The tint that `skc` uses to validate WGSL, and that two extra tests use |
| `SLANGKIT_BUILD_JS` | `ON` when top level, on Emscripten | Builds `slangkit.mjs`, the WebAssembly module with a JavaScript API |
| `FETCHCONTENT_SOURCE_DIR_SLANG_DIST` | | An extracted Slang release to use instead of downloading one |

## Build for WebAssembly

SlangKit builds with Emscripten, and the Slang compiler comes with it: a
renderer compiled to WebAssembly can compile a user's hook in the browser,
the same way it does on the desktop.

```sh
emcmake cmake -S . -B build-wasm -DCMAKE_BUILD_TYPE=Release
cmake --build build-wasm
ctest --test-dir build-wasm
cmake --install build-wasm --prefix /path/to/install-wasm
```

CMake downloads Slang's WebAssembly libraries for the same Slang release and
verifies their hash. On Emscripten SlangKit is a static library, and the
install includes Slang's static libraries, which the `SlangKit::SlangKit`
target passes on to the link. The tests run in node.

A renderer finds the package through `SlangKit_DIR`, because Emscripten's
toolchain file keeps `CMAKE_PREFIX_PATH` inside its own sysroot:

```sh
emcmake cmake -S . -B build -DSlangKit_DIR=/path/to/install-wasm/lib/cmake/SlangKit
```

Three things have to match between SlangKit, Slang's libraries and the
renderer, because they end up in one WebAssembly module:

- **Exceptions.** Slang's libraries use WebAssembly exceptions
  (`-fwasm-exceptions`) with the legacy encoding, which is Emscripten's
  default. `SlangKit::SlangKit` adds `-fwasm-exceptions` to the link.
- **Memory model.** Slang's libraries are single-threaded, so configuring
  with `-pthread` stops with an error. CMake downloads 32-bit or 64-bit
  libraries to match the build.
- **Emscripten version.** Slang 2026.13.1 builds its libraries with
  Emscripten 6.0.0. SlangKit links them with newer versions too, and CI tests
  6.0.0 and 6.0.13. Build SlangKit with the version that builds the renderer.

VTK's default WebAssembly build uses these same settings, so it can link
SlangKit as it is.

Slang publishes only 32-bit WebAssembly libraries. For a build with 64-bit
memory (`-m64`, or the older `-sMEMORY64`), such as VTK's 64-bit build,
CMake downloads libraries that SlangKit builds from the same Slang release
with `tools/slang/build-slang.sh`:

```sh
emcmake cmake -S . -B build-wasm64 -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_CXX_FLAGS=-m64 -DCMAKE_EXE_LINKER_FLAGS=-m64
```

The tests of a 64-bit build need node 24 or newer, and emsdk 6.0.0 installs
node 22. `emsdk install node-24.7.0-64bit` followed by
`emsdk activate 6.0.0 node-24.7.0-64bit` adds a newer one that `emcmake`
then uses.

For Slang releases before 2026.16, which treat every WebAssembly target as
32-bit, the script also applies a one-line fix to `slang.h`. To build those
libraries yourself, which takes about 15 minutes, run
`tools/slang/build-slang.sh wasm64 2026.13.1 <dir>` after sourcing
`emsdk_env.sh`, and configure SlangKit with
`-DFETCHCONTENT_SOURCE_DIR_SLANG_DIST=<dir>`.

Threaded builds (`-pthread`) are not covered yet.

The compiler adds about 22 MB to the module, or 9.5 MB compressed with gzip.
Link with `-sALLOW_MEMORY_GROWTH=1`; a compile needs more than Emscripten's
default 16 MB. Link with `-sSTACK_SIZE=1MB` as well. Slang recurses deeply
while it compiles, and Emscripten's default stack of 64 KB leaves little
room: a 64-bit build of Slang's development version overflows it.
`SLANGKIT_USE_SLANG=OFF` still builds the small library that serves only
precompiled programs.

### Use it from JavaScript

`site/` holds the playground, a page with two small WebGPU renderers that use
this module: `host.slang` shades a surface and `volume.slang` marches a volume.
Its examples are in `site/examples`, listed with their parameter values in
`index.json`, and the `SlangKit.SiteExamples` test compiles each one.
`cmake --build build-wasm --target SlangKitSite` puts the page and the module
together in `build-wasm/site`; serve that directory with any static file
server, for example `python -m http.server -d build-wasm/site`.

The build also produces `slangkit.mjs` and `slangkit.wasm`, installed with
their TypeScript declarations under `share/SlangKit/js`. They give a web
page, or a renderer written in JavaScript, the compiler, the reflection and
the parameter packing:

```js
import createSlangKit from "./slangkit.mjs";

const sk = await createSlangKit();
const compiler = new sk.Compiler();
const result = compiler.compile({
  source: program,
  entryPoints: ["fragmentMain"],
  modules: [userModule],
  specializations: { IShaderHooks: "Dim" },
  hostOwned: ["scene"],
});
if (!result.ok) throw new Error(result.diagnostics);

const shader = device.createShaderModule({ code: result.wgsl });
const block = result.schema.blocks[0];
const { bytes } = sk.packBlock(block, { "hooks.amount": 0.5 });
device.queue.writeBuffer(uniformBuffer, 0, bytes);
```

`result.bindings` lists every reflected binding, and `result.schema` lists
the blocks and resources the renderer fills for the user, with each field's
type, layout and attributes such as `[Range]`. Call `compiler.delete()` when
done; a compiler keeps every module it has compiled.

## Add SlangKit to your renderer

```cmake
find_package(SlangKit 0.1 REQUIRED)
target_link_libraries(my_renderer PRIVATE SlangKit::SlangKit)
```

Until 1.0 a version request matches only its own minor version, so this
accepts 0.1.x.

Or fetch it at a commit, as anari-webgpu does:

```cmake
include(FetchContent)
FetchContent_Declare(SlangKit
  GIT_REPOSITORY https://github.com/sankhesh/SlangKit.git
  GIT_TAG <commit>)
FetchContent_MakeAvailable(SlangKit)
```

## Use it from Python

The `slangkit` Python package carries the same SDK (the library with its
Slang runtime, headers, CMake package and `skc`) in one wheel per platform,
for any Python from 3.9. It is not on PyPI yet; build it from a checkout
with `pip install .`.

A C++ project can build against the wheel:

```sh
cmake -S . -B build -DCMAKE_PREFIX_PATH="$(python -m slangkit --prefix)"
```

The package also has a small Python API over `skc`, for build scripts and
tools that need compiled code or reflection:

```python
import slangkit

artifact = slangkit.compile_source(
    program, modules=[dim], specializations={"IShaderHooks": "Dim"})
print(artifact.wgsl)
for binding in artifact.bindings:
    print(binding.group, binding.binding, binding.name, binding.kind)
```

[python/README.md](python/README.md) has the details.

## Try a custom hook

Start with a small change: `Dim` exposes an `amount` parameter and scales the
fragment color through the `lit()` hook. The renderer supplies the program;
the user supplies the hook.

The program declares a `type_param` for each interface it lets users replace,
with a `Default_<Interface>` typealias for its default implementation. Select
`Dim` by name, compile, and use reflection to pack its parameter:

```cpp
#include <SlangKit.h>

#include <iostream>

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

  for (const auto& block : plan.blocks)
  {
    if (const slangkit::UniformField* field = slangkit::findField(block, "hooks.amount"))
    {
      float amount = 0.5f;
      std::vector<uint8_t> bytes = slangkit::blockBytes(block);
      slangkit::pack(*field, { slangkit::ScalarType::Float32, 1, 1, &amount }, bytes);
    }
  }

  std::cout << artifact.wgsl;
  return 0;
}
```

`artifact.wgsl` is ready for `wgpuDeviceCreateShaderModule`. The plan has one
16-byte block, `hookBlock` at group 0, binding 0, with `hooks.amount` at
offset 0; the renderer uploads `bytes` to the uniform buffer it binds there.
The predicate passed to `planBindings()` returns true for the bindings the
renderer fills itself, which then stay out of the plan.

The program and modules are source text, so they can come from anywhere:
embedded in the renderer at build time, or read from `.slang` files. Imports
resolve through `CompileOptions::searchPaths`, so a module on disk can import
the modules next to it:

```cpp
std::ifstream file("materials/dim.slang");
options.modules = { std::string(std::istreambuf_iterator<char>(file), {}) };
options.searchPaths = { "materials" };
```

Diagnostics name such a module `slangkit-embedded:/<module>.slang` rather than
its path on disk.

A mistake in the user's module fails the compile with Slang's error in that
module. Misspell `color` as `colour` and the diagnostics read:

```
error[E30027]: member not found
 --> slangkit-embedded:/dim.slang:8:57
  |
8 | public override void lit(inout FragmentContext f) { f.colour.rgb *= amount; }
  |                                                       ^^^^^^ 'colour' is not a member of 'FragmentContext'.
```

## skc

Try a shader change without launching the renderer. `skc` compiles a
program with the same options, prints reflected parameters or a schema, and
validates WGSL with tint when available.

```sh
skc host.slang -m dim.slang -s IShaderHooks=Dim --reflect -o host.wgsl
skc host.slang -m dim.slang -s IShaderHooks=Dim --schema -
skc host.slang --target spirv -o host.spv --reflect-json host.json
```

`--reflect` prints each binding and its fields:

```
group 0 binding 0: hookBlock (uniform, 16 bytes)
  hooks.amount: float at 0, 4 bytes, 1 x 1 every 4 bytes [Range(0, 1)] [Label(Amount)]
```

To bring a shader problem out of the renderer and into the command line, set
`SLANGKIT_DUMP_DIR` and run your application. Compiler requests that reach the
dump path write a bundle with the program, its modules, options, and output
or diagnostics. `skc --replay` compiles the bundle again; use `-m` or
`-s` to replace its user modules or specializations and try a fix.
Precompiled returns bypass dumping.

```sh
SLANGKIT_DUMP_DIR=/tmp/slangkit-dumps ./my_renderer
skc --replay /tmp/slangkit-dumps/compile-42ae86a615844535 -o -
```

## Environment variables

| Variable | Effect |
| --- | --- |
| `SLANGKIT_DUMP_DIR` | Enable compilation reproducer bundles, unless `setDumpDirectory()` named a directory |
| `SLANGKIT_DISABLE_SLANG` | `1` makes the process behave as if Slang were missing: `slangAvailable()` is false, and only precompiled artifacts come back. Useful for testing a renderer's fallback |
| `SLANGKIT_TINT` | The tint `skc` uses when `--tint` isn't given |

## Contributing

Bug reports, fixes and new shared interfaces are welcome.

- [CONTRIBUTING.md](CONTRIBUTING.md): what belongs in SlangKit, how to build
  and test a change, and what a pull request needs.
- [COMPATIBILITY.md](COMPATIBILITY.md): what is versioned, what can change,
  and the platforms CI covers.
- [CHANGELOG.md](CHANGELOG.md): changes a renderer could notice.
- [SECURITY.md](SECURITY.md): how to report a vulnerability, and what
  SlangKit trusts.
- [RELEASING.md](RELEASING.md): what a release contains and how one is made.
- [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md): what we expect of everyone who
  takes part, and how to report a concern.

## License

SlangKit is distributed under the BSD 3-Clause license; see
[LICENSE](LICENSE). Builds that download Slang redistribute its runtime under
Slang's own license, which an install places next to SlangKit's.
