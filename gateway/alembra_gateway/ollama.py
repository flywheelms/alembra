"""Ollama, through its HTTP API (step B1). Returns the client's shapes
(`app/lib/domain/on_device.dart`): `InstalledModel`, `PullProgress` and
`LoadedModel`, with the same field names."""

from __future__ import annotations

import asyncio
import json
from collections.abc import AsyncIterator
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx

DEFAULT_URL = "http://127.0.0.1:11434"

_GB = 1000**3

#: Ollama reports a model kept loaded (`keep_alive: -1`) as expiring centuries
#: from now; anything this far off is "kept loaded".
_KEPT_LOADED_AFTER = timedelta(days=365 * 10)


class OllamaUnavailable(Exception):
    """Ollama does not answer."""


class OllamaError(Exception):
    """Ollama answered with an error."""

    def __init__(self, message: str, status_code: int = 502) -> None:
        super().__init__(message)
        self.status_code = status_code


def kv_bytes_per_token(model_info: dict[str, Any]) -> int | None:
    """The KV cache per token of context, from a model's architecture in
    `/api/show`: layers × KV heads × (key size + value size) × 2 bytes (f16).
    With key and value the same size, that is layers × KV heads × head size × 2 × 2.
    Null when the architecture does not say."""
    arch = model_info.get("general.architecture")
    if not arch:
        return None

    def get(key: str) -> Any:
        return model_info.get(f"{arch}.{key}")

    layers = get("block_count")
    heads = get("attention.head_count")
    kv_heads = get("attention.head_count_kv")
    if kv_heads is None:
        kv_heads = heads
    if not isinstance(layers, int) or kv_heads is None:
        return None
    if isinstance(heads, list):
        heads = max(heads) if heads else None
    key_size = get("attention.key_length")
    value_size = get("attention.value_length")
    if key_size is None or value_size is None:
        embedding = get("embedding_length")
        if not isinstance(embedding, int) or not isinstance(heads, int) or heads == 0:
            return None
        head_size = embedding // heads
        key_size = key_size or head_size
        value_size = value_size or head_size
    # Some architectures give KV heads per layer.
    if isinstance(kv_heads, list):
        total_kv_heads = sum(kv_heads[:layers])
    else:
        total_kv_heads = layers * kv_heads
    result = total_kv_heads * (key_size + value_size) * 2
    return result or None


def max_context_window(model_info: dict[str, Any]) -> int | None:
    """The longest context a model was trained for, from `<arch>.context_length`
    in `/api/show`. Null when the architecture does not say."""
    arch = model_info.get("general.architecture")
    value = model_info.get(f"{arch}.context_length") if arch else None
    return value if isinstance(value, int) and value > 0 else None


def _parse_time(value: str | None) -> datetime | None:
    if not value:
        return None
    # Ollama gives nanoseconds; Python parses microseconds.
    if "." in value:
        head, rest = value.split(".", 1)
        n = len(rest) - len(rest.lstrip("0123456789"))
        digits, zone = rest[:n], rest[n:]
        value = f"{head}.{digits[:6]}{zone}"
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def _iso(value: datetime | None) -> str | None:
    return value.astimezone(UTC).isoformat().replace("+00:00", "Z") if value else None


class PullTracker:
    """Turns Ollama's pull reports, one per layer, into the client's
    `PullProgress`: `phase` (starting, downloading, verifying or done) and the
    bytes done and in all, summed over the layers."""

    def __init__(self) -> None:
        self._layers: dict[str, tuple[int, int]] = {}

    def report(self, event: dict[str, Any]) -> dict[str, Any]:
        if error := event.get("error"):
            # Ollama answers 200 and reports a missing model inside the stream.
            raise OllamaError(error, status_code=404 if "file does not exist" in error else 502)
        status = event.get("status", "")
        digest = event.get("digest")
        if digest and "total" in event:
            self._layers[digest] = (event.get("completed", 0), event["total"])
        completed = sum(c for c, _ in self._layers.values())
        total = sum(t for _, t in self._layers.values())
        if status == "success":
            phase = "done"
            completed = total
        elif status.startswith(("verifying", "writing", "removing")):
            phase = "verifying"
        elif self._layers:
            phase = "downloading"
        else:
            phase = "starting"
        return {"phase": phase, "completedBytes": completed, "totalBytes": total}


