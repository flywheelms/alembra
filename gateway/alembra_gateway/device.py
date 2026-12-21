"""This machine's identity, for On Device models (D42)."""

from __future__ import annotations

import os
import platform
import socket
import sys
import uuid
from pathlib import Path


def config_dir() -> Path:
    """Where the Local Model Gateway keeps its own files on this machine."""
    if override := os.environ.get("ALEMBRA_GATEWAY_HOME"):
        return Path(override)
    if sys.platform == "win32":
        base = Path(os.environ.get("APPDATA", Path.home() / "AppData" / "Roaming"))
    elif sys.platform == "darwin":
        base = Path.home() / "Library" / "Application Support"
    else:
        base = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
    return base / "alembra" / "local-model-gateway"


def device_id(directory: Path | None = None) -> str:
    """A stable id for this machine, made once and kept in [config_dir]."""
    path = (directory or config_dir()) / "device-id"
    try:
        existing = path.read_text().strip()
        if existing:
            return existing
    except FileNotFoundError:
        pass
    new_id = str(uuid.uuid4())
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(new_id + "\n")
    return new_id


def device_name() -> str:
    """This machine's name, shown to the user, such as `workstation`."""
    name = socket.gethostname().split(".")[0]
    return name or platform.node() or "this device"
