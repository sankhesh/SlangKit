# Security policy

## Reporting a vulnerability

Report a vulnerability privately through GitHub: open the repository's
**Security** tab and choose **Report a vulnerability**. Please do not open a
public issue or pull request for it.

Include the SlangKit commit or version, the platform, and the smallest input
that shows the problem. A reproducer bundle written with `SLANGKIT_DUMP_DIR`
is ideal when the problem is in a compilation.

Expect an acknowledgment within a week. Once a fix is ready, we agree on a
disclosure date with you and credit you in the advisory unless you prefer
otherwise.

## Supported versions

SlangKit has no tagged release yet. Fixes land on `main`. Once releases
exist, the latest release also receives security fixes.

## What to expect from SlangKit

SlangKit runs inside a renderer and handles input that the renderer passes
on, some of which may come from that renderer's users.

**In scope.** Memory errors, crashes and unbounded resource use in SlangKit's
own code, whatever the input:

- reflection, binding plans and uniform packing
- the disk cache reader
- the reproducer bundle reader used by `skc --replay`
- `skc` argument and file handling

**Slang.** SlangKit passes shader source to the Slang compiler, which is a
compiler and not a sandbox. A renderer that compiles shaders from an
untrusted source should treat that compilation the way it would treat any
other compiler run on untrusted input. Problems in Slang itself belong
[upstream](https://github.com/shader-slang/slang/security), though a report
here is welcome if SlangKit can work around one.

**Directories are trusted.** SlangKit does not authenticate the files it
reads back:

- Anyone who can write to the directory given to `setCacheDirectory()` can
  replace the shader code a later compilation returns. Use a directory only
  the application's user can write to.
- `SLANGKIT_DUMP_DIR` and `setDumpDirectory()` write the program, its
  modules and its options to disk in plain text. Do not point them at a
  shared location if shader source is confidential.
- `skc --tint` and `SLANGKIT_TINT` run the executable they name.

## Supply chain

- The Slang release that CMake downloads is pinned by version and verified
  against a SHA-256 hash recorded in `CMakeLists.txt`.
- Every install carries an SPDX SBOM, `share/SlangKit/SlangKit.spdx.json`,
  that records that Slang release and hash.
- Release files come with checksums and a build provenance attestation; see
  [RELEASING.md](RELEASING.md).
- GitHub Actions are pinned by commit, and Dependabot proposes their updates.
- CodeQL analyzes the C++ sources and the workflows on every pull request.
- CI fuzzes the disk cache reader and the reproducer bundle reader with
  libFuzzer under AddressSanitizer and UndefinedBehaviorSanitizer.
- OpenSSF Scorecard checks the repository's settings and workflows weekly.
