# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

import ctypes
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import slangkit

DEPENDENT = Path(__file__).resolve().parent / "dependent"


@unittest.skipUnless(shutil.which("cmake"), "needs cmake")
class DependentPackage(unittest.TestCase):
    """A library in a sibling package loads the SlangKit that the slangkit package carries."""

    def test_a_sibling_package_uses_the_installed_slangkit(self):
        # A loaded DLL cannot be deleted on Windows, so leave what cleanup cannot remove.
        work = Path(tempfile.mkdtemp(prefix="slangkit-dependent-"))
        self.addCleanup(shutil.rmtree, work, ignore_errors=True)
        site = work / "site"
        site.mkdir()

        def run(*arguments):
            result = subprocess.run(arguments, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

        run(
            "cmake",
            "-S",
            str(DEPENDENT),
            "-B",
            str(work / "build"),
            "-DCMAKE_BUILD_TYPE=Release",
            f"-DCMAKE_PREFIX_PATH={slangkit.root().as_posix()}",
        )
        run("cmake", "--build", str(work / "build"), "--config", "Release")
        run("cmake", "--install", str(work / "build"), "--config", "Release", "--prefix", str(site / "dependent"))

        if sys.platform == "win32":
            library = site / "dependent" / "dependent.dll"
        else:
            os.symlink(slangkit.root(), site / "slangkit", target_is_directory=True)
            suffix = ".dylib" if sys.platform == "darwin" else ".so"
            library = site / "dependent" / f"libdependent{suffix}"

        dependent = ctypes.CDLL(str(library))
        self.assertEqual(dependent.compileDim(), 0)


if __name__ == "__main__":
    unittest.main()
