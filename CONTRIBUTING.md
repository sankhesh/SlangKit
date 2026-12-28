# Contributing to SlangKit

SlangKit is shared by more than one renderer, so a change here reaches all of
them. This guide covers what belongs in the library, how to build and test a
change, and what a pull request needs before it is reviewed.

## What belongs here

SlangKit stays independent of the renderers that use it. A renderer's bind
group numbering, uniform layout, pipelines and GPU resources stay in that
renderer.

New work should pass one of two tests: moving it into SlangKit removes code
from more than one renderer, or it adds a capability that no single renderer
would build alone. If a change only serves one renderer, it probably belongs
in that renderer.

For anything larger than a fix, open an issue first and describe the problem.
It is much cheaper to agree on an interface before it is written.

Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).

## Build and test

You need CMake 3.21 or newer and a C++17 compiler. CMake downloads the pinned
Slang release unless `find_package(Slang)` finds one.

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
ctest --test-dir build --output-on-failure
```

Two more configurations are worth running before you open a pull request,
because CI runs both:

```sh
# Without the Slang compiler: only precompiled programs are available.
cmake -S . -B build-noslang -DSLANGKIT_USE_SLANG=OFF
cmake --build build-noslang && ctest --test-dir build-noslang

# The installed package, as a consumer sees it.
cmake --install build --prefix "$PWD/install"
cmake -S tests/package -B build-package -DCMAKE_PREFIX_PATH="$PWD/install"
cmake --build build-package && ctest --test-dir build-package
```

Four `skc` tests validate WGSL with [tint](https://dawn.googlesource.com/dawn).
They are added only when `tint` is on `PATH` or `SLANGKIT_TINT_EXECUTABLE`
names one. CI does not have tint yet, so run them locally if your change
affects the generated WGSL.

## Tests

Add or update a test with every change in behavior.

- `tests/TestCompiler.cpp` covers compilation, specialization, reflection,
  caching and reproducer bundles.
- `tests/TestParameters.cpp` covers binding plans, packing and the parameter
  schema.
- `tests/CMakeLists.txt` runs `skc` against the programs in `tests/data`.
  A new shared module or entry point should get a host program there.
- `tests/package` builds the README example against an installed SlangKit.
  Keep it in step with the README.
- `tests/fuzz` holds libFuzzer targets for the code that reads files back:
  the disk cache and reproducer bundles. Build them with Clang and
  `-DSLANGKIT_BUILD_FUZZERS=ON`, then run `ctest -R Fuzz`. A change to
  either reader, or a new one, should come with a fuzz target. An input that
  finds a bug goes in `tests/fuzz/corpus/<target>` with the fix, so every
  later run replays it. CI replays the corpus on a pull request and fuzzes
  each reader for a minute after a push to `main`.
- `js/test.mjs` covers the JavaScript module. It runs with the other tests
  in a build configured with `emcmake cmake`, where every test runs in node.
- `SlangKit.SiteExamples` compiles every example on the playground page
  against the page's program for the hooks it implements, `site/host.slang`
  for `IShaderHooks` and `site/volume.slang` for `IVolumeShaderHooks`, so a
  change to a shared module cannot break the page unnoticed. A new example
  goes in `site/examples/index.json`.
- `python/tests` covers the Python package. Run it against any install with
  `SLANGKIT_ROOT=<prefix> PYTHONPATH=python python -m unittest discover -s python/tests`,
  or against a wheel after `pip install .`.

## Code style

- C++ is formatted with VTK's `.clang-format`, using clang-format 18. Other
  versions format a few constructs differently, and CI checks with 18.1.8.
  [pre-commit.ci](https://pre-commit.ci) formats each pull request and pushes
  a commit with the changes to its branch. On a branch in a fork, that needs
  "Allow edits by maintainers", which is on by default. To format before you
  commit, install the same hook with [pre-commit](https://pre-commit.com):

  ```sh
  pipx install pre-commit
  pre-commit install
  ```

  `pre-commit run --all-files` formats everything once. If the check fails,
  its log shows the diff to apply.
- The library builds without warnings under `-Wall -Wextra` with GCC and
  Clang, and under MSVC's default warning level. CI treats warnings as errors.
- CI also runs clang-tidy with the checks in `.clang-tidy`. Only the
  `bugprone` and `clang-analyzer` checks fail the job; the others are advice.
  To run it locally, configure with
  `-DCMAKE_CXX_CLANG_TIDY="clang-tidy;--warnings-as-errors=bugprone-*,clang-analyzer-*"`
  and build.
- Keep comments to a minimum. Code that needs a comment to be understood is
  usually better renamed or restructured. License lines stay.
- Use US English spelling in code, documentation and commit messages.
- Public symbols carry `SLANGKIT_EXPORT`; everything else is hidden. No public
  header may include `slang.h`.
- The C++ build must not require Python or any tool beyond CMake and a
  compiler.

## Compatibility

[COMPATIBILITY.md](COMPATIBILITY.md) describes what SlangKit promises to the
renderers that use it. A pull request that changes any of the following says
so in its description. Add a line to [CHANGELOG.md](CHANGELOG.md) as well, or
leave it for a maintainer:

- the C++ API, or the layout or signature of anything exported
  (`SLANGKIT_ABI_VERSION` in `CMakeLists.txt`)
- a shared Slang module (its `k*InterfaceVersion` constant for a change that
  can break existing code, its `k*InterfaceRevision` for an addition, and the
  `Module interfaces:` line in `CHANGELOG.md`)
- `skc` options, environment variables, the parameter schema, or the files
  an install produces
- the pinned Slang release

## Commits and pull requests

- Write the commit summary as one or two plain sentences that describe the
  change. No prefixes or tags.
- Keep a pull request to one topic. Mechanical changes such as a rename or a
  reformat go in their own commit, apart from changes in behavior.
- Fill in the pull request template. Say what you ran and on which platform.
- The builds and tests, and the clang-format and clang-tidy checks, must pass
  before a pull request is merged. CodeQL findings are discussed in review.
  If a check fails for a reason that has nothing to do with your change, say
  so, and a maintainer will look into it.
- A first pull request doesn't have to be perfect. Maintainers can push small
  fixes, such as formatting, to your branch.

## License

SlangKit is distributed under the BSD 3-Clause license. By submitting a
contribution, you agree to license it under the same terms, as
[GitHub's terms of service](https://docs.github.com/en/site-policy/github-terms/github-terms-of-service#6-contributions-under-repository-license)
describe. New source files start with the two license lines the existing
files use.

## Security

Please do not report a vulnerability in a public issue. See
[SECURITY.md](SECURITY.md).
