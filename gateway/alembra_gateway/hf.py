"""The Hugging Face catalog, proxied for the client (step B3): GGUF search,
a repository's quantizations with sizes, licenses, and the curated
Recommended list. Returns the client's `HfModel` and `GgufFile` shapes."""

from __future__ import annotations

import asyncio
import re
import time
from collections.abc import Awaitable, Callable
from typing import Any

import httpx

from .recommended import bundled

API = "https://huggingface.co/api"

#: Search and file lists change slowly; a short cache keeps typing in the
#: search field from asking Hugging Face for every keystroke twice.
CACHE_SECONDS = 10 * 60

_EXPAND = ["downloads", "lastModified", "cardData", "tags"]

#: `phi-4-Q4_K_M.gguf`, `…-UD-Q2_K_XL.gguf`, `…-Q8_0-00001-of-00002.gguf`.
_QUANT = re.compile(r"[-_.]((?:UD-)?(?:IQ\d\w*?|Q\d\w*?|BF16|F16|F32))(?:-(\d{5})-of-(\d{5}))?\.gguf$", re.IGNORECASE)


class HfNotFound(Exception):
    """No such repository, or it is private or gated."""


class HfUnavailable(Exception):
    """Hugging Face did not answer."""


def license_of(model: dict[str, Any]) -> str:
    """The license from the model card, or its `license:` tag: an SPDX id such
    as `apache-2.0`, or a name such as `gemma`; `other` when it says nothing
    more."""
    card = model.get("cardData") or {}
    license_ = card.get("license")
    if isinstance(license_, list):
        license_ = license_[0] if license_ else None
    if license_ == "other" and card.get("license_name"):
        return str(card["license_name"])
    if license_:
        return str(license_)
    tags = [t.removeprefix("license:") for t in model.get("tags", []) if t.startswith("license:")]
    return tags[0] if tags else "other"


def hf_model(model: dict[str, Any], specialty: str | None = None) -> dict[str, Any]:
    return {
        "repoId": model["id"],
        "downloads": model.get("downloads", 0),
        "lastModified": model.get("lastModified"),
        "license": license_of(model),
        "specialty": specialty,
    }


def gguf_files(tree: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """A repository's quantizations: one entry per single-file GGUF, and one
    per split GGUF (`*-00001-of-0000N.gguf`) with all its parts' size. Vision
    projectors (`mmproj-*`) are not models and are left out."""
    singles: list[dict[str, Any]] = []
    splits: dict[tuple[str, str], dict[str, Any]] = {}
    for f in tree:
        path = f.get("path", "")
        name = path.rsplit("/", 1)[-1]
        if f.get("type") == "directory" or not name.lower().endswith(".gguf") or name.lower().startswith("mmproj"):
            continue
        m = _QUANT.search(name)
        if not m:
            continue
        size = (f.get("lfs") or {}).get("size") or f.get("size") or 0
        quant = m.group(1).upper()
        if m.group(2):
            key = (path.rsplit("/", 1)[0] if "/" in path else "", quant)
            entry = splits.setdefault(key, {"fileName": path, "quantization": quant, "sizeBytes": 0, "split": True})
            entry["sizeBytes"] += size
            if m.group(2) == "00001":
                entry["fileName"] = path
        else:
            singles.append({"fileName": path, "quantization": quant, "sizeBytes": size, "split": False})
    # Ollama pulls by quantization tag (`hf.co/{repo}:Q4_K_M`), so a repository
    # holding one quantization twice (in two folders) shows it once; a single
    # file wins over a split one.
    files: dict[str, dict[str, Any]] = {}
    for f in singles + list(splits.values()):
        files.setdefault(f["quantization"], f)
    return sorted(files.values(), key=lambda f: f["sizeBytes"])


def recommended_list() -> dict[str, Any]:
    """The curated list shipped with the Gateway: the fallback for the one
    published on alembra.org (`recommended.py`)."""
    return bundled()


class HuggingFace:
    def __init__(
        self,
        http: httpx.AsyncClient,
        clock: Callable[[], float] = time.monotonic,
        auth: Callable[[], dict[str, str]] = dict,
        picks: Callable[[], Awaitable[dict[str, Any]]] | None = None,
    ) -> None:
        self._http = http
        self._clock = clock
        #: The Hugging Face token's header, when one is set (step B5), so
        #: gated and private repositories can be listed.
        self._auth = auth
        #: The curated list to look up: by default the bundled one.
        self._picks = picks
        self._cache: dict[str, tuple[float, Any]] = {}

    async def _get(self, path: str, params: list[tuple[str, str]] | None = None) -> Any:
        headers = self._auth()
        key = ("auth:" if headers else "") + path + "?" + "&".join(f"{k}={v}" for k, v in params or [])
        now = self._clock()
        if (hit := self._cache.get(key)) and now - hit[0] < CACHE_SECONDS:
            return hit[1]
        try:
            r = await self._http.get(f"{API}{path}", params=params, headers=headers, timeout=20)
        except httpx.TransportError as e:
            raise HfUnavailable("Hugging Face did not answer. Installed models keep working.") from e
        # Hugging Face answers 401 for a repository that does not exist, so as
        # not to tell it apart from a private one.
        if r.status_code in (401, 404):
            raise HfNotFound("No such repository on Hugging Face, or it is private or gated.")
        if r.status_code >= 400:
            raise HfUnavailable(f"Hugging Face answered {r.status_code}. Installed models keep working.")
        data = r.json()
        self._cache[key] = (now, data)
        return data

    async def search(self, query: str, limit: int = 20) -> list[dict[str, Any]]:
        """GGUF repositories matching [query], most downloaded first."""
        params = [
            ("search", query),
            ("filter", "gguf"),
            ("sort", "downloads"),
            ("direction", "-1"),
            ("limit", str(max(1, min(limit, 100)))),
            *[("expand[]", e) for e in _EXPAND],
        ]
        return [hf_model(m) for m in await self._get("/models", params)]

    async def model(self, repo_id: str, specialty: str | None = None) -> dict[str, Any]:
        data = await self._get(f"/models/{repo_id}", [("expand[]", e) for e in _EXPAND])
        return hf_model(data, specialty)

    async def files(self, repo_id: str) -> list[dict[str, Any]]:
        """[repo_id]'s quantizations, with sizes and split flags."""
        return gguf_files(await self._get(f"/models/{repo_id}/tree/main", [("recursive", "true")]))

    async def recommended(self) -> list[dict[str, Any]]:
        """The curated list, with each model's downloads, date and license
        from Hugging Face. A model that cannot be found is left out."""
        picks = (await self._picks() if self._picks else recommended_list())["models"]
        found = await asyncio.gather(*(self.model(p["repoId"], p["specialty"]) for p in picks), return_exceptions=True)
        for result in found:
            if isinstance(result, HfUnavailable):
                raise result
        return [m for m in found if isinstance(m, dict)]
