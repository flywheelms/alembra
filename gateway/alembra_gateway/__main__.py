"""Runs the Gateway: `python -m alembra_gateway [--device] [--host H] [--port P]`."""

from __future__ import annotations

import argparse
import sys

from .settings import CLOUD_PORT, DEVICE_PORT, Settings, is_loopback


def parse_args(argv: list[str] | None = None) -> Settings:
    p = argparse.ArgumentParser(prog="alembra-gateway", description=__doc__)
    p.add_argument("--device", action="store_true", help="run as the Local Model Gateway on this machine (D41)")
    p.add_argument("--host", default="127.0.0.1", help="address to bind (default: 127.0.0.1, loopback only)")
    p.add_argument("--port", type=int, help=f"port (default: {CLOUD_PORT}, or {DEVICE_PORT} with --device)")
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
        port=a.port or (DEVICE_PORT if a.device else CLOUD_PORT),
        extra_origins=tuple(a.allow_origin),
        ollama_url=a.ollama_url,
    )


def main(argv: list[str] | None = None) -> None:
    settings = parse_args(argv)
    import uvicorn

    from .app import create_app

    uvicorn.run(create_app(settings), host=settings.host, port=settings.port)


if __name__ == "__main__":
    main(sys.argv[1:])
