"""Consultation answers from On Device models (Consultation C2)."""

import asyncio
import json

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.chat import (
    LENGTH_ERROR,
    MAX_TOKENS,
    TEMPLATE_ERROR,
    chat_events,
    classify,
    ollama_body,
)
from alembra_gateway.secrets import MemoryStore
from alembra_gateway.settings import Settings

from .fake_ollama import ClosingStream, FakeOllama
from .fake_system import FakeSystem

LLAMA = "llama3.1:latest"
PHI = "hf.co/unsloth/phi-4-GGUF:Q4_K_M"


def answer(*parts: str, done_reason: str = "stop", thinking: tuple[str, ...] = ()) -> list[dict]:
    chunks = [{"message": {"role": "assistant", "content": "", "thinking": t}, "done": False} for t in thinking]
    chunks += [{"message": {"role": "assistant", "content": p}, "done": False} for p in parts]
    chunks.append(
        {
            "message": {"role": "assistant", "content": ""},
            "done": True,
            "done_reason": done_reason,
            "total_duration": 9_000_000_000,
            "load_duration": 8_185_000_000,
            "prompt_eval_count": 42,
            "prompt_eval_duration": 41_000_000,
            "eval_count": 6,
            "eval_duration": 60_000_000,
        }
    )
    return chunks


@pytest.fixture
def ollama():
    o = FakeOllama()
    o.chat_lines = answer("Paris is", " the capital.")
    return o


def collect(ollama: FakeOllama, name: str = LLAMA, body: dict | None = None, **kwargs) -> list[dict]:
    async def go():
        return [e async for e in chat_events(ollama.client(), name, body or {"messages": []}, **kwargs)]

    return asyncio.run(go())


def app_for(ollama: FakeOllama, tmp_path):
    return create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=ollama.client(),
        system=FakeSystem(),
        secrets=MemoryStore(),
        internet=httpx.MockTransport(lambda r: httpx.Response(200)),
    )


def sse(text: str) -> list[tuple[str, dict]]:
    events = []
    for block in text.strip().split("\n\n"):
        lines = dict(line.split(": ", 1) for line in block.splitlines())
        events.append((lines["event"], json.loads(lines["data"])))
    return events


# ── The Ollama request ──────────────────────────────────────────────────────


def test_the_models_settings_and_the_conversation_are_sent():
    body = ollama_body(
        [
            {"role": "user", "content": "Hi"},
            {"role": "assistant", "content": "Hello"},
            {"role": "user", "content": "And?"},
        ],
        system_prompt="Be brief.",
        temperature=0.3,
        context_window=16384,
        keep_alive="-1",
    )
    assert body["messages"][0] == {"role": "system", "content": "Be brief."}
    assert [m["role"] for m in body["messages"]] == ["system", "user", "assistant", "user"]
    assert body["options"] == {"num_predict": MAX_TOKENS, "temperature": 0.3, "num_ctx": 16384}
    assert body["keep_alive"] == -1


def test_no_system_prompt_and_no_settings():
    body = ollama_body([{"role": "user", "content": "Hi"}], system_prompt="  ")
    assert body["messages"] == [{"role": "user", "content": "Hi"}]
    assert body["options"] == {"num_predict": MAX_TOKENS}
    assert "keep_alive" not in body


def test_top_p_and_a_lower_length_limit_are_sent():
    body = ollama_body([{"role": "user", "content": "Hi"}], top_p=0.9, max_tokens=4096)
    assert body["options"] == {"num_predict": 4096, "top_p": 0.9}


def test_a_length_limit_never_rises_above_the_maximum():
    body = ollama_body([{"role": "user", "content": "Hi"}], max_tokens=MAX_TOKENS * 4)
    assert body["options"]["num_predict"] == MAX_TOKENS


def test_a_system_message_already_in_the_conversation_is_kept():
    body = ollama_body(
        [{"role": "system", "content": "Own"}, {"role": "user", "content": "Hi"}], system_prompt="Model's"
    )
    assert [m["content"] for m in body["messages"]] == ["Own", "Hi"]


