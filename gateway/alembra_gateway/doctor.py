"""The Local Device Doctor's checks (step B2), in the client's `DoctorCheck`
shape: `id`, `label`, `status` (pass, warn, fail or skipped), `measured`,
`message`, `remediationId` and, for Ollama, `updateVersion`. The wording
follows the review build's sample data (`app/lib/data/mock/mock_on_device.dart`)."""

from __future__ import annotations

import asyncio
import time
from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlparse

import httpx

from .hardware import GB, cpu_feature, detect_gpu, models_dir
from .ollama import OllamaClient, OllamaError, OllamaUnavailable
from .releases import MIN_VERSION_FOR_HF, OfflineLocked, Releases, parse_version, version_text
from .system import System

LABELS = {
    "os": "Operating system and CPU",
    "gpu": "GPU and memory",
    "disk": "Disk space",
    "ollama": "Ollama",
    "huggingFace": "Hugging Face Hub",
    "hfToken": "Hugging Face token",
    "hfSshKey": "Ollama key for private repositories",
}
CHECK_IDS = list(LABELS)

#: Ollama's GPU docs: NVIDIA driver 550 or newer.
MIN_NVIDIA_DRIVER = 550

#: Free space below which the disk check fails or warns.
DISK_FAIL_GB = 5
DISK_WARN_GB = 20

HF_PROBE_URL = "https://huggingface.co/api/models?limit=1"

_OS_NAMES = {"linux": "Linux", "macos": "macOS", "windows": "Windows"}


def check(
    id: str,
    status: str,
    measured: str,
    message: str,
    remediation: str | None = None,
    update_version: str | None = None,
) -> dict:
    return {
        "id": id,
        "label": LABELS[id],
        "status": status,
        "measured": measured,
        "message": message,
        "remediationId": remediation,
        "updateVersion": update_version,
    }


def linux_service_installed(system: System) -> bool:
    """Whether Ollama is installed as a systemd service, as its Linux installer does."""
    if system.os != "linux":
        return False
    r = system.run(["systemctl", "list-unit-files", "ollama.service", "--no-legend"])
    return bool(r and r.ok and r.stdout.strip())


def find_ollama(system: System) -> str | None:
    """The `ollama` program, on the PATH or where its installers put it."""
    if found := system.which("ollama"):
        return found
    candidates = {
        "macos": [Path("/Applications/Ollama.app/Contents/Resources/ollama")],
        "windows": [Path(system.env("LOCALAPPDATA") or "") / "Programs" / "Ollama" / "ollama.exe"],
        "linux": [Path("/usr/local/bin/ollama"), Path("/usr/bin/ollama")],
    }.get(system.os, [])
    return next((str(p) for p in candidates if system.exists(p)), None)


def installed_version(system: System, binary: str) -> str | None:
    """From `ollama --version`, which works while Ollama is stopped."""
    r = system.run([binary, "--version"])
    v = parse_version((r.stdout + r.stderr) if r else "")
    return version_text(v) if v else None


def public_key_path(system: System) -> Path | None:
    """The key Ollama signs private-repository pulls with: the service user's
    on Linux, otherwise this user's."""
    candidates = [system.home() / ".ollama" / "id_ed25519.pub"]
    if linux_service_installed(system):
        candidates.insert(0, Path("/usr/share/ollama/.ollama/id_ed25519.pub"))
    return next((p for p in candidates if system.read_text(p)), None)


