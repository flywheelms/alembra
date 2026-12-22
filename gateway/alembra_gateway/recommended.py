"""The curated Recommended list: published on alembra.org so it can change
without a release, with the copy shipped in the Gateway as the fallback.

The list is one file in the repository, `alembra_gateway/data/recommended.json`.
The site publishes it at [URL] whenever it changes on main, and each release
ships the copy it was built with. The Gateway uses whichever copy has the
highest `version`: the one on alembra.org, the last one it downloaded (kept in
[cache_file], so a restart without the internet keeps it), or its own. A copy
that cannot be read, or holds no valid models, is ignored."""

from __future__ import annotations

import json
import re
import time
from collections.abc import Callable
from importlib import resources
from pathlib import Path
from typing import Any

import httpx

URL = "https://alembra.org/local-model-gateway/recommended.json"

#: The list changes rarely; checking a few times a day is plenty.
CACHE_SECONDS = 6 * 60 * 60

#: After a failed download, how long to use what is saved or bundled before
#: trying again, so an unreachable site does not slow every Recommended tab.
RETRY_SECONDS = 5 * 60

#: More than this is not a short list any more, so the rest is left out.
MAX_MODELS = 12

_REPO = re.compile(r"^[\w.-]+/[\w.-]+$")


def bundled() -> dict[str, Any]:
    """The list shipped with this Gateway."""
    return json.loads(resources.files("alembra_gateway").joinpath("data/recommended.json").read_text())


def valid(data: Any) -> dict[str, Any] | None:
    """[data] as a list the Gateway can use, or None. Models without a
    `{owner}/{repo}` id or a specialty are left out; so is everything past
    [MAX_MODELS]. Fields this Gateway does not know are ignored."""
    if not isinstance(data, dict) or not isinstance(data.get("version"), int) or isinstance(data["version"], bool):
        return None
    models = [
        {"repoId": m["repoId"], "specialty": m["specialty"]}
        for m in data.get("models") or []
        if isinstance(m, dict)
        and isinstance(m.get("repoId"), str)
        and _REPO.match(m["repoId"])
        and isinstance(m.get("specialty"), str)
        and m["specialty"].strip()
    ][:MAX_MODELS]
    return {"version": data["version"], "models": models} if models else None


class RecommendedList:
    """The newest copy of the list among alembra.org, the saved download, and
    the bundled file."""

    def __init__(
        self,
        http: httpx.AsyncClient,
        cache_file: Path | None,
        *,
        clock: Callable[[], float] = time.time,
        url: str = URL,
    ) -> None:
        self._http = http
        self._cache_file = cache_file
        self._clock = clock
        self._url = url
        self._fetched_at: float | None = None
        self._saved: dict[str, Any] | None = None
        self._loaded = False
        self._failed_at: float | None = None

    def _read_saved(self) -> None:
        if self._loaded:
            return
        self._loaded = True
        if not (self._cache_file and self._cache_file.exists()):
            return
        try:
            saved = json.loads(self._cache_file.read_text())
            self._saved = valid(saved.get("list"))
            self._fetched_at = float(saved["fetchedAt"]) if self._saved else None
        except (OSError, ValueError, KeyError, TypeError, AttributeError):
            self._saved = None

    async def current(self) -> dict[str, Any]:
        """The list to show. Downloads it again when the saved copy is more
        than [CACHE_SECONDS] old. Offline Lock's refusal is not caught: the
        Recommended tab cannot reach Hugging Face either."""
        self._read_saved()
        now = self._clock()
        stale = self._fetched_at is None or now - self._fetched_at >= CACHE_SECONDS
        backing_off = self._failed_at is not None and now - self._failed_at < RETRY_SECONDS
        if stale and not backing_off:
            await self._fetch(now)
        own = valid(bundled())
        candidates = [c for c in (self._saved, own) if c]
        return max(candidates, key=lambda c: c["version"])

    async def _fetch(self, now: float) -> None:
        try:
            r = await self._http.get(self._url, timeout=10)
            r.raise_for_status()
            data = valid(r.json())
        except (httpx.HTTPError, ValueError):
            data = None
        if data is None:
            # Not reachable, or not a list: use what is saved or bundled, and
            # try again after [RETRY_SECONDS].
            self._failed_at = now
            return
        self._saved, self._fetched_at, self._failed_at = data, now, None
        if self._cache_file:
            try:
                self._cache_file.parent.mkdir(parents=True, exist_ok=True)
                self._cache_file.write_text(json.dumps({"fetchedAt": now, "list": data}))
            except OSError:
                pass
