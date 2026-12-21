"""Ollama's releases on GitHub (step B2): the latest one, cached for a day and
never looked up under Offline Lock."""

from __future__ import annotations

import json
import re
import time
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path

import httpx

from .offline import OfflineLocked

__all__ = ["OfflineLocked", "Release", "Releases"]

LATEST_URL = "https://api.github.com/repos/ollama/ollama/releases/latest"

#: Pulling `hf.co/{owner}/{repo}:{quant}` works through Hugging Face's
#: Ollama-compatible registry, announced on 2024-10-16. Ollama's release
#: notes never name the first version that pulls from it, so this is the first
#: release published after the announcement (0.4.0, 2024-10-21); older ones
#: may work but are not relied on.
MIN_VERSION_FOR_HF = "0.4.0"

CACHE_SECONDS = 24 * 60 * 60


def parse_version(text: str) -> tuple[int, ...] | None:
    """`0.32.1` from `v0.32.1`, `ollama version is 0.32.1` or a client warning."""
    found = re.findall(r"(\d+)\.(\d+)\.(\d+)", text)
    return tuple(int(n) for n in found[-1]) if found else None


def version_text(v: tuple[int, ...]) -> str:
    return ".".join(str(n) for n in v)


@dataclass(frozen=True)
class Asset:
    name: str
    url: str
    size: int
    #: `sha256:…` as GitHub reports it, when it does.
    digest: str | None = None


@dataclass(frozen=True)
class Release:
    version: str
    notes_url: str
    assets: dict[str, Asset] = field(default_factory=dict)

    @classmethod
    def from_github(cls, data: dict) -> Release:
        return cls(
            version=data["tag_name"].lstrip("v"),
            notes_url=data.get("html_url", ""),
            assets={
                a["name"]: Asset(a["name"], a["browser_download_url"], a.get("size", 0), a.get("digest"))
                for a in data.get("assets", [])
            },
        )


class Releases:
    """The latest Ollama release, kept for a day in memory and in [cache_file]."""

    def __init__(
        self,
        http: httpx.AsyncClient,
        cache_file: Path | None,
        *,
        offline: Callable[[], bool],
        clock: Callable[[], float] = time.time,
    ) -> None:
        self._http = http
        self._cache_file = cache_file
        self._offline = offline
        self._clock = clock
        self._cached: tuple[float, dict] | None = None

    def _read_cache(self) -> tuple[float, dict] | None:
        if self._cached:
            return self._cached
        if self._cache_file and self._cache_file.exists():
            try:
                saved = json.loads(self._cache_file.read_text())
                self._cached = (float(saved["fetchedAt"]), saved["release"])
            except (OSError, ValueError, KeyError):
                return None
        return self._cached

    async def latest(self) -> Release:
        """Raises [OfflineLocked] under Offline Lock, and `httpx.HTTPError`
        when GitHub cannot be reached and nothing is cached."""
        if self._offline():
            raise OfflineLocked("Offline Lock is on.")
        cached = self._read_cache()
        now = self._clock()
        if cached and now - cached[0] < CACHE_SECONDS:
            return Release.from_github(cached[1])
        try:
            r = await self._http.get(LATEST_URL, headers={"Accept": "application/vnd.github+json"}, timeout=10)
            r.raise_for_status()
            data = r.json()
            if not isinstance(data, dict) or "tag_name" not in data:
                raise httpx.DecodingError("GitHub did not answer with a release.")
        except (httpx.HTTPError, ValueError) as e:
            if cached:
                return Release.from_github(cached[1])
            if isinstance(e, httpx.HTTPError):
                raise
            raise httpx.DecodingError("GitHub's answer could not be read.") from e
        self._cached = (now, data)
        if self._cache_file:
            try:
                self._cache_file.parent.mkdir(parents=True, exist_ok=True)
                self._cache_file.write_text(json.dumps({"fetchedAt": now, "release": data}))
            except OSError:
                pass
        return Release.from_github(data)
