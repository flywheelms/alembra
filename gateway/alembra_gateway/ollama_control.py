"""Starting and updating Ollama (step B2). Nothing runs silently: starting is
done as this user, and an update asks the system for the user's password
(`pkexec` on Linux) after the user confirmed it in the client."""

from __future__ import annotations

import asyncio
import hashlib
import shutil
import tempfile
from collections.abc import AsyncIterator, Awaitable, Callable
from pathlib import Path

import httpx

from .doctor import find_ollama, installed_version, linux_service_installed
from .ollama import OllamaClient, OllamaError, OllamaUnavailable
from .releases import Asset, Release, Releases, parse_version
from .system import System


class OllamaControlError(Exception):
    """Ollama could not be started or updated; the message says why, in plain words."""

    def __init__(self, message: str, status_code: int = 409) -> None:
        super().__init__(message)
        self.status_code = status_code


async def _answers(ollama: OllamaClient) -> str | None:
    try:
        return await ollama.version()
    except (OllamaUnavailable, OllamaError):
        return None


async def wait_until_answers(
    ollama: OllamaClient, seconds: float, sleep: Callable[[float], Awaitable[None]] = asyncio.sleep
) -> str | None:
    """Ollama's version once it answers, or None after [seconds]."""
    for _ in range(max(1, int(seconds * 2))):
        if version := await _answers(ollama):
            return version
        await sleep(0.5)
    return None


async def start_ollama(
    system: System,
    ollama: OllamaClient,
    log: Path | None = None,
    sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
) -> None:
    """Starts Ollama as this user (`startOllama`). A Linux system service needs
    `sudo`, so the client gets a command to copy instead."""
    if await _answers(ollama):
        return
    if linux_service_installed(system):
        raise OllamaControlError("Ollama runs as a system service. Start it with: sudo systemctl start ollama")
    app = {
        "macos": Path("/Applications/Ollama.app"),
        "windows": Path(system.env("LOCALAPPDATA") or "") / "Programs" / "Ollama" / "ollama app.exe",
    }.get(system.os)
    if app is not None and system.exists(app):
        system.spawn(["open", "-a", str(app)] if system.os == "macos" else [str(app)], log)
    else:
        binary = find_ollama(system)
        if binary is None:
            raise OllamaControlError("Ollama is not installed.", status_code=404)
        system.spawn([binary, "serve"], log)
    if not await wait_until_answers(ollama, 15, sleep):
        raise OllamaControlError("Ollama did not start. Try `ollama serve` in a terminal to see why.", 502)


# Updating ---------------------------------------------------------------------

#: Run as root by `pkexec`, so the system asks for the password once. Moves the
#: old Ollama aside, unpacks the release, checks that the new one runs and, for a
#: system service, that it answers; on any failure puts the old one back and
#: starts it again. Prints `@phase …` lines for the client's progress.
LINUX_INSTALL_SCRIPT = r"""
set -u
PREFIX=$1; ARCHIVE=$2; EXTRA=$3; SERVICE=$4
BACKUP="$PREFIX/lib/.ollama-previous-alembra"
restore() {
  if [ -e "$BACKUP/bin-ollama" ]; then
    rm -rf "$PREFIX/lib/ollama"
    if [ -d "$BACKUP/lib-ollama" ]; then mv "$BACKUP/lib-ollama" "$PREFIX/lib/ollama"; fi
    mv -f "$BACKUP/bin-ollama" "$PREFIX/bin/ollama"
  fi
  rm -rf "$BACKUP"
  if [ "$SERVICE" = 1 ]; then systemctl start ollama; fi
}
fail() { echo "@error $1"; restore; exit 3; }
echo "@phase stopping"
if [ "$SERVICE" = 1 ]; then systemctl stop ollama; fi
rm -rf "$BACKUP"; mkdir -p "$BACKUP" || fail "could not prepare the update"
mv "$PREFIX/bin/ollama" "$BACKUP/bin-ollama" || fail "could not move the old Ollama aside"
if [ -d "$PREFIX/lib/ollama" ]; then
  mv "$PREFIX/lib/ollama" "$BACKUP/lib-ollama" || fail "could not move the old Ollama aside"
fi
echo "@phase installing"
tar --zstd -xf "$ARCHIVE" -C "$PREFIX" || fail "could not unpack the release"
if [ -n "$EXTRA" ]; then tar --zstd -xf "$EXTRA" -C "$PREFIX" || fail "could not unpack the release"; fi
"$PREFIX/bin/ollama" --version >/dev/null 2>&1 || fail "the new Ollama does not run on this computer"
if [ "$SERVICE" = 1 ]; then
  echo "@phase starting"
  systemctl start ollama || fail "the new Ollama did not start"
  ok=0
  for i in $(seq 1 30); do
    if "$PREFIX/bin/ollama" list >/dev/null 2>&1; then ok=1; break; fi
    sleep 1
  done
  if [ "$ok" != 1 ]; then systemctl stop ollama; fail "the new Ollama did not answer"; fi
fi
rm -rf "$BACKUP"
echo "@done"
"""

