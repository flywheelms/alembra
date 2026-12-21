"""Packages the Local Model Gateway as a standalone program with PyInstaller
(step B7): no Python needed on the user's machine.

    python packaging/build.py [--version 0.2.0] [--archive]

Writes `dist/alembra-local-model-gateway/` (the program and its libraries),
which the desktop builds bundle when it is there (app/linux/CMakeLists.txt,
app/windows/CMakeLists.txt; the macOS app is assembled in CI), and with
--archive the standalone download the install scripts fetch:
`dist/alembra-local-model-gateway-<os>-<arch>.tar.gz` (`.zip` on Windows)
and its `.sha256`.

It must run on each operating system it packages for: PyInstaller does not
cross-compile. On Windows it is a windowed program, so starting it opens no
console window (its output then goes to a log, see `ensure_streams`).

The version defaults to the git tag (`git describe`), as the client's does,
so both carry one version number.
"""

from __future__ import annotations

import argparse
import hashlib
import platform
import shutil
import subprocess
import sys
import tarfile
import zipfile
from pathlib import Path

NAME = "alembra-local-model-gateway"
GATEWAY = Path(__file__).resolve().parent.parent
BUILD_VERSION = GATEWAY / "alembra_gateway" / "_build.py"


def git_version() -> str:
    try:
        v = subprocess.run(
            ["git", "describe", "--tags", "--always"], cwd=GATEWAY, capture_output=True, text=True, check=True
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return "0.1.0"
    return v.removeprefix("v")


def target() -> str:
    os_name = {"linux": "linux", "darwin": "macos", "win32": "windows"}.get(sys.platform, sys.platform)
    arch = {"x86_64": "x64", "amd64": "x64", "aarch64": "arm64", "arm64": "arm64"}.get(platform.machine().lower())
    return f"{os_name}-{arch or platform.machine().lower()}"


def build(version: str, dist: Path) -> Path:
    BUILD_VERSION.write_text(f'VERSION = "{version}"\n')
    try:
        subprocess.run(
            [
                sys.executable,
                "-m",
                "PyInstaller",
                "--noconfirm",
                "--clean",
                "--onedir",
                "--name",
                NAME,
                "--distpath",
                str(dist),
                "--workpath",
                str(GATEWAY / "build" / "pyinstaller"),
                "--specpath",
                str(GATEWAY / "build"),
                # Loaded by name at run time, so not found by import analysis.
                "--collect-submodules",
                "uvicorn",
                "--collect-submodules",
                "alembra_gateway",
                "--collect-data",
                "alembra_gateway",
                *(["--noconsole"] if sys.platform == "win32" else []),
                str(GATEWAY / "packaging" / "local_model_gateway.py"),
            ],
            check=True,
        )
    finally:
        BUILD_VERSION.unlink(missing_ok=True)
    program = dist / NAME / (NAME + (".exe" if sys.platform == "win32" else ""))
    reported = subprocess.run([str(program), "--version"], capture_output=True, text=True, check=True).stdout.strip()
    if reported != version:
        sys.exit(f"The packaged program reports version {reported}, not {version}")
    return program


def archive(dist: Path) -> Path:
    if sys.platform == "win32":
        out = dist / f"{NAME}-{target()}.zip"
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
            for f in sorted((dist / NAME).rglob("*")):
                z.write(f, Path(NAME) / f.relative_to(dist / NAME))
    else:
        out = dist / f"{NAME}-{target()}.tar.gz"
        with tarfile.open(out, "w:gz") as tar:
            tar.add(dist / NAME, arcname=NAME)
    digest = hashlib.sha256(out.read_bytes()).hexdigest()
    (dist / f"{out.name}.sha256").write_text(f"{digest}  {out.name}\n")
    return out


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--version", default=None, help="version to build (default: from git describe)")
    p.add_argument("--archive", action="store_true", help="also write the standalone download and its checksum")
    p.add_argument("--dist", type=Path, default=GATEWAY / "dist", help="output folder (default: gateway/dist)")
    a = p.parse_args()
    version = a.version or git_version()
    shutil.rmtree(a.dist / NAME, ignore_errors=True)
    program = build(version, a.dist)
    print(f"Built {program} ({version})")
    if a.archive:
        print(f"Archived {archive(a.dist)}")


if __name__ == "__main__":
    main()
