"""This machine's hardware, as the client's `HardwareProfile` (step B2)."""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path

from .system import System

GB = 1000**3
_MIB = 1024**2


@dataclass(frozen=True)
class Gpu:
    vendor: str  # nvidia, amd or apple
    name: str
    total_gb: float
    free_gb: float | None = None
    #: Such as `driver 595.99 · CUDA 13.0`, `ROCm 6.4` or `Metal`.
    runtime: str = ""
    driver_major: int | None = None
    #: Apple silicon: the GPU shares system memory.
    unified: bool = False


def models_dir(system: System) -> Path:
    """Where Ollama keeps its models: `OLLAMA_MODELS`, the Linux system
    service's folder when it exists, or `~/.ollama/models`."""
    if custom := system.env("OLLAMA_MODELS"):
        return Path(custom)
    service = Path("/usr/share/ollama/.ollama/models")
    if system.os == "linux" and system.exists(service):
        return service
    return system.home() / ".ollama" / "models"


def cpu_feature(system: System) -> str | None:
    """`AVX2` or `NEON` when the CPU has it (llama.cpp's fast paths), else None."""
    if system.arch == "arm64":
        return "NEON"
    if system.os == "linux":
        info = system.read_text(Path("/proc/cpuinfo")) or ""
        return "AVX2" if re.search(r"^flags\s*:.*\bavx2\b", info, re.M) else None
    if system.os == "macos":
        r = system.run(["sysctl", "-n", "machdep.cpu.leaf7_features"])
        return "AVX2" if r and r.ok and "AVX2" in r.stdout.upper() else None
    if system.os == "windows":
        return "AVX2" if system.windows_processor_feature(40) else None
    return None


def _nvidia(system: System) -> Gpu | None:
    r = system.run(
        ["nvidia-smi", "--query-gpu=name,driver_version,memory.total,memory.free", "--format=csv,noheader,nounits"]
    )
    if not r or not r.ok or not r.stdout.strip():
        return None
    rows = [[c.strip() for c in line.split(",")] for line in r.stdout.strip().splitlines()]
    try:
        total = sum(float(row[2]) for row in rows) * _MIB / GB
        free = sum(float(row[3]) for row in rows) * _MIB / GB
    except (IndexError, ValueError):
        return None
    name = rows[0][0] + (f" ×{len(rows)}" if len(rows) > 1 else "")
    driver = rows[0][1]
    header = system.run(["nvidia-smi"])
    cuda = re.search(r"CUDA Version:\s*([\d.]+)", header.stdout) if header and header.ok else None
    runtime = f"driver {driver}" + (f" · CUDA {cuda.group(1)}" if cuda else "")
    major = int(driver.split(".")[0]) if driver.split(".")[0].isdigit() else None
    return Gpu("nvidia", name, round(total, 1), round(free, 1), runtime, major)


def _amd(system: System) -> Gpu | None:
    if system.os != "linux":
        return None
    r = system.run(["rocm-smi", "--showproductname", "--showmeminfo", "vram", "--json"])
    if not r or not r.ok:
        return None
    try:
        cards = [c for k, c in json.loads(r.stdout).items() if k.startswith("card")]
        total = sum(int(c["VRAM Total Memory (B)"]) for c in cards)
        used = sum(int(c["VRAM Total Used Memory (B)"]) for c in cards)
        name = cards[0].get("Card Series") or cards[0].get("Card series") or "AMD GPU"
    except (ValueError, KeyError, IndexError, TypeError):
        return None
    version = (system.read_text(Path("/opt/rocm/.info/version")) or "").strip()
    runtime = f"ROCm {version.split('-')[0]}" if version else "ROCm"
    name += f" ×{len(cards)}" if len(cards) > 1 else ""
    return Gpu("amd", name, round(total / GB, 1), round((total - used) / GB, 1), runtime)


def _apple(system: System) -> Gpu | None:
    if system.os != "macos" or system.arch != "arm64":
        return None
    r = system.run(["sysctl", "-n", "machdep.cpu.brand_string"])
    name = r.stdout.strip() if r and r.ok and r.stdout.strip() else "Apple silicon"
    ram = system.ram_bytes() / GB
    return Gpu("apple", name, round(ram, 1), None, "Metal", unified=True)


def detect_gpu(system: System) -> Gpu | None:
    """The GPU Ollama can use: NVIDIA (CUDA), AMD (ROCm, Linux) or Apple
    silicon (Metal); None when models run on the CPU."""
    return _nvidia(system) or _amd(system) or _apple(system)


def hardware_profile(system: System, gpu: Gpu | None = None) -> dict:
    gpu = gpu if gpu is not None else detect_gpu(system)
    return {
        "os": system.os,
        "arch": system.arch,
        "cpuCores": system.cpu_cores(),
        "ramGb": round(system.ram_bytes() / GB, 1),
        "diskFreeGb": round(system.disk_free_bytes(models_dir(system)) / GB, 1),
        "gpuName": gpu.name if gpu else None,
        "vramTotalGb": gpu.total_gb if gpu and not gpu.unified else None,
        "vramFreeGb": gpu.free_gb if gpu and not gpu.unified else None,
        "unifiedMemory": bool(gpu and gpu.unified),
    }
