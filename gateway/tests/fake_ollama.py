"""A fake Ollama for tests, behind httpx.MockTransport."""

from __future__ import annotations

import hashlib
import json
from typing import Any

import httpx

from alembra_gateway.ollama import OllamaClient

LLAMA_INFO = {
    "general.architecture": "llama",
    "llama.block_count": 32,
    "llama.attention.head_count": 32,
    "llama.attention.head_count_kv": 8,
    "llama.embedding_length": 4096,
    "llama.context_length": 131072,
}


class ClosingStream(httpx.AsyncByteStream):
    """A response body that records whether the Gateway closed it early."""

    def __init__(self, lines: list[dict[str, Any]]) -> None:
        self.lines = lines
        self.sent = 0
        self.closed = False

    async def __aiter__(self):
        for line in self.lines:
            self.sent += 1
            yield (json.dumps(line) + "\n").encode()

    async def aclose(self) -> None:
        self.closed = True


class FakeOllama:
    def __init__(self) -> None:
        self.models: dict[str, dict[str, Any]] = {
            "llama3.1:latest": {
                "size": 4920753328,
                "modified_at": "2026-07-21T12:09:46.737888808-04:00",
                "details": {"family": "llama", "parameter_size": "8.0B", "quantization_level": "Q4_K_M"},
                "model_info": LLAMA_INFO,
            },
            "hf.co/unsloth/phi-4-GGUF:Q4_K_M": {
                "size": 9053116391,
                "modified_at": "2026-12-01T08:00:00Z",
                "details": {"family": "phi3", "parameter_size": "14.7B", "quantization_level": "Q4_K_M"},
                "model_info": {},
            },
        }
        self.loaded: list[dict[str, Any]] = []
        #: As Ollama does, an unloaded model stays in `/api/ps` for this many
        #: more listings.
        self.unload_lag = 0
        self._unloading: dict[str, int] = {}
        self.requests: list[tuple[str, str, Any]] = []
        self.pull_lines: list[dict[str, Any]] = []
        self.pull_stream: ClosingStream | None = None
        self.down = False
        self.version = "0.32.1"
        self.capabilities: dict[str, list[str]] = {}
        self.chat_lines: list[dict[str, Any]] = []
        self.chat_bodies: list[dict[str, Any]] = []
        #: Files Ollama has, by digest, and the models created from them.
        self.blobs: dict[str, bytes] = {}
        self.created: list[dict[str, Any]] = []
        self.create_error: str | None = None

    def client(self) -> OllamaClient:
        return OllamaClient("http://ollama.test", transport=httpx.MockTransport(self.handle))

    def handle(self, request: httpx.Request) -> httpx.Response:
        if self.down:
            raise httpx.ConnectError("Connection refused", request=request)
        path = request.url.path
        if path.startswith("/api/blobs/"):
            digest = path.removeprefix("/api/blobs/")
            self.requests.append((request.method, path, None))
            if request.method == "HEAD":
                return httpx.Response(200 if digest in self.blobs else 404)
            data = request.read()
            if "sha256:" + hashlib.sha256(data).hexdigest() != digest:
                return httpx.Response(400, json={"error": "digest mismatch"})
            self.blobs[digest] = data
            return httpx.Response(201)
        body = json.loads(request.content) if request.content else None
        self.requests.append((request.method, path, body))
        if path == "/api/version":
            return httpx.Response(200, json={"version": self.version})
        if path == "/api/tags":
            return httpx.Response(
                200,
                json={
                    "models": [
                        {"name": n, **{k: v for k, v in m.items() if k != "model_info"}} for n, m in self.models.items()
                    ]
                },
            )
        if path == "/api/show":
            m = self.models.get(body["model"])
            if m is None:
                return httpx.Response(404, json={"error": f"model '{body['model']}' not found"})
            return httpx.Response(
                200,
                json={
                    "details": m["details"],
                    "model_info": m["model_info"],
                    "capabilities": self.capabilities.get(body["model"], ["completion"]),
                },
            )
        if path == "/api/chat":
            self.chat_bodies.append(body)
            if body["model"] not in self.models:
                return httpx.Response(404, json={"error": f"model '{body['model']}' not found"})
            return httpx.Response(200, stream=ClosingStream(self.chat_lines))
        if path == "/api/ps":
            for name, left in list(self._unloading.items()):
                if left <= 0:
                    self.loaded = [m for m in self.loaded if m.get("name") != name]
                    del self._unloading[name]
                else:
                    self._unloading[name] = left - 1
            return httpx.Response(200, json={"models": self.loaded})
        if path == "/api/delete":
            if self.models.pop(body["model"], None) is None:
                return httpx.Response(404, json={"error": f"model '{body['model']}' not found"})
            return httpx.Response(200)
        if path == "/api/generate":
            if body["model"] not in self.models:
                return httpx.Response(404, json={"error": f"model '{body['model']}' not found"})
            if body.get("keep_alive") == 0:
                self._unloading[body["model"]] = self.unload_lag
            return httpx.Response(200, json={"model": body["model"], "done": True})
        if path == "/api/create":
            self.created.append(body)
            if self.create_error:
                return httpx.Response(200, json={"error": self.create_error})
            missing = [d for d in body.get("files", {}).values() if d not in self.blobs]
            if missing:
                return httpx.Response(400, json={"error": f"missing blob {missing[0]}"})
            self.models[body["model"]] = {
                "size": sum(len(self.blobs[d]) for d in body["files"].values()),
                "modified_at": "2026-12-27T12:00:00Z",
                "details": {"family": "mistral3", "parameter_size": "24B", "quantization_level": "Q4_K_M"},
                "model_info": {},
            }
            return httpx.Response(200, json={"status": "success"})
        if path == "/api/pull":
            lines = self.pull_lines
            if body["model"].startswith("missing"):
                # As Ollama 0.32.1 does: 200, then the error in the stream.
                lines = [{"status": "pulling manifest"}, {"error": "pull model manifest: file does not exist"}]
            self.pull_stream = ClosingStream(lines)
            return httpx.Response(200, stream=self.pull_stream)
        return httpx.Response(404)
