# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

"""``python -m slangkit`` prints where the SDK is, for build scripts."""

import argparse

from . import __version__
from ._paths import cmake_dir, include_dir, library_dir, root, shader_dir, skc


def main() -> None:
    parser = argparse.ArgumentParser(prog="python -m slangkit", description=__doc__)
    parser.add_argument("--version", action="version", version=__version__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--prefix", action="store_true", help="the SDK prefix, for CMAKE_PREFIX_PATH")
    group.add_argument("--cmake-dir", action="store_true", help="the directory of SlangKitConfig.cmake")
    group.add_argument("--include-dir", action="store_true", help="the header directory")
    group.add_argument("--library-dir", action="store_true", help="the library directory")
    group.add_argument("--shader-dir", action="store_true", help="the shared Slang module sources")
    group.add_argument("--skc", action="store_true", help="the skc executable")
    arguments = parser.parse_args()
    if arguments.prefix:
        print(root())
    elif arguments.cmake_dir:
        print(cmake_dir())
    elif arguments.include_dir:
        print(include_dir())
    elif arguments.library_dir:
        print(library_dir())
    elif arguments.shader_dir:
        print(shader_dir())
    else:
        print(skc())


if __name__ == "__main__":
    main()
