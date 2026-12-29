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
`macos-x86_64`, `windows-x86_64`, `windows-arm64`, `wasm32-emscripten` and
`wasm64-emscripten`.
The Linux archives are built in the `manylinux_2_28` containers, so they run
on distributions with glibc 2.28 or newer.

The `wasm32-emscripten` and `wasm64-emscripten` archives are for renderers
built with Emscripten, with 32-bit and with 64-bit memory. They hold static
libraries, SlangKit's and Slang's, in place of a shared library, have no
`skc`, and add the JavaScript module under `share/SlangKit/js`. They are built
with Emscripten 6.0.13, the version VTK uses, and need 6.0.6 or newer. For an
older one, build SlangKit from source.

Every file is covered by a build provenance attestation, which records the
commit and workflow that produced it. Anyone can verify a download:

```sh
gh attestation verify SlangKit-<version>-linux-x86_64.tar.gz --repo sankhesh/SlangKit
```

## Before tagging

1. Decide the version from [COMPATIBILITY.md](COMPATIBILITY.md). Check
   whether `SLANGKIT_ABI_VERSION` and the `k*InterfaceVersion` and
   `k*InterfaceRevision` constants reflect everything that changed since the
   last release. Compare the `Module interfaces:` line under `## Unreleased`
   in `CHANGELOG.md` with the one of the last release: a higher interface
   version needs a new minor version before 1.0 and a new major version
   after, and a higher revision needs at least a new patch version before
   1.0 and a new minor version after.
2. Set the version in `project()` in `CMakeLists.txt`.
3. In `CHANGELOG.md`, rename `## Unreleased` to `## <version> - <date>` and
   start a new `## Unreleased` above it that holds only a copy of the
   `Module interfaces:` line. The workflow takes the release notes from the
   renamed section and fails if it is missing. The `SlangKit.InterfaceVersions`
   test, which the workflow also runs before it builds anything, fails if the
   version does not follow step 1.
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
archives, their `SHA256SUMS` and a provenance attestation. Publish that
draft without marking it as the latest release.

`CMakeLists.txt` downloads the `wasm64` and macOS archives from that
release, with the hashes in `SHA256SUMS`. Moving the Slang pin to a new
version therefore takes three steps: change `_SLANG_VER` and Slang's own
hashes in a pull request, run this workflow on that branch with a draft
release and publish it, then add the hashes of its three archives to the
same pull request.

## Snapshots

A renderer's CI needs a build that stays available and never changes, also
between releases. Workflow artifacts expire, so the Release workflow can keep
the archives of one commit as a snapshot.

Run it from the Actions page on `main`, with **Create a draft snapshot
release** ticked. It creates a draft prerelease named
`snapshot-<date>-<commit>` that holds the same archives as a release, their
`SHA256SUMS` and a provenance attestation. Publish that draft without marking
it as the latest release; publishing creates the tag.

A snapshot is not a release of SlangKit. The archives keep the version in
`CMakeLists.txt`, so two snapshots can hold files of the same name with
different contents. A renderer that downloads one should pin the snapshot's
tag and the archive's hash from `SHA256SUMS`. Do not delete or replace a
published snapshot that a renderer may still pin.

## Trying the workflow without releasing

The workflow also runs on pull requests that change it or the CMake files,
and from the Actions page with **Run workflow**. Unless a snapshot is asked
for, those runs build and upload the same archives as workflow artifacts, but
create no attestation and no release.
