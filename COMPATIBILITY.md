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
| Shared Slang modules | Public declarations in `slangkit_*` | Each module's `k*InterfaceVersion` |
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
are source that SlangKit compiles, so they have their own version constants:
`kShadingInterfaceVersion`, `kHooksInterfaceVersion`,
`kSurfaceInterfaceVersion`, `kVolumeInterfaceVersion` and
`kIntersectInterfaceVersion`.

A constant is incremented when a change can stop an existing implementation
from compiling or change what it computes: a renamed or removed method, a
changed context field, or a changed meaning such as the units of
`LightSample.irradiance`. Adding a method with a default implementation, or a
new function, does not increment it.

A renderer or a user module can check a constant at compile time. Slang
accepts `static_assert` inside a function body:

```slang
import slangkit_shading;

void requireShadingInterface()
{
  static_assert(kShadingInterfaceVersion == 3, "written for shading interface 3");
}
```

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

CI also builds SlangKit to WebAssembly with Emscripten 6.0.0 and runs the
tests in node. That build links Slang's released WebAssembly libraries,
which are 32-bit, single-threaded and use WebAssembly exceptions. A renderer
built with `-sMEMORY64` needs a Slang built from source with
`tools/slang/build-slang.sh`; see the README. Threaded builds are not
supported yet.

The JavaScript API of `slangkit.mjs` is new and may change in any release
before 1.0.

The minimum requirements are CMake 3.21 and a C++17 compiler.

The Python package needs Python 3.9 or newer. Its wheels follow the
platforms above: glibc 2.28 on Linux, and on macOS the version Slang's
prebuilt libraries require, which is macOS 26 for Slang 2026.13.1. Built
against a Slang from `tools/slang/build-slang.sh`, they support macOS 11.0
on arm64 and 10.15 on x86_64.

A wheel that links against the SlangKit in the `slangkit` package depends on
its ABI, so until 1.0 it must require the minor version it was built
against, for example `slangkit==0.1.*`.
