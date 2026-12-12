# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

"""SlangKit: compile Slang programs to WGSL or SPIR-V and reflect their bindings.

The package carries the SlangKit SDK (the library, its headers, the CMake
package and ``skc``) and a small Python API on top of ``skc``.
"""

import os as _os
import sys as _sys
from importlib import metadata as _metadata

from ._api import (
    Artifact,
    Attribute,
    Binding,
    CompileError,
    Field,
    SlangKitError,
    compile_file,
    compile_source,
    parameter_schema,
    slang_version,
)
from ._paths import cmake_dir, include_dir, library_dir, root, shader_dir, skc

# Lets extension modules in other packages find the SlangKit and Slang DLLs once slangkit is
# imported. Linux and macOS use a relative rpath instead; see python/README.md.
if _sys.platform == "win32" and (root() / "bin").is_dir():
    _dll_directory = _os.add_dll_directory(str(root() / "bin"))

try:
    __version__ = _metadata.version("slangkit")
except _metadata.PackageNotFoundError:
    __version__ = "0+unknown"

__all__ = [
    "Artifact",
    "Attribute",
    "Binding",
    "CompileError",
    "Field",
    "SlangKitError",
    "cmake_dir",
    "compile_file",
    "compile_source",
    "include_dir",
    "library_dir",
    "parameter_schema",
    "root",
    "shader_dir",
    "skc",
    "slang_version",
]
