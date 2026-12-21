"""The command line: the version, the port fallback the desktop app relies on,
and exiting with the app that started it (step B7)."""

import asyncio
import json
import socket
import subprocess
import sys
import time
import urllib.request

import pytest

from alembra_gateway import __version__
from alembra_gateway.__main__ import bind, ensure_streams, exit_with_parent, parse_args, url_of
from alembra_gateway.settings import LISTENING_PREFIX


def test_version(capsys):
    with pytest.raises(SystemExit) as e:
        parse_args(["--version"])
    assert e.value.code == 0
    assert capsys.readouterr().out.strip() == __version__


def test_flags():
    s = parse_args(["--device", "--port", "0", "--port-fallback", "--parent-pid", "42"])
    assert (s.port, s.port_fallback, s.parent_pid) == (0, True, 42)
    assert parse_args(["--device"]).port_fallback is False


def test_a_taken_port_falls_back_to_a_free_one():
    taken = bind("127.0.0.1", 0, fallback=False)
    port = taken.getsockname()[1]
    try:
        with pytest.raises(OSError):
            bind("127.0.0.1", port, fallback=False)
        other = bind("127.0.0.1", port, fallback=True)
        assert other.getsockname()[1] not in (0, port)
        assert url_of(other) == f"http://127.0.0.1:{other.getsockname()[1]}"
        other.close()
    finally:
        taken.close()


def test_stops_when_the_parent_exits():
    class Server:
        should_exit = False

    parent = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)"])
    server = Server()

    async def run():
        task = asyncio.create_task(exit_with_parent(parent.pid, server, interval=0.05))
        await asyncio.sleep(0.2)
        assert not server.should_exit
        parent.kill()
        parent.wait()
        await asyncio.wait_for(task, 2)

    asyncio.run(run())
    assert server.should_exit


def _free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def _systemroot() -> dict[str, str]:
    import os

    return {"SYSTEMROOT": os.environ["SYSTEMROOT"]} if "SYSTEMROOT" in os.environ else {}


def test_end_to_end_the_app_reads_the_url_and_the_gateway_exits_with_it(tmp_path):
    """As the desktop app starts it: on a taken port it falls back, prints its
    URL, answers there, and exits when the app does."""
    taken = bind("127.0.0.1", _free_port(), fallback=False)
    app = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)"])
    gateway = subprocess.Popen(
        [
            sys.executable,
            "-m",
            "alembra_gateway",
            "--device",
            "--port",
            str(taken.getsockname()[1]),
            "--port-fallback",
            "--parent-pid",
            str(app.pid),
            "--ollama-url",
            "http://127.0.0.1:9",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        # Python on Windows cannot start without SYSTEMROOT.
        env={"ALEMBRA_GATEWAY_HOME": str(tmp_path), "PATH": "", **_systemroot()},
    )
    try:
        line = gateway.stdout.readline().strip()
        assert line.startswith(LISTENING_PREFIX)
        url = line.removeprefix(LISTENING_PREFIX)
        assert url != f"http://127.0.0.1:{taken.getsockname()[1]}"
        body = None
        for _ in range(100):
            try:
                with urllib.request.urlopen(f"{url}/api/v1/device", timeout=1) as r:
                    body = json.load(r)
                break
            except OSError:
                time.sleep(0.1)
        assert body and body["version"] == __version__
        app.kill()
        app.wait()
        assert gateway.wait(timeout=10) == 0
    finally:
        taken.close()
        for p in (app, gateway):
            if p.poll() is None:
                p.kill()


def test_one_version_number_with_the_client():
    """A source checkout's version matches the client's (app/pubspec.yaml);
    releases set both from the git tag (packaging/build.py, ALEMBRA_VERSION)."""
    import re
    import tomllib
    from pathlib import Path

    import alembra_gateway

    repo = Path(__file__).resolve().parents[2]
    pubspec = re.search(r"^version:\s*([^\s+]+)", (repo / "app" / "pubspec.yaml").read_text(), re.M).group(1)
    pyproject = tomllib.loads((repo / "gateway" / "pyproject.toml").read_text())["project"]["version"]
    source_default = re.search(r'__version__ = "([^"]+)"', Path(alembra_gateway.__file__).read_text()).group(1)
    assert pubspec == pyproject == source_default


def test_without_a_console_its_output_goes_to_a_log(tmp_path, monkeypatch):
    """The windowed Windows build, started at login, has no stdout or stderr."""
    monkeypatch.setenv("ALEMBRA_GATEWAY_HOME", str(tmp_path))
    monkeypatch.setattr(sys, "stdout", None)
    monkeypatch.setattr(sys, "stderr", None)
    ensure_streams()
    print("listening", file=sys.stdout)
    print("a warning", file=sys.stderr)
    sys.stdout.flush()
    log = sys.stdout
    monkeypatch.undo()
    log.close()
    assert (tmp_path / "local-model-gateway.log").read_text(encoding="utf-8") == "listening\na warning\n"


def test_with_streams_nothing_changes(tmp_path, monkeypatch):
    monkeypatch.setenv("ALEMBRA_GATEWAY_HOME", str(tmp_path))
    out, err = sys.stdout, sys.stderr
    ensure_streams()
    assert (sys.stdout, sys.stderr) == (out, err)
    assert not (tmp_path / "local-model-gateway.log").exists()
