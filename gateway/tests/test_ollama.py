import asyncio
import json
from datetime import UTC, datetime, timedelta

import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.ollama import OllamaError, PullTracker, kv_bytes_per_token, max_context_window
from alembra_gateway.settings import Settings

from .fake_ollama import LLAMA_INFO, FakeOllama

PHI = "hf.co/unsloth/phi-4-GGUF:Q4_K_M"


@pytest.fixture
def ollama():
    return FakeOllama()


@pytest.fixture
def gateway(ollama, tmp_path):
    app = create_app(Settings(device=True, port=4001), home=tmp_path, ollama=ollama.client())
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        yield client


def sse(text: str) -> list[tuple[str, dict]]:
    events = []
    for block in text.strip().split("\n\n"):
        lines = dict(line.split(": ", 1) for line in block.splitlines())
        events.append((lines["event"], json.loads(lines["data"])))
    return events


# KV cache per token ---------------------------------------------------------


def test_kv_cache_from_the_architecture():
    # 32 layers × 8 KV heads × 128 head size × 2 (K and V) × 2 bytes.
    assert kv_bytes_per_token(LLAMA_INFO) == 131072


def test_kv_cache_with_explicit_key_and_value_sizes():
    info = {
        "general.architecture": "gemma2",
        "gemma2.block_count": 42,
        "gemma2.attention.head_count": 16,
        "gemma2.attention.head_count_kv": 8,
        "gemma2.attention.key_length": 256,
        "gemma2.attention.value_length": 256,
        "gemma2.embedding_length": 3584,
    }
    assert kv_bytes_per_token(info) == 42 * 8 * (256 + 256) * 2


def test_kv_cache_with_kv_heads_per_layer():
    info = {
        "general.architecture": "x",
        "x.block_count": 3,
        "x.attention.head_count": 4,
        "x.attention.head_count_kv": [2, 0, 2],
        "x.embedding_length": 256,
    }
    assert kv_bytes_per_token(info) == 4 * (64 + 64) * 2


def test_kv_cache_unknown_without_the_architecture():
    assert kv_bytes_per_token({}) is None
    assert kv_bytes_per_token({"general.architecture": "llama"}) is None


def test_max_context_window_from_the_architecture():
    assert max_context_window(LLAMA_INFO) == 131072
    assert max_context_window({}) is None
    assert max_context_window({"general.architecture": "llama"}) is None


# Installed models -----------------------------------------------------------


def test_lists_installed_models_in_the_clients_shape(gateway):
    models = {m["providerModelId"]: m for m in gateway.get("/api/v1/device/models").json()}
    assert set(models) == {"llama3.1:latest", PHI}
    llama = models["llama3.1:latest"]
    assert llama == {
        "providerModelId": "llama3.1:latest",
        "sizeBytes": 4920753328,
        "modifiedAt": "2026-07-21T16:09:46.737888Z",
        "quantization": "Q4_K_M",
        "parameterSize": "8.0B",
        "family": "llama",
        "kvBytesPerToken": 131072,
        "maxContextWindow": 131072,
        "capabilities": ["completion"],
    }
    assert models[PHI]["kvBytesPerToken"] is None
    assert models[PHI]["maxContextWindow"] is None


def test_ollama_down_is_a_503(gateway, ollama):
    ollama.down = True
    r = gateway.get("/api/v1/device/models")
    assert r.status_code == 503
    assert "Ollama is not running" in r.json()["detail"]


# Pull -----------------------------------------------------------------------


def test_pull_progress_sums_the_layers():
    t = PullTracker()
    assert t.report({"status": "pulling manifest"})["phase"] == "starting"
    t.report({"status": "pulling a", "digest": "a", "total": 100, "completed": 50})
    p = t.report({"status": "pulling b", "digest": "b", "total": 10, "completed": 5})
    assert p == {"phase": "downloading", "completedBytes": 55, "totalBytes": 110}
    assert t.report({"status": "verifying sha256 digest"})["phase"] == "verifying"
    assert t.report({"status": "writing manifest"})["phase"] == "verifying"
    assert t.report({"status": "success"}) == {"phase": "done", "completedBytes": 110, "totalBytes": 110}
    with pytest.raises(OllamaError):
        t.report({"error": "disk full"})


def test_pull_streams_progress_as_server_sent_events(gateway, ollama):
    ollama.pull_lines = [
        {"status": "pulling manifest"},
        {"status": "pulling a", "digest": "a", "total": 100, "completed": 40},
        {"status": "pulling a", "digest": "a", "total": 100, "completed": 100},
        {"status": "verifying sha256 digest"},
        {"status": "success"},
    ]
    r = gateway.post("/api/v1/device/models/pull", json={"model": PHI})
    assert r.status_code == 200
    assert r.headers["content-type"].startswith("text/event-stream")
    events = sse(r.text)
    assert [e for e, _ in events] == ["progress"] * 5
    assert [d["phase"] for _, d in events] == ["starting", "downloading", "downloading", "verifying", "done"]
    assert events[1][1] == {"phase": "downloading", "completedBytes": 40, "totalBytes": 100}


