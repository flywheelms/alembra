"""Offline Lock in the Local Model Gateway: while it is on, nothing leaves
this machine (steps B2, B3)."""

from __future__ import annotations

from collections.abc import Callable

import httpx


class OfflineLocked(Exception):
    """Offline Lock is on, so nothing leaves this machine."""


class OfflineLockTransport(httpx.AsyncBaseTransport):
    """Refuses every request while Offline Lock is on: Hugging Face, GitHub,
    anything else on the internet. Ollama on this machine is reached through
    its own client and keeps working."""

    def __init__(self, inner: httpx.AsyncBaseTransport, offline: Callable[[], bool]) -> None:
        self._inner = inner
        self._offline = offline

    async def handle_async_request(self, request: httpx.Request) -> httpx.Response:
        if self._offline():
            raise OfflineLocked(f"Offline Lock is on, so {request.url.host} was not contacted.")
        return await self._inner.handle_async_request(request)

    async def aclose(self) -> None:
        await self._inner.aclose()