class OllamaClient:
    def __init__(self, base_url: str = DEFAULT_URL, *, transport: httpx.AsyncBaseTransport | None = None) -> None:
        self._http = httpx.AsyncClient(base_url=base_url, transport=transport, timeout=httpx.Timeout(30.0, read=None))

    async def aclose(self) -> None:
        await self._http.aclose()

    async def _request(self, method: str, path: str, **kwargs: Any) -> httpx.Response:
        try:
            r = await self._http.request(method, path, **kwargs)
        except httpx.TransportError as e:
            raise OllamaUnavailable(str(e)) from e
        if r.status_code >= 400:
            try:
                message = r.json().get("error") or r.text
            except ValueError:
                message = r.text
            raise OllamaError(message, status_code=r.status_code)
        return r

    async def version(self) -> str:
        return (await self._request("GET", "/api/version")).json()["version"]

    async def show(self, name: str) -> dict[str, Any]:
        """`/api/show`: details, architecture (`model_info`), capabilities, license."""
        return (await self._request("POST", "/api/show", json={"model": name})).json()

    async def list_installed(self) -> list[dict[str, Any]]:
        """Every model in Ollama, as the client's `InstalledModel`."""
        tags = (await self._request("GET", "/api/tags")).json().get("models", [])

        async def info(name: str) -> dict[str, Any]:
            try:
                return await self.show(name)
            except OllamaError:
                return {}

        shown = await asyncio.gather(*(info(m["name"]) for m in tags))
        result = []
        for m, show in zip(tags, shown, strict=True):
            model_info = show.get("model_info") or {}
            details = m.get("details") or {}
            result.append(
                {
                    "providerModelId": m["name"],
                    "sizeBytes": m.get("size", 0),
                    "modifiedAt": _iso(_parse_time(m.get("modified_at"))),
                    "quantization": details.get("quantization_level") or None,
                    "parameterSize": details.get("parameter_size") or None,
                    "family": details.get("family") or None,
                    "kvBytesPerToken": kv_bytes_per_token(model_info),
                    "maxContextWindow": max_context_window(model_info),
                    #: Such as `completion`, `vision`, `tools`, `thinking`.
                    "capabilities": list(show.get("capabilities") or []),
                }
            )
        return result

    async def pull(self, name: str) -> AsyncIterator[dict[str, Any]]:
        """Pulls [name], yielding `PullProgress`. Closing the iterator closes
        the request, which cancels the pull in Ollama. Ollama keeps what it has
        downloaded and resumes from there on the next pull of the same model,
        also after a restart (confirmed with Ollama 0.32.1)."""
        tracker = PullTracker()
        try:
            async with self._http.stream("POST", "/api/pull", json={"model": name, "stream": True}) as r:
                if r.status_code >= 400:
                    body = await r.aread()
                    try:
                        message = json.loads(body).get("error") or body.decode()
                    except ValueError:
                        message = body.decode()
                    raise OllamaError(message, status_code=r.status_code)
                async for line in r.aiter_lines():
                    if line.strip():
                        yield tracker.report(json.loads(line))
        except httpx.TransportError as e:
            raise OllamaUnavailable(str(e)) from e

    async def chat(self, name: str, body: dict[str, Any]) -> AsyncIterator[dict[str, Any]]:
        """`/api/chat`, streamed: yields each chunk Ollama sends."""
        try:
            async with self._http.stream("POST", "/api/chat", json={"model": name, "stream": True, **body}) as r:
                if r.status_code >= 400:
                    raw = await r.aread()
                    try:
                        message = json.loads(raw).get("error") or raw.decode()
                    except ValueError:
                        message = raw.decode()
                    raise OllamaError(message, status_code=r.status_code)
                async for line in r.aiter_lines():
                    if line.strip():
                        chunk = json.loads(line)
                        if error := chunk.get("error"):
                            raise OllamaError(error)
                        yield chunk
        except httpx.TransportError as e:
            raise OllamaUnavailable(str(e)) from e

    async def has_blob(self, digest: str) -> bool:
        """`HEAD /api/blobs/{digest}`: whether Ollama already has this file."""
        try:
            r = await self._http.head(f"/api/blobs/{digest}")
        except httpx.TransportError as e:
            raise OllamaUnavailable(str(e)) from e
        return r.status_code == 200

    async def push_blob(self, digest: str, content: AsyncIterator[bytes] | bytes) -> None:
        """`POST /api/blobs/{digest}`: gives Ollama a file, which it checks
        against [digest]."""
        await self._request("POST", f"/api/blobs/{digest}", content=content)

    async def create(self, body: dict[str, Any]) -> None:
        """`POST /api/create`, not streamed: creates a model from files Ollama has."""
        r = await self._request("POST", "/api/create", json={**body, "stream": False})
        try:
            error = r.json().get("error")
        except ValueError:
            error = None
        if error:
            raise OllamaError(error)

    async def delete(self, name: str) -> None:
        await self._request("DELETE", "/api/delete", json={"model": name})

    async def loaded(self) -> list[dict[str, Any]]:
        """`/api/ps`: models in memory now, as the client's `LoadedModel`."""
        models = (await self._request("GET", "/api/ps")).json().get("models", [])
        now = datetime.now(UTC)
        result = []
        for m in models:
            expires = _parse_time(m.get("expires_at"))
            if expires and expires - now > _KEPT_LOADED_AFTER:
                expires = None
            result.append(
                {
                    "providerModelId": m["name"],
                    "vramGb": round(m.get("size_vram", 0) / _GB, 2),
                    "expiresAt": _iso(expires),
                }
            )
        return result

    async def load(self, name: str, keep_alive: str | int | None = None) -> None:
        """Loads [name] into memory: a generate request with no prompt. With
        [keep_alive], it stays loaded that long when idle (`-1`: kept loaded)."""
        body: dict[str, Any] = {"model": name}
        if keep_alive is not None:
            body["keep_alive"] = ollama_keep_alive(keep_alive)
        await self._request("POST", "/api/generate", json=body)

    async def unload(self, name: str, *, timeout: float = 10.0, interval: float = 0.1) -> None:
        """Unloads [name] from memory. Ollama answers before the model has
        left: `/api/ps` still lists it for a moment (step B8), so this waits,
        up to [timeout], until it does not, and the client's next listing is
        right."""
        await self._request("POST", "/api/generate", json={"model": name, "keep_alive": 0})
        names = {name, name if ":" in name.rsplit("/", 1)[-1] else f"{name}:latest"}
        deadline = asyncio.get_running_loop().time() + timeout
        while asyncio.get_running_loop().time() < deadline:
            listed = (await self._request("GET", "/api/ps")).json().get("models") or []
            if not any(m.get("name") in names or m.get("model") in names for m in listed):
                return
            await asyncio.sleep(interval)


def ollama_keep_alive(keep_alive: str | int) -> str | int:
    """[keep_alive] as Ollama takes it. The client keeps `-1` and `0` as
    strings; Ollama takes a bare number as seconds and refuses a string
    without a unit, so those become numbers. `30m` stays as it is."""
    if isinstance(keep_alive, str) and keep_alive.lstrip("-").isdigit():
        return int(keep_alive)
    return keep_alive
