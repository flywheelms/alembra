"""Consultation answers from On Device models (Consultation C2): Ollama's
`/api/chat`, streamed as the events the client's `HttpGatewayClient` reads.

Events, in order:
* `token`: `{"text": …}`, the answer as it is written;
* `thinking`: `{"text": …}`, a thinking model's reasoning, kept apart from the answer;
* `usage`: when Ollama finishes, its counts and timings
  (`promptTokens`, `tokens`, `loadMs`, `promptMs`, `evalMs`, `totalMs`, `tokensPerSecond`, `doneReason`);
* `error`: `{"failure": …, "message": …}`, where `failure` is the client's
  `ResponseFailure`: `outOfMemory`, `timeout`, `template` or `other`.

The stream ends after `usage`, or after `error`. Closing it closes the request
to Ollama, which stops generating."""

from __future__ import annotations

import asyncio
from collections.abc import AsyncIterator
from contextlib import aclosing
from typing import Any

from .ollama import OllamaClient, OllamaError, OllamaUnavailable, ollama_keep_alive

#: An answer longer than this is stopped: a template that never stops would
#: otherwise run until the context window is full.
MAX_TOKENS = 8192

#: Loading a large model from disk, then reading a long conversation, can take a while.
FIRST_TOKEN_TIMEOUT_SECONDS = 300

#: Chat-template markers that should never appear in an answer. One appearing
#: means the model has run past its own end, so the template is wrong.
TEMPLATE_MARKERS = (
    "<|im_start|>",
    "<|im_end|>",
    "<|eot_id|>",
    "<|start_header_id|>",
    "<|end_header_id|>",
    "<start_of_turn>",
    "<end_of_turn>",
    "<|endoftext|>",
    "<|end|>",
    "<|user|>",
    "<|assistant|>",
    "[INST]",
    "[/INST]",
)
_LONGEST_MARKER = max(len(m) for m in TEMPLATE_MARKERS)

_OUT_OF_MEMORY = (
    "more system memory",
    "out of memory",
    "insufficient memory",
    "not enough memory",
    "cudamalloc",
    "failed to allocate",
    "unable to allocate",
)

TEMPLATE_ERROR = "The answer did not stop at the end of the reply, so the chat template may be wrong."
LENGTH_ERROR = f"The answer did not stop within {MAX_TOKENS} tokens, so the chat template may be wrong."


def classify(message: str) -> str:
    """The `ResponseFailure` for Ollama's error [message]."""
    lower = message.lower()
    if any(m in lower for m in _OUT_OF_MEMORY):
        return "outOfMemory"
    if "timed out" in lower or "timeout" in lower:
        return "timeout"
    return "other"


def ollama_body(
    messages: list[dict[str, str]],
    *,
    system_prompt: str | None = None,
    temperature: float | None = None,
    context_window: int | None = None,
    keep_alive: str | None = None,
    top_p: float | None = None,
    max_tokens: int | None = None,
) -> dict[str, Any]:
    """The `/api/chat` body for the model's settings and the conversation.
    [max_tokens] lowers the answer's length limit below [MAX_TOKENS], such as
    for a Distillation; it never raises it."""
    sent = list(messages)
    if system_prompt and system_prompt.strip() and not any(m.get("role") == "system" for m in sent):
        sent.insert(0, {"role": "system", "content": system_prompt})
    limit = min(max_tokens, MAX_TOKENS) if max_tokens and max_tokens > 0 else MAX_TOKENS
    options: dict[str, Any] = {"num_predict": limit}
    if temperature is not None:
        options["temperature"] = temperature
    if top_p is not None:
        options["top_p"] = top_p
    if context_window:
        options["num_ctx"] = context_window
    body: dict[str, Any] = {"messages": sent, "options": options}
    if keep_alive is not None:
        body["keep_alive"] = ollama_keep_alive(keep_alive)
    return body


def _ms(ns: Any) -> int | None:
    return round(ns / 1_000_000) if isinstance(ns, int | float) and ns else None


def usage(final: dict[str, Any]) -> dict[str, Any]:
    """Counts and timings from Ollama's last chunk."""
    tokens = final.get("eval_count")
    eval_ns = final.get("eval_duration")
    return {
        "doneReason": final.get("done_reason"),
        "promptTokens": final.get("prompt_eval_count"),
        "tokens": tokens,
        "loadMs": _ms(final.get("load_duration")),
        "promptMs": _ms(final.get("prompt_eval_duration")),
        "evalMs": _ms(eval_ns),
        "totalMs": _ms(final.get("total_duration")),
        "tokensPerSecond": round(tokens / (eval_ns / 1_000_000_000), 1) if tokens and eval_ns else None,
    }


def _error(failure: str, message: str) -> dict[str, Any]:
    return {"event": "error", "failure": failure, "message": message}


async def chat_events(
    ollama: OllamaClient,
    name: str,
    body: dict[str, Any],
    *,
    ollama_url: str = "",
    first_token_timeout: float = FIRST_TOKEN_TIMEOUT_SECONDS,
) -> AsyncIterator[dict[str, Any]]:
    """Streams [name]'s answer as events (see the module's description). Every
    failure is an `error` event, never an exception, so the client always
    learns why an answer stopped."""
    stream = ollama.chat(name, body)
    tail = ""
    try:
        async with aclosing(stream):
            iterator = aiter(stream)
            try:
                async with asyncio.timeout(first_token_timeout):
                    chunk = await anext(iterator, None)
            except TimeoutError:
                yield _error(
                    "timeout", f"The model did not start answering within {first_token_timeout / 60:.0f} minutes."
                )
                return
            while chunk is not None:
                message = chunk.get("message") or {}
                if thinking := message.get("thinking"):
                    yield {"event": "thinking", "text": thinking}
                if text := message.get("content"):
                    seen = tail + text
                    marker = min((i for m in TEMPLATE_MARKERS if (i := seen.find(m)) >= 0), default=-1)
                    if marker >= 0:
                        # The text before the marker, less any already sent.
                        if marker > len(tail):
                            yield {"event": "token", "text": seen[len(tail) : marker]}
                        yield _error("template", TEMPLATE_ERROR)
                        return
                    tail = seen[-(_LONGEST_MARKER - 1) :]
                    yield {"event": "token", "text": text}
                if chunk.get("done"):
                    stats = usage(chunk)
                    yield {"event": "usage", **stats}
                    if stats["doneReason"] == "length":
                        limit = (body.get("options") or {}).get("num_predict", MAX_TOKENS)
                        if limit < MAX_TOKENS:
                            # A limit the client chose: the answer is cut off,
                            # not running past its end.
                            yield _error("other", f"The answer reached its limit of {limit} tokens before it finished.")
                        else:
                            yield _error("template", LENGTH_ERROR)
                    return
                chunk = await anext(iterator, None)
    except OllamaUnavailable:
        yield _error("other", f"Ollama is not running at {ollama_url}." if ollama_url else "Ollama is not running.")
    except OllamaError as e:
        if e.status_code == 404:
            yield _error("other", f"{name} is not in Ollama.")
        else:
            yield _error(classify(str(e)), str(e))
