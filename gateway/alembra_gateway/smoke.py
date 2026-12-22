"""The smoke test (`validate`, step B4): whether a model is in Ollama, whether
a short deterministic prompt's answer streams, stops cleanly and is complete,
its load time, time to first token, speed and GPU memory, and its
capabilities from `/api/show`. Returns the client's `ValidationResult`."""

from __future__ import annotations

import asyncio
import re
import time
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any

from .ollama import OllamaClient, OllamaError, ollama_keep_alive

PROMPT = "Reply with exactly this sentence and nothing else: The smoke test passed."
EXPECTED = "the smoke test passed"

#: Deterministic, and short: a template that never stops is cut off here.
OPTIONS = {"temperature": 0, "seed": 42, "num_predict": 256}

#: Loading a large model from disk can take a while.
TIMEOUT_SECONDS = 180

#: The capabilities the client shows.
SHOWN = ("completion", "tools", "vision", "thinking")

TEMPLATE_ERROR = (
    "The answer did not stop at the end of the reply, so the chat template may be wrong. "
    "Try a GGUF from another quantizer."
)
INCOMPLETE_ERROR = "The answer was not the one asked for, so the model may not follow instructions well."

_NS = 1_000_000_000


def _normalize(text: str) -> str:
    text = re.sub(r"<think>.*?(</think>|$)", " ", text, flags=re.S | re.I)
    return " ".join(re.sub(r"[^a-z0-9]+", " ", text.lower()).split())


def _ms(ns: int | None) -> int | None:
    return round(ns / 1_000_000) if ns else None


def _iso(t: datetime) -> str:
    return t.astimezone(UTC).isoformat().replace("+00:00", "Z")


async def validate(
    ollama: OllamaClient,
    name: str,
    *,
    now: Callable[[], datetime] = lambda: datetime.now(UTC),
    timeout: float = TIMEOUT_SECONDS,
    keep_alive: str | int | None = None,
) -> dict[str, Any]:
    checked_at = now()
    result: dict[str, Any] = {
        "checkedAt": _iso(checked_at),
        "present": False,
        "streamed": False,
        "cleanStop": False,
        "complete": False,
        "loadTimeMs": None,
        "timeToFirstTokenMs": None,
        "tokensPerSecond": None,
        "residentVramGb": None,
        "capabilities": [],
        "error": None,
    }
    try:
        info = await ollama.show(name)
    except OllamaError as e:
        if e.status_code == 404:
            result["error"] = "The model is not in Ollama."
            return result
        raise
    result["present"] = True
    capabilities = info.get("capabilities") or []
    result["capabilities"] = [c for c in SHOWN if c in capabilities]
    if "completion" not in capabilities:
        result["error"] = "This model makes embeddings, so it cannot answer prompts."
        return result

    body: dict[str, Any] = {"messages": [{"role": "user", "content": PROMPT}], "options": OPTIONS}
    if keep_alive is not None:
        # The model stays loaded after the test as its **Keep loaded when
        # idle** setting says; without it, Ollama's default (5 minutes) would
        # replace a longer one set by Load now.
        body["keep_alive"] = ollama_keep_alive(keep_alive)
    if "thinking" in capabilities:
        # The answer, not the reasoning, is what is checked; and it is quicker.
        body["think"] = False

    answer: list[str] = []
    chunks_with_text = 0
    final: dict[str, Any] = {}
    started = time.monotonic()
    first_token: float | None = None
    try:
        async with asyncio.timeout(timeout):
            async for chunk in ollama.chat(name, body):
                text = (chunk.get("message") or {}).get("content") or ""
                if text:
                    chunks_with_text += 1
                    answer.append(text)
                    if first_token is None:
                        first_token = time.monotonic()
                if chunk.get("done"):
                    final = chunk
    except TimeoutError:
        result["streamed"] = chunks_with_text > 1
        result["error"] = f"The model did not finish answering within {timeout / 60:.0f} minutes."
        return result
    except OllamaError as e:
        result["streamed"] = chunks_with_text > 1
        result["error"] = f"Ollama said: {e}"
        return result

    result["streamed"] = chunks_with_text > 1
    result["cleanStop"] = final.get("done_reason") == "stop"
    result["complete"] = result["cleanStop"] and EXPECTED in _normalize("".join(answer))
    load_ns = final.get("load_duration")
    result["loadTimeMs"] = _ms(load_ns)
    # Time to first token after loading: Ollama's prompt time, or measured.
    ttft = _ms(final.get("prompt_eval_duration"))
    if ttft is None and first_token is not None:
        ttft = max(0, round((first_token - started) * 1000) - (_ms(load_ns) or 0))
    result["timeToFirstTokenMs"] = ttft
    if final.get("eval_count") and final.get("eval_duration"):
        result["tokensPerSecond"] = round(final["eval_count"] / (final["eval_duration"] / _NS), 1)
    try:
        loaded = {m["providerModelId"]: m for m in await ollama.loaded()}
        if name in loaded:
            result["residentVramGb"] = loaded[name]["vramGb"]
    except OllamaError:
        pass
    if not result["cleanStop"]:
        result["error"] = TEMPLATE_ERROR
    elif not result["complete"]:
        result["error"] = INCOMPLETE_ERROR
    return result
