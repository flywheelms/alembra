"""Hosted models, reached per model (D124): a frontier model is called directly
with the user's own key for its provider when there is one, so the provider's
credits pay for it; every other hosted model, and a frontier model without a
provider key, goes through OpenRouter with one OpenRouter key.

Keys are validated with their provider and kept in the secret store (D45);
none is ever returned. Models are named by their OpenRouter ID, such as
`anthropic/claude-opus-5.6`; for a direct call it is matched to the ID the
provider's own API lists for the user's account, such as `claude-opus-5-6`.

Every provider is asked through its OpenAI-compatible chat endpoint, and the
answer is streamed as the events `chat.py` describes (`token`, `thinking`,
`usage`, `error`), after a first `route` event that says how it was reached."""

from __future__ import annotations

import json
import re
import time
from collections.abc import AsyncIterator, Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import httpx

from .offline import OfflineLocked
from .secrets import SecretStore


@dataclass(frozen=True)
class Provider:
    id: str
    label: str
    #: The OpenAI-compatible API, whose `/chat/completions` answers.
    base: str
    #: Where its keys are made.
    key_url: str
    #: The prefix of its models' OpenRouter IDs, or None for OpenRouter itself.
    openrouter_prefix: str | None


OPENROUTER = Provider(
    "openrouter", "OpenRouter", "https://openrouter.ai/api/v1", "https://openrouter.ai/settings/keys", None
)

PROVIDERS: dict[str, Provider] = {
    p.id: p
    for p in (
        OPENROUTER,
        Provider(
            "anthropic", "Anthropic", "https://api.anthropic.com/v1", "https://console.anthropic.com/settings/keys",
            "anthropic",
        ),
        Provider("openai", "OpenAI", "https://api.openai.com/v1", "https://platform.openai.com/api-keys", "openai"),
        Provider(
            "google", "Google", "https://generativelanguage.googleapis.com/v1beta/openai",
            "https://aistudio.google.com/apikey", "google",
        ),
        Provider("mistral", "Mistral", "https://api.mistral.ai/v1", "https://console.mistral.ai/api-keys", "mistralai"),
    )
}  # fmt: skip

#: How long the models listed for a provider key are kept before being asked again.
MODELS_SECONDS = 10 * 60

#: Longer answers than this are stopped, as for On Device models.
MAX_TOKENS = 8192

#: OpenRouter counts a model's reasoning toward `max_tokens`, so a model that
#: reasons gets this many more: its answer keeps the whole of its own limit.
REASONING_TOKENS = 16384

#: How long OpenRouter's public catalog is kept before being asked again.
CATALOG_SECONDS = 6 * 60 * 60


def secret_key(provider: str) -> str:
    return f"provider-key-{provider}"


def provider_for(openrouter_id: str) -> Provider | None:
    """The provider whose own key can reach [openrouter_id], if any."""
    prefix = openrouter_id.split("/", 1)[0]
    return next((p for p in PROVIDERS.values() if p.openrouter_prefix == prefix), None)


def _norm(model_id: str) -> str:
    return re.sub(r"[^a-z0-9]", "", model_id.lower().removeprefix("models/"))


def match_native(openrouter_id: str, native_ids: list[str]) -> str | None:
    """The provider's own ID for [openrouter_id] among [native_ids]: the same
    name once punctuation is ignored (`claude-opus-5.6` is `claude-opus-5-6`),
    or that name with a date after it (`claude-sonnet-4-20250514`, `mistral-large-2411`), the newest
    date first. None when the account lists no such model."""
    if "/" not in openrouter_id or ":" in openrouter_id:
        return None
    target = _norm(openrouter_id.split("/", 1)[1])
    exact = [n for n in native_ids if _norm(n) == target]
    if exact:
        return exact[0].removeprefix("models/")

    def is_date(rest: str) -> bool:
        return len(rest) >= 4 and rest.isdigit()

    dated = [n for n in native_ids if _norm(n).startswith(target) and is_date(_norm(n)[len(target) :])]
    return max(dated).removeprefix("models/") if dated else None


class KeyCheckFailed(Exception):
    """The provider could not be asked; nothing was changed."""


class UnknownProvider(Exception):
    pass


