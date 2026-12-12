# Changelog

Changes that a renderer using SlangKit could notice. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
the policy in [COMPATIBILITY.md](COMPATIBILITY.md).

SlangKit has no tagged release yet. Changes made before this file was started
are in the Git history.

## Unreleased

### Added

- Prebuilt Slang is downloaded for Linux aarch64 and Windows arm64 as well as
  the platforms supported before.
- An install includes the SlangKit and Slang licenses under
  `share/SlangKit/licenses`.
- An install includes `share/SlangKit/SlangKit.spdx.json`, an SPDX 2.3 SBOM
  that names the Slang release SlangKit was built with and its SHA-256 hash.
- A release workflow that builds an archive for each platform, with
  checksums and build provenance.
- `tests/package` builds a consumer against an installed SlangKit.
- Contributor, security and compatibility documentation.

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
- Sources are formatted with VTK's clang-format configuration.
