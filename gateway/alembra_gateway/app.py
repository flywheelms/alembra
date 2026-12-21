"""The FastAPI app. Each Track B step adds its routes (SDLC/3-Construction/OnDeviceModel_TaskList.md)."""

from __future__ import annotations

import asyncio
import json
from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import aclosing, asynccontextmanager
from dataclasses import dataclass, field
from pathlib import Path

import httpx
from fastapi import APIRouter, FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from fastapi.responses import JSONResponse, Response, StreamingResponse
from pydantic import BaseModel

from . import __version__
from .device import config_dir, device_id, device_name
from .doctor import CHECK_IDS, Doctor, DoctorContext, public_key_path
from .hardware import hardware_profile
from .ollama import OllamaClient, OllamaError, OllamaUnavailable
from .ollama_control import OllamaControlError, OllamaUpdater, start_ollama
from .releases import Releases
from .settings import LOCAL_ORIGIN_REGEX, Settings, is_loopback
from .system import System


@dataclass
class DeviceState:
    #: Offline Lock (`setOfflineLock`): nothing leaves this machine while it is on.
    offline_lock: bool = False
    #: Pulls streaming now, by request.
    pulls: set[int] = field(default_factory=set)


@dataclass
class Device:
    """What device mode's routes use."""

    home: Path | None
    ollama: OllamaClient
    ollama_url: str
    system: System
    http: httpx.AsyncClient
    state: DeviceState
    doctor: Doctor
    updater: OllamaUpdater
    sleep: Callable[[float], Awaitable[None]]


def create_app(
    settings: Settings | None = None,
    *,
    home: Path | None = None,
    ollama: OllamaClient | None = None,
    system: System | None = None,
    http: httpx.AsyncClient | None = None,
    sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
) -> FastAPI:
    """[http] reaches the internet (GitHub, Hugging Face); [system] is this machine."""
    settings = settings or Settings()
    device = _device(settings, home, ollama, system, http, sleep) if settings.device else None

    @asynccontextmanager
    async def lifespan(_: FastAPI):
        yield
        if device is not None:
            await device.ollama.aclose()
            await device.http.aclose()

    app = FastAPI(
        title="Alembra Local Model Gateway" if settings.device else "Alembra Gateway",
        version=__version__,
        lifespan=lifespan,
    )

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

    if device is not None:
        _handle_errors(app, settings.ollama_url)
        app.include_router(_device_router(device))
    return app


def _device(
    settings: Settings,
    home: Path | None,
    ollama: OllamaClient | None,
    system: System | None,
    http: httpx.AsyncClient | None,
    sleep: Callable[[float], Awaitable[None]],
) -> Device:
    folder = home or config_dir()
    state = DeviceState()
    system = system or System()
    ollama = ollama or OllamaClient(settings.ollama_url)
    http = http or httpx.AsyncClient(headers={"User-Agent": f"alembra-local-model-gateway/{__version__}"})

    def offline() -> bool:
        return state.offline_lock

    releases = Releases(http, folder / "ollama-latest-release.json", offline=offline)
    doctor = Doctor(
        DoctorContext(
            system=system, ollama=ollama, ollama_url=settings.ollama_url, releases=releases, http=http, offline=offline
        )
    )
    updater = OllamaUpdater(
        system, ollama, releases, http, offline=offline, busy=lambda: bool(state.pulls), log=folder / "ollama.log",
        sleep=sleep,
    )  # fmt: skip
    return Device(folder, ollama, settings.ollama_url, system, http, state, doctor, updater, sleep)


def _handle_errors(app: FastAPI, ollama_url: str) -> None:
    @app.exception_handler(OllamaControlError)
    async def control(_: Request, e: OllamaControlError) -> JSONResponse:
        return JSONResponse({"detail": str(e)}, status_code=e.status_code)

    @app.exception_handler(OllamaUnavailable)
    async def unavailable(_: Request, e: OllamaUnavailable) -> JSONResponse:
        return JSONResponse({"detail": f"Ollama is not running at {ollama_url}."}, status_code=503)

    @app.exception_handler(OllamaError)
    async def failed(_: Request, e: OllamaError) -> JSONResponse:
        # Ollama's 404 (no such model) stays a 404; other failures are Ollama's, not ours.
        return JSONResponse({"detail": str(e)}, status_code=404 if e.status_code == 404 else 502)


class PullRequest(BaseModel):
    model: str


class OfflineLockRequest(BaseModel):
    on: bool


class LoadRequest(BaseModel):
    #: Ollama `keep_alive`: `5m`, `30m`, `-1` (kept loaded) or `0`.
    keepAlive: str | None = None


def _sse(event: str, data: dict) -> bytes:
    return f"event: {event}\ndata: {json.dumps(data)}\n\n".encode()


async def _hold_until(progress: AsyncIterator[dict], ready: Callable[[dict], bool]) -> list[dict]:
    """Reads [progress] until [ready], so that a failure before then is an HTTP
    error and not a broken stream."""
    early: list[dict] = []
    try:
        async for p in progress:
            early.append(p)
            if ready(p):
                break
    except BaseException:
        await progress.aclose()  # type: ignore[attr-defined]
        raise
    return early


