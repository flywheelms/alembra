#!/usr/bin/env python3
"""Serves Alembra's web app on localhost for bin/alembra.sh -web.

Refreshing the browser tab always loads the latest app:

* When the page itself is asked for, the app's source (lib/, web/, assets/,
  pubspec.yaml and pubspec.lock) is compared with the build. If any of it is
  newer, as after an edit, a pull or a branch switch, the app is built again
  first (`alembra.sh -build-web`), and the page waits for it. A failed build
  shows its log instead of an older app.
* Every response says `Cache-Control: no-cache`, so the browser never keeps
  an old file; unchanged files are answered `304 Not Modified`.

Usage: serve-web.py PORT APP_DIR BUILD_COMMAND...
"""

from __future__ import annotations

import functools
import html
import subprocess
import sys
import threading
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

SOURCES = ("lib", "web", "assets", "pubspec.yaml", "pubspec.lock")


def newest_source(app_dir: Path) -> float:
    """The latest modification time among the app's source files."""
    newest = 0.0
    for name in SOURCES:
        path = app_dir / name
        if path.is_file():
            newest = max(newest, path.stat().st_mtime)
        elif path.is_dir():
            for child in path.rglob("*"):
                if child.is_file():
                    newest = max(newest, child.stat().st_mtime)
    return newest


class Builder:
    """Builds the app again when its source is newer than the build."""

    def __init__(self, app_dir: Path, command: list[str]) -> None:
        self.app_dir = app_dir
        self.command = command
        self.lock = threading.Lock()

    @property
    def built(self) -> Path:
        return self.app_dir / "build" / "web" / "main.dart.wasm"

    def stale(self) -> bool:
        return not self.built.exists() or newest_source(self.app_dir) > self.built.stat().st_mtime

    def ensure(self) -> str | None:
        """Builds if the source changed; returns the log of a failed build."""
        with self.lock:
            if not self.stale():
                return None
            print("The source changed: building the web app again…", flush=True)
            done = subprocess.run(self.command, capture_output=True, text=True)
            log = done.stdout + done.stderr
            print(log, flush=True)
            if done.returncode != 0:
                return log
            # A build that changed nothing leaves main.dart.wasm as it was.
            self.built.touch()
            return None


class Handler(SimpleHTTPRequestHandler):
    builder: Builder

    def do_GET(self) -> None:
        if self.path.split("?")[0] in ("/", "/index.html"):
            if (failure := self.builder.ensure()) is not None:
                self.fail(failure)
                return
        super().do_GET()

    def fail(self, log: str) -> None:
        body = (
            "<!DOCTYPE html><title>Alembra did not build</title>"
            "<h1>The Alembra web app did not build</h1>"
            "<p>Fix the error, then refresh this tab.</p>"
            f"<pre>{html.escape(log[-20000:])}</pre>"
        ).encode()
        self.send_response(500)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()


def main() -> None:
    if len(sys.argv) < 4:
        sys.exit("usage: serve-web.py PORT APP_DIR BUILD_COMMAND...")
    port, app_dir, command = int(sys.argv[1]), Path(sys.argv[2]), sys.argv[3:]
    handler = type("BoundHandler", (Handler,), {"builder": Builder(app_dir, command)})
    handler = functools.partial(handler, directory=str(app_dir / "build" / "web"))
    with ThreadingHTTPServer(("127.0.0.1", port), handler) as server:
        print(f"Serving {app_dir}/build/web on http://localhost:{port}/, rebuilt when the source changes", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