# ── The events ──────────────────────────────────────────────────────────────


def test_an_answer_streams_then_its_usage(ollama):
    events = collect(ollama)
    assert events[:2] == [{"event": "token", "text": "Paris is"}, {"event": "token", "text": " the capital."}]
    assert events[2] == {
        "event": "usage",
        "doneReason": "stop",
        "promptTokens": 42,
        "tokens": 6,
        "loadMs": 8185,
        "promptMs": 41,
        "evalMs": 60,
        "totalMs": 9000,
        "tokensPerSecond": 100.0,
    }
    assert len(events) == 3


def test_thinking_is_kept_apart_from_the_answer(ollama):
    ollama.chat_lines = answer("42.", thinking=("Let me", " think."))
    events = collect(ollama)
    assert [e["event"] for e in events] == ["thinking", "thinking", "token", "usage"]
    assert "".join(e["text"] for e in events if e["event"] == "token") == "42."


def test_a_template_marker_stops_the_answer(ollama):
    ollama.chat_lines = answer("The answer.", " Done<|im_end|> <|im_start|>user", " more")
    events = collect(ollama)
    assert [e for e in events if e["event"] == "token"] == [
        {"event": "token", "text": "The answer."},
        {"event": "token", "text": " Done"},
    ]
    assert events[-1] == {"event": "error", "failure": "template", "message": TEMPLATE_ERROR}


def test_a_marker_split_across_chunks_is_found(ollama):
    ollama.chat_lines = answer("Fine.<|eot", "_id|>assistant")
    events = collect(ollama)
    assert events[-1]["failure"] == "template"


def test_an_answer_that_never_stops_is_a_template_failure(ollama):
    ollama.chat_lines = answer("again", " and again", done_reason="length")
    events = collect(ollama)
    assert [e["event"] for e in events] == ["token", "token", "usage", "error"]
    assert events[-1] == {"event": "error", "failure": "template", "message": LENGTH_ERROR}


def test_an_answer_cut_off_by_a_chosen_limit_says_so(ollama):
    ollama.chat_lines = answer("a long", " distillation", done_reason="length")
    events = collect(ollama, body={"messages": [], "options": {"num_predict": 4096}})
    assert events[-1] == {
        "event": "error",
        "failure": "other",
        "message": "The answer reached its limit of 4096 tokens before it finished.",
    }


@pytest.mark.parametrize(
    ("message", "failure"),
    [
        ("model requires more system memory (31.2 GiB) than is available (12.0 GiB)", "outOfMemory"),
        ("CUDA error: out of memory", "outOfMemory"),
        ("cudaMalloc failed: out of memory", "outOfMemory"),
        ("timed out waiting for llama runner to start", "timeout"),
        ("llama runner process has terminated: exit status 2", "other"),
    ],
)
def test_ollama_errors_become_failures(ollama, message, failure):
    assert classify(message) == failure
    ollama.chat_lines = [{"message": {"content": "Par"}, "done": False}, {"error": message}]
    events = collect(ollama)
    assert events == [{"event": "token", "text": "Par"}, {"event": "error", "failure": failure, "message": message}]


def test_a_model_not_in_ollama(ollama):
    assert collect(ollama, "nope:1b") == [
        {"event": "error", "failure": "other", "message": "nope:1b is not in Ollama."}
    ]


def test_ollama_not_running(ollama):
    ollama.down = True
    events = collect(ollama, ollama_url="http://127.0.0.1:11434")
    assert events == [
        {"event": "error", "failure": "other", "message": "Ollama is not running at http://127.0.0.1:11434."}
    ]


def test_a_model_that_does_not_start_answering_in_time(ollama):
    client = ollama.client()

    async def never(name, body):
        await asyncio.sleep(10)
        yield {}

    client.chat = never  # type: ignore[method-assign]

    async def go():
        return [e async for e in chat_events(client, LLAMA, {}, first_token_timeout=0.01)]

    events = asyncio.run(go())
    assert [(e["event"], e["failure"]) for e in events] == [("error", "timeout")]


