import asyncio
import json
from urllib.parse import parse_qs, urlparse

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.hosted import match_native, openai_messages, reasoning_room, secret_key
from alembra_gateway.openrouter_connect import CONNECT_SECONDS, OpenRouterConnect, challenge
from alembra_gateway.secrets import MemoryStore
from alembra_gateway.settings import Settings

from .fake_ollama import FakeOllama
from .fake_system import FakeSystem

KEYS = {
    "openrouter": "sk-or-good",
    "anthropic": "sk-ant-good",
    "openai": "sk-openai-good",
    "google": "AI-good",
    "mistral": "mistral-good",
}

NATIVE = {
    "api.anthropic.com": ["claude-opus-5-6", "claude-sonnet-4-20250514", "claude-sonnet-4-20250101"],
    "api.openai.com": ["gpt-6.3-astra", "gpt-6"],
    "generativelanguage.googleapis.com": ["models/gemini-helium"],
    "api.mistral.ai": ["mistral-large-latest"],
}


def _key(request: httpx.Request) -> str:
    return request.headers.get("x-api-key") or request.headers.get("Authorization", "").removeprefix("Bearer ")


class Providers:
    """Every provider's API, with [KEYS] accepted."""

    def __init__(self) -> None:
        self.requests: list[httpx.Request] = []
        self.up = True
        self.chat_status = 200
        #: OpenRouter's public catalog; empty when it cannot be read.
        self.catalog: list[dict] = []
        #: Why an answer ends.
        self.finish = "stop"
        #: OpenRouter's stream ends with an error part way.
        self.breaks = False
        #: OAuth codes OpenRouter has issued, with the challenge each was issued for.
        self.codes: dict[str, str] = {}
        #: The key OpenRouter makes when a code is exchanged.
        self.made_key = KEYS["openrouter"]

    def handle(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(request)
        if not self.up:
            raise httpx.ConnectError("offline", request=request)
        if request.url.host == "openrouter.ai" and request.url.path == "/api/v1/auth/keys":
            body = json.loads(request.content)
            issued = self.codes.pop(body.get("code"), None)
            if body.get("code_challenge_method") != "S256":
                return httpx.Response(400, json={"error": {"message": "Invalid code_challenge_method"}})
            if issued is None or challenge(body.get("code_verifier", "")) != issued:
                return httpx.Response(403, json={"error": {"message": "Invalid code or code_verifier"}})
            return httpx.Response(200, json={"key": self.made_key, "user_id": "u1"})
        if request.url.host == "openrouter.ai" and request.url.path == "/api/v1/models":
            # Public: no key is asked for, and none is sent.
            assert not _key(request)
            return httpx.Response(200 if self.catalog else 503, json={"data": self.catalog})
        if _key(request) not in KEYS.values():
            return httpx.Response(401, json={"error": {"message": "invalid key"}})
        host, path = request.url.host, request.url.path
        if host == "openrouter.ai" and path == "/api/v1/key":
            return httpx.Response(200, json={"data": {"label": "alembra"}})
        if path.endswith("/models"):
            return httpx.Response(200, json={"data": [{"id": i} for i in NATIVE[host]]})
        if path.endswith("/chat/completions"):
            if self.chat_status != 200:
                return httpx.Response(self.chat_status, json={"error": {"message": "no"}})
            body = json.loads(request.content)
            chunks = [
                {"choices": [{"delta": {"reasoning": "hm"}}]},
                {"choices": [{"delta": {"content": f"Hello from {host} as {body['model']}"}}]},
                {"choices": [{"delta": {}, "finish_reason": self.finish}]},
                {"choices": [], "usage": {"prompt_tokens": 7, "completion_tokens": 5}},
            ]
            if host == "openrouter.ai":
                # As OpenRouter documents it: the usage chunk repeats the
                # finish_reason instead of having no choices.
                chunks[-1]["choices"] = [{"delta": {"content": ""}, "finish_reason": self.finish}]
                chunks[-1]["usage"]["cost"] = 0.00012
                if self.breaks:
                    error = {"code": 502, "message": "Provider disconnected unexpectedly"}
                    chunks[2:] = [{"error": error, "choices": [{"delta": {"content": ""}, "finish_reason": "error"}]}]
            keep_alive = ": OPENROUTER PROCESSING\n\n" if host == "openrouter.ai" else ""
            text = keep_alive + "".join(f"data: {json.dumps(c)}\n\n" for c in chunks) + "data: [DONE]\n\n"
            return httpx.Response(200, text=text, headers={"Content-Type": "text/event-stream"})
        return httpx.Response(404)


@pytest.fixture
def providers():
    return Providers()


@pytest.fixture
def store():
    return MemoryStore()


@pytest.fixture
def gateway(providers, store, tmp_path):
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=FakeOllama().client(),
        system=FakeSystem(),
        internet=httpx.MockTransport(providers.handle),
        secrets=store,
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        yield client


def put_key(client: TestClient, provider: str, key: str) -> dict:
    return client.put(f"/api/v1/device/providers/{provider}/key", json={"key": key}).json()


def status(client: TestClient, provider: str) -> str | None:
    return next(p for p in client.get("/api/v1/device/providers").json()["providers"] if p["id"] == provider)["status"]


def route(client: TestClient, model: str) -> dict:
    return client.get("/api/v1/device/hosted/route", params={"model": model}).json()


def events(client: TestClient, model: str, **body) -> list[tuple[str, dict]]:
    r = client.post(
        "/api/v1/device/hosted/chat",
        json={"model": model, "messages": [{"role": "user", "content": "hi"}], **body},
    )
    out = []
    for block in r.text.strip().split("\n\n"):
        lines = dict(line.split(": ", 1) for line in block.split("\n"))
        out.append((lines["event"], json.loads(lines["data"])))
    return out


def test_keys_are_checked_kept_and_never_sent_back(gateway, store, providers):
    assert [p["id"] for p in gateway.get("/api/v1/device/providers").json()["providers"]] == [
        "openrouter", "anthropic", "openai", "google", "mistral",
    ]  # fmt: skip
    r = gateway.put("/api/v1/device/providers/anthropic/key", json={"key": KEYS["anthropic"]})
    assert r.json() == {"accepted": True}
    assert store.get(secret_key("anthropic")) == KEYS["anthropic"]
    assert providers.requests[-1].headers["x-api-key"] == KEYS["anthropic"]
    assert status(gateway, "anthropic") == "set"
    assert KEYS["anthropic"] not in gateway.get("/api/v1/device/providers").text

    # A rejected key does not replace one that works.
    assert put_key(gateway, "anthropic", "sk-ant-bad") == {"accepted": False}
    assert store.get(secret_key("anthropic")) == KEYS["anthropic"]
    assert status(gateway, "anthropic") == "set"
    # Without one, it is recorded as rejected.
    assert put_key(gateway, "openai", "bad") == {"accepted": False}
    assert status(gateway, "openai") == "rejected"
    # Empty removes it.
    assert put_key(gateway, "anthropic", "") == {"accepted": False}
    assert store.get(secret_key("anthropic")) is None
    assert status(gateway, "anthropic") is None


def test_an_unanswered_check_changes_nothing(gateway, store, providers):
    providers.up = False
    r = gateway.put("/api/v1/device/providers/openrouter/key", json={"key": KEYS["openrouter"]})
    assert r.status_code == 502
    assert store.get(secret_key("openrouter")) is None
    assert gateway.put("/api/v1/device/providers/nobody/key", json={"key": "x"}).status_code == 404


def test_offline_lock_refuses_new_keys_and_routes(gateway):
    gateway.put("/api/v1/device/offline-lock", json={"on": True})
    assert gateway.put("/api/v1/device/providers/openrouter/key", json={"key": KEYS["openrouter"]}).status_code == 403
    assert gateway.get("/api/v1/device/hosted/route", params={"model": "a/b"}).status_code == 403
    assert events(gateway, "anthropic/claude-opus-5.6")[-1][1]["message"].startswith("Offline Lock is on")


def test_a_frontier_model_goes_direct_with_its_provider_key_and_the_rest_through_openrouter(gateway):
    assert route(gateway, "anthropic/claude-opus-5.6")["route"] == "none"
    assert "Add your Anthropic key" in route(gateway, "anthropic/claude-opus-5.6")["reason"]
    assert route(gateway, "qwen/qwen4-coder")["reason"] == "Connect OpenRouter to reach this model."

    put_key(gateway, "openrouter", KEYS["openrouter"])
    assert route(gateway, "anthropic/claude-opus-5.6") == {
        "route": "openrouter", "provider": "anthropic", "model": "anthropic/claude-opus-5.6",
    }  # fmt: skip
    put_key(gateway, "anthropic", KEYS["anthropic"])
    assert route(gateway, "anthropic/claude-opus-5.6") == {
        "route": "direct", "provider": "anthropic", "model": "claude-opus-5-6",
    }  # fmt: skip
    # A model the account does not list still reaches OpenRouter, saying why.
    r = route(gateway, "anthropic/claude-mythos-5.2")
    assert (r["route"], r["note"]) == ("openrouter", "your Anthropic key does not list this model")
    assert route(gateway, "qwen/qwen4-coder")["route"] == "openrouter"
    assert route(gateway, "meta/muse-ember-1.1")["route"] == "openrouter"


def test_chat_streams_through_the_route_it_takes(gateway, providers):
    put_key(gateway, "openrouter", KEYS["openrouter"])
    put_key(gateway, "google", KEYS["google"])
    direct = events(gateway, "google/gemini-helium", systemPrompt="Be brief.", temperature=0.2, maxTokens=99999)
    assert direct[0] == ("route", {"route": "direct", "provider": "google", "model": "gemini-helium"})
    assert ("thinking", {"text": "hm"}) in direct
    assert ("token", {"text": "Hello from generativelanguage.googleapis.com as gemini-helium"}) in direct
    usage = dict(direct)["usage"]
    assert (usage["promptTokens"], usage["tokens"], usage["doneReason"], usage["cost"]) == (7, 5, "stop", None)
    sent = json.loads(providers.requests[-1].content)
    assert providers.requests[-1].url.path == "/v1beta/openai/chat/completions"
    assert providers.requests[-1].headers["Authorization"] == f"Bearer {KEYS['google']}"
    assert sent["messages"][0] == {"role": "system", "content": "Be brief."}
    assert (sent["temperature"], sent["max_tokens"], sent["stream"]) == (0.2, 8192, True)

    through = events(gateway, "deepseek/deepseek-v4.1-flash-1214")
    assert through[0][1]["route"] == "openrouter"
    assert providers.requests[-1].url.host == "openrouter.ai"
    assert providers.requests[-1].headers["Authorization"] == f"Bearer {KEYS['openrouter']}"
    assert json.loads(providers.requests[-1].content)["model"] == "deepseek/deepseek-v4.1-flash-1214"


def test_chat_failures_are_error_events(gateway, providers):
    assert events(gateway, "qwen/qwen4-coder")[-1] == (
        "error", {"failure": "other", "message": "Connect OpenRouter to reach this model."},
    )  # fmt: skip
    put_key(gateway, "openrouter", KEYS["openrouter"])
    providers.chat_status = 402
    assert "no credit left" in events(gateway, "qwen/qwen4-coder")[-1][1]["message"]
    providers.chat_status = 429
    assert "limiting requests" in events(gateway, "qwen/qwen4-coder")[-1][1]["message"]


def test_match_native():
    natives = NATIVE["api.anthropic.com"]
    assert match_native("anthropic/claude-opus-5.6", natives) == "claude-opus-5-6"
    assert match_native("anthropic/claude-sonnet-4", natives) == "claude-sonnet-4-20250514"
    assert match_native("openai/gpt-6", NATIVE["api.openai.com"]) == "gpt-6"
    assert match_native("openai/gpt-6.3-astra", NATIVE["api.openai.com"]) == "gpt-6.3-astra"
    assert match_native("google/gemini-helium", NATIVE["generativelanguage.googleapis.com"]) == "gemini-helium"
    assert match_native("anthropic/claude-opus-5.6:batch", natives) is None
    assert match_native("anthropic/claude-opus-5", natives) is None


def test_images_become_openai_parts():
    sent = openai_messages([{"role": "user", "content": "look", "images": ["AAA"]}], None)
    assert sent == [
        {
            "role": "user",
            "content": [
                {"type": "text", "text": "look"},
                {"type": "image_url", "image_url": {"url": "data:image/png;base64,AAA"}},
            ],
        }
    ]


def test_openrouter_stream_as_documented(gateway, providers):
    put_key(gateway, "openrouter", KEYS["openrouter"])
    answer = events(gateway, "qwen/qwen4-coder")
    assert [name for name, _ in answer] == ["route", "thinking", "token", "usage"]
    assert (answer[-1][1]["tokens"], answer[-1][1]["doneReason"], answer[-1][1]["cost"]) == (5, "stop", 0.00012)
    providers.breaks = True
    answer = events(gateway, "qwen/qwen4-coder")
    assert [name for name, _ in answer] == ["route", "thinking", "token", "error"]
    assert answer[-1][1]["message"] == "OpenRouter: Provider disconnected unexpectedly"
    providers.chat_status = 403
    assert events(gateway, "qwen/qwen4-coder")[-1][1]["message"] == "OpenRouter refused the request: no."


def test_reasoning_does_not_use_up_the_answers_limit(gateway, providers):
    def sent(model: str, **body) -> int:
        events(gateway, model, **body)
        return json.loads(providers.requests[-1].content)["max_tokens"]

    put_key(gateway, "openrouter", KEYS["openrouter"])
    # The catalog cannot be read: the answer is asked for all the same.
    assert sent("deepseek/flash", maxTokens=6144) == 6144
    thinks = {"default_enabled": True, "mandatory": False}
    providers.catalog = [
        {"id": "deepseek/flash", "context_length": 1048576, "reasoning": thinks},
        {"id": "plain/model", "context_length": 1048576},
    ]
    assert sent("deepseek/flash", maxTokens=6144) == 6144 + 16384
    assert sent("deepseek/flash") == 8192 + 16384
    assert sent("plain/model", maxTokens=6144) == 6144
    # Read once, then kept.
    assert sum(r.url.path == "/api/v1/models" for r in providers.requests) == 2
    providers.finish = "length"
    message = events(gateway, "deepseek/flash", maxTokens=6144)[-1][1]["message"]
    assert message == "The answer reached its limit of 22528 tokens, its reasoning included, before it finished."


def test_reasoning_room_keeps_to_what_the_model_can_do():
    thinks = {"reasoning": {"mandatory": True}}
    hi = [{"content": "x" * 3000}]
    assert reasoning_room({}, 6144, hi) == 0
    assert reasoning_room({"reasoning": {"default_enabled": False}}, 6144, hi) == 0
    assert reasoning_room(thinks, 6144, hi) == 16384
    assert reasoning_room({**thinks, "top_provider": {"max_completion_tokens": 8192}}, 6144, hi) == 2048
    assert reasoning_room({**thinks, "top_provider": {"max_completion_tokens": 4096}}, 6144, hi) == 0
    assert reasoning_room({**thinks, "context_length": 16384}, 6144, hi) == 16384 - 1000 - 6144


# Connect OpenRouter with OAuth PKCE -------------------------------------------------


def start_connect(client: TestClient) -> tuple[str, dict[str, str]]:
    r = client.post("/api/v1/device/providers/openrouter/connect")
    assert r.status_code == 200
    body = r.json()
    url = urlparse(body["url"])
    assert (url.scheme, url.netloc, url.path) == ("https", "openrouter.ai", "/auth")
    query = {k: v[0] for k, v in parse_qs(url.query).items()}
    assert query["state"] == body["state"]
    return body["state"], query


def approve(client: TestClient, providers: Providers, query: dict[str, str], code: str = "code-1"):
    """The user approves at OpenRouter, which sends the browser back."""
    providers.codes[code] = query["code_challenge"]
    callback = urlparse(query["callback_url"])
    return client.get(callback.path, params={"code": code, "state": query["state"]})


def progress(client: TestClient, state: str) -> dict:
    return client.get("/api/v1/device/providers/openrouter/connect", params={"state": state}).json()


def test_connecting_openrouter_keeps_its_key_without_sending_it_back(gateway, store, providers):
    state, query = start_connect(gateway)
    assert query["callback_url"] == "http://localhost:4001/api/v1/device/providers/openrouter/callback"
    assert query["code_challenge_method"] == "S256"
    assert query["key_label"] == "Alembra"
    assert progress(gateway, state) == {"status": "waiting", "message": None}

    page = approve(gateway, providers, query)
    assert page.status_code == 200
    assert "text/html" in page.headers["content-type"]
    assert "OpenRouter is connected" in page.text
    assert KEYS["openrouter"] not in page.text
    exchange = next(r for r in providers.requests if r.url.path == "/api/v1/auth/keys")
    assert json.loads(exchange.content)["code_challenge_method"] == "S256"
    assert store.get(secret_key("openrouter")) == KEYS["openrouter"]
    assert status(gateway, "openrouter") == "set"
    assert progress(gateway, state) == {"status": "connected", "message": None}
    assert KEYS["openrouter"] not in gateway.get("/api/v1/device/providers").text
    # The code is used once; coming back again changes nothing.
    assert "already connected" in approve(gateway, providers, query, code="code-2").text


def test_a_callback_the_gateway_did_not_start_is_refused(gateway, store, providers):
    providers.codes["code-1"] = "anything"
    r = gateway.get("/api/v1/device/providers/openrouter/callback", params={"code": "code-1", "state": "forged"})
    assert r.status_code == 400
    assert "not started by Alembra" in r.text
    assert store.get(secret_key("openrouter")) is None
    assert not any(r.url.path == "/api/v1/auth/keys" for r in providers.requests)
    assert progress(gateway, "forged")["status"] == "unknown"


def test_connecting_fails_plainly(gateway, store, providers):
    # Not approved: OpenRouter comes back without a code.
    state, query = start_connect(gateway)
    r = gateway.get(urlparse(query["callback_url"]).path, params={"state": state})
    assert r.status_code == 400
    assert progress(gateway, state) == {
        "status": "failed",
        "message": "OpenRouter was not approved, so no key was made.",
    }

    # A code issued for another challenge is refused by OpenRouter.
    state, query = start_connect(gateway)
    providers.codes["stolen"] = challenge("someone else's verifier")
    r = gateway.get(urlparse(query["callback_url"]).path, params={"code": "stolen", "state": state})
    assert "refused this approval" in r.text
    assert progress(gateway, state)["status"] == "failed"

    # OpenRouter does not answer.
    state, query = start_connect(gateway)
    providers.up = False
    assert "did not answer" in approve(gateway, providers, query).text
    providers.up = True

    # The key it makes is refused when checked.
    state, query = start_connect(gateway)
    providers.made_key = "sk-or-revoked"
    assert "refused it" in approve(gateway, providers, query).text
    assert store.get(secret_key("openrouter")) is None


def test_connecting_is_refused_under_offline_lock(gateway, providers):
    state, query = start_connect(gateway)
    gateway.put("/api/v1/device/offline-lock", json={"on": True})
    assert gateway.post("/api/v1/device/providers/openrouter/connect").status_code == 403
    before = len(providers.requests)
    r = approve(gateway, providers, query)
    assert r.status_code == 400 and "Offline Lock" in r.text
    assert len(providers.requests) == before


def test_an_unapproved_connection_expires():
    now = [1000.0]

    class Keys:
        async def set(self, provider, key):  # pragma: no cover - never reached
            raise AssertionError

    connect = OpenRouterConnect(Keys(), httpx.AsyncClient(), clock=lambda: now[0])  # type: ignore[arg-type]
    state = connect.start("http://localhost:4001/cb")["state"]
    now[0] += CONNECT_SECONDS + 1
    assert connect.progress(state)["status"] == "expired"
    ok, message = asyncio.run(connect.finish(state, "late"))
    assert not ok and "not approved in time" in message
    now[0] += 2 * CONNECT_SECONDS
    assert connect.progress(state)["status"] == "unknown"
