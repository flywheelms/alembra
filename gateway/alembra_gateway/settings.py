"""How the Gateway runs: its mode, address and the web origins it answers."""

from __future__ import annotations

import ipaddress
from dataclasses import dataclass, field

#: The Gateway in the Knowledge Cloud.
CLOUD_PORT = 4000

#: The Local Model Gateway on the user's machine (D41); the client's default
#: Local Model Gateway URL is http://127.0.0.1:4001.
DEVICE_PORT = 4001

#: The line printed once the Local Model Gateway listens, followed by its
#: URL, such as `ALEMBRA_LOCAL_MODEL_GATEWAY_URL=http://127.0.0.1:4001`.
LISTENING_PREFIX = "ALEMBRA_LOCAL_MODEL_GATEWAY_URL="

#: The web app's origin.
ALEMBRA_ORIGINS = ("https://alembra.org", "https://www.alembra.org")

#: Local builds of the web app (`flutter run -d chrome`, a local web server),
#: on any port.
LOCAL_ORIGIN_REGEX = r"https?://(localhost|127\.0\.0\.1|\[::1\])(:\d+)?"


def is_loopback(host: str) -> bool:
    """Whether [host] is a loopback address or `localhost`."""
    if host == "localhost":
        return True
    try:
        return ipaddress.ip_address(host.strip("[]")).is_loopback
    except ValueError:
        return False


@dataclass(frozen=True)
class Settings:
    #: Device mode serves this machine's On Device models: the Local Model Gateway.
    device: bool = False
    host: str = "127.0.0.1"
    port: int = CLOUD_PORT
    #: Web origins allowed besides alembra.org and local builds.
    extra_origins: tuple[str, ...] = field(default_factory=tuple)
    #: This machine's Ollama (device mode).
    ollama_url: str = "http://127.0.0.1:11434"
    #: When [port] is taken, listen on a free port instead (the desktop app's
    #: bundled copy, which reads the port it got from [LISTENING_PREFIX]).
    port_fallback: bool = False
    #: Exit when this process does: the desktop app that started it.
    parent_pid: int | None = None

    @property
    def allowed_origins(self) -> list[str]:
        return [*ALEMBRA_ORIGINS, *self.extra_origins]
