import asyncio
import json
from pathlib import Path

import httpx
import pytest

from alembra_gateway.doctor import Doctor, DoctorContext
from alembra_gateway.hardware import detect_gpu, hardware_profile
from alembra_gateway.releases import Releases
from alembra_gateway.system import Run

from .fake_ollama import FakeOllama
from .fake_system import GB, FakeSystem, nvidia, service

LATEST = {"tag_name": "v0.40.25", "html_url": "https://github.com/ollama/ollama/releases/tag/v0.40.25", "assets": []}


class Internet:
    def __init__(self) -> None:
        self.up = True
        self.requests: list[str] = []

    def handle(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(str(request.url))
        if not self.up:
            raise httpx.ConnectError("offline", request=request)
        if request.url.host == "api.github.com":
            return httpx.Response(200, json=LATEST)
        return httpx.Response(200, json=[])


class Setup:
    def __init__(self, tmp_path) -> None:
        self.system = FakeSystem()
        self.system.files["/proc/cpuinfo"] = "processor : 0\nflags : fpu sse avx avx2\n"
        self.system.programs["ollama"] = "/usr/local/bin/ollama"
        self.system.commands[("/usr/local/bin/ollama", "--version")] = Run(0, "ollama version is 0.32.1\n")
        nvidia(self.system)
        self.ollama = FakeOllama()
        self.internet = Internet()
        self.offline = False
        self.token: str | None = None
        http = httpx.AsyncClient(transport=httpx.MockTransport(self.internet.handle))
        self.releases = Releases(http, tmp_path / "latest.json", offline=lambda: self.offline)
        self.doctor = Doctor(
            DoctorContext(
                system=self.system,
                ollama=self.ollama.client(),
                ollama_url="http://127.0.0.1:11434",
                releases=self.releases,
                http=http,
                offline=lambda: self.offline,
                hf_token_status=self.token_status,
                clock=lambda: 1000.0,
            )
        )

    async def token_status(self, online: bool):
        return self.token, (940.0 if self.token else None)

    def run(self, check_id: str) -> dict:
        return asyncio.run(self.doctor.run(check_id))


@pytest.fixture
def setup(tmp_path):
    return Setup(tmp_path)


def test_every_check_has_the_clients_shape(setup):
    checks = asyncio.run(setup.doctor.run_all())
    assert [c["id"] for c in checks] == ["os", "gpu", "disk", "ollama", "huggingFace", "hfToken", "hfSshKey"]
    for c in checks:
        assert set(c) == {"id", "label", "status", "measured", "message", "remediationId", "updateVersion"}
        assert c["status"] in ("pass", "warn", "fail", "skipped")


# OS and CPU -------------------------------------------------------------------


def test_os_reports_cores_and_avx2(setup):
    c = setup.run("os")
    assert (c["status"], c["measured"], c["message"]) == ("pass", "Linux x86_64 · 16 cores · AVX2", "Supported.")


def test_os_warns_without_avx2(setup):
    setup.system.files["/proc/cpuinfo"] = "flags : fpu sse avx\n"
    assert setup.run("os")["status"] == "warn"


def test_arm_has_neon(setup):
    setup.system.os, setup.system.arch = "macos", "arm64"
    assert setup.run("os")["measured"] == "macOS arm64 · 16 cores · NEON"


def test_windows_asks_the_processor_for_avx2(setup):
    setup.system.os = "windows"
    assert setup.run("os")["measured"].endswith("AVX2")
    setup.system.avx2 = False
    assert setup.run("os")["status"] == "warn"


# GPU --------------------------------------------------------------------------


def test_nvidia_gpu(setup):
    c = setup.run("gpu")
    assert c["status"] == "pass"
    assert c["measured"] == "NVIDIA GeForce RTX 4090 · driver 595.99.02 · CUDA 13.2 · 26 GB, 25 GB free"


def test_old_nvidia_driver_warns(setup):
    nvidia(setup.system, driver="535.104.05")
    c = setup.run("gpu")
    assert (c["status"], c["remediationId"]) == ("warn", "installGpuDriver")
    assert "550 or later" in c["message"]


def test_no_gpu_fails_with_the_driver_fix(setup):
    setup.system.commands.clear()
    c = setup.run("gpu")
    assert (c["status"], c["measured"], c["remediationId"]) == (
        "fail",
        "No supported GPU · 64 GB RAM",
        "installGpuDriver",
    )


def test_amd_gpu_through_rocm(setup):
    setup.system.commands.clear()
    setup.system.commands[("rocm-smi",)] = Run(
        0,
        json.dumps(
            {"card0": {"Card Series": "Radeon RX 7900 XTX", "VRAM Total Memory (B)": "25753026560",
                       "VRAM Total Used Memory (B)": "753026560"}}
        ),
    )  # fmt: skip
    setup.system.files["/opt/rocm/.info/version"] = "6.4.1-120\n"
    c = setup.run("gpu")
    assert c["measured"] == "Radeon RX 7900 XTX · ROCm 6.4.1 · 26 GB, 25 GB free"


def test_apple_silicon_uses_unified_memory(setup):
    setup.system.commands.clear()
    setup.system.os, setup.system.arch = "macos", "arm64"
    setup.system.commands[("sysctl", "-n", "machdep.cpu.brand_string")] = Run(0, "Apple M2 Max\n")
    assert setup.run("gpu")["measured"] == "Apple M2 Max · Metal · 64 GB unified memory"
    profile = hardware_profile(setup.system)
    assert profile["unifiedMemory"] is True
    assert profile["vramTotalGb"] is None


def test_hardware_profile_matches_the_client(setup):
    profile = hardware_profile(setup.system, detect_gpu(setup.system))
    assert profile == {
        "os": "linux",
        "arch": "x86_64",
        "cpuCores": 16,
        "ramGb": 64.0,
        "diskFreeGb": 400.0,
        "gpuName": "NVIDIA GeForce RTX 4090",
        "vramTotalGb": 25.8,
        "vramFreeGb": 25.2,
        "unifiedMemory": False,
    }


# Disk -------------------------------------------------------------------------


def test_disk_space_where_ollama_keeps_models(setup):
    assert setup.run("disk")["measured"] == "400 GB free in ~/.ollama/models"
    setup.system.environ["OLLAMA_MODELS"] = "/data/models"
    assert setup.run("disk")["measured"] == "400 GB free in /data/models"
    setup.system.environ.clear()
    setup.system.paths.add("/usr/share/ollama/.ollama/models")
    assert setup.run("disk")["measured"] == "400 GB free in /usr/share/ollama/.ollama/models"


def test_paths_under_the_home_folder_are_shown_with_a_tilde_in_each_systems_form():
    from alembra_gateway.doctor import _short

    assert _short(FakeSystem("linux"), Path("/home/ada/.ollama/models")) == "~/.ollama/models"
    assert _short(FakeSystem("linux"), Path("/data/models")) == "/data/models"
    # On Windows the separator is a backslash, which the old check missed.
    assert _short(FakeSystem("windows"), Path("/home/ada/.ollama/models")) == "~\\.ollama\\models"


@pytest.mark.parametrize(("free", "status"), [(4, "fail"), (12, "warn"), (20, "pass")])
def test_little_disk_space(setup, free, status):
    setup.system.free_bytes = free * GB
    c = setup.run("disk")
    assert c["status"] == status
    assert c["remediationId"] == (None if status == "pass" else "diskPath")


# Ollama -----------------------------------------------------------------------


def test_ollama_running_with_an_update(setup):
    c = setup.run("ollama")
    assert (c["status"], c["measured"]) == ("pass", "0.32.1 · running on 127.0.0.1:11434")
    assert c["message"] == "Ready. Ollama 0.40.25 is available."
    assert c["updateVersion"] == "0.40.25"


def test_ollama_up_to_date(setup):
    LATEST_SAME = dict(LATEST, tag_name="v0.32.1")
    setup.internet.handle = lambda r: httpx.Response(200, json=LATEST_SAME)  # type: ignore[method-assign]
    setup.releases._http = httpx.AsyncClient(transport=httpx.MockTransport(setup.internet.handle))
    c = setup.run("ollama")
    assert (c["message"], c["updateVersion"]) == ("Ready. Up to date.", None)


def test_ollama_not_running(setup):
    setup.ollama.down = True
    c = setup.run("ollama")
    assert (c["status"], c["measured"], c["remediationId"]) == ("fail", "Not running", "startOllama")
    assert c["message"] == "Ollama 0.32.1 is installed but not running."
    # The version comes from `ollama --version`, which works while Ollama is stopped.
    assert c["updateVersion"] == "0.40.25"


def test_ollama_not_installed(setup):
    setup.ollama.down = True
    setup.system.programs.clear()
    c = setup.run("ollama")
    assert (c["status"], c["measured"], c["remediationId"]) == ("fail", "Not installed", "installOllama")


def test_ollama_exposed_to_the_network(setup):
    setup.system.listening.add(("192.168.1.20", 11434))
    c = setup.run("ollama")
    assert (c["status"], c["remediationId"]) == ("warn", "bindLoopback")
    assert c["measured"] == "0.32.1 · listening on 192.168.1.20:11434"


def test_ollama_too_old_for_hugging_face(setup):
    setup.ollama.version = "0.3.12"
    c = setup.run("ollama")
    assert (c["status"], c["remediationId"]) == ("warn", "installOllama")
    assert "Update to 0.4.0 or later" in c["message"]


def test_no_update_lookup_under_offline_lock(setup):
    setup.offline = True
    c = setup.run("ollama")
    assert c["message"] == "Ready. Not checked for updates: Offline Lock is on."
    assert c["updateVersion"] is None
    assert not any("github" in u for u in setup.internet.requests)


def test_github_unreachable(setup):
    setup.internet.up = False
    c = setup.run("ollama")
    assert (c["status"], c["message"], c["updateVersion"]) == ("pass", "Ready. Could not check for updates.", None)


# Hugging Face -----------------------------------------------------------------


def test_hub_reachable(setup):
    c = setup.run("huggingFace")
    assert c["status"] == "pass"
    assert c["measured"].startswith("Reachable · ")


def test_hub_skipped_under_offline_lock(setup):
    setup.offline = True
    c = setup.run("huggingFace")
    assert (c["status"], c["message"]) == ("skipped", "Offline Lock is on.")
    assert setup.internet.requests == []


def test_hub_unreachable(setup):
    setup.internet.up = False
    assert setup.run("huggingFace")["status"] == "warn"


@pytest.mark.parametrize(
    ("token", "status", "measured"),
    [
        (None, "skipped", "Not set (optional)"),
        ("set", "pass", "Set · validated 1 min ago"),
        ("rejected", "fail", "Rejected by Hugging Face"),
    ],
)
def test_hf_token(setup, token, status, measured):
    setup.token = token
    c = setup.run("hfToken")
    assert (c["status"], c["measured"], c["remediationId"]) == (status, measured, "setHfToken")


def test_ssh_key_of_this_user(setup):
    assert setup.run("hfSshKey")["status"] == "skipped"
    setup.system.files["/home/ada/.ollama/id_ed25519.pub"] = "ssh-ed25519 AAAA ada"
    c = setup.run("hfSshKey")
    assert (c["status"], c["measured"], c["remediationId"]) == ("pass", "Found ~/.ollama/id_ed25519.pub", "copySshKey")


def test_ssh_key_of_the_linux_service(setup):
    service(setup.system)
    setup.system.files["/home/ada/.ollama/id_ed25519.pub"] = "ssh-ed25519 AAAA ada"
    setup.system.files["/usr/share/ollama/.ollama/id_ed25519.pub"] = "ssh-ed25519 BBBB ollama"
    assert setup.run("hfSshKey")["measured"] == "Found /usr/share/ollama/.ollama/id_ed25519.pub"


def test_an_unknown_check(setup):
    with pytest.raises(KeyError):
        setup.run("nope")
