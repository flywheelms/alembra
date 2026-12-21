"""The Hugging Face token (step B5, G6, D45): validated with Hugging Face, kept
in the secret store, and never returned. The client sees only whether a token
is set and validated, and when it was last checked."""

from __future__ import annotations

import json
import time
from collections.abc import Callable
from pathlib import Path
from typing import Any

import httpx

from .secrets import SecretStore

KEY = "huggingface-token"
WHOAMI_URL = "https://huggingface.co/api/whoami-v2"

#: How long a validation holds before the Doctor checks the token again.
RECHECK_SECONDS = 10 * 60


class TokenCheckFailed(Exception):
    """Hugging Face could not be asked; nothing was changed."""


class HfToken:
    """[status_file] keeps only whether the token was accepted and when; the
    token itself is in [store]."""

    def __init__(
        self,
        store: Callable[[], SecretStore],
        status_file: Path,
        http: httpx.AsyncClient,
        clock: Callable[[], float] = time.time,
    ) -> None:
        self._store = store
        self._status_file = status_file
        self._http = http
        self._clock = clock

    # Status ---------------------------------------------------------------------

    def _status(self) -> dict[str, Any]:
        try:
            return json.loads(self._status_file.read_text())
        except (OSError, ValueError):
            return {}

    def _save_status(self, status: str | None) -> None:
        if status is None:
            self._status_file.unlink(missing_ok=True)
            return
        self._status_file.parent.mkdir(parents=True, exist_ok=True)
        self._status_file.write_text(json.dumps({"status": status, "checkedAt": self._clock()}))

    def status(self) -> tuple[str | None, float | None]:
        """`set` or `rejected`, or None when no token is set; and when it was
        last checked."""
        s = self._status()
        return s.get("status"), s.get("checkedAt")

    # Hugging Face -----------------------------------------------------------------

    async def _accepted(self, token: str) -> bool:
        try:
            r = await self._http.get(WHOAMI_URL, headers={"Authorization": f"Bearer {token}"}, timeout=15)
        except httpx.TransportError as e:
            raise TokenCheckFailed("Hugging Face did not answer, so the token was not checked.") from e
        if r.status_code in (401, 403):
            return False
        if r.status_code >= 400:
            raise TokenCheckFailed(f"Hugging Face answered {r.status_code}, so the token was not checked.")
        return True

    async def set(self, token: str) -> bool:
        """`setHfToken`: an empty token removes the stored one. Otherwise the
        token is kept only if Hugging Face accepts it; a rejected one does not
        replace a token that works. Returns whether it was accepted."""
        token = token.strip()
        store = self._store()
        if not token:
            store.delete(KEY)
            self._save_status(None)
            return False
        if not await self._accepted(token):
            if store.get(KEY) is None:
                self._save_status("rejected")
            return False
        store.set(KEY, token)
        self._save_status("set")
        return True

    async def recheck(self) -> tuple[str | None, float | None]:
        """For the Doctor: checks a stored token again when the last check is
        older than [RECHECK_SECONDS], since a token can be revoked. Keeps the
        last status when Hugging Face cannot be asked."""
        status, checked = self.status()
        token = self._store().get(KEY)
        if token is None:
            return (status, checked) if status == "rejected" else (None, None)
        if checked is not None and self._clock() - checked < RECHECK_SECONDS:
            return status, checked
        try:
            self._save_status("set" if await self._accepted(token) else "rejected")
        except TokenCheckFailed:
            return status, checked
        return self.status()

    def authorization(self) -> dict[str, str]:
        """The header for the Gateway's own Hugging Face requests, so gated
        and private repositories can be listed; empty without a token."""
        token = self._store().get(KEY)
        return {"Authorization": f"Bearer {token}"} if token else {}
