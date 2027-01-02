"""Connect OpenRouter with OAuth PKCE (D124) instead of pasting a key.

The Local Model Gateway starts each connection and finishes it, so the key
never passes through the client, the browser or the clipboard:

1. `start` makes a code verifier and a `state`, keeps them for
   [CONNECT_SECONDS], and returns OpenRouter's authorization URL, whose
   callback is this Gateway on localhost (OpenRouter accepts localhost
   callbacks on any port).
2. The user signs in to OpenRouter in their browser and approves; OpenRouter
   sends the browser back to the callback with `code` and `state`.
3. `finish` matches the `state`, exchanges the code and the verifier for a
   key (`POST /api/v1/auth/keys`), and keeps it like a pasted key
   (`ProviderKeys.set`, which checks it with OpenRouter first).

The client asks `progress(state)` until the connection is `connected`,
`failed` or `expired`."""

from __future__ import annotations

import base64
import hashlib
import secrets
import time
from collections.abc import Callable
from dataclasses import dataclass, field
from urllib.parse import urlencode

import httpx

from .hosted import OPENROUTER, KeyCheckFailed, ProviderKeys
from .offline import OfflineLocked

AUTH_URL = "https://openrouter.ai/auth"
EXCHANGE_URL = f"{OPENROUTER.base}/auth/keys"

#: OpenRouter's authorization codes last 10 minutes; a connection waits as long.
CONNECT_SECONDS = 10 * 60

#: The label OpenRouter suggests for the key it makes, shown on its keys page.
KEY_LABEL = "Alembra"


def challenge(verifier: str) -> str:
    """The S256 code challenge: base64url of SHA-256, without padding."""
    digest = hashlib.sha256(verifier.encode("ascii")).digest()
    return base64.urlsafe_b64encode(digest).rstrip(b"=").decode("ascii")


@dataclass
class _Connection:
    verifier: str
    started: float
    #: waiting, connected, failed or expired.
    status: str = "waiting"
    message: str | None = field(default=None)


class OpenRouterConnect:
    def __init__(
        self,
        keys: ProviderKeys,
        http: httpx.AsyncClient,
        clock: Callable[[], float] = time.time,
    ) -> None:
        self._keys = keys
        self._http = http
        self._clock = clock
        self._connections: dict[str, _Connection] = {}

    def _prune(self) -> None:
        now = self._clock()
        for state, c in list(self._connections.items()):
            if now - c.started > 2 * CONNECT_SECONDS:
                del self._connections[state]
            elif c.status == "waiting" and now - c.started > CONNECT_SECONDS:
                c.status = "expired"
                c.message = "OpenRouter was not approved in time. Try again."

    def start(self, callback_url: str) -> dict[str, str]:
        """A new connection: the URL to open in the browser, and its `state`."""
        self._prune()
        verifier = secrets.token_urlsafe(48)
        state = secrets.token_urlsafe(24)
        self._connections[state] = _Connection(verifier, self._clock())
        query = urlencode(
            {
                "callback_url": callback_url,
                "code_challenge": challenge(verifier),
                "code_challenge_method": "S256",
                "key_label": KEY_LABEL,
                "state": state,
            }
        )
        return {"url": f"{AUTH_URL}?{query}", "state": state}

    def progress(self, state: str) -> dict[str, str | None]:
        """`waiting`, `connected`, `failed` or `expired`; `unknown` for a
        `state` this Gateway did not start (or has forgotten)."""
        self._prune()
        c = self._connections.get(state)
        if c is None:
            return {"status": "unknown", "message": "This connection was not started here. Try again."}
        return {"status": c.status, "message": c.message}

    def _fail(self, c: _Connection, message: str) -> tuple[bool, str]:
        c.status = "failed"
        c.message = message
        return False, message

    async def finish(self, state: str | None, code: str | None) -> tuple[bool, str]:
        """OpenRouter's callback. Returns whether the key is kept, and what to
        tell the user in the browser tab."""
        self._prune()
        c = self._connections.get(state or "")
        if c is None:
            return False, "This connection was not started by Alembra, or it has expired. Start it again in Settings."
        if c.status != "waiting":
            if c.status == "connected":
                return True, "OpenRouter is already connected."
            return False, c.message or "This connection has ended. Start it again in Settings."
        if not code:
            return self._fail(c, "OpenRouter was not approved, so no key was made.")
        try:
            r = await self._http.post(
                EXCHANGE_URL,
                json={"code": code, "code_verifier": c.verifier, "code_challenge_method": "S256"},
                timeout=15,
            )
        except OfflineLocked:
            return self._fail(c, "Offline Lock is on, so OpenRouter was not asked.")
        except httpx.TransportError:
            return self._fail(c, "OpenRouter did not answer, so no key was made. Try again.")
        if r.status_code == 403:
            return self._fail(c, "OpenRouter refused this approval; it may have expired. Try again.")
        if r.status_code >= 400:
            return self._fail(c, f"OpenRouter answered {r.status_code}, so no key was made. Try again.")
        try:
            key = str(r.json()["key"])
        except (ValueError, KeyError, TypeError):
            return self._fail(c, "OpenRouter answered without a key. Try again.")
        try:
            accepted = await self._keys.set(OPENROUTER.id, key)
        except OfflineLocked:
            return self._fail(c, "Offline Lock is on, so the key was not checked.")
        except KeyCheckFailed as e:
            return self._fail(c, str(e))
        if not accepted:
            return self._fail(c, "OpenRouter made a key but then refused it. Try again.")
        c.status = "connected"
        c.message = None
        return True, "OpenRouter is connected. Its key is kept on your Local Model Gateway."
