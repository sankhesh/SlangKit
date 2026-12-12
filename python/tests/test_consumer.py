# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

import slangkit

PACKAGE_TEST = Path(__file__).resolve().parents[2] / "tests" / "package"


@unittest.skipUnless(shutil.which("cmake"), "needs cmake")
@unittest.skipUnless(PACKAGE_TEST.is_dir(), "needs the SlangKit source tree")
class Consumer(unittest.TestCase):
    def test_a_cmake_project_builds_against_the_wheel(self):
        environment = dict(os.environ)
        environment["PATH"] = str(slangkit.root() / "bin") + os.pathsep + environment["PATH"]
        with tempfile.TemporaryDirectory(prefix="slangkit-consumer-") as build:

            def run(*arguments):
                result = subprocess.run(arguments, env=environment, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

            run(
                "cmake",
                "-S",
                str(PACKAGE_TEST),
                "-B",
                build,
                "-DCMAKE_BUILD_TYPE=Release",
                f"-DCMAKE_PREFIX_PATH={slangkit.root().as_posix()}",
            )
            run("cmake", "--build", build, "--config", "Release")
            run("ctest", "--test-dir", build, "-C", "Release", "--output-on-failure")


if __name__ == "__main__":
    unittest.main()