#: `pkexec`: the user dismissed the password prompt, or was not authorized.
_PKEXEC_DECLINED = (126, 127)


def release_assets(system: System, release: Release, old_prefix: Path | None) -> list[Asset]:
    """The release files to install on this machine: the archive for this OS
    and processor and, on Linux, the ROCm add-on when the old install had it."""
    if system.os == "linux":
        arch = {"x86_64": "amd64", "arm64": "arm64"}.get(system.arch)
        names = [f"ollama-linux-{arch}.tar.zst"]
        if arch == "amd64" and old_prefix and system.exists(old_prefix / "lib" / "ollama" / "rocm"):
            names.append("ollama-linux-amd64-rocm.tar.zst")
    elif system.os == "macos":
        names = ["Ollama-darwin.zip"]
    elif system.os == "windows":
        names = ["OllamaSetup.exe"]
    else:
        names = []
    missing = [n for n in names if n not in release.assets]
    if not names or missing:
        raise OllamaControlError(f"Ollama {release.version} has no release for this computer.", 404)
    return [release.assets[n] for n in names]


def checksums(text: str) -> dict[str, str]:
    """`sha256sum.txt`: `<hex>  <file>` per line."""
    sums = {}
    for line in text.splitlines():
        parts = line.split()
        if len(parts) >= 2:
            sums[parts[-1].lstrip("*").removeprefix("./")] = parts[0].lower()
    return sums


