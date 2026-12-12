# Releasing SlangKit

A release is a tag on `main`. The release workflow builds the archives from
that tag, and a maintainer publishes them. Nothing is published
automatically.

## What a release contains

| File | Contents |
| --- | --- |
| `SlangKit-<version>-<platform>.tar.gz` or `.zip` | An install tree: headers, the library and the Slang runtime it needs, `skc`, the CMake package, the shared module sources, licenses and the SBOM |
| `SlangKit-<version>-<platform>.spdx.json` | The SPDX 2.3 SBOM for that archive, which names the Slang release and its SHA-256 hash |
| `SlangKit-<version>.tar.gz` | The sources at the tag |
| `SHA256SUMS` | A checksum for every file above |

The platforms are `linux-x86_64`, `linux-aarch64`, `macos-arm64`,
`macos-x86_64`, `windows-x86_64`, `windows-arm64` and `wasm32-emscripten`.
The Linux archives are built in the `manylinux_2_28` containers, so they run
on distributions with glibc 2.28 or newer.

The `wasm32-emscripten` archive is for renderers built with Emscripten. It
holds static libraries, SlangKit's and Slang's, in place of a shared library,
has no `skc`, and adds the JavaScript module under `share/SlangKit/js`.

Every file is covered by a build provenance attestation, which records the
commit and workflow that produced it. Anyone can verify a download:

```sh
gh attestation verify SlangKit-<version>-linux-x86_64.tar.gz --repo sankhesh/SlangKit
```

## Before tagging

1. Decide the version from [COMPATIBILITY.md](COMPATIBILITY.md). Check
   whether `SLANGKIT_ABI_VERSION` and the `k*InterfaceVersion` constants
   reflect everything that changed since the last release.
2. Set the version in `project()` in `CMakeLists.txt`.
3. In `CHANGELOG.md`, rename `## Unreleased` to `## <version> - <date>` and
   start a new, empty `## Unreleased` above it. The workflow takes the
   release notes from that section and fails if it is missing.
4. Merge those changes to `main` through a pull request, and wait for CI.

## Tagging

```sh
git switch main && git pull
git tag -s v<version> -m "SlangKit <version>"
git push origin v<version>
```

The tag must be `v` followed by the version in `CMakeLists.txt`; the workflow
stops if they differ.

## Publishing

The workflow finishes with a draft release that holds the files and the
notes. Read the notes, download an archive and try it, then publish the draft
from the repository's Releases page.

If something is wrong, delete the draft and the tag, fix the problem on
`main`, and tag again. Once a release is published, do not move its tag: fix
the problem in a new patch version.

## Publishing the Python package

The Wheels workflow builds one wheel per platform and a source distribution
on every pull request that touches the package. It publishes only when a
maintainer runs it by hand from the Actions page and picks a destination:

1. Run it with **testpypi** first, from any branch, and install the result
   with `pip install --index-url https://test.pypi.org/simple/ slangkit`.
2. Run it with **pypi** from the release tag. The job refuses to run from
   anything but a tag.

Both use PyPI's trusted publishing, so the repository holds no token. Before
the first upload, register the publisher on PyPI and on TestPyPI: owner and
repository of this project, workflow `wheels.yml`, and environment `pypi` or
`testpypi`. Create those two environments in the repository settings, and
require a reviewer on `pypi`.

A version can be uploaded to PyPI only once. If a wheel is wrong, yank the
release on PyPI and publish a new patch version.

## Slang builds

Slang publishes no WebAssembly libraries with 64-bit memory, and its macOS
libraries require macOS 26. The Slang builds workflow compiles those variants
from source with `tools/slang/build-slang.sh`, at the Slang version
`CMakeLists.txt` pins: `wasm64`, `macos-aarch64` for macOS 11.0 and
`macos-x86_64` for 10.15.

Run it from the Actions page. With **Create a draft release** ticked, it
also creates a draft release named `slang-v<version>` that holds the
archives, their `SHA256SUMS` and a provenance attestation. Publishing that
draft gives the archives stable URLs, which `CMakeLists.txt` can then
download with pinned hashes, the same way it downloads Slang's own releases.

## Trying the workflow without releasing

The workflow also runs on pull requests that change it or the CMake files,
and from the Actions page with **Run workflow**. Those runs build and upload
the same archives as workflow artifacts, but create no attestation and no
release.