def _device_router(device: Device) -> APIRouter:
    router = APIRouter(prefix="/api/v1/device")
    ollama = device.ollama

    @router.get("")
    def status() -> dict[str, str]:
        """`OnDeviceService.status`: the Local Model Gateway's version and this machine."""
        return {"version": __version__, "deviceId": device_id(device.home), "deviceName": device_name()}

    @router.get("/hardware")
    async def hardware() -> dict:
        """`OnDeviceService.hardwareProfile`."""
        return await asyncio.to_thread(hardware_profile, device.system)

    @router.get("/doctor")
    async def run_doctor() -> list[dict]:
        """`OnDeviceService.runDoctor`: every Local Device Doctor check."""
        return await device.doctor.run_all()

    @router.post("/doctor/{check_id}")
    async def recheck(check_id: str) -> dict:
        """`OnDeviceService.recheck`: one check, run again."""
        if check_id not in CHECK_IDS:
            return JSONResponse({"detail": f"No check named {check_id}."}, status_code=404)  # type: ignore[return-value]
        return await device.doctor.run(check_id)

    @router.put("/offline-lock", status_code=204)
    async def set_offline_lock(body: OfflineLockRequest) -> Response:
        """`OnDeviceService.setOfflineLock`: while on, nothing leaves this machine."""
        device.state.offline_lock = body.on
        return Response(status_code=204)

    @router.post("/ollama/start", status_code=204)
    async def start() -> Response:
        """`OnDeviceService.startOllama`, as this user."""
        await start_ollama(device.system, ollama, device.home / "ollama.log" if device.home else None, device.sleep)
        return Response(status_code=204)

    @router.post("/ollama/update")
    async def update() -> StreamingResponse:
        """`OnDeviceService.updateOllama`: progress as server-sent events
        (`progress`, then `error` if it does not finish)."""
        progress = device.updater.update()
        early = await _hold_until(progress, lambda p: True)

        async def events() -> AsyncIterator[bytes]:
            async with aclosing(progress):
                for p in early:
                    yield _sse("progress", p)
                try:
                    async for p in progress:
                        yield _sse("progress", p)
                except (OllamaControlError, httpx.HTTPError, OSError) as e:
                    yield _sse("error", {"message": str(e)})

        return StreamingResponse(events(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})

    @router.get("/ollama/public-key")
    async def public_key() -> dict:
        """`OnDeviceService.ollamaPublicKey`: the key Ollama signs private-repository pulls with."""
        path = await asyncio.to_thread(public_key_path, device.system)
        key = path and device.system.read_text(path)
        if not key:
            return JSONResponse({"detail": "Ollama has no key yet."}, status_code=404)  # type: ignore[return-value]
        return {"publicKey": key.strip()}

    @router.get("/models")
    async def list_installed() -> list[dict]:
        """`OnDeviceService.listInstalled`: every model in Ollama."""
        return await ollama.list_installed()

    @router.post("/models/pull")
    async def pull(body: PullRequest) -> StreamingResponse:
        """`OnDeviceService.pull`: progress as server-sent events (`progress`,
        then `error` if it fails). Closing the stream cancels the pull."""
        if device.state.offline_lock:
            return JSONResponse({"detail": "Offline Lock is on, so nothing can be downloaded."}, status_code=403)  # type: ignore[return-value]
        progress = ollama.pull(body.model)
        # Held until the manifest is read: no such model is then a 404.
        early = await _hold_until(progress, lambda p: p["phase"] != "starting")
        token = id(progress)

        async def events() -> AsyncIterator[bytes]:
            device.state.pulls.add(token)
            async with aclosing(progress):
                for p in early:
                    yield _sse("progress", p)
                if early and early[-1]["phase"] == "done":
                    return
                try:
                    async for p in progress:
                        yield _sse("progress", p)
                except (OllamaError, OllamaUnavailable) as e:
                    yield _sse("error", {"message": str(e)})
                finally:
                    device.state.pulls.discard(token)

        return StreamingResponse(events(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})

    @router.get("/ps")
    async def loaded() -> list[dict]:
        """`OnDeviceService.loaded`: models in memory now."""
        return await ollama.loaded()

    # `{name:path}`: Ollama names may hold slashes (`hf.co/owner/repo:Q4_K_M`).
    @router.post("/models/{name:path}/load", status_code=204)
    async def load(name: str, body: LoadRequest | None = None) -> Response:
        await ollama.load(name, keep_alive=body.keepAlive if body else None)
        return Response(status_code=204)

    @router.post("/models/{name:path}/unload", status_code=204)
    async def unload(name: str) -> Response:
        await ollama.unload(name)
        return Response(status_code=204)

    @router.delete("/models/{name:path}", status_code=204)
    async def remove(name: str) -> Response:
        """`OnDeviceService.remove`: deletes the weights from Ollama."""
        await ollama.delete(name)
        return Response(status_code=204)

    return router
