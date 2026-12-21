"""Runs the Linux install script for real, with `sh` instead of `pkexec`, on a
throwaway install folder: the new release goes in, or the old one stays."""

import shutil
import subprocess
import sys
import tarfile
from pathlib import Path

import pytest

from alembra_gateway.ollama_control import LINUX_INSTALL_SCRIPT

pytestmark = pytest.mark.skipif(
    sys.platform == "win32" or not (shutil.which("zstd") and shutil.which("tar") and shutil.which("sh")),
    reason="the Linux install script: needs a POSIX sh, tar and zstd",
)


def fake_ollama(version: str, works: bool = True) -> str:
    return f"#!/bin/sh\necho 'ollama version is {version}'\nexit {0 if works else 1}\n"


def install(prefix: Path, version: str) -> None:
    (prefix / "bin").mkdir(parents=True)
    (prefix / "lib" / "ollama").mkdir(parents=True)
    binary = prefix / "bin" / "ollama"
    binary.write_text(fake_ollama(version))
    binary.chmod(0o755)
    (prefix / "lib" / "ollama" / "libggml.so").write_text(version)


def release(tmp: Path, version: str, works: bool = True) -> Path:
    staging = tmp / f"staging-{version}"
    (staging / "bin").mkdir(parents=True)
    (staging / "lib" / "ollama").mkdir(parents=True)
    binary = staging / "bin" / "ollama"
    binary.write_text(fake_ollama(version, works))
    binary.chmod(0o755)
    (staging / "lib" / "ollama" / "libggml.so").write_text(version)
    plain = tmp / f"ollama-{version}.tar"
    with tarfile.open(plain, "w") as t:
        t.add(staging / "bin", arcname="bin")
        t.add(staging / "lib", arcname="lib")
    subprocess.run(["zstd", "-q", "--rm", str(plain), "-o", f"{plain}.zst"], check=True)
    return Path(f"{plain}.zst")


def run_script(prefix: Path, archive: Path) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["sh", "-c", LINUX_INSTALL_SCRIPT, "alembra-update", str(prefix), str(archive), "", "0"],
        capture_output=True,
        text=True,
        check=False,
    )


def installed(prefix: Path) -> tuple[str, str]:
    out = subprocess.run([str(prefix / "bin" / "ollama")], capture_output=True, text=True, check=False).stdout
    return out.strip(), (prefix / "lib" / "ollama" / "libggml.so").read_text()


def test_installs_the_new_release(tmp_path):
    prefix = tmp_path / "usr-local"
    install(prefix, "0.32.1")
    r = run_script(prefix, release(tmp_path, "0.40.25"))
    assert r.returncode == 0, r.stdout + r.stderr
    assert r.stdout.split() == ["@phase", "stopping", "@phase", "installing", "@done"]
    assert installed(prefix) == ("ollama version is 0.40.25", "0.40.25")
    assert not (prefix / "lib" / ".ollama-previous-alembra").exists()


def test_a_release_that_does_not_run_is_rolled_back(tmp_path):
    prefix = tmp_path / "usr-local"
    install(prefix, "0.32.1")
    r = run_script(prefix, release(tmp_path, "0.40.25", works=False))
    assert r.returncode == 3
    assert "@error the new Ollama does not run on this computer" in r.stdout
    assert installed(prefix) == ("ollama version is 0.32.1", "0.32.1")
    assert not (prefix / "lib" / ".ollama-previous-alembra").exists()


def test_a_damaged_archive_is_rolled_back(tmp_path):
    prefix = tmp_path / "usr-local"
    install(prefix, "0.32.1")
    broken = tmp_path / "broken.tar.zst"
    broken.write_bytes(b"not an archive")
    r = run_script(prefix, broken)
    assert r.returncode == 3
    assert "@error could not unpack the release" in r.stdout
    assert installed(prefix) == ("ollama version is 0.32.1", "0.32.1")
