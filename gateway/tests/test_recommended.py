import asyncio
import json

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.hf_token import KEY
from alembra_gateway.offline import OfflineLocked, OfflineLockTransport
from alembra_gateway.recommended import CACHE_SECONDS, MAX_MODELS, RETRY_SECONDS, URL, RecommendedList, bundled, valid
from alembra_gateway.secrets import MemoryStore
from alembra_gateway.settings import Settings

from .fake_ollama import FakeOllama
from .fake_system import FakeSystem
from .test_hf import Hub

NEWER = {
    "version": bundled()["version"] + 1,
    "updated": "2027-01-15",
    "models": [{"repoId": "unsloth/new-model-GGUF", "specialty": "Coding", "note": "fields not known are ignored"}],
}


class Site:
    """alembra.org: serves [body] at the list's address, or is down."""

    def __init__(self, body: object = NEWER, status: int = 200) -> None:
        self.body = body
        self.status = status
        self.up = True
        self.requests = 0

    def handle(self, request: httpx.Request) -> httpx.Response:
        self.requests += 1
        if not self.up:
            raise httpx.ConnectError("offline", request=request)
        assert str(request.url) == URL
        return httpx.Response(self.status, json=self.body)


def make(site: Site, tmp_path, now: list[float], offline: list[bool] | None = None) -> RecommendedList:
    transport = httpx.MockTransport(site.handle)
    if offline is not None:
        transport = OfflineLockTransport(transport, lambda: offline[0])
    return RecommendedList(httpx.AsyncClient(transport=transport), tmp_path / "recommended.json", clock=lambda: now[0])


def current(rec: RecommendedList) -> dict:
    return asyncio.run(rec.current())


def test_a_newer_list_on_the_site_is_used_and_saved(tmp_path):
    site = Site()
    rec = make(site, tmp_path, [1000.0])
    data = current(rec)
    assert data == {
        "version": NEWER["version"],
        "models": [{"repoId": "unsloth/new-model-GGUF", "specialty": "Coding"}],
    }
    saved = json.loads((tmp_path / "recommended.json").read_text())
    assert saved == {"fetchedAt": 1000.0, "list": data}


def test_an_older_list_on_the_site_loses_to_the_bundled_one(tmp_path):
    site = Site({**NEWER, "version": bundled()["version"] - 1})
    assert current(make(site, tmp_path, [0.0]))["version"] == bundled()["version"]


def test_the_site_is_asked_again_only_when_the_copy_is_old(tmp_path):
    site = Site()
    now = [0.0]
    rec = make(site, tmp_path, now)
    current(rec)
    now[0] += CACHE_SECONDS - 1
    current(rec)
    assert site.requests == 1
    now[0] += 2
    current(rec)
    assert site.requests == 2


def test_the_saved_copy_survives_a_restart_without_the_internet(tmp_path):
    current(make(Site(), tmp_path, [0.0]))
    down = Site()
    down.up = False
    data = current(make(down, tmp_path, [CACHE_SECONDS * 10]))
    assert data["models"][0]["repoId"] == "unsloth/new-model-GGUF"


def test_an_unreachable_site_falls_back_and_backs_off(tmp_path):
    site = Site()
    site.up = False
    now = [0.0]
    rec = make(site, tmp_path, now)
    assert current(rec) == valid(bundled())
    current(rec)
    assert site.requests == 1
    now[0] += RETRY_SECONDS
    site.up = True
    assert current(rec)["version"] == NEWER["version"]


@pytest.mark.parametrize(
    "body,status",
    [
        ({"version": 99, "models": []}, 200),
        ({"version": "99", "models": NEWER["models"]}, 200),
        ({"version": 99, "models": [{"repoId": "not a repo", "specialty": "Coding"}]}, 200),
        ([1, 2, 3], 200),
        (NEWER, 404),
    ],
)
def test_a_broken_list_on_the_site_is_ignored(tmp_path, body, status):
    assert current(make(Site(body, status), tmp_path, [0.0])) == valid(bundled())


def test_a_broken_saved_copy_is_ignored(tmp_path):
    (tmp_path / "recommended.json").write_text("{not json")
    down = Site()
    down.up = False
    assert current(make(down, tmp_path, [0.0])) == valid(bundled())


def test_a_long_list_is_cut_short():
    models = [{"repoId": f"o/m{i}-GGUF", "specialty": "Chat"} for i in range(MAX_MODELS + 5)]
    assert len(valid({"version": 1, "models": models})["models"]) == MAX_MODELS


def test_offline_lock_contacts_nothing(tmp_path):
    site = Site()
    rec = make(site, tmp_path, [0.0], offline=[True])
    with pytest.raises(OfflineLocked):
        current(rec)
    assert site.requests == 0


def test_the_bundled_list_is_valid_as_published():
    data = bundled()
    assert valid(data) == {"version": data["version"], "models": data["models"]}


# Route ------------------------------------------------------------------------


def test_the_recommended_route_uses_the_list_from_the_site(tmp_path):
    hub = Hub()
    secrets = MemoryStore()
    secrets.values[KEY] = "hf_secret"
    to_site: list[httpx.Request] = []

    def internet(request: httpx.Request) -> httpx.Response:
        if request.url.host == "alembra.org":
            to_site.append(request)
            return httpx.Response(200, json=NEWER)
        return hub.handle(request)

    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=FakeOllama().client(),
        system=FakeSystem(),
        secrets=secrets,
        internet=httpx.MockTransport(internet),
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        models = client.get("/api/v1/hf/recommended").json()
    assert [(m["repoId"], m["specialty"]) for m in models] == [("unsloth/new-model-GGUF", "Coding")]
    # The Hugging Face token is never sent to alembra.org.
    assert len(to_site) == 1
    assert "authorization" not in to_site[0].headers
    # Hugging Face itself does get it.
    assert hub.requests[0].headers["authorization"] == "Bearer hf_secret"


# Packaging --------------------------------------------------------------------


def _refresh_module():
    import importlib.util
    from pathlib import Path

    path = Path(__file__).resolve().parent.parent / "packaging" / "refresh_recommended.py"
    spec = importlib.util.spec_from_file_location("refresh_recommended", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@pytest.fixture
def bundled_file(tmp_path):
    target = tmp_path / "recommended.json"
    target.write_text(json.dumps(bundled()))
    return target


def test_packaging_bundles_a_newer_published_list(bundled_file):
    changed, message = _refresh_module().refresh(bundled_file, lambda: json.dumps(NEWER).encode())
    assert changed
    assert f"to {NEWER['version']}" in message
    assert json.loads(bundled_file.read_text(encoding="utf-8")) == NEWER


@pytest.mark.parametrize(
    "published",
    [
        json.dumps({**NEWER, "version": bundled()["version"]}).encode(),
        json.dumps({"version": 999, "models": []}).encode(),
        b"<html>not found</html>",
    ],
)
def test_packaging_keeps_the_bundled_list_otherwise(bundled_file, published):
    before = bundled_file.read_text()
    changed, _ = _refresh_module().refresh(bundled_file, lambda: published)
    assert not changed
    assert bundled_file.read_text() == before


def test_packaging_warns_when_the_site_is_down(bundled_file):
    def down() -> bytes:
        raise OSError("no route to host")

    changed, message = _refresh_module().refresh(bundled_file, down)
    assert not changed
    assert message.startswith("warning:") and "no route to host" in message