def test_a_missing_model_is_a_404_before_the_stream(gateway):
    r = gateway.post("/api/v1/device/models/pull", json={"model": "missing:1b"})
    assert r.status_code == 404
    assert "file does not exist" in r.json()["detail"]


def test_a_failure_during_the_pull_is_an_error_event(gateway, ollama):
    ollama.pull_lines = [
        {"status": "pulling a", "digest": "a", "total": 100, "completed": 40},
        {"error": "write: no space left on device"},
    ]
    events = sse(gateway.post("/api/v1/device/models/pull", json={"model": PHI}).text)
    assert events[-1] == ("error", {"message": "write: no space left on device"})


def test_closing_the_pull_cancels_it_in_ollama(ollama):
    ollama.pull_lines = [{"status": "pulling a", "digest": "a", "total": 100, "completed": i} for i in range(100)]

    async def run():
        client = ollama.client()
        progress = client.pull(PHI)
        for _ in range(3):
            await anext(progress)
        await progress.aclose()
        await client.aclose()

    asyncio.run(run())
    assert ollama.pull_stream.closed
    assert ollama.pull_stream.sent < 100


def test_ollama_down_during_a_pull_is_a_503(gateway, ollama):
    ollama.down = True
    assert gateway.post("/api/v1/device/models/pull", json={"model": PHI}).status_code == 503


# Remove, loaded models, load and unload -------------------------------------


def test_remove_deletes_the_weights(gateway, ollama):
    assert gateway.delete(f"/api/v1/device/models/{PHI}").status_code == 204
    assert ("DELETE", "/api/delete", {"model": PHI}) in ollama.requests
    assert PHI not in ollama.models
    assert gateway.delete(f"/api/v1/device/models/{PHI}").status_code == 404


def test_loaded_models(gateway, ollama):
    soon = datetime.now(UTC) + timedelta(minutes=5)
    ollama.loaded = [
        {"name": "llama3.1:latest", "size_vram": 6_300_000_000, "expires_at": soon.isoformat()},
        # keep_alive -1: Ollama reports an expiry centuries away.
        {"name": PHI, "size_vram": 11_000_000_000, "expires_at": "2318-01-01T00:00:00.123456789-05:00"},
    ]
    loaded = {m["providerModelId"]: m for m in gateway.get("/api/v1/device/ps").json()}
    assert loaded["llama3.1:latest"]["vramGb"] == 6.3
    expires = datetime.fromisoformat(loaded["llama3.1:latest"]["expiresAt"].replace("Z", "+00:00"))
    assert abs(expires - soon) < timedelta(seconds=1)
    assert loaded[PHI]["expiresAt"] is None


def test_load_and_unload_set_keep_alive(gateway, ollama):
    assert gateway.post(f"/api/v1/device/models/{PHI}/load", json={"keepAlive": "-1"}).status_code == 204
    # Sent as a number: Ollama refuses "-1" as a string.
    assert ("POST", "/api/generate", {"model": PHI, "keep_alive": -1}) in ollama.requests
    assert gateway.post(f"/api/v1/device/models/{PHI}/load", json={"keepAlive": "30m"}).status_code == 204
    assert ("POST", "/api/generate", {"model": PHI, "keep_alive": "30m"}) in ollama.requests
    assert gateway.post("/api/v1/device/models/llama3.1:latest/load").status_code == 204
    assert ("POST", "/api/generate", {"model": "llama3.1:latest"}) in ollama.requests
    assert gateway.post(f"/api/v1/device/models/{PHI}/unload").status_code == 204
    assert ("POST", "/api/generate", {"model": PHI, "keep_alive": 0}) in ollama.requests


def test_unload_answers_once_ollama_has_let_go(gateway, ollama):
    """Ollama answers an unload before the model has left `/api/ps` (B8): the
    Gateway waits, so the client's next listing no longer shows it."""
    ollama.loaded = [{"name": PHI, "model": PHI, "size_vram": 9 * 10**9, "expires_at": "0001-01-01T00:00:00Z"}]
    ollama.unload_lag = 3
    assert gateway.post(f"/api/v1/device/models/{PHI}/unload").status_code == 204
    assert gateway.get("/api/v1/device/ps").json() == []
    assert sum(1 for r in ollama.requests if r[:2] == ("GET", "/api/ps")) >= 4


def test_loading_a_missing_model_is_a_404(gateway):
    assert gateway.post("/api/v1/device/models/nope:1b/load").status_code == 404


def test_cloud_mode_has_no_ollama_routes(tmp_path):
    client = TestClient(create_app(Settings(), home=tmp_path), base_url="http://127.0.0.1:4000")
    assert client.get("/api/v1/device/models").status_code == 404
