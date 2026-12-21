import asyncio
import hashlib
import json
import sys

import httpx
import pytest
from fastapi.testclient import TestClient

from alembra_gateway.app import create_app
from alembra_gateway.ollama_control import (
    LINUX_INSTALL_SCRIPT,
    OllamaControlError,
    OllamaUpdater,
    checksums,
    start_ollama,
)
from alembra_gateway.releases import CACHE_SECONDS, OfflineLocked, Releases, parse_version
from alembra_gateway.secrets import MemoryStore
from alembra_gateway.settings import Settings
from alembra_gateway.system import Run

from .fake_ollama import FakeOllama
from .fake_system import FakeProcess, FakeSystem, service

ARCHIVE = b"new ollama" * 1000
SUMS = f"{hashlib.sha256(ARCHIVE).hexdigest()}  ./ollama-linux-amd64.tar.zst\n"

#: These simulate updating Ollama on Linux, which resolves the real path of
#: the `ollama` program; on a Windows host that path gains a drive letter.
simulates_linux = pytest.mark.skipif(sys.platform == "win32", reason="simulates a Linux machine's paths")


async def no_sleep(_: float) -> None:
    return None


class GitHub:
    def __init__(self, version: str = "0.40.25", archive: bytes = ARCHIVE, sums: str = SUMS) -> None:
        self.version = version
        self.archive = archive
        self.sums = sums
        self.requests: list[str] = []

    def release(self) -> dict:
        base = "https://github.com/ollama/ollama/releases/download"
        return {
            "tag_name": f"v{self.version}",
            "html_url": f"https://github.com/ollama/ollama/releases/tag/v{self.version}",
            "assets": [
                {
                    "name": "ollama-linux-amd64.tar.zst",
                    "browser_download_url": f"{base}/a.tar.zst",
                    "size": len(self.archive),
                },
                {"name": "sha256sum.txt", "browser_download_url": f"{base}/sha256sum.txt", "size": len(self.sums)},
            ],
        }

    def handle(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(str(request.url))
        if request.url.host == "api.github.com":
            return httpx.Response(200, json=self.release())
        if request.url.path.endswith("sha256sum.txt"):
            return httpx.Response(200, text=self.sums)
        return httpx.Response(200, content=self.archive)


class Machine:
    def __init__(self, tmp_path, github: GitHub | None = None) -> None:
        self.github = github or GitHub()
        self.system = FakeSystem()
        self.system.programs.update(
            {"ollama": "/usr/local/bin/ollama", "pkexec": "/usr/bin/pkexec", "zstd": "/usr/bin/zstd"}
        )
        self.system.paths.add("/usr/local/bin")
        self.system.commands[("/usr/local/bin/ollama", "--version")] = Run(0, "ollama version is 0.32.1\n")
        self.ollama = FakeOllama()
        self.offline = False
        self.busy = False
        http = httpx.AsyncClient(transport=httpx.MockTransport(self.github.handle))
        self.releases = Releases(http, tmp_path / "latest.json", offline=lambda: self.offline)
        self.updater = OllamaUpdater(
            self.system, self.ollama.client(), self.releases, http,
            offline=lambda: self.offline, busy=lambda: self.busy, sleep=no_sleep,
        )  # fmt: skip

    def update(self) -> list[dict]:
        async def run() -> list[dict]:
            return [p async for p in self.updater.update()]

        return asyncio.run(run())


@pytest.fixture
def machine(tmp_path, monkeypatch):
    m = Machine(tmp_path)
    # Ollama answers with the new version once the script has run.
    original = m.system.run_lines

    async def run_lines(args):
        async for line in original(args):
            yield line
        if m.system.script_lines and m.system.script_lines[-1] == 0:
            m.ollama.version = m.github.version

    m.system.run_lines = run_lines  # type: ignore[method-assign]
    return m


# Releases ---------------------------------------------------------------------


def test_versions_parse_from_tags_and_the_cli():
    assert parse_version("v0.40.25") == (0, 40, 25)
    assert parse_version("Warning: could not connect\nWarning: client version is 0.32.1") == (0, 32, 1)
    assert parse_version("nothing") is None


def test_the_latest_release_is_cached_for_a_day(tmp_path):
    github = GitHub()
    now = [1000.0]
    http = httpx.AsyncClient(transport=httpx.MockTransport(github.handle))
    releases = Releases(http, tmp_path / "latest.json", offline=lambda: False, clock=lambda: now[0])
    assert asyncio.run(releases.latest()).version == "0.40.25"
    now[0] += CACHE_SECONDS - 1
    asyncio.run(releases.latest())
    assert len(github.requests) == 1
    # Kept on disk, so a restart does not ask again.
    again = Releases(http, tmp_path / "latest.json", offline=lambda: False, clock=lambda: now[0])
    asyncio.run(again.latest())
    assert len(github.requests) == 1
    now[0] += 2
    github.version = "0.41.0"
    assert asyncio.run(releases.latest()).version == "0.41.0"
    assert len(github.requests) == 2


def test_never_looked_up_under_offline_lock(tmp_path):
    github = GitHub()
    http = httpx.AsyncClient(transport=httpx.MockTransport(github.handle))
    with pytest.raises(OfflineLocked):
        asyncio.run(Releases(http, None, offline=lambda: True).latest())
    assert github.requests == []


def test_checksums_file():
    assert checksums("abc  ./a.tar.zst\nDEF *b.zip\n") == {"a.tar.zst": "abc", "b.zip": "def"}


# Starting Ollama --------------------------------------------------------------


def test_start_runs_ollama_serve_as_this_user(machine):
    machine.ollama.down = True
    started = []

    def spawn(args, log=None):
        started.append(args)
        machine.ollama.down = False

    machine.system.spawn = spawn  # type: ignore[method-assign]
    asyncio.run(start_ollama(machine.system, machine.ollama.client(), sleep=no_sleep))
    assert started == [["/usr/local/bin/ollama", "serve"]]


def test_start_does_nothing_when_ollama_answers(machine):
    asyncio.run(start_ollama(machine.system, machine.ollama.client(), sleep=no_sleep))
    assert machine.system.spawned == []


def test_a_system_service_gets_a_command_instead(machine):
    machine.ollama.down = True
    service(machine.system)
    with pytest.raises(OllamaControlError, match="sudo systemctl start ollama"):
        asyncio.run(start_ollama(machine.system, machine.ollama.client(), sleep=no_sleep))
    assert machine.system.spawned == []


def test_start_reports_when_ollama_does_not_come_up(machine):
    machine.ollama.down = True
    with pytest.raises(OllamaControlError, match="did not start"):
        asyncio.run(start_ollama(machine.system, machine.ollama.client(), sleep=no_sleep))


# Updating ---------------------------------------------------------------------


@simulates_linux
def test_linux_service_update(machine):
    service(machine.system)
    machine.system.script_lines = ["@phase stopping", "@phase installing", "@phase starting", "@done", 0]
    progress = machine.update()
    phases = [p["phase"] for p in progress]
    # Ollama keeps running while the release downloads.
    assert phases[0] == "downloading"
    assert phases[-4:] == ["stopping", "installing", "starting", "done"]
    assert progress[len([p for p in phases if p == "downloading"]) - 1]["completedBytes"] == len(ARCHIVE)
    pkexec = next(a for a in machine.system.ran if a[0] == "pkexec")
    assert pkexec[1:4] == ["/bin/sh", "-c", LINUX_INSTALL_SCRIPT]
    assert pkexec[5:] == ["/usr/local", pkexec[6], "", "1"]
    assert pkexec[6].endswith("ollama-linux-amd64.tar.zst")


@simulates_linux
def test_declining_the_password_prompt_keeps_the_old_version(machine):
    service(machine.system)
    machine.system.script_lines = [126]
    with pytest.raises(OllamaControlError, match="Permission to install was not given, so Ollama is still 0.32.1"):
        machine.update()


@simulates_linux
def test_a_failed_install_is_rolled_back_by_the_script(machine):
    service(machine.system)
    machine.system.script_lines = ["@phase stopping", "@phase installing", "@error could not unpack the release", 3]
    with pytest.raises(OllamaControlError, match="could not unpack the release.*still 0.32.1"):
        machine.update()


@simulates_linux
def test_a_users_own_ollama_is_stopped_and_started_again(machine):
    process = FakeProcess()
    machine.system.user_processes = [process]
    machine.system.script_lines = ["@phase stopping", "@phase installing", "@done", 0]
    phases = [p["phase"] for p in machine.update()]
    assert process.terminated
    assert phases[-4:] == ["stopping", "installing", "starting", "done"]
    assert ["/usr/local/bin/ollama", "serve"] in machine.system.spawned


@simulates_linux
def test_a_users_own_ollama_restarts_when_the_update_is_declined(machine):
    machine.system.script_lines = [127]
    with pytest.raises(OllamaControlError, match="Permission"):
        machine.update()
    assert ["/usr/local/bin/ollama", "serve"] in machine.system.spawned


def test_a_damaged_download_changes_nothing(tmp_path):
    m = Machine(tmp_path, GitHub(sums="0" * 64 + "  ./ollama-linux-amd64.tar.zst\n"))
    with pytest.raises(OllamaControlError, match="damaged"):
        m.update()
    assert not any(a[0] == "pkexec" for a in m.system.ran)


def test_nothing_to_do_when_up_to_date(tmp_path):
    m = Machine(tmp_path, GitHub(version="0.32.1"))
    assert [p["phase"] for p in m.update()] == ["done"]
    assert not any(a[0] == "pkexec" for a in m.system.ran)


def test_refused_under_offline_lock_and_during_downloads(machine):
    machine.offline = True
    with pytest.raises(OllamaControlError, match="Offline Lock"):
        machine.update()
    machine.offline = False
    machine.busy = True
    with pytest.raises(OllamaControlError, match="model downloads"):
        machine.update()
    assert machine.github.requests == []


def test_zstd_is_needed_on_linux(machine):
    del machine.system.programs["zstd"]
    with pytest.raises(OllamaControlError, match="zstd"):
        machine.update()


def test_windows_runs_the_installer_silently(tmp_path):
    github = GitHub()
    setup = b"setup"
    m = Machine(tmp_path, github)
    m.system.os = "windows"
    m.system.environ["LOCALAPPDATA"] = "C:/Users/ada/AppData/Local"
    release = github.release()
    release["assets"][0]["name"] = "OllamaSetup.exe"
    github.release = lambda: release  # type: ignore[method-assign]
    github.archive = setup
    github.sums = f"{hashlib.sha256(setup).hexdigest()}  OllamaSetup.exe\n"
    release["assets"][0]["size"] = len(setup)
    m.system.commands[("taskkill",)] = Run(0, "")

    def installed(args, timeout=15):
        m.system.ran.append(list(args))
        if args[0].endswith("OllamaSetup.exe"):
            m.ollama.version = "0.40.25"
            return Run(0, "")
        return Run(0, "")

    m.system.run = installed  # type: ignore[method-assign]
    phases = [p["phase"] for p in m.update()]
    assert phases[-4:] == ["stopping", "installing", "starting", "done"]
    setup_run = next(a for a in m.system.ran if a[0].endswith("OllamaSetup.exe"))
    assert setup_run[1:] == ["/VERYSILENT", "/NORESTART", "/SUPPRESSMSGBOXES"]


# Routes -----------------------------------------------------------------------


@pytest.fixture
def gateway(machine, tmp_path):
    app = create_app(
        Settings(device=True, port=4001),
        home=tmp_path,
        ollama=machine.ollama.client(),
        system=machine.system,
        secrets=MemoryStore(),
        internet=httpx.MockTransport(machine.github.handle),
        sleep=no_sleep,
    )
    with TestClient(app, base_url="http://127.0.0.1:4001") as client:
        yield client


def sse(text: str) -> list[tuple[str, dict]]:
    out = []
    for block in text.strip().split("\n\n"):
        lines = dict(line.split(": ", 1) for line in block.splitlines())
        out.append((lines["event"], json.loads(lines["data"])))
    return out


def test_doctor_routes(gateway):
    checks = gateway.get("/api/v1/device/doctor").json()
    assert len(checks) == 7
    assert gateway.post("/api/v1/device/doctor/disk").json()["id"] == "disk"
    assert gateway.post("/api/v1/device/doctor/nope").status_code == 404


def test_hardware_route(gateway):
    body = gateway.get("/api/v1/device/hardware").json()
    assert body["os"] == "linux"
    assert set(body) == {
        "os",
        "arch",
        "cpuCores",
        "ramGb",
        "diskFreeGb",
        "gpuName",
        "vramTotalGb",
        "vramFreeGb",
        "unifiedMemory",
    }


def test_offline_lock_refuses_pulls_and_updates_and_skips_the_hub(gateway, machine):
    assert gateway.put("/api/v1/device/offline-lock", json={"on": True}).status_code == 204
    assert gateway.post("/api/v1/device/models/pull", json={"model": "x"}).status_code == 403
    assert gateway.post("/api/v1/device/ollama/update").status_code == 403
    assert gateway.post("/api/v1/device/doctor/huggingFace").json()["status"] == "skipped"
    assert machine.github.requests == []
    gateway.put("/api/v1/device/offline-lock", json={"on": False})
    assert gateway.post("/api/v1/device/doctor/huggingFace").json()["status"] != "skipped"


@simulates_linux
def test_update_route_streams_progress(gateway, machine):
    service(machine.system)
    machine.system.script_lines = ["@phase stopping", "@phase installing", "@phase starting", "@done", 0]
    events = sse(gateway.post("/api/v1/device/ollama/update").text)
    assert events[-1] == ("progress", {"phase": "done", "completedBytes": 0, "totalBytes": 0})


@simulates_linux
def test_update_route_reports_a_declined_prompt_as_an_error_event(gateway, machine):
    service(machine.system)
    machine.system.script_lines = [126]
    events = sse(gateway.post("/api/v1/device/ollama/update").text)
    assert events[-1][0] == "error"
    assert "Permission to install was not given" in events[-1][1]["message"]


def test_start_route(gateway, machine):
    machine.ollama.down = True
    service(machine.system)
    r = gateway.post("/api/v1/device/ollama/start")
    assert r.status_code == 409
    assert "sudo systemctl start ollama" in r.json()["detail"]


def test_public_key_route(gateway, machine):
    assert gateway.get("/api/v1/device/ollama/public-key").status_code == 404
    machine.system.files["/home/ada/.ollama/id_ed25519.pub"] = "ssh-ed25519 AAAA ada\n"
    assert gateway.get("/api/v1/device/ollama/public-key").json() == {"publicKey": "ssh-ed25519 AAAA ada"}


def test_an_answer_that_is_not_a_release_counts_as_unreachable(tmp_path):
    http = httpx.AsyncClient(transport=httpx.MockTransport(lambda r: httpx.Response(200, json=[])))
    with pytest.raises(httpx.HTTPError):
        asyncio.run(Releases(http, tmp_path / "latest.json", offline=lambda: False).latest())