def ago(seconds: float) -> str:
    """`just now`, `5 min ago`, `3 h ago`, `2 days ago`."""
    if seconds < 60:
        return "just now"
    if seconds < 3600:
        return f"{int(seconds // 60)} min ago"
    if seconds < 86400:
        return f"{int(seconds // 3600)} h ago"
    days = int(seconds // 86400)
    return f"{days} day{'s' if days != 1 else ''} ago"


def _short(system: System, path: Path) -> str:
    """[path] as the user knows it, with the home folder as `~`, in the form
    of the system it is on: `~/.ollama/models`, or `~\\.ollama\\models` on
    Windows."""
    sep = "\\" if system.os == "windows" else "/"
    try:
        rest = path.relative_to(system.home()).parts
    except ValueError:
        return str(path) if system.os == "windows" else path.as_posix()
    return sep.join(["~", *rest])


@dataclass
class DoctorContext:
    system: System
    ollama: OllamaClient
    ollama_url: str
    releases: Releases
    http: httpx.AsyncClient
    offline: Callable[[], bool]
    #: The Hugging Face token's status (step B5): `set`, `rejected`, or None
    #: when none is set; and when it was last checked (seconds since the epoch).
    #: Checked again online; under Offline Lock the last status is shown.
    hf_token_status: Callable[[bool], Awaitable[tuple[str | None, float | None]]] | None = None
    clock: Callable[[], float] = time.time


class Doctor:
    def __init__(self, ctx: DoctorContext) -> None:
        self.ctx = ctx

    async def run_all(self) -> list[dict]:
        return list(await asyncio.gather(*(self.run(i) for i in CHECK_IDS)))

    async def run(self, check_id: str) -> dict:
        method = getattr(self, f"_{check_id}", None)
        if method is None:
            raise KeyError(check_id)
        return await method()

    # Checks -------------------------------------------------------------------

    async def _os(self) -> dict:
        s = self.ctx.system
        feature = await asyncio.to_thread(cpu_feature, s)
        parts = [f"{_OS_NAMES.get(s.os, s.os)} {s.arch}", f"{s.cpu_cores()} cores"]
        if feature:
            parts.append(feature)
        measured = " · ".join(parts)
        if s.os not in _OS_NAMES or s.arch not in ("x86_64", "arm64"):
            return check("os", "fail", measured, "Ollama does not run on this operating system or processor.")
        if s.arch == "x86_64" and feature is None:
            return check("os", "warn", measured, "This CPU has no AVX2, so models that run on the CPU are much slower.")
        return check("os", "pass", measured, "Supported.")

    async def _gpu(self) -> dict:
        s = self.ctx.system
        gpu = await asyncio.to_thread(detect_gpu, s)
        ram = f"{s.ram_bytes() / GB:.0f} GB RAM"
        if gpu is None:
            if s.os == "macos":
                return check("gpu", "fail", f"No supported GPU · {ram}", "Ollama runs on the CPU on Intel Macs.")
            return check(
                "gpu",
                "fail",
                f"No supported GPU · {ram}",
                "Models will run on the CPU, which is much slower.",
                "installGpuDriver",
            )
        if gpu.unified:
            return check("gpu", "pass", f"{gpu.name} · Metal · {gpu.total_gb:.0f} GB unified memory", "Ready.")
        memory = f"{gpu.total_gb:.0f} GB" + (f", {gpu.free_gb:.0f} GB free" if gpu.free_gb is not None else "")
        measured = f"{gpu.name} · {gpu.runtime} · {memory}"
        if gpu.vendor == "nvidia" and gpu.driver_major is not None and gpu.driver_major < MIN_NVIDIA_DRIVER:
            return check(
                "gpu",
                "warn",
                measured,
                f"The NVIDIA driver is older than Ollama needs ({MIN_NVIDIA_DRIVER} or later).",
                "installGpuDriver",
            )
        return check("gpu", "pass", measured, "Ready.")

    async def _disk(self) -> dict:
        s = self.ctx.system
        folder = models_dir(s)
        free = await asyncio.to_thread(s.disk_free_bytes, folder) / GB
        measured = f"{free:.0f} GB free in {_short(s, folder)}"
        if free < DISK_FAIL_GB:
            status = "fail"
        elif free < DISK_WARN_GB:
            status = "warn"
        else:
            return check("disk", "pass", measured, "Plenty of space.")
        return check(
            "disk",
            status,
            measured,
            "Not enough space for most models. Free some space or move the model folder (OLLAMA_MODELS).",
            "diskPath",
        )

    async def _ollama(self) -> dict:
        ctx = self.ctx
        s = ctx.system
        binary = await asyncio.to_thread(find_ollama, s)
        try:
            running = await ctx.ollama.version()
        except (OllamaUnavailable, OllamaError):
            running = None
        version = running or (binary and await asyncio.to_thread(installed_version, s, binary))
        if not version:
            return check("ollama", "fail", "Not installed", "Install Ollama to run On Device models.", "installOllama")
        update, update_note = await self._update_for(version)
        if running is None:
            return check(
                "ollama",
                "fail",
                "Not running",
                f"Ollama {version} is installed but not running.",
                "startOllama",
                update,
            )
        url = urlparse(ctx.ollama_url)
        host, port = url.hostname or "127.0.0.1", url.port or 11434
        lan = await asyncio.to_thread(s.lan_address)
        if lan and await asyncio.to_thread(s.can_connect, lan, port):
            return check(
                "ollama",
                "warn",
                f"{version} · listening on {lan}:{port}",
                "Ollama accepts connections from your network. Bind it to 127.0.0.1 unless you mean to share it.",
                "bindLoopback",
                update,
            )
        measured = f"{version} · running on {host}:{port}"
        if (parse_version(version) or ()) < (parse_version(MIN_VERSION_FOR_HF) or ()):
            return check(
                "ollama",
                "warn",
                measured,
                f"Ollama {version} is too old to download models from Hugging Face. "
                f"Update to {MIN_VERSION_FOR_HF} or later.",
                "installOllama",
                update,
            )
        return check("ollama", "pass", measured, f"Ready. {update_note}", None, update)

    async def _update_for(self, version: str) -> tuple[str | None, str]:
        """A newer release than [version], and what to say about it."""
        try:
            latest = await self.ctx.releases.latest()
        except OfflineLocked:
            return None, "Not checked for updates: Offline Lock is on."
        except httpx.HTTPError:
            return None, "Could not check for updates."
        newer = (parse_version(latest.version) or ()) > (parse_version(version) or ())
        return (latest.version, f"Ollama {latest.version} is available.") if newer else (None, "Up to date.")

    async def _huggingFace(self) -> dict:  # noqa: N802
        if self.ctx.offline():
            return check("huggingFace", "skipped", "Not checked", "Offline Lock is on.")
        started = time.monotonic()
        try:
            r = await self.ctx.http.get(HF_PROBE_URL, timeout=10)
            r.raise_for_status()
        except httpx.HTTPError:
            return check(
                "huggingFace", "warn", "Not reachable", "Check your network connection. Installed models keep working."
            )
        ms = round((time.monotonic() - started) * 1000)
        return check("huggingFace", "pass", f"Reachable · {ms} ms", "Ready.")

    async def _hfToken(self) -> dict:  # noqa: N802
        status, checked = (
            await self.ctx.hf_token_status(not self.ctx.offline()) if self.ctx.hf_token_status else (None, None)
        )
        if status == "set":
            when = f" {ago(self.ctx.clock() - checked)}" if checked is not None else ""
            return check("hfToken", "pass", f"Set · validated{when}", "Gated models can be downloaded.", "setHfToken")
        if status == "rejected":
            return check(
                "hfToken",
                "fail",
                "Rejected by Hugging Face",
                "The token is invalid or expired. Set a new one.",
                "setHfToken",
            )
        return check("hfToken", "skipped", "Not set (optional)", "Only needed for gated models.", "setHfToken")

    async def _hfSshKey(self) -> dict:  # noqa: N802
        s = self.ctx.system
        path = await asyncio.to_thread(public_key_path, s)
        if path is None:
            return check(
                "hfSshKey",
                "skipped",
                "Not found (optional)",
                "Ollama creates it the first time it runs. Only needed for private repositories.",
            )
        return check(
            "hfSshKey",
            "pass",
            f"Found {_short(s, path)}",
            "Add it to your Hugging Face account to pull private repositories.",
            "copySshKey",
        )
