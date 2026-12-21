"""A fake machine for the Doctor and the Ollama updater."""

from __future__ import annotations

from collections.abc import AsyncIterator, Sequence
from pathlib import Path

from alembra_gateway.system import Run, System

GB = 1000**3


class FakeProcess:
    def __init__(self) -> None:
        self.terminated = False

    def terminate(self) -> None:
        self.terminated = True

    def wait(self, timeout: float | None = None) -> None:
        return None

    def kill(self) -> None:
        self.terminated = True


class FakeSystem(System):
    def __init__(self, os: str = "linux", arch: str = "x86_64") -> None:  # noqa: A002
        self.os = os
        self.arch = arch
        self.commands: dict[tuple[str, ...], Run] = {}
        self.programs: dict[str, str] = {}
        self.files: dict[str, str] = {}
        self.paths: set[str] = set()
        self.environ: dict[str, str] = {}
        self.free_bytes = 400 * GB
        self.cores = 16
        self.ram = 64 * GB
        self.lan: str | None = "192.168.1.20"
        self.listening: set[tuple[str, int]] = set()
        self.spawned: list[list[str]] = []
        self.ran: list[list[str]] = []
        self.script_lines: list[str | int] = []
        self.user_processes: list[FakeProcess] = []
        self.avx2 = True

    def which(self, name: str) -> str | None:
        return self.programs.get(name)

    def run(self, args: Sequence[str], timeout: float = 15) -> Run | None:
        self.ran.append(list(args))
        for n in range(len(args), 0, -1):
            if (hit := self.commands.get(tuple(args[:n]))) is not None:
                return hit
        return None

    async def run_lines(self, args: Sequence[str]) -> AsyncIterator[str | int]:
        self.ran.append(list(args))
        for line in self.script_lines:
            yield line

    def spawn(self, args: Sequence[str], log: Path | None = None) -> None:
        self.spawned.append(list(args))

    def processes(self, name: str) -> list:
        return self.user_processes

    def env(self, name: str) -> str | None:
        return self.environ.get(name)

    def home(self) -> Path:
        return Path("/home/ada")

    # Keys are written as POSIX paths (`/home/ada/...`); `as_posix` finds them on
    # a Windows host too, where `Path("/home/ada")` prints with backslashes.
    def exists(self, path: Path) -> bool:
        return path.as_posix() in self.paths or path.as_posix() in self.files

    def read_text(self, path: Path) -> str | None:
        return self.files.get(path.as_posix())

    def disk_free_bytes(self, path: Path) -> int:
        return self.free_bytes

    def cpu_cores(self) -> int:
        return self.cores

    def ram_bytes(self) -> int:
        return self.ram

    def windows_processor_feature(self, feature: int) -> bool:
        return self.avx2

    def lan_address(self) -> str | None:
        return self.lan

    def can_connect(self, host: str, port: int, timeout: float = 0.5) -> bool:
        return (host, port) in self.listening


def nvidia(system: FakeSystem, driver: str = "595.99.02", total_mib: int = 24564, free_mib: int = 24000) -> None:
    system.commands[("nvidia-smi", "--query-gpu=name,driver_version,memory.total,memory.free")] = Run(
        0, f"NVIDIA GeForce RTX 4090, {driver}, {total_mib}, {free_mib}\n"
    )
    system.commands[("nvidia-smi",)] = Run(0, "| NVIDIA-SMI 595.99  Driver Version: 595.99  CUDA Version: 13.2 |")


def service(system: FakeSystem) -> None:
    """Ollama installed by its Linux installer, as a systemd service."""
    system.commands[("systemctl", "list-unit-files", "ollama.service")] = Run(0, "ollama.service enabled enabled\n")
