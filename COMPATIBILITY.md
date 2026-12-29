# Versioning and compatibility

A renderer that depends on SlangKit needs to know what can change under it
and when. This page describes what SlangKit treats as its interface, how each
part is versioned, and what is deliberately left out.

## Version numbers

SlangKit follows [semantic versioning](https://semver.org). The version is in
`CMakeLists.txt`, in `SlangKitVersion.h` as `SLANGKIT_VERSION_MAJOR`,
`_MINOR`, `_PATCH` and `_STRING`, and in the CMake package.

SlangKit is at 0.1.0 and has no tagged release yet. Until 1.0:

- A minor version (0.1 to 0.2) may change or remove API.
- A patch version (0.1.0 to 0.1.1) does not.
- `find_package(SlangKit 0.1)` accepts only 0.1.x, so a renderer is never
  handed a minor version it was not written for.
- Renderers that fetch SlangKit with `FetchContent` should pin a commit.

From 1.0 on, a breaking change needs a new major version, and
`find_package(SlangKit 1.2)` accepts any 1.x at or above 1.2. An API that is
going away is deprecated for at least one minor release before it is removed.

Every change that a renderer could notice is recorded in
[CHANGELOG.md](CHANGELOG.md).

## What the interface is

| Part | Where | Versioned by |
| --- | --- | --- |
| C++ API | The installed headers, namespace `slangkit` | SlangKit version |
| C++ ABI | Symbols marked `SLANGKIT_EXPORT` | `SLANGKIT_ABI_VERSION`, the library's `SOVERSION` |
| CMake package | `find_package(SlangKit)`, target `SlangKit::SlangKit`, the `SLANGKIT_*` options | SlangKit version |
| Shared Slang modules | Public declarations in `slangkit_*` | Each module's `k*InterfaceVersion` and `k*InterfaceRevision` |
| `skc` | Options, exit codes, `--reflect`, `--reflect-json` and `--schema` output | SlangKit version |
| Parameter schema and reflection | JSON from `parameterSchema()`, `reflectionJson()`, `skc --schema` and `skc --reflect-json` | SlangKit version |
| Python package | The names exported by `slangkit`, `python -m slangkit`, and the SDK layout inside the wheel | SlangKit version |
| Environment variables | `SLANGKIT_DUMP_DIR`, `SLANGKIT_DISABLE_SLANG`, `SLANGKIT_TINT` | SlangKit version |
| Install layout | Headers, library, `share/SlangKit/shaders`, `share/SlangKit/licenses`, `share/SlangKit/SlangKit.spdx.json`, the CMake package directory | SlangKit version |

## ABI

The shared library exports only the symbols marked `SLANGKIT_EXPORT`.
Everything else is hidden, Slang included: no public header includes
`slang.h`, and SlangKit links Slang privately.

`SLANGKIT_ABI_VERSION` becomes the library's `SOVERSION`
(`libSlangKit.so.0`, `libSlangKit.0.dylib`). It is incremented whenever a
release changes the layout or signature of anything a renderer links against,
and is independent of the SlangKit version. Before 1.0, expect it to change
with most minor versions.

The API passes standard library types such as `std::string` and
`std::vector` across the library boundary. Build SlangKit and the renderer
with the same C++ standard library, and on Windows with the same runtime
library and build configuration.

## Shared Slang modules

Materials, lighting models and hooks written against the shared interfaces
are source that SlangKit compiles. A shader cannot ask CMake which SlangKit
it has, and the modules change at different rates, so each interface module
exports two constants of its own:

| Module | Version | Revision |
| --- | --- | --- |
| `slangkit_shading` | `kShadingInterfaceVersion` | `kShadingInterfaceRevision` |
| `slangkit_hooks` | `kHooksInterfaceVersion` | `kHooksInterfaceRevision` |
| `slangkit_surface` | `kSurfaceInterfaceVersion` | `kSurfaceInterfaceRevision` |
| `slangkit_volume` | `kVolumeInterfaceVersion` | `kVolumeInterfaceRevision` |
| `slangkit_intersect` | `kIntersectInterfaceVersion` | `kIntersectInterfaceRevision` |

The **version** is incremented when a change can stop existing code from
compiling or change what it computes. The **revision** is incremented when a
module gains something that existing code cannot notice, and goes back to 0
when the version is incremented.

| Change to a module | Increment |
| --- | --- |
| A public declaration is removed or renamed | Version |
| A signature changes, or a parameter is added without a default value | Version |
| An interface gains a method without a default implementation | Version |
| A field is removed, renamed, retyped or inserted before another | Version |
| A field is added to a struct that a renderer lays out in a buffer | Version |
| A meaning changes, such as the units of `LightSample.irradiance` | Version |
| An interface gains a method with a default implementation | Revision |
| A field is added at the end of a struct | Revision |
| A parameter is added with a default value | Revision |
| A function, type or constant is added | Revision |

When it is unclear which row a change falls in, increment the version. A
needless version costs a renderer one line; a break recorded as an addition
reaches users as a shader that no longer compiles. `SlangKit.Compiler` tests
the rows about interfaces, structs and parameters with the Slang that
SlangKit pins.

A renderer or a user module requires the version it was written for, and at
least the revision that added what it uses. Slang accepts `static_assert`
inside a function body:

```slang
import slangkit_volume;

void requireVolumeInterface()
{
  static_assert(kVolumeInterfaceVersion == 3 && kVolumeInterfaceRevision >= 1,
    "written for slangkit_volume 3.1");
}
```

`scatterLight()` arrived in `slangkit_volume` 3.1, so a renderer that calls it
asks for revision 1, and a renderer that does not asks for revision 0. Both
stop at version 4, which is the point: something they rely on may have
changed.

### How a release's version follows the modules

| Since the last release | Before 1.0 | From 1.0 on |
| --- | --- | --- |
| The version of any module went up | New minor version | New major version |
| Only revisions went up | New patch version or higher | New minor version or higher |

Each release's section of [CHANGELOG.md](CHANGELOG.md) starts with a line
that records what its modules declare:

```
Module interfaces: shading 3.0, hooks 2.0, surface 2.0, volume 3.1, intersect 1.0.
```

That line turns "needs `slangkit_volume` 3.1" into "needs SlangKit 0.1.1 or
newer". The `SlangKit.InterfaceVersions` test fails when the line of the
newest section differs from the constants, when a version or revision goes
down, and when a release's version number does not follow the table above.

### The SlangKit version in a shader

`slangkit_version` exports `kSlangKitVersionMajor`, `kSlangKitVersionMinor`
and `kSlangKitVersionPatch`, the version of the SlangKit that compiles the
shader. It is there to report, in a diagnostic or a debug view. To require
something of a module, use that module's constants: they say what a shader
can rely on, and they are right for a snapshot between two releases too.

## Slang

SlangKit pins one Slang release, currently 2026.13.1, and CI tests only that
release. Changing the pin is a minor version change before 1.0, because Slang
can change the WGSL it generates and the layouts it reflects.

`find_package(Slang)` lets a build supply its own Slang. That works when the
version matches the pin; other versions are untested.

Slang's WGSL target is marked experimental upstream.

## What is not stable

- **Generated code.** The WGSL and SPIR-V text for a program can change with
  any SlangKit or Slang version. Regenerate precompiled artifacts when either
  changes.
- **Diagnostics.** The text comes from Slang. Match on it in tests only
  loosely.
- **The disk cache.** Its format is private. Entries are keyed on the
  compilation inputs, the Slang version and the shared module sources, and a
  format change makes SlangKit ignore older entries. A cache directory can
  always be deleted.
- **Reproducer bundles.** A bundle is meant to be replayed by the `skc` built
  from the same SlangKit version that wrote it.
- **Anything not installed.** Sources, tests and CMake internals can change
  at any time.

## Platforms

CI builds and tests each of these on every pull request:

| Platform | Architecture | Compiler |
| --- | --- | --- |
| Linux (Ubuntu 24.04) | x86_64, aarch64 | GCC |
| macOS 15 | arm64, x86_64 | Apple Clang |
| Windows | x86_64, arm64 | MSVC |

Linux x86_64 also runs without Slang and under AddressSanitizer and
UndefinedBehaviorSanitizer with Clang.

On Linux the downloaded Slang needs glibc 2.28 or newer. Release archives
are built against that glibc as well.

On macOS, CMake downloads a Slang that SlangKit builds from the same Slang
release, because Slang's own macOS libraries require macOS 26. It runs on
macOS 11.0 and newer on arm64, and 10.15 and newer on x86_64.

CI also builds SlangKit to WebAssembly with Emscripten 6.0.0, with 32-bit
and with 64-bit memory, and runs the tests in node. Release archives are
built with Emscripten 6.0.13 and need 6.0.6 or newer. The 32-bit build links
Slang's released WebAssembly libraries. Slang publishes no 64-bit ones, so
for a build with `-m64` or `-sMEMORY64`, CMake downloads libraries that
SlangKit builds from the same Slang release. Both are single-threaded and
use WebAssembly exceptions. Threaded builds are not supported yet.

The JavaScript API of `slangkit.mjs` is new and may change in any release
before 1.0.

The minimum requirements are CMake 3.21 and a C++17 compiler.

The Python package needs Python 3.9 or newer. Its wheels follow the
platforms above: glibc 2.28 on Linux, macOS 11.0 on arm64 and macOS 10.15
on x86_64.

A wheel that links against the SlangKit in the `slangkit` package depends on
its ABI, so until 1.0 it must require the minor version it was built
against, for example `slangkit==0.1.*`.
