"""Finishing a Hugging Face pull that Ollama gave up on (ollama/ollama#20912)."""

import asyncio
import hashlib
import json

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.hf_registry import (
    MODEL,
    PARAMS,
    PROJECTOR,
    SYSTEM,
    TEMPLATE,
    HfPullCompleter,
    pull_with_completion,
    repo_and_tag,
)
from alembra_gateway.ollama import OllamaError
from alembra_gateway.settings import Settings

from .fake_ollama import FakeOllama

NAME = "hf.co/unsloth/Mistral-Small-3.2-24B-Instruct-2506-GGUF:Q4_K_M"
REPO = "unsloth/Mistral-Small-3.2-24B-Instruct-2506-GGUF"
NO_LOCATION = {"error": "http: no Location header in response"}


def digest(data: bytes) -> str:
    return "sha256:" + hashlib.sha256(data).hexdigest()


class FakeHf:
    """The Hugging Face registry: a manifest, and its files behind redirects,
    the small ones answered directly as Hugging Face now does."""

    def __init__(self) -> None:
        self.weights = b"GGUF-weights" * 100
        self.projector = b"GGUF-projector" * 10
        self.files = {
            MODEL: self.weights,
            PROJECTOR: self.projector,
            TEMPLATE: b"{{ .Prompt }}",
            SYSTEM: b"You are Mistral Small 3.2.",
            PARAMS: json.dumps({"temperature": 0.15, "stop": ["</s>"]}).encode(),
        }
        self.requests: list[str] = []
        self.corrupt: str | None = None

    def manifest(self) -> dict:
        return {
            "schemaVersion": 2,
            "layers": [{"mediaType": k, "digest": digest(v), "size": len(v)} for k, v in self.files.items()],
        }

    def handle(self, request: httpx.Request) -> httpx.Response:
        url = str(request.url)
        self.requests.append(url)
        if url == f"https://huggingface.co/v2/{REPO}/manifests/Q4_K_M":
            return httpx.Response(200, json=self.manifest())
        by_digest = {digest(v): (k, v) for k, v in self.files.items()}
        prefix = f"https://huggingface.co/v2/{REPO}/blobs/"
        if url.startswith(prefix) and (hit := by_digest.get(url.removeprefix(prefix))):
            kind, _ = hit
            # A relative redirect, then the file: as for `system` today.
            return httpx.Response(307, headers={"Location": f"/{REPO}/resolve/main/{kind.rsplit('.', 1)[-1]}"})
        for kind, data in self.files.items():
            if url == f"https://huggingface.co/{REPO}/resolve/main/{kind.rsplit('.', 1)[-1]}":
                return httpx.Response(200, content=b"tampered" if self.corrupt == kind else data)
        return httpx.Response(404)


@pytest.fixture
def hf():
    return FakeHf()


@pytest.fixture
def ollama(hf):
    o = FakeOllama()
    # The pull had downloaded the weights before it stopped.
    o.blobs[digest(hf.weights)] = hf.weights
    return o


def run(ollama, hf, pull_lines):
    ollama.pull_lines = pull_lines

    async def go():
        client = ollama.client()
        http = httpx.AsyncClient(transport=httpx.MockTransport(hf.handle))
        completer = HfPullCompleter(client, http)
        events = [p async for p in pull_with_completion(client.pull(NAME), NAME, completer)]
        await http.aclose()
        await client.aclose()
        return events

    return asyncio.run(go())


def test_names_of_hugging_face_models():
    assert repo_and_tag(NAME) == (REPO, "Q4_K_M")
    assert repo_and_tag("huggingface.co/a/b") == ("a/b", "latest")
    assert repo_and_tag("llama3.1:8b") is None
    assert repo_and_tag("hf.co/a/b/c:x") is None


def test_the_known_failure_is_finished_from_hugging_face(ollama, hf):
    events = run(
        ollama,
        hf,
        [
            {"status": "pulling manifest"},
            {"status": "pulling a", "digest": digest(hf.weights), "total": 1200, "completed": 1200},
            NO_LOCATION,
        ],
    )
    assert events[-1]["phase"] == "done"
    assert events[-2]["phase"] == "verifying"
    created = ollama.created[-1]
    # The same name, so the client finds the model it asked for.
    assert created["model"] == NAME
    assert set(created["files"].values()) == {digest(hf.weights), digest(hf.projector)}
    assert all(name.endswith(".gguf") for name in created["files"])
    assert created["template"] == "{{ .Prompt }}"
    assert created["system"] == "You are Mistral Small 3.2."
    assert created["parameters"] == {"temperature": 0.15, "stop": ["</s>"]}
    assert NAME in ollama.models
    # The weights Ollama had were not downloaded again; the projector was.
    assert not any(u.endswith("/resolve/main/model") for u in hf.requests)
    assert ollama.blobs[digest(hf.projector)] == hf.projector


def test_another_failure_is_not_worked_around(ollama, hf):
    with pytest.raises(OllamaError, match="no space left"):
        run(ollama, hf, [{"error": "write: no space left on device"}])
    assert ollama.created == []
    assert hf.requests == []


def test_a_file_that_does_not_match_its_digest_is_refused(ollama, hf):
    hf.corrupt = SYSTEM
    with pytest.raises(OllamaError) as e:
        run(ollama, hf, [NO_LOCATION])
    assert "no Location header" in str(e.value)
    assert "did not match its digest" in str(e.value)
    assert ollama.created == []


def test_ollama_refusing_to_create_keeps_both_reasons(ollama, hf):
    ollama.create_error = "unsupported architecture"
    with pytest.raises(OllamaError) as e:
        run(ollama, hf, [NO_LOCATION])
    assert "no Location header" in str(e.value)
    assert "unsupported architecture" in str(e.value)


def test_the_pull_route_finishes_it_too(ollama, hf, tmp_path):
    ollama.pull_lines = [
        {"status": "pulling manifest"},
        {"status": "pulling a", "digest": digest(hf.weights), "total": 1200, "completed": 1200},
        NO_LOCATION,
    ]
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=ollama.client(),
        internet=httpx.MockTransport(hf.handle),
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        r = client.post("/api/v1/device/models/pull", json={"model": NAME})
    blocks = [b for b in r.text.strip().split("\n\n") if b]
    events = [dict(line.split(": ", 1) for line in b.splitlines()) for b in blocks]
    assert all(e["event"] == "progress" for e in events)
    assert json.loads(events[-1]["data"])["phase"] == "done"
    assert NAME in ollama.models