class OllamaUpdater:
    def __init__(
        self,
        system: System,
        ollama: OllamaClient,
        releases: Releases,
        http: httpx.AsyncClient,
        *,
        offline: Callable[[], bool],
        busy: Callable[[], bool] = lambda: False,
        log: Path | None = None,
        sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
    ) -> None:
        self.system = system
        self.ollama = ollama
        self.releases = releases
        self.http = http
        self.offline = offline
        self.busy = busy
        self.log = log
        self.sleep = sleep
        self.running = False

    async def update(self) -> AsyncIterator[dict]:
        """`updateOllama`: yields `OllamaUpdateProgress` (downloading,
        stopping, installing, starting, done). Ollama keeps running while the
        release downloads. Raises [OllamaControlError] when it cannot finish;
        Ollama is then back on the version it had and running, where it can be."""
        if self.offline():
            raise OllamaControlError("Offline Lock is on, so Ollama cannot be updated.", 403)
        if self.busy():
            raise OllamaControlError("Wait for the model downloads to finish, then update Ollama.")
        if self.running:
            raise OllamaControlError("Ollama is already being updated.")
        self.running = True
        try:
            async for p in self._update():
                yield p
        finally:
            self.running = False

    async def _update(self) -> AsyncIterator[dict]:
        s = self.system
        binary = find_ollama(s)
        old = (await _answers(self.ollama)) or (binary and installed_version(s, binary))
        if not old or not binary:
            raise OllamaControlError("Ollama is not installed.", 404)
        release = await self.releases.latest()
        if (parse_version(release.version) or ()) <= (parse_version(old) or ()):
            yield {"phase": "done", "completedBytes": 0, "totalBytes": 0}
            return
        prefix = Path(binary).resolve().parent.parent
        assets = release_assets(s, release, prefix)
        if s.os == "linux" and not s.which("zstd"):
            raise OllamaControlError(
                "Updating needs zstd. Install it (for example `sudo apt install zstd`), then try again."
            )

        with tempfile.TemporaryDirectory(prefix="alembra-ollama-") as tmp:
            files = []
            async for p in self._download(release, assets, Path(tmp)):
                if isinstance(p, Path):
                    files.append(p)
                else:
                    yield p
            install = {"linux": self._install_linux, "macos": self._install_macos, "windows": self._install_windows}
            async for p in install[s.os](old, release.version, prefix, files):
                yield p
        yield {"phase": "done", "completedBytes": 0, "totalBytes": 0}

    async def _download(self, release: Release, assets: list[Asset], folder: Path) -> AsyncIterator[dict | Path]:
        """Downloads [assets], checking each one's SHA-256 against the
        release's `sha256sum.txt` (and GitHub's digest, when given)."""
        sums_asset = release.assets.get("sha256sum.txt")
        sums = {}
        if sums_asset:
            r = await self.http.get(sums_asset.url, follow_redirects=True, timeout=30)
            r.raise_for_status()
            sums = checksums(r.text)
        total = sum(a.size for a in assets)
        done = 0
        for asset in assets:
            expected = sums.get(asset.name) or (asset.digest or "").removeprefix("sha256:") or None
            if expected is None:
                raise OllamaControlError(f"Ollama {release.version} publishes no checksum for {asset.name}.", 502)
            path = folder / asset.name
            digest = hashlib.sha256()
            async with self.http.stream("GET", asset.url, follow_redirects=True, timeout=60) as r:
                r.raise_for_status()
                with path.open("wb") as out:
                    async for chunk in r.aiter_bytes(1 << 20):
                        out.write(chunk)
                        digest.update(chunk)
                        done += len(chunk)
                        yield {"phase": "downloading", "completedBytes": done, "totalBytes": total}
            got = digest.hexdigest()
            if got != expected.lower() or (asset.digest and asset.digest.removeprefix("sha256:") != got):
                raise OllamaControlError(
                    f"The download of Ollama {release.version} is damaged (its checksum does not match). "
                    "Nothing was changed.",
                    502,
                )
            yield path

    def _stop_user_ollama(self) -> None:
        for p in self.system.processes("ollama"):
            p.terminate()
        for p in self.system.processes("ollama"):
            try:
                p.wait(timeout=10)
            except Exception:  # noqa: BLE001
                p.kill()

    async def _confirm(self, old: str, new: str, *, start: list[str] | None) -> None:
        if start:
            self.system.spawn(start, self.log)
        running = await wait_until_answers(self.ollama, 30, self.sleep)
        if running != new:
            raise OllamaControlError(
                f"Ollama {new} was installed but does not answer. Install it from ollama.com/download.", 502
            )

    async def _install_linux(self, old: str, new: str, prefix: Path, files: list[Path]) -> AsyncIterator[dict]:
        s = self.system
        if prefix.name == "" or not s.exists(prefix / "bin"):
            raise OllamaControlError("Alembra cannot tell where Ollama is installed.", 404)
        if not s.which("pkexec"):
            raise OllamaControlError(
                "Updating needs pkexec to ask for your password. Run the installer instead: "
                "curl -fsSL https://ollama.com/install.sh | sh"
            )
        service = linux_service_installed(s)
        if not service:
            yield {"phase": "stopping", "completedBytes": 0, "totalBytes": 0}
            await asyncio.to_thread(self._stop_user_ollama)
        args = [
            "pkexec", "/bin/sh", "-c", LINUX_INSTALL_SCRIPT, "alembra-update",
            str(prefix), str(files[0]), str(files[1]) if len(files) > 1 else "", "1" if service else "0",
        ]  # fmt: skip
        error = None
        code = 0
        async for line in s.run_lines(args):
            if isinstance(line, int):
                code = line
            elif line.startswith("@phase "):
                phase = line.removeprefix("@phase ")
                if not (phase == "stopping" and not service):
                    yield {"phase": phase, "completedBytes": 0, "totalBytes": 0}
            elif line.startswith("@error "):
                error = line.removeprefix("@error ")
        if code != 0:
            if not service:
                # This user's Ollama was stopped first; start it again.
                s.spawn([str(prefix / "bin" / "ollama"), "serve"], self.log)
            if code in _PKEXEC_DECLINED:
                raise OllamaControlError(
                    f"Permission to install was not given, so Ollama is still {old}. It is running again."
                )
            raise OllamaControlError(
                f"The update did not finish ({error or f'exit code {code}'}), so Ollama is still {old}. "
                "It is running again.",
                502,
            )
        if not service:
            yield {"phase": "starting", "completedBytes": 0, "totalBytes": 0}
        await self._confirm(old, new, start=None if service else [str(prefix / "bin" / "ollama"), "serve"])

    async def _install_macos(self, old: str, new: str, prefix: Path, files: list[Path]) -> AsyncIterator[dict]:
        s = self.system
        app = Path("/Applications/Ollama.app")
        previous = app.with_name("Ollama.app.previous-alembra")
        yield {"phase": "stopping", "completedBytes": 0, "totalBytes": 0}
        s.run(["osascript", "-e", 'quit app "Ollama"'])
        await asyncio.to_thread(self._stop_user_ollama)
        yield {"phase": "installing", "completedBytes": 0, "totalBytes": 0}
        try:
            if previous.exists():
                shutil.rmtree(previous)
            app.rename(previous)
        except OSError as e:
            s.spawn(["open", "-a", str(app)], self.log)
            raise OllamaControlError(f"Alembra cannot replace {app} ({e.strerror}). Ollama is still {old}.") from e
        unpacked = s.run(["ditto", "-x", "-k", str(files[0]), str(app.parent)], timeout=600)
        yield {"phase": "starting", "completedBytes": 0, "totalBytes": 0}
        try:
            if not unpacked or not unpacked.ok:
                raise OllamaControlError(f"The update did not finish, so Ollama is still {old}. It is running again.")
            await self._confirm(old, new, start=["open", "-a", str(app)])
        except OllamaControlError:
            shutil.rmtree(app, ignore_errors=True)
            previous.rename(app)
            s.spawn(["open", "-a", str(app)], self.log)
            raise
        shutil.rmtree(previous, ignore_errors=True)

    async def _install_windows(self, old: str, new: str, prefix: Path, files: list[Path]) -> AsyncIterator[dict]:
        s = self.system
        app = Path(s.env("LOCALAPPDATA") or "") / "Programs" / "Ollama" / "ollama app.exe"
        yield {"phase": "stopping", "completedBytes": 0, "totalBytes": 0}
        s.run(["taskkill", "/IM", "ollama app.exe", "/F"])
        s.run(["taskkill", "/IM", "ollama.exe", "/F"])
        yield {"phase": "installing", "completedBytes": 0, "totalBytes": 0}
        # Inno Setup: silent, and it rolls itself back if it fails.
        r = s.run([str(files[0]), "/VERYSILENT", "/NORESTART", "/SUPPRESSMSGBOXES"], timeout=900)
        yield {"phase": "starting", "completedBytes": 0, "totalBytes": 0}
        if not r or not r.ok:
            s.spawn([str(app)], self.log)
            raise OllamaControlError(f"The update did not finish, so Ollama is still {old}. It is running again.")
        await self._confirm(old, new, start=None if await _answers(self.ollama) else [str(app)])
