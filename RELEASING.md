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
`macos-x86_64`, `windows-x86_64` and `windows-arm64`. The Linux archives are
built in the `manylinux_2_28` containers, so they run on distributions with
glibc 2.28 or newer.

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

## Trying the workflow without releasing

The workflow also runs on pull requests that change it or the CMake files,
and from the Actions page with **Run workflow**. Those runs build and upload
the same archives as workflow artifacts, but create no attestation and no
release.
