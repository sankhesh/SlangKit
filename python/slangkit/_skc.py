# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

"""The ``skc`` command installed with the package: runs the bundled ``skc``."""

import os
import subprocess
import sys

from ._paths import skc


def main() -> None:
    executable = str(skc())
    arguments = [executable, *sys.argv[1:]]
    if sys.platform == "win32":
        sys.exit(subprocess.run(arguments, check=False).returncode)
    os.execv(executable, arguments)
