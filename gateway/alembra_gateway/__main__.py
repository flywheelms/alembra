"""Runs the Gateway: `python -m alembra_gateway [--device] [--host H] [--port P]`."""

from __future__ import annotations

import argparse
import asyncio
import socket
import sys

from . import __version__
from .settings import CLOUD_PORT, DEVICE_PORT, LISTENING_PREFIX, Settings, is_loopback


def parse_args(argv: list[str] | None = None) -> Settings:
    p = argparse.ArgumentParser(prog="alembra-gateway", description=__doc__)
    p.add_argument("--version", action="version", version=__version__)
    p.add_argument("--device", action="store_true", help="run as the Local Model Gateway on this machine (D41)")
    p.add_argument("--host", default="127.0.0.1", help="address to bind (default: 127.0.0.1, loopback only)")
    p.add_argument("--port", type=int, help=f"port (default: {CLOUD_PORT}, or {DEVICE_PORT} with --device)")
    p.add_argument(
        "--port-fallback",
        action="store_true",
        help=f"if the port is taken, listen on a free one; the URL is printed after {LISTENING_PREFIX}",
    )
    p.add_argument("--parent-pid", type=int, help="exit when this process exits (the app that started it)")
    p.add_argument(
        "--allow-remote",
        action="store_true",
        help="allow binding to an address other networks can reach (never in device mode)",
    )
    p.add_argument(
        "--ollama-url", default="http://127.0.0.1:11434", help="this machine's Ollama (default: %(default)s)"
    )
    p.add_argument("--allow-origin", action="append", default=[], help="another web origin to allow (repeatable)")
    a = p.parse_args(argv)
    if not is_loopback(a.host):
        if a.device:
            p.error("the Local Model Gateway binds to loopback only")
        if not a.allow_remote:
            p.error(f"{a.host} is not a loopback address; pass --allow-remote to bind to it")
    return Settings(
        device=a.device,
        host=a.host,
        port=a.port if a.port is not None else (DEVICE_PORT if a.device else CLOUD_PORT),
        extra_origins=tuple(a.allow_origin),
        ollama_url=a.ollama_url,
        port_fallback=a.port_fallback,
        parent_pid=a.parent_pid,
    )


def bind(host: str, port: int, fallback: bool) -> socket.socket:
    """A listening socket on [host]:[port], or on a free port when [port] is
    taken and [fallback] is set."""
    family = socket.AF_INET6 if ":" in host else socket.AF_INET
    address = host.strip("[]")
    sock = socket.socket(family, socket.SOCK_STREAM)
    # On Windows SO_REUSEADDR would let two servers share a port.
    if sys.platform != "win32":
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        sock.bind((address, port))
    except OSError:
        if not fallback or port == 0:
            sock.close()
            raise
        sock.bind((address, 0))
    sock.listen(128)
    return sock


def url_of(sock: socket.socket) -> str:
    host, port = sock.getsockname()[:2]
    return f"http://[{host}]:{port}" if ":" in host else f"http://{host}:{port}"


def parent_alive(pid: int) -> bool:
    import psutil

    try:
        return psutil.Process(pid).status() != psutil.STATUS_ZOMBIE
    except psutil.Error:
        return False


async def exit_with_parent(pid: int, server, interval: float = 1.0) -> None:
    """Stops [server] once process [pid] has exited, so the Local Model Gateway
    never outlives the desktop app, even when the app is killed."""
    while not server.should_exit:
        if not parent_alive(pid):
            server.should_exit = True
            return
        await asyncio.sleep(interval)


async def serve(settings: Settings, sock: socket.socket) -> None:
    import uvicorn

    from .app import create_app

    server = uvicorn.Server(uvicorn.Config(create_app(settings), log_level="info"))
    watcher = asyncio.create_task(exit_with_parent(settings.parent_pid, server)) if settings.parent_pid else None
    try:
        await server.serve(sockets=[sock])
    finally:
        if watcher:
            watcher.cancel()


def ensure_streams() -> None:
    """Gives a program started without a console somewhere to write.

    The Windows build is a windowed program, so starting it at login or from
    the desktop app opens no console window; started that way without pipes,
    Python gives it no `sys.stdout` or `sys.stderr`. Its output then goes to
    `local-model-gateway.log` in its own folder. With pipes, as from the
    desktop app, both are there and nothing changes."""
    if sys.stdout is not None and sys.stderr is not None:
        return
    from .device import config_dir

    folder = config_dir()
    folder.mkdir(parents=True, exist_ok=True)
    log = open(folder / "local-model-gateway.log", "a", buffering=1, encoding="utf-8")
    if sys.stdout is None:
        sys.stdout = log
    if sys.stderr is None:
        sys.stderr = log


def main(argv: list[str] | None = None) -> None:
    ensure_streams()
    settings = parse_args(argv)
    try:
        sock = bind(settings.host, settings.port, settings.port_fallback)
    except OSError as e:
        sys.exit(f"alembra-gateway: cannot listen on {settings.host}:{settings.port}: {e.strerror or e}")
    # The app that started it reads this line to learn the URL.
    print(f"{LISTENING_PREFIX}{url_of(sock)}", flush=True)
    asyncio.run(serve(settings, sock))


if __name__ == "__main__":
    main(sys.argv[1:])
