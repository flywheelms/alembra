import asyncio
from datetime import UTC, datetime

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.secrets import MemoryStore
from alembra_gateway.settings import Settings
from alembra_gateway.smoke import EXPECTED, INCOMPLETE_ERROR, OPTIONS, PROMPT, TEMPLATE_ERROR, validate

from .fake_ollama import FakeOllama
from .fake_system import FakeSystem

LLAMA = "llama3.1:latest"
NOW = datetime(2026, 12, 21, 4, 13, 25, tzinfo=UTC)


def answer(*parts: str, done_reason: str = "stop") -> list[dict]:
    chunks = [{"message": {"role": "assistant", "content": p}, "done": False} for p in parts]
    chunks.append(
        {
            "message": {"role": "assistant", "content": ""},
            "done": True,
            "done_reason": done_reason,
            "load_duration": 8_185_000_000,
            "prompt_eval_duration": 41_000_000,
            "eval_count": 6,
            "eval_duration": 60_000_000,
        }
    )
    return chunks


@pytest.fixture
def ollama():
    o = FakeOllama()
    o.capabilities[LLAMA] = ["completion", "tools", "insert"]
    o.chat_lines = answer("The smoke", " test passed.")
    o.loaded = [{"name": LLAMA, "size_vram": 6_590_000_000, "expires_at": "2026-12-21T04:18:25Z"}]
    return o


def run(ollama: FakeOllama, name: str = LLAMA, **kwargs) -> dict:
    return asyncio.run(validate(ollama.client(), name, now=lambda: NOW, **kwargs))


def test_a_model_that_passes(ollama):
    r = run(ollama)
    assert r == {
        "checkedAt": "2026-12-21T04:13:25Z",
        "present": True,
        "streamed": True,
        "cleanStop": True,
        "complete": True,
        "loadTimeMs": 8185,
        "timeToFirstTokenMs": 41,
        "tokensPerSecond": 100.0,
        "residentVramGb": 6.59,
        # Only the capabilities the client shows.
        "capabilities": ["completion", "tools"],
        "error": None,
    }


def test_the_prompt_is_short_and_deterministic(ollama):
    run(ollama)
    body = ollama.chat_bodies[-1]
    assert body["messages"] == [{"role": "user", "content": PROMPT}]
    assert body["options"] == OPTIONS
    assert body["options"]["temperature"] == 0
    assert "think" not in body
    assert EXPECTED in PROMPT.lower()


def test_a_thinking_model_answers_without_thinking(ollama):
    ollama.capabilities[LLAMA] = ["completion", "thinking"]
    ollama.chat_lines = answer("<think>The user wants a sentence.</think>", "The smoke test passed.")
    r = run(ollama)
    assert ollama.chat_bodies[-1]["think"] is False
    # Thinking that comes through anyway is not part of the answer.
    assert r["complete"] is True
    assert r["capabilities"] == ["completion", "thinking"]


def test_a_template_that_never_stops(ollama):
    ollama.chat_lines = answer("The smoke test passed.", " <|im_end|> The smoke", done_reason="length")
    r = run(ollama)
    assert (r["present"], r["streamed"], r["cleanStop"], r["complete"]) == (True, True, False, False)
    assert r["error"] == TEMPLATE_ERROR


def test_an_answer_that_is_not_the_one_asked_for(ollama):
    ollama.chat_lines = answer("Sure!", " Here you go.")
    r = run(ollama)
    assert (r["cleanStop"], r["complete"], r["error"]) == (True, False, INCOMPLETE_ERROR)


def test_an_answer_in_one_chunk_did_not_stream(ollama):
    ollama.chat_lines = answer("The smoke test passed.")
    r = run(ollama)
    assert r["streamed"] is False
    assert r["complete"] is True


def test_a_model_not_in_ollama(ollama):
    r = run(ollama, "nope:1b")
    assert (r["present"], r["error"]) == (False, "The model is not in Ollama.")
    assert ollama.chat_bodies == []


def test_an_embedding_model_cannot_answer(ollama):
    ollama.capabilities[LLAMA] = ["embedding"]
    r = run(ollama)
    assert r["present"] is True
    assert r["error"] == "This model makes embeddings, so it cannot answer prompts."
    assert ollama.chat_bodies == []


def test_ollamas_own_error_is_kept(ollama):
    ollama.chat_lines = [{"error": "model requires more system memory (31.2 GiB) than is available (12.0 GiB)"}]
    r = run(ollama)
    assert r["error"] == "Ollama said: model requires more system memory (31.2 GiB) than is available (12.0 GiB)"


def test_a_model_that_does_not_answer_in_time():
    async def never(name, body):
        await asyncio.sleep(10)
        yield {}

    ollama = FakeOllama()
    client = ollama.client()
    client.chat = never  # type: ignore[method-assign]
    r = asyncio.run(validate(client, LLAMA, now=lambda: NOW, timeout=0.05))
    assert r["present"] is True
    assert "did not finish answering" in r["error"]


def test_ollama_down_is_a_503(ollama, tmp_path):
    ollama.down = True
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=ollama.client(),
        system=FakeSystem(),
        secrets=MemoryStore(),
        internet=httpx.MockTransport(lambda r: httpx.Response(200)),
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        assert client.post(f"/api/v1/device/models/{LLAMA}/validate").status_code == 503


def test_validate_route(ollama, tmp_path):
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=ollama.client(),
        system=FakeSystem(),
        secrets=MemoryStore(),
        internet=httpx.MockTransport(lambda r: httpx.Response(200)),
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        r = client.post("/api/v1/device/models/hf.co/unsloth/phi-4-GGUF:Q4_K_M/validate")
        assert r.status_code == 200
        assert r.json()["present"] is True
        failed = client.post("/api/v1/device/models/nope:1b/validate")
        # A failed test is a result, not an HTTP error.
        assert (failed.status_code, failed.json()["present"]) == (200, False)


def test_works_under_offline_lock(ollama, tmp_path):
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=ollama.client(),
        system=FakeSystem(),
        secrets=MemoryStore(),
        internet=httpx.MockTransport(lambda r: httpx.Response(200)),
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        client.put("/api/v1/device/offline-lock", json={"on": True})
        assert client.post(f"/api/v1/device/models/{LLAMA}/validate").json()["complete"] is True


@pytest.mark.parametrize("keep_alive,sent", [("-1", -1), ("30m", "30m"), ("0", 0)])
def test_the_model_stays_loaded_as_its_setting_says(ollama, keep_alive, sent):
    run(ollama, keep_alive=keep_alive)
    assert ollama.chat_bodies[-1]["keep_alive"] == sent


def test_without_a_setting_ollamas_default_applies(ollama):
    run(ollama)
    assert "keep_alive" not in ollama.chat_bodies[-1]


def test_the_validate_route_passes_keep_alive(ollama, tmp_path):
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=ollama.client(),
        system=FakeSystem(),
        secrets=MemoryStore(),
        internet=httpx.MockTransport(lambda r: httpx.Response(200)),
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        r = client.post(f"/api/v1/device/models/{LLAMA}/validate", json={"keepAlive": "-1"})
        assert r.json()["complete"] is True
    assert ollama.chat_bodies[-1]["keep_alive"] == -1
