"""The FastAPI app. Each Track B step adds its routes (SDLC/3-Construction/OnDeviceModel_TaskList.md)."""

from __future__ import annotations

import json
from collections.abc import AsyncIterator
from contextlib import aclosing, asynccontextmanager
from pathlib import Path

from fastapi import APIRouter, FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from fastapi.responses import JSONResponse, Response, StreamingResponse
from pydantic import BaseModel

from . import __version__
from .device import device_id, device_name
from .ollama import OllamaClient, OllamaError, OllamaUnavailable
from .settings import LOCAL_ORIGIN_REGEX, Settings, is_loopback


def create_app(
    settings: Settings | None = None, *, home: Path | None = None, ollama: OllamaClient | None = None
) -> FastAPI:
    settings = settings or Settings()
    ollama_client = (ollama or OllamaClient(settings.ollama_url)) if settings.device else None

    @asynccontextmanager
    async def lifespan(_: FastAPI):
        yield
        if ollama_client is not None:
            await ollama_client.aclose()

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

    if ollama_client is not None:
        _handle_ollama_errors(app, settings.ollama_url)
        app.include_router(_device_router(home, ollama_client))
    return app


def _handle_ollama_errors(app: FastAPI, ollama_url: str) -> None:
    @app.exception_handler(OllamaUnavailable)
    async def unavailable(_: Request, e: OllamaUnavailable) -> JSONResponse:
        return JSONResponse({"detail": f"Ollama is not running at {ollama_url}."}, status_code=503)

    @app.exception_handler(OllamaError)
    async def failed(_: Request, e: OllamaError) -> JSONResponse:
        # Ollama's 404 (no such model) stays a 404; other failures are Ollama's, not ours.
        return JSONResponse({"detail": str(e)}, status_code=404 if e.status_code == 404 else 502)


class PullRequest(BaseModel):
    model: str


class LoadRequest(BaseModel):
    #: Ollama `keep_alive`: `5m`, `30m`, `-1` (kept loaded) or `0`.
    keepAlive: str | None = None


def _sse(event: str, data: dict) -> bytes:
    return f"event: {event}\ndata: {json.dumps(data)}\n\n".encode()


def _device_router(home: Path | None, ollama: OllamaClient) -> APIRouter:
    router = APIRouter(prefix="/api/v1/device")

    @router.get("")
    def status() -> dict[str, str]:
        """`OnDeviceService.status`: the Local Model Gateway's version and this machine."""
        return {"version": __version__, "deviceId": device_id(home), "deviceName": device_name()}

    @router.get("/models")
    async def list_installed() -> list[dict]:
        """`OnDeviceService.listInstalled`: every model in Ollama."""
        return await ollama.list_installed()

    @router.post("/models/pull")
    async def pull(body: PullRequest) -> StreamingResponse:
        """`OnDeviceService.pull`: progress as server-sent events (`progress`,
        then `error` if it fails). Closing the stream cancels the pull."""
        progress = ollama.pull(body.model)
        # Reports are held until the manifest is read, so that Ollama being
        # down, or no such model, is an HTTP error and not a broken stream.
        early: list[dict] = []
        try:
            async for p in progress:
                early.append(p)
                if p["phase"] != "starting":
                    break
        except BaseException:
            await progress.aclose()
            raise

        async def events() -> AsyncIterator[bytes]:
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