class ProviderKeys:
    """The keys, in [store]; [status_file] keeps only whether each was
    accepted and when."""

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
        self._models: dict[str, tuple[float, list[str]]] = {}
        self._catalog: tuple[float, dict[str, dict[str, Any]]] | None = None

    # Status -----------------------------------------------------------------------

    def _statuses(self) -> dict[str, Any]:
        try:
            return json.loads(self._status_file.read_text())
        except (OSError, ValueError):
            return {}

    def _save_status(self, provider: str, status: str | None) -> None:
        statuses = self._statuses()
        if status is None:
            statuses.pop(provider, None)
        else:
            statuses[provider] = {"status": status, "checkedAt": self._clock()}
        self._status_file.parent.mkdir(parents=True, exist_ok=True)
        self._status_file.write_text(json.dumps(statuses))

    def statuses(self) -> list[dict[str, Any]]:
        """Each provider, with `set` or `rejected` (or None when no key is
        set), when it was checked, and where its keys are made. Never a key."""
        saved = self._statuses()
        return [
            {
                "id": p.id,
                "label": p.label,
                "keyUrl": p.key_url,
                "status": (saved.get(p.id) or {}).get("status"),
                "checkedAt": (saved.get(p.id) or {}).get("checkedAt"),
            }
            for p in PROVIDERS.values()
        ]

    def key(self, provider: str) -> str | None:
        return self._store().get(secret_key(provider))

    # Providers ----------------------------------------------------------------------

    def _headers(self, provider: Provider, key: str) -> dict[str, str]:
        return {"Authorization": f"Bearer {key}"}

    async def _list(self, provider: Provider, key: str) -> list[str] | None:
        """The model IDs [key] may use, or None when the provider refuses it."""
        url = f"{OPENROUTER.base}/key" if provider is OPENROUTER else f"{provider.base}/models"
        headers = self._headers(provider, key)
        if provider.id == "anthropic":
            headers = {"x-api-key": key, "anthropic-version": "2023-06-01"}
        try:
            r = await self._http.get(url, headers=headers, timeout=15)
        except OfflineLocked:
            raise
        except httpx.TransportError as e:
            raise KeyCheckFailed(f"{provider.label} did not answer, so the key was not checked.") from e
        if r.status_code in (401, 403):
            return None
        if r.status_code >= 400:
            raise KeyCheckFailed(f"{provider.label} answered {r.status_code}, so the key was not checked.")
        if provider is OPENROUTER:
            return []
        try:
            data = r.json().get("data") or []
            return [str(m["id"]) for m in data if isinstance(m, dict) and "id" in m]
        except (ValueError, AttributeError) as e:
            raise KeyCheckFailed(f"{provider.label} answered with no model list, so the key was not checked.") from e

    async def set(self, provider_id: str, key: str) -> bool:
        """An empty [key] removes the stored one. Otherwise the key is kept
        only if its provider accepts it; a rejected one does not replace a
        key that works. Returns whether it was accepted."""
        provider = PROVIDERS.get(provider_id)
        if provider is None:
            raise UnknownProvider(provider_id)
        key = key.strip()
        store = self._store()
        self._models.pop(provider_id, None)
        if not key:
            store.delete(secret_key(provider_id))
            self._save_status(provider_id, None)
            return False
        models = await self._list(provider, key)
        if models is None:
            if store.get(secret_key(provider_id)) is None:
                self._save_status(provider_id, "rejected")
            return False
        store.set(secret_key(provider_id), key)
        self._save_status(provider_id, "set")
        self._models[provider_id] = (self._clock(), models)
        return True

    async def models(self, provider_id: str) -> list[str]:
        """The model IDs the stored key for [provider_id] may use, kept for
        [MODELS_SECONDS]; empty without a key."""
        key = self.key(provider_id)
        if key is None:
            return []
        cached = self._models.get(provider_id)
        if cached and self._clock() - cached[0] < MODELS_SECONDS:
            return cached[1]
        listed = await self._list(PROVIDERS[provider_id], key)
        if listed is None:
            self._save_status(provider_id, "rejected")
            return []
        self._models[provider_id] = (self._clock(), listed)
        return listed

    async def listing(self, openrouter_id: str) -> dict[str, Any]:
        """What OpenRouter's public catalog says of [openrouter_id]; empty when
        it is not listed or the catalog cannot be read, which never stops an
        answer."""
        if self._catalog is None or self._clock() - self._catalog[0] >= CATALOG_SECONDS:
            try:
                r = await self._http.get(f"{OPENROUTER.base}/models", timeout=10)
                r.raise_for_status()
                listed = {m["id"]: m for m in r.json()["data"]}
            except OfflineLocked:
                raise
            except (httpx.HTTPError, ValueError, KeyError, TypeError):
                return self._catalog[1].get(openrouter_id, {}) if self._catalog else {}
            self._catalog = (self._clock(), listed)
        return self._catalog[1].get(openrouter_id, {})

    async def route(self, openrouter_id: str) -> dict[str, Any]:
        """How [openrouter_id] is reached now:
        * `direct`: with the user's key for its provider, as the provider names it;
        * `openrouter`: with the OpenRouter key;
        * `none`: no key reaches it, and `reason` says which to add.
        `provider` is the provider whose key could reach it directly, if any."""
        provider = provider_for(openrouter_id)
        note = None
        if provider is not None and self.key(provider.id) is not None:
            try:
                native = match_native(openrouter_id, await self.models(provider.id))
            except KeyCheckFailed:
                native, note = None, f"{provider.label} did not answer"
            if native is not None:
                return {"route": "direct", "provider": provider.id, "model": native}
            note = note or f"your {provider.label} key does not list this model"
        base = {"provider": provider.id if provider else None}
        if self.key(OPENROUTER.id) is not None:
            return {**base, "route": "openrouter", "model": openrouter_id, **({"note": note} if note else {})}
        if provider is None:
            reason = "Connect OpenRouter to reach this model."
        elif note:
            reason = f"{note[0].upper()}{note[1:]}. Connect OpenRouter to reach it."
        else:
            reason = f"Add your {provider.label} key to use your {provider.label} credits, or connect OpenRouter."
        return {**base, "route": "none", "model": None, "reason": reason}


