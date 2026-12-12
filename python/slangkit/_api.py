# Copyright 2026 Sankhesh Jhaveri
# SPDX-License-Identifier: BSD-3-Clause

"""Compile, reflect and describe Slang programs by running ``skc``."""

import json
import os
import subprocess
import tempfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, Iterable, List, Mapping, Optional, Sequence, Union

from ._paths import skc

PathLike = Union[str, "os.PathLike[str]"]


class SlangKitError(RuntimeError):
    """``skc`` could not run or rejected its arguments."""


class CompileError(SlangKitError):
    """The program did not compile, or tint rejected the WGSL.

    ``diagnostics`` holds what Slang reported.
    """

    def __init__(self, diagnostics: str):
        super().__init__(diagnostics.strip() or "the Slang compile failed")
        self.diagnostics = diagnostics


@dataclass(frozen=True)
class Attribute:
    """A user attribute on a field, such as ``[Range(0, 1)]``."""

    name: str
    arguments: List[str]


@dataclass(frozen=True)
class Field:
    """One field of a uniform block, with the layout needed to pack it."""

    name: str
    type: str
    scalar: str
    width: int
    runs: int
    offset: int
    size: int
    stride: int
    attributes: List[Attribute]


@dataclass(frozen=True)
class Binding:
    """One reflected binding.

    ``kind`` is ``uniform``, ``read-only-storage``, ``storage``, ``texture``,
    ``storage-texture``, ``sampler`` or ``other``. ``dimension`` is a WebGPU
    texture view dimension, or ``none``.
    """

    name: str
    group: int
    binding: int
    kind: str
    dimension: str
    used: bool
    size_bytes: int
    fields: List[Field]


@dataclass(frozen=True)
class Artifact:
    """The result of a compilation.

    ``wgsl`` is set for the ``wgsl`` target and ``spirv`` for ``spirv``.
    ``diagnostics`` holds any warnings.
    """

    target: str
    wgsl: str = ""
    spirv: bytes = b""
    bindings: List[Binding] = field(default_factory=list)
    diagnostics: str = ""


def _run(arguments: Sequence[str]) -> "subprocess.CompletedProcess[str]":
    executable = skc()
    try:
        return subprocess.run(
            [str(executable), *arguments],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            check=False,
        )
    except OSError as error:
        raise SlangKitError(f"cannot run {executable}: {error}") from error


def _check(result: "subprocess.CompletedProcess[str]") -> None:
    if result.returncode == 1:
        raise CompileError(result.stderr)
    if result.returncode != 0:
        raise SlangKitError(result.stderr.strip() or f"skc exited with {result.returncode}")


def _options(
    work: Path,
    entry_points: Iterable[str],
    modules: Iterable[str],
    specializations: Optional[Mapping[str, str]],
    defines: Optional[Mapping[str, str]],
    search_paths: Iterable[PathLike],
) -> List[str]:
    arguments: List[str] = []
    for name in entry_points:
        arguments += ["-e", name]
    for index, source in enumerate(modules):
        path = work / f"module{index}.slang"
        path.write_text(source, encoding="utf-8")
        arguments += ["-m", str(path)]
    for interface, implementation in (specializations or {}).items():
        arguments += ["-s", f"{interface}={implementation}"]
    for name, value in (defines or {}).items():
        arguments += ["-D", f"{name}={value}"]
    for directory in search_paths:
        arguments += ["-I", os.fspath(directory)]
    return arguments


def _bindings(document: Dict) -> List[Binding]:
    return [
        Binding(
            name=b["name"],
            group=b["group"],
            binding=b["binding"],
            kind=b["kind"],
            dimension=b["dimension"],
            used=b["used"],
            size_bytes=b["sizeBytes"],
            fields=[
                Field(
                    name=f["name"],
                    type=f["type"],
                    scalar=f["scalar"],
                    width=f["width"],
                    runs=f["runs"],
                    offset=f["offset"],
                    size=f["size"],
                    stride=f["stride"],
                    attributes=[Attribute(a["name"], list(a["arguments"])) for a in f["attributes"]],
                )
                for f in b["fields"]
            ],
        )
        for b in document["bindings"]
    ]


def compile_file(
    program: PathLike,
    *,
    entry_points: Iterable[str] = (),
    modules: Iterable[str] = (),
    specializations: Optional[Mapping[str, str]] = None,
    defines: Optional[Mapping[str, str]] = None,
    search_paths: Iterable[PathLike] = (),
    target: str = "wgsl",
    tint: Optional[PathLike] = None,
) -> Artifact:
    """Compile the Slang program in the file ``program``.

    ``modules`` are the sources of user modules, imported by the name each
    declares. ``specializations`` maps an interface name to the type that
    implements it. ``tint`` names a tint executable to validate WGSL with.

    Raises ``CompileError`` with Slang's diagnostics when the compile fails.
    """
    if target not in ("wgsl", "spirv"):
        raise ValueError(f"target must be 'wgsl' or 'spirv', not {target!r}")
    with tempfile.TemporaryDirectory(prefix="slangkit-") as directory:
        work = Path(directory)
        output = work / ("program.spv" if target == "spirv" else "program.wgsl")
        reflection = work / "reflection.json"
        arguments = [os.fspath(program), "--target", target, "-o", str(output)]
        arguments += ["--reflect-json", str(reflection)]
        arguments += ["--tint", os.fspath(tint)] if tint is not None else ["--no-tint"]
        arguments += _options(work, entry_points, modules, specializations, defines, search_paths)
        result = _run(arguments)
        _check(result)
        bindings = _bindings(json.loads(reflection.read_text(encoding="utf-8")))
        if target == "spirv":
            return Artifact(target, spirv=output.read_bytes(), bindings=bindings, diagnostics=result.stderr)
        return Artifact(
            target, wgsl=output.read_text(encoding="utf-8"), bindings=bindings, diagnostics=result.stderr
        )


def compile_source(source: str, **options) -> Artifact:
    """Compile a Slang program given as text. Takes the options of ``compile_file``."""
    with tempfile.TemporaryDirectory(prefix="slangkit-") as directory:
        program = Path(directory) / "program.slang"
        program.write_text(source, encoding="utf-8")
        return compile_file(program, **options)


def parameter_schema(
    source: str,
    *,
    parameters: Iterable[str] = (),
    entry_points: Iterable[str] = (),
    modules: Iterable[str] = (),
    specializations: Optional[Mapping[str, str]] = None,
    defines: Optional[Mapping[str, str]] = None,
    search_paths: Iterable[PathLike] = (),
) -> Dict:
    """The parameter schema of a program given as text: the uniform blocks and
    resources a user interface can build controls from.

    ``parameters`` names the top-level shader parameters the schema covers;
    the default is ``shading`` and ``hookBlock``.
    """
    with tempfile.TemporaryDirectory(prefix="slangkit-") as directory:
        work = Path(directory)
        program = work / "program.slang"
        program.write_text(source, encoding="utf-8")
        schema = work / "schema.json"
        arguments = [str(program), "--no-tint", "--schema", str(schema)]
        for name in parameters:
            arguments += ["--parameters", name]
        arguments += _options(work, entry_points, modules, specializations, defines, search_paths)
        _check(_run(arguments))
        return json.loads(schema.read_text(encoding="utf-8"))


def slang_version() -> str:
    """The version of Slang that ``skc`` was built with, or an empty string."""
    result = _run(["--version"])
    _check(result)
    marker = "(Slang "
    start = result.stdout.find(marker)
    if start < 0:
        return ""
    version = result.stdout[start + len(marker) :].split(")")[0]
    return "" if version == "unavailable" else version