def test_closing_the_stream_closes_the_request_to_ollama(ollama):
    ollama.chat_lines = answer(*[f" word{i}" for i in range(50)])
    stream = ClosingStream(ollama.chat_lines)
    handle = ollama.handle

    def capture(request):
        response = handle(request)
        if request.url.path == "/api/chat":
            return httpx.Response(200, stream=stream)
        return response

    client = ollama.client()
    client._http._transport = httpx.MockTransport(capture)

    async def go():
        events = chat_events(client, LLAMA, {"messages": []})
        first = await anext(events)
        await events.aclose()
        return first

    assert asyncio.run(go()) == {"event": "token", "text": " word0"}
    assert stream.closed
    assert stream.sent < len(ollama.chat_lines)


# ── The route ───────────────────────────────────────────────────────────────


def test_the_chat_route_streams_server_sent_events(ollama, tmp_path):
    with TestClient(app_for(ollama, tmp_path), base_url="http://127.0.0.1:4001") as client:
        r = client.post(
            f"/api/v1/device/models/{PHI}/chat",
            json={
                "messages": [{"role": "user", "content": "Capital of France?"}],
                "systemPrompt": "Be brief.",
                "temperature": 0.2,
                "contextWindow": 8192,
                "keepAlive": "30m",
                "topP": 0.9,
                "maxTokens": 4096,
            },
        )
        assert r.status_code == 200
        assert r.headers["content-type"].startswith("text/event-stream")
        events = sse(r.text)
    assert [e for e, _ in events] == ["token", "token", "usage"]
    assert events[0][1] == {"text": "Paris is"}
    sent = ollama.chat_bodies[-1]
    assert sent["model"] == PHI
    assert sent["stream"] is True
    assert sent["messages"][0] == {"role": "system", "content": "Be brief."}
    assert sent["options"] == {"num_predict": 4096, "temperature": 0.2, "num_ctx": 8192, "top_p": 0.9}
    assert sent["keep_alive"] == "30m"


def test_images_go_to_ollama_with_their_message(ollama, tmp_path):
    with TestClient(app_for(ollama, tmp_path), base_url="http://127.0.0.1:4001") as client:
        r = client.post(
            f"/api/v1/device/models/{PHI}/chat",
            json={
                "messages": [
                    {"role": "user", "content": "Earlier"},
                    {"role": "assistant", "content": "Answer"},
                    {"role": "user", "content": "What is in it?", "images": ["aW1hZ2U="]},
                ]
            },
        )
        assert r.status_code == 200
    sent = ollama.chat_bodies[-1]["messages"]
    assert sent[0] == {"role": "user", "content": "Earlier"}, "no images key on a message without images"
    assert sent[2] == {"role": "user", "content": "What is in it?", "images": ["aW1hZ2U="]}


def test_a_failure_is_an_event_not_an_http_error(ollama, tmp_path):
    with TestClient(app_for(ollama, tmp_path), base_url="http://127.0.0.1:4001") as client:
        r = client.post("/api/v1/device/models/nope:1b/chat", json={"messages": [{"role": "user", "content": "Hi"}]})
    assert r.status_code == 200
    assert sse(r.text) == [("error", {"failure": "other", "message": "nope:1b is not in Ollama."})]


def test_chat_works_under_offline_lock(ollama, tmp_path):
    with TestClient(app_for(ollama, tmp_path), base_url="http://127.0.0.1:4001") as client:
        assert client.put("/api/v1/device/offline-lock", json={"on": True}).status_code == 204
        r = client.post(f"/api/v1/device/models/{LLAMA}/chat", json={"messages": [{"role": "user", "content": "Hi"}]})
    assert [e for e, _ in sse(r.text)] == ["token", "token", "usage"]


def test_a_bad_request_is_refused(ollama, tmp_path):
    with TestClient(app_for(ollama, tmp_path), base_url="http://127.0.0.1:4001") as client:
        assert client.post(f"/api/v1/device/models/{LLAMA}/chat", json={}).status_code == 422
