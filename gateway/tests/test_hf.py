import asyncio

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.hf import CACHE_SECONDS, HfNotFound, HuggingFace, gguf_files, license_of, recommended_list
from alembra_gateway.offline import OfflineLocked, OfflineLockTransport
from alembra_gateway.secrets import MemoryStore
from alembra_gateway.settings import Settings

from .fake_ollama import FakeOllama
from .fake_system import FakeSystem


def card(repo: str, license_: str = "apache-2.0", downloads: int = 1000) -> dict:
    return {
        "id": repo,
        "downloads": downloads,
        "lastModified": "2026-01-30T06:29:38.000Z",
        "cardData": {"license": license_},
        "tags": ["gguf", f"license:{license_}"],
    }


PHI_TREE = [
    {"type": "file", "path": ".gitattributes", "size": 1942},
    {"type": "file", "path": "phi-4-Q4_K_M.gguf", "size": 8890306112, "lfs": {"size": 8890306112}},
    {"type": "file", "path": "phi-4-Q8_0.gguf", "size": 15580507712, "lfs": {"size": 15580507712}},
    {"type": "file", "path": "mmproj-phi-4-F16.gguf", "size": 800000000},
    {"type": "directory", "path": "Q6_K"},
    {"type": "file", "path": "Q6_K/phi-4-Q6_K-00001-of-00002.gguf", "size": 7000000000},
    {"type": "file", "path": "Q6_K/phi-4-Q6_K-00002-of-00002.gguf", "size": 5000000000},
    {"type": "file", "path": "phi-4-UD-Q2_K_XL.gguf", "size": 5700000000},
]