# Chat --------------------------------------------------------------------------------


def openai_messages(messages: list[dict[str, Any]], system_prompt: str | None) -> list[dict[str, Any]]:
    """The conversation in the OpenAI chat format: images, sent by the client
    as base64 as Ollama takes them, become `image_url` parts."""
    sent: list[dict[str, Any]] = []
    if system_prompt and system_prompt.strip() and not any(m.get("role") == "system" for m in messages):
        sent.append({"role": "system", "content": system_prompt})
    for m in messages:
        images = m.get("images") or []
        if images:
            content: Any = [{"type": "text", "text": m.get("content") or ""}] + [
                {"type": "image_url", "image_url": {"url": f"data:image/png;base64,{i}"}} for i in images
            ]
        else:
            content = m.get("content") or ""
        sent.append({"role": m.get("role", "user"), "content": content})
    return sent


def reasoning_room(listing: dict[str, Any], limit: int, messages: list[dict[str, Any]]) -> int:
    """How many tokens past [limit] a model may use to reason: none unless its
    [listing] says it reasons by default, and never more than it can write, or
    than its context window holds beside [messages]."""
    reasoning = listing.get("reasoning") or {}
    if not (reasoning.get("mandatory") or reasoning.get("default_enabled")):
        return 0
    most = limit + REASONING_TOKENS
    if longest := (listing.get("top_provider") or {}).get("max_completion_tokens"):
        most = min(most, longest)
    if window := listing.get("context_length"):
        # Three characters a token errs high, and an image is reckoned at 1024.
        read = sum(len(m.get("content") or "") // 3 + 1024 * len(m.get("images") or []) for m in messages)
        most = min(most, window - read)
    return max(0, most - limit)


def _error(failure: str, message: str) -> dict[str, Any]:
    return {"event": "error", "failure": failure, "message": message}


def _failure(provider: str, status: int, text: str) -> dict[str, Any]:
    try:
        detail = json.loads(text).get("error")
        detail = detail.get("message") if isinstance(detail, dict) else detail
    except (ValueError, AttributeError):
        detail = None
    detail = f": {detail}" if detail else ""
    if status == 401:
        return _error("other", f"{provider} refused the key{detail}. Check it in Settings.")
    if status == 403:
        # A key's spending limit or a content rule, as well as a key without access.
        return _error("other", f"{provider} refused the request{detail}.")
    if status == 402:
        return _error("other", f"{provider} says the account has no credit left{detail}.")
    if status == 404:
        return _error("other", f"{provider} does not know this model{detail}.")
    if status == 429:
        return _error("other", f"{provider} is limiting requests now{detail}. Try again shortly.")
    return _error("other", f"{provider} answered {status}{detail}.")


async def chat_events(
    keys: ProviderKeys,
    http: httpx.AsyncClient,
    openrouter_id: str,
    messages: list[dict[str, Any]],
    *,
    system_prompt: str | None = None,
    temperature: float | None = None,
    top_p: float | None = None,
    max_tokens: int | None = None,
    clock: Callable[[], float] = time.monotonic,
) -> AsyncIterator[dict[str, Any]]:
    """Streams [openrouter_id]'s answer, reached as [ProviderKeys.route]
    decides. Every failure is an `error` event, never an exception."""
    try:
        route = await keys.route(openrouter_id)
    except OfflineLocked:
        yield _error("other", "Offline Lock is on, so hosted models are not reached.")
        return
    yield {"event": "route", **route}
    if route["route"] == "none":
        yield _error("other", route["reason"])
        return
    provider = PROVIDERS[route["provider"]] if route["route"] == "direct" else OPENROUTER
    key = keys.key(provider.id)
    if key is None:
        yield _error("other", f"The {provider.label} key was removed.")
        return
    limit = min(max_tokens, MAX_TOKENS) if max_tokens and max_tokens > 0 else MAX_TOKENS
    room = 0
    if provider is OPENROUTER:
        try:
            read = [*messages, {"content": system_prompt or ""}]
            room = reasoning_room(await keys.listing(openrouter_id), limit, read)
        except OfflineLocked:
            yield _error("other", "Offline Lock is on, so hosted models are not reached.")
            return
    body: dict[str, Any] = {
        "model": route["model"],
        "messages": openai_messages(messages, system_prompt),
        "stream": True,
        "max_tokens": limit + room,
    }
    if temperature is not None:
        body["temperature"] = temperature
    if top_p is not None:
        body["top_p"] = top_p
    if provider.id in ("openrouter", "openai"):
        body["stream_options"] = {"include_usage": True}
    started = clock()
    first: float | None = None
    usage: dict[str, Any] = {}
    done_reason = None
    try:
        async with http.stream(
            "POST",
            f"{provider.base}/chat/completions",
            json=body,
            headers={**keys._headers(provider, key), "X-Title": "Alembra"},
            timeout=httpx.Timeout(30, read=300),
        ) as r:
            if r.status_code >= 400:
                yield _failure(provider.label, r.status_code, (await r.aread()).decode(errors="replace"))
                return
            async for line in r.aiter_lines():
                if not line.startswith("data:"):
                    continue
                data = line[5:].strip()
                if data == "[DONE]":
                    break
                try:
                    chunk = json.loads(data)
                except ValueError:
                    continue
                if err := chunk.get("error"):
                    yield _error("other", f"{provider.label}: {err.get('message') if isinstance(err, dict) else err}")
                    return
                usage = chunk.get("usage") or usage
                for choice in chunk.get("choices") or []:
                    delta = choice.get("delta") or {}
                    thinking = delta.get("reasoning") or delta.get("reasoning_content")
                    if thinking:
                        yield {"event": "thinking", "text": thinking}
                    if text := delta.get("content"):
                        first = first or clock()
                        yield {"event": "token", "text": text}
                    done_reason = choice.get("finish_reason") or done_reason
    except OfflineLocked:
        yield _error("other", "Offline Lock is on, so hosted models are not reached.")
        return
    except httpx.TimeoutException:
        yield _error("timeout", f"{provider.label} stopped answering.")
        return
    except httpx.TransportError as e:
        yield _error("other", f"{provider.label} could not be reached: {e}")
        return
    total = clock() - started
    tokens = usage.get("completion_tokens")
    writing = total - (first - started) if first else None
    yield {
        "event": "usage",
        "doneReason": done_reason,
        "promptTokens": usage.get("prompt_tokens"),
        "tokens": tokens,
        "promptMs": round((first - started) * 1000) if first else None,
        "totalMs": round(total * 1000),
        "tokensPerSecond": round(tokens / writing, 1) if tokens and writing else None,
        # What OpenRouter charged, in US dollars; no provider reports it itself.
        "cost": usage.get("cost") if provider is OPENROUTER else None,
    }
    if done_reason == "length":
        counted = ", its reasoning included," if room else ""
        yield _error("other", f"The answer reached its limit of {limit + room} tokens{counted} before it finished.")
