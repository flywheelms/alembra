"""The machine the Local Model Gateway runs on: commands, files, memory, disk
and sockets. Everything the Doctor and the Ollama updater learn about the
machine goes through [System], so tests can replace it (step B2)."""

from __future__ import annotations

import asyncio
import os
import platform
import shutil
import socket
import subprocess
import sys
from collections.abc import AsyncIterator, Sequence
from dataclasses import dataclass
from pathlib import Path

import psutil


@dataclass(frozen=True)
class Run:
    returncode: int
    stdout: str
    stderr: str = ""

    @property
    def ok(self) -> bool:
        return self.returncode == 0


def _os_name() -> str:
    return {"darwin": "macos", "win32": "windows"}.get(sys.platform, "linux")


def _arch() -> str:
    machine = platform.machine().lower()
    return {"amd64": "x86_64", "x64": "x86_64", "aarch64": "arm64"}.get(machine, machine)


class System:
    """The real machine."""

    def __init__(self) -> None:
        self.os = _os_name()
        self.arch = _arch()

    # Commands ---------------------------------------------------------------

    def which(self, name: str) -> str | None:
        return shutil.which(name)

    def run(self, args: Sequence[str], timeout: float = 15) -> Run | None:
        """Runs a command and waits; None when it is not installed."""
        try:
            p = subprocess.run(list(args), capture_output=True, text=True, timeout=timeout, check=False)
        except (FileNotFoundError, PermissionError):
            return None
        except subprocess.TimeoutExpired:
            return Run(124, "", "timed out")
        return Run(p.returncode, p.stdout, p.stderr)

    async def run_lines(self, args: Sequence[str]) -> AsyncIterator[str | int]:
        """Runs a command, yielding each line of its output as it comes, then
        its exit code."""
        p = await asyncio.create_subprocess_exec(
            *args, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT
        )
        assert p.stdout is not None
        async for raw in p.stdout:
            yield raw.decode(errors="replace").rstrip("\n")
        yield await p.wait()

    def spawn(self, args: Sequence[str], log: Path | None = None) -> None:
        """Starts a program that outlives the request, as this user."""
        out = open(log, "ab") if log else subprocess.DEVNULL  # noqa: SIM115
        kwargs: dict = {"stdin": subprocess.DEVNULL, "stdout": out, "stderr": subprocess.STDOUT}
        if self.os == "windows":
            kwargs["creationflags"] = subprocess.CREATE_NEW_PROCESS_GROUP | subprocess.DETACHED_PROCESS  # type: ignore[attr-defined]
        else:
            kwargs["start_new_session"] = True
        subprocess.Popen(list(args), **kwargs)  # noqa: S603

    def processes(self, name: str) -> list[psutil.Process]:
        """This user's processes named [name] (`ollama`, `ollama.exe`)."""
        found = []
        for p in psutil.process_iter(["name", "username"]):
            try:
                if p.info["name"] in (name, f"{name}.exe") and p.info["username"] == psutil.Process().username():
                    found.append(p)
            except (psutil.NoSuchProcess, psutil.AccessDenied):
                continue
        return found

    # Files and environment --------------------------------------------------

    def env(self, name: str) -> str | None:
        return os.environ.get(name)

    def home(self) -> Path:
        return Path.home()

    def exists(self, path: Path) -> bool:
        return path.exists()

    def read_text(self, path: Path) -> str | None:
        try:
            return path.read_text()
        except OSError:
            return None

    def disk_free_bytes(self, path: Path) -> int:
        """Free space on [path]'s partition, or its nearest existing parent's."""
        while not path.exists() and path.parent != path:
            path = path.parent
        return shutil.disk_usage(path).free

    # Hardware ---------------------------------------------------------------

    def cpu_cores(self) -> int:
        return psutil.cpu_count(logical=False) or os.cpu_count() or 1

    def ram_bytes(self) -> int:
        return psutil.virtual_memory().total

    def os_release(self) -> str:
        return platform.release()

    def windows_processor_feature(self, feature: int) -> bool:
        """Windows `IsProcessorFeaturePresent` (40: AVX2)."""
        import ctypes

        return bool(ctypes.windll.kernel32.IsProcessorFeaturePresent(feature))  # type: ignore[attr-defined]

    # Network ----------------------------------------------------------------

    def lan_address(self) -> str | None:
        """This machine's address on its network, if it has one. Opening a UDP
        socket sends nothing."""
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        try:
            s.connect(("192.0.2.1", 9))  # TEST-NET-1: never routed
            address = s.getsockname()[0]
        except OSError:
            return None
        finally:
            s.close()
        return None if address.startswith("127.") or address == "0.0.0.0" else address

    def can_connect(self, host: str, port: int, timeout: float = 0.5) -> bool:
        try:
            with socket.create_connection((host, port), timeout=timeout):
                return True
        except OSError:
            return False