class Hub:
    def __init__(self) -> None:
        self.requests: list[httpx.Request] = []
        self.up = True

    def handle(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(request)
        if not self.up:
            raise httpx.ConnectError("offline", request=request)
        path = request.url.path
        if path == "/api/models":
            return httpx.Response(200, json=[card("unsloth/phi-4-GGUF", "mit"), card("bartowski/x-GGUF")])
        if path.endswith("/tree/main"):
            if "phi-4" in path:
                return httpx.Response(200, json=PHI_TREE)
            return httpx.Response(401, json={"error": "Repository not found"})
        if path.startswith("/api/models/"):
            repo = path.removeprefix("/api/models/")
            if repo.startswith("missing/"):
                return httpx.Response(401, json={"error": "Repository not found"})
            return httpx.Response(200, json=card(repo, "gemma" if "gemma" in repo else "apache-2.0"))
        return httpx.Response(404)


@pytest.fixture
def hub():
    return Hub()


@pytest.fixture
def gateway(hub, tmp_path):
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=FakeOllama().client(),
        system=FakeSystem(),
        secrets=MemoryStore(),
        internet=httpx.MockTransport(hub.handle),
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        yield client


# Licenses and files -----------------------------------------------------------


def test_license_from_the_card_then_the_tags():
    assert license_of({"cardData": {"license": "mit"}}) == "mit"
    assert license_of({"cardData": {"license": "other", "license_name": "qwen-research"}}) == "qwen-research"
    assert license_of({"cardData": {"license": ["llama3.1"]}}) == "llama3.1"
    assert license_of({"tags": ["gguf", "license:gemma"]}) == "gemma"
    assert license_of({"cardData": {"license": "other"}}) == "other"
    assert license_of({}) == "other"


def test_quantizations_with_sizes_and_split_files():
    files = {f["quantization"]: f for f in gguf_files(PHI_TREE)}
    assert set(files) == {"Q4_K_M", "Q8_0", "Q6_K", "UD-Q2_K_XL"}
    assert files["Q4_K_M"] == {
        "fileName": "phi-4-Q4_K_M.gguf",
        "quantization": "Q4_K_M",
        "sizeBytes": 8890306112,
        "split": False,
    }
    # A split GGUF is one entry, with all its parts' size, marked split.
    assert files["Q6_K"] == {
        "fileName": "Q6_K/phi-4-Q6_K-00001-of-00002.gguf",
        "quantization": "Q6_K",
        "sizeBytes": 12000000000,
        "split": True,
    }
    # Smallest first.
    assert [f["quantization"] for f in gguf_files(PHI_TREE)][0] == "UD-Q2_K_XL"


def test_a_quantization_held_twice_is_shown_once_preferring_a_single_file():
    tree = [
        {"type": "file", "path": "A/m-Q6_K-00001-of-00002.gguf", "size": 2},
        {"type": "file", "path": "A/m-Q6_K-00002-of-00002.gguf", "size": 2},
        {"type": "file", "path": "B/m-Q6_K-00001-of-00002.gguf", "size": 3},
        {"type": "file", "path": "B/m-Q6_K-00002-of-00002.gguf", "size": 3},
        {"type": "file", "path": "m-Q6_K.gguf", "size": 4},
    ]
    assert gguf_files(tree) == [{"fileName": "m-Q6_K.gguf", "quantization": "Q6_K", "sizeBytes": 4, "split": False}]


def test_the_recommended_list_is_a_versioned_file():
    data = recommended_list()
    assert isinstance(data["version"], int)
    assert 4 <= len(data["models"]) <= 6
    assert all(m["repoId"].endswith("GGUF") and m["specialty"] for m in data["models"])


# Routes -----------------------------------------------------------------------


def test_search_is_gguf_only_most_downloaded_first(gateway, hub):
    results = gateway.get("/api/v1/hf/search", params={"q": "phi 4", "limit": 5}).json()
    assert results[0] == {
        "repoId": "unsloth/phi-4-GGUF",
        "downloads": 1000,
        "lastModified": "2026-01-30T06:29:38.000Z",
        "license": "mit",
        "specialty": None,
    }
    params = hub.requests[-1].url.params
    assert (params["search"], params["filter"], params["sort"], params["direction"], params["limit"]) == (
        "phi 4", "gguf", "downloads", "-1", "5",
    )  # fmt: skip


def test_files_route(gateway):
    files = gateway.get("/api/v1/hf/models/unsloth/phi-4-GGUF/files").json()
    assert {f["quantization"] for f in files} == {"Q4_K_M", "Q8_0", "Q6_K", "UD-Q2_K_XL"}


def test_a_missing_or_private_repository_is_a_404(gateway):
    r = gateway.get("/api/v1/hf/models/missing/nothing-GGUF/files")
    assert r.status_code == 404
    assert "private or gated" in r.json()["detail"]


def test_recommended_comes_with_licenses_and_specialties(gateway):
    models = gateway.get("/api/v1/hf/recommended").json()
    assert [m["repoId"] for m in models] == [m["repoId"] for m in recommended_list()["models"]]
    gemma = next(m for m in models if "gemma" in m["repoId"])
    assert (gemma["license"], gemma["specialty"]) == ("gemma", "General chat and images")


def test_hugging_face_down_is_a_502(gateway, hub):
    hub.up = False
    r = gateway.get("/api/v1/hf/search", params={"q": "new"})
    assert r.status_code == 502
    assert "Installed models keep working" in r.json()["detail"]


def test_answers_are_cached_briefly(hub):
    now = [0.0]
    hf = HuggingFace(httpx.AsyncClient(transport=httpx.MockTransport(hub.handle)), clock=lambda: now[0])
    asyncio.run(hf.files("unsloth/phi-4-GGUF"))
    asyncio.run(hf.files("unsloth/phi-4-GGUF"))
    assert len(hub.requests) == 1
    now[0] += CACHE_SECONDS + 1
    asyncio.run(hf.files("unsloth/phi-4-GGUF"))
    assert len(hub.requests) == 2
    with pytest.raises(HfNotFound):
        asyncio.run(hf.files("missing/x"))


# Offline Lock -----------------------------------------------------------------


def test_offline_lock_refuses_every_hugging_face_route_and_sends_nothing(gateway, hub):
    assert gateway.get("/api/v1/hf/recommended").status_code == 200
    sent = len(hub.requests)
    gateway.put("/api/v1/device/offline-lock", json={"on": True})
    for path in ["/api/v1/hf/recommended", "/api/v1/hf/search?q=phi", "/api/v1/hf/models/unsloth/phi-4-GGUF/files"]:
        r = gateway.get(path)
        assert r.status_code == 403, path
        assert r.json()["detail"] == "Offline Lock is on, so nothing leaves this computer."
    # Cached answers are refused too, and nothing reached huggingface.co.
    assert len(hub.requests) == sent
    # Installed models keep working.
    assert gateway.get("/api/v1/device/models").status_code == 200
    gateway.put("/api/v1/device/offline-lock", json={"on": False})
    assert gateway.get("/api/v1/hf/search", params={"q": "phi"}).status_code == 200


def test_the_offline_transport_refuses_every_host():
    sent = []
    locked = [True]
    transport = OfflineLockTransport(
        httpx.MockTransport(lambda r: sent.append(r) or httpx.Response(200)), lambda: locked[0]
    )
    client = httpx.AsyncClient(transport=transport)
    for url in ["https://huggingface.co/api/models", "https://hf.co/v2/x/manifests/Q4_K_M", "https://api.github.com/"]:
        with pytest.raises(OfflineLocked):
            asyncio.run(client.get(url))
    assert sent == []
    locked[0] = False
    assert asyncio.run(client.get("https://hf.co/")).status_code == 200
