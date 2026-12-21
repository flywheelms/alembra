import asyncio
import os
import stat

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway import secrets as secrets_module
from alembra_gateway.app import create_app
from alembra_gateway.hf_token import KEY, RECHECK_SECONDS, HfToken
from alembra_gateway.secrets import FileStore, MemoryStore, default_store
from alembra_gateway.settings import Settings

from .fake_ollama import FakeOllama
from .fake_system import FakeSystem

GOOD = "hf_" + "a" * 34
BAD = "hf_" + "b" * 34


class Hub:
    def __init__(self) -> None:
        self.valid = {GOOD}
        self.requests: list[httpx.Request] = []
        self.up = True

    def handle(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(request)
        if not self.up:
            raise httpx.ConnectError("offline", request=request)
        auth = request.headers.get("Authorization", "")
        if request.url.path == "/api/whoami-v2":
            if auth.removeprefix("Bearer ") in self.valid:
                return httpx.Response(200, json={"name": "ada", "type": "user"})
            return httpx.Response(401, json={"error": "Invalid credentials in Authorization header"})
        if request.url.path.endswith("/tree/main"):
            # A gated repository: listed only with a token.
            if auth.removeprefix("Bearer ") in self.valid:
                return httpx.Response(200, json=[{"type": "file", "path": "m-Q4_K_M.gguf", "size": 5}])
            return httpx.Response(401, json={"error": "Access to this repository is restricted"})
        return httpx.Response(200, json=[])


@pytest.fixture
def hub():
    return Hub()


@pytest.fixture
def store():
    return MemoryStore()


@pytest.fixture
def gateway(hub, store, tmp_path):
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=FakeOllama().client(),
        system=FakeSystem(),
        internet=httpx.MockTransport(hub.handle),
        secrets=store,
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        yield client


def token_check(client: TestClient) -> dict:
    return client.post("/api/v1/device/doctor/hfToken").json()


def test_an_accepted_token_is_kept_and_never_sent_back(gateway, store, hub):
    r = gateway.put("/api/v1/device/hf-token", json={"token": GOOD})
    assert r.json() == {"accepted": True}
    assert GOOD not in r.text
    assert store.get(KEY) == GOOD
    assert hub.requests[-1].headers["Authorization"] == f"Bearer {GOOD}"
    c = token_check(gateway)
    assert (c["status"], c["measured"]) == ("pass", "Set · validated just now")
    assert GOOD not in str(c)


def test_no_route_returns_the_token(gateway):
    gateway.put("/api/v1/device/hf-token", json={"token": GOOD})
    paths = gateway.get("/openapi.json").json()["paths"]
    assert set(paths["/api/v1/device/hf-token"]) == {"put"}
    for path, methods in paths.items():
        if "get" in methods and "{" not in path:
            assert GOOD not in gateway.get(path).text, path


def test_a_rejected_token_is_not_kept(gateway, store):
    assert gateway.put("/api/v1/device/hf-token", json={"token": BAD}).json() == {"accepted": False}
    assert store.get(KEY) is None
    c = token_check(gateway)
    assert (c["status"], c["measured"]) == ("fail", "Rejected by Hugging Face")


def test_a_rejected_token_does_not_replace_one_that_works(gateway, store):
    gateway.put("/api/v1/device/hf-token", json={"token": GOOD})
    assert gateway.put("/api/v1/device/hf-token", json={"token": BAD}).json() == {"accepted": False}
    assert store.get(KEY) == GOOD
    assert token_check(gateway)["status"] == "pass"


def test_an_empty_token_removes_it(gateway, store):
    gateway.put("/api/v1/device/hf-token", json={"token": GOOD})
    assert gateway.put("/api/v1/device/hf-token", json={"token": "  "}).json() == {"accepted": False}
    assert store.get(KEY) is None
    assert token_check(gateway)["status"] == "skipped"


def test_not_checked_under_offline_lock_but_can_be_removed(gateway, store, hub):
    gateway.put("/api/v1/device/hf-token", json={"token": GOOD})
    sent = len(hub.requests)
    gateway.put("/api/v1/device/offline-lock", json={"on": True})
    assert gateway.put("/api/v1/device/hf-token", json={"token": BAD}).status_code == 403
    # The Doctor shows the last status without asking Hugging Face.
    assert token_check(gateway)["status"] == "pass"
    assert gateway.put("/api/v1/device/hf-token", json={"token": ""}).status_code == 200
    assert store.get(KEY) is None
    assert len(hub.requests) == sent


def test_hugging_face_down_changes_nothing(gateway, store, hub):
    hub.up = False
    r = gateway.put("/api/v1/device/hf-token", json={"token": GOOD})
    assert r.status_code == 502
    assert "not checked" in r.json()["detail"]
    assert store.get(KEY) is None


def test_the_token_lists_gated_repositories(gateway):
    assert gateway.get("/api/v1/hf/models/google/gated-GGUF/files").status_code == 404
    gateway.put("/api/v1/device/hf-token", json={"token": GOOD})
    files = gateway.get("/api/v1/hf/models/google/gated-GGUF/files").json()
    assert files[0]["quantization"] == "Q4_K_M"


def test_a_revoked_token_shows_as_rejected_after_the_recheck_interval(hub, store, tmp_path):
    now = [1000.0]
    http = httpx.AsyncClient(transport=httpx.MockTransport(hub.handle))
    token = HfToken(lambda: store, tmp_path / "status.json", http, clock=lambda: now[0])
    assert asyncio.run(token.set(GOOD)) is True
    hub.valid.clear()
    sent = len(hub.requests)
    now[0] += RECHECK_SECONDS - 1
    assert asyncio.run(token.recheck()) == ("set", 1000.0)
    assert len(hub.requests) == sent
    now[0] += 2
    assert asyncio.run(token.recheck())[0] == "rejected"
    # Kept, so the user can see what is wrong and set a new one.
    assert store.get(KEY) == GOOD


def test_the_file_store_is_readable_only_by_this_user(tmp_path):
    folder = tmp_path / "secrets"
    store = FileStore(folder)
    store.set(KEY, GOOD)
    assert store.get(KEY) == GOOD
    if os.name == "posix":
        assert stat.S_IMODE(os.stat(folder / KEY).st_mode) == 0o600
        assert stat.S_IMODE(os.stat(folder).st_mode) == 0o700
    store.delete(KEY)
    assert store.get(KEY) is None
    store.delete(KEY)


def test_without_a_working_keyring_the_file_store_is_used(tmp_path, monkeypatch):
    import keyring

    class Broken:
        priority = 5

        def get_password(self, service, key):
            raise RuntimeError("no D-Bus session")

    monkeypatch.setattr(keyring, "get_keyring", lambda: Broken())
    monkeypatch.setattr(keyring, "get_password", Broken().get_password)
    assert isinstance(default_store(tmp_path), FileStore)
    assert secrets_module.SERVICE == "alembra-local-model-gateway"
