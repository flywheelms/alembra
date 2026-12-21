"""The FastAPI app. Each Track B step adds its routes (SDLC/3-Construction/OnDeviceModel_TaskList.md)."""

from __future__ import annotations

from pathlib import Path

from fastapi import APIRouter, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware

from . import __version__
from .device import device_id, device_name
from .settings import LOCAL_ORIGIN_REGEX, Settings, is_loopback


def create_app(settings: Settings | None = None, *, home: Path | None = None) -> FastAPI:
    settings = settings or Settings()
    app = FastAPI(title="Alembra Local Model Gateway" if settings.device else "Alembra Gateway", version=__version__)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.allowed_origins,
        allow_origin_regex=LOCAL_ORIGIN_REGEX,
        allow_methods=["GET", "POST", "PUT", "DELETE"],
        allow_headers=["Content-Type", "Authorization"],
        max_age=600,
        # Older Chrome releases send the Private Network Access preflight
        # (`Access-Control-Request-Private-Network: true`). Current Chrome asks
        # the user for its Local Network Access permission instead and does not
        # send it (B0).
        allow_private_network=True,
    )
    if is_loopback(settings.host):
        # Bound to loopback, so only local names may reach it; this also
        # refuses DNS rebinding from a web page.
        app.add_middleware(TrustedHostMiddleware, allowed_hosts=["127.0.0.1", "localhost", "[::1]", "::1"])

    @app.get("/healthz")
    def healthz() -> dict[str, str]:
        return {"status": "ok", "mode": "device" if settings.device else "cloud", "version": __version__}

    if settings.device:
        app.include_router(_device_router(home))
    return app


def _device_router(home: Path | None) -> APIRouter:
    router = APIRouter(prefix="/api/v1/device")

    @router.get("")
    def status() -> dict[str, str]:
        """`OnDeviceService.status`: the Local Model Gateway's version and this machine."""
        return {"version": __version__, "deviceId": device_id(home), "deviceName": device_name()}

    return router
