# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

"""Where the SlangKit SDK lives inside the installed package."""

import os
import sys
from pathlib import Path


def root() -> Path:
    """The SDK prefix: pass it to CMake as ``CMAKE_PREFIX_PATH``.

    ``SLANGKIT_ROOT`` overrides it, to point the Python API at another
    SlangKit install.
    """
    override = os.environ.get("SLANGKIT_ROOT")
    return Path(override) if override else Path(__file__).resolve().parent


def cmake_dir() -> Path:
    """The directory holding ``SlangKitConfig.cmake``."""
    return root() / "lib" / "cmake" / "SlangKit"


def include_dir() -> Path:
    """The directory to add to a compiler's include path."""
    return root() / "include" / "SlangKit"


def library_dir() -> Path:
    """The directory holding the library a consumer links against."""
    return root() / "lib"


def shader_dir() -> Path:
    """The sources of the shared Slang modules, for editors and other tools."""
    return root() / "share" / "SlangKit" / "shaders"


def skc() -> Path:
    """The ``skc`` executable."""
    return root() / "bin" / ("skc.exe" if sys.platform == "win32" else "skc")
