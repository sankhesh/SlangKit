#!/bin/bash
# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause
#
# Builds Slang from source for a configuration Slang does not publish, and lays the result out
# like a Slang release archive (include/, lib/, LICENSE), ready for
# FETCHCONTENT_SOURCE_DIR_SLANG_DIST or for an archive.
#
#   build-slang.sh <variant> <slang version> <output directory>
#
# Variants:
#   wasm64          WebAssembly with 64-bit memory. Source emsdk_env.sh first.
#   macos-aarch64   macOS 11.0 and newer, which Slang's own builds do not support.
#   macos-x86_64    macOS 10.15 and newer.
#
# SLANG_BUILD_DIR sets where the sources and build trees go (default: ./slang-build).

set -euo pipefail

variant=$1
version=$2
out=$(mkdir -p "$3" && cd "$3" && pwd)
here=$(cd "$(dirname "$0")" && pwd)
work=${SLANG_BUILD_DIR:-$PWD/slang-build}
src=$work/slang-$version

if [ ! -d "$src/.git" ]; then
  git clone --depth 1 --branch "v$version" --recurse-submodules --shallow-submodules \
    https://github.com/shader-slang/slang.git "$src"
fi
cd "$src"

# Tools that generate parts of Slang's sources; they run on the build machine.
if [ ! -x generators/bin/slang-fiddle ]; then
  cmake --workflow --preset generators --fresh
  cmake --install build --config Release --component generators --prefix generators
fi

common=(
  -DSLANG_GENERATORS_PATH=generators/bin
  -DSLANG_SLANG_LLVM_FLAVOR=DISABLE
  -DSLANG_ENABLE_EXAMPLES=OFF
  -DSLANG_ENABLE_TESTS=OFF
  -DSLANG_ENABLE_GFX=OFF
  -DSLANG_ENABLE_SLANG_RHI=OFF
)

case $variant in
  wasm64)
    # slang.h counts every WebAssembly target as 32-bit.
    if git apply --check "$here/wasm64-pointer-size.patch" 2>/dev/null; then
      git apply "$here/wasm64-pointer-size.patch"
    fi
    flags="-sMEMORY64=1 -fwasm-exceptions -Os"
    build=build-$variant
    emcmake cmake --preset emscripten -B "$build" "${common[@]}" \
      "-DCMAKE_C_FLAGS=$flags" "-DCMAKE_CXX_FLAGS=$flags"
    cmake --build "$build" --config Release --target slang
    mkdir -p "$out/lib" "$out/include"
    cp "$build"/Release/lib/lib{slang-compiler,compiler-core,core}.a "$out/lib/"
    find "$build/external" -path '*Release*' \
      \( -name libcmark-gfm.a -o -name liblz4.a -o -name libminiz.a \) -exec cp {} "$out/lib/" \;
    ;;
  macos-aarch64 | macos-x86_64)
    arch=${variant#macos-}
    arch=${arch/aarch64/arm64}
    target=11.0
    if [ "$arch" = x86_64 ]; then target=10.15; fi
    build=build-$variant
    cmake --preset default -B "$build" "${common[@]}" \
      -DSLANG_STANDARD_MODULE_DEVELOP_BUILD=OFF \
      -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET="$target"
    cmake --build "$build" --config Release --target slang
    mkdir -p "$out/lib" "$out/include"
    cp -a "$build"/Release/lib/libslang*.dylib "$out/lib/"
    ;;
  *)
    echo "unknown variant: $variant" >&2
    exit 2
    ;;
esac

cp include/*.h "$out/include/"
cp "$build/Release/include/slang-tag-version.h" "$out/include/"
cp LICENSE "$out/"
echo "Slang $version for $variant is in $out"
