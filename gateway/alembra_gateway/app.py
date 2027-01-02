"""The FastAPI app. Each Track B step adds its routes (SDLC/3-Construction/OnDeviceModel_TaskList.md)."""

from __future__ import annotations

import asyncio
import json
from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import aclosing, asynccontextmanager
from dataclasses import dataclass, field
from html import escape
from pathlib import Path

import httpx
from fastapi import APIRouter, Depends, FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from fastapi.responses import HTMLResponse, JSONResponse, Response, StreamingResponse
from pydantic import BaseModel

from . import API, __version__
from .chat import chat_events, ollama_body
from .device import config_dir, device_id, device_name
from .doctor import CHECK_IDS, Doctor, DoctorContext, public_key_path
from .documents import MAX_PDF_BYTES, DocumentError, pdf_text
from .hardware import hardware_profile
from .hf import HfNotFound, HfUnavailable, HuggingFace
from .hf_registry import HfPullCompleter, pull_with_completion
from .hf_token import HfToken, TokenCheckFailed
from .hosted import KeyCheckFailed, ProviderKeys, UnknownProvider
from .hosted import chat_events as hosted_chat_events
from .offline import OfflineLocked, OfflineLockTransport
from .ollama import OllamaClient, OllamaError, OllamaUnavailable
from .ollama_control import OllamaControlError, OllamaUpdater, start_ollama
from .openrouter_connect import OpenRouterConnect
from .recommended import RecommendedList
from .releases import Releases
from .secrets import SecretStore, default_store
from .settings import LOCAL_ORIGIN_REGEX, Settings, is_loopback
from .smoke import validate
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
    hf: HuggingFace
    hf_token: HfToken
    sleep: Callable[[float], Awaitable[None]]
    #: Keys for hosted models, and how each model is reached (D124).
    provider_keys: ProviderKeys
    #: Connecting OpenRouter with OAuth PKCE, which keeps its key in [provider_keys].
    openrouter_connect: OpenRouterConnect


def create_app(
    settings: Settings | None = None,
    *,
    home: Path | None = None,
    ollama: OllamaClient | None = None,
    system: System | None = None,
    internet: httpx.AsyncBaseTransport | None = None,
    secrets: SecretStore | None = None,
    sleep: Callable[[float], Awaitable[None]] = asyncio.sleep,
) -> FastAPI:
    """[internet] reaches GitHub and Hugging Face (replaced in tests); every
    request through it is refused under Offline Lock. [system] is this machine."""
    settings = settings or Settings()
    device = _device(settings, home, ollama, system, internet, secrets, sleep) if settings.device else None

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
        app.include_router(_hf_router(device.hf, lambda: device.state.offline_lock))
    return app


def _device(
    settings: Settings,
    home: Path | None,
    ollama: OllamaClient | None,
    system: System | None,
    internet: httpx.AsyncBaseTransport | None,
    secrets: SecretStore | None,
    sleep: Callable[[float], Awaitable[None]],
) -> Device:
    folder = home or config_dir()
    state = DeviceState()
    system = system or System()
    ollama = ollama or OllamaClient(settings.ollama_url)

    def offline() -> bool:
        return state.offline_lock

    http = httpx.AsyncClient(
        transport=OfflineLockTransport(internet or httpx.AsyncHTTPTransport(), offline),
        headers={"User-Agent": f"alembra-local-model-gateway/{__version__}"},
    )

    releases = Releases(http, folder / "ollama-latest-release.json", offline=offline)
    store: list[SecretStore] = [secrets] if secrets else []

    def secret_store() -> SecretStore:
        # Chosen on first use: asking the system for its credential store can be slow.
        if not store:
            store.append(default_store(folder / "secrets"))
        return store[0]

    hf_token = HfToken(secret_store, folder / "hf-token-status.json", http)

    async def token_status(online: bool) -> tuple[str | None, float | None]:
        return await hf_token.recheck() if online else hf_token.status()

    doctor = Doctor(
        DoctorContext(
            system=system,
            ollama=ollama,
            ollama_url=settings.ollama_url,
            releases=releases,
            http=http,
            offline=offline,
            hf_token_status=token_status,
        )
    )
    updater = OllamaUpdater(
        system, ollama, releases, http, offline=offline, busy=lambda: bool(state.pulls), log=folder / "ollama.log",
        sleep=sleep,
    )  # fmt: skip
    recommended = RecommendedList(http, folder / "recommended.json")
    hf = HuggingFace(http, auth=hf_token.authorization, picks=recommended.current)
    provider_keys = ProviderKeys(secret_store, folder / "provider-keys-status.json", http)
    return Device(
        folder,
        ollama,
        settings.ollama_url,
        system,
        http,
        state,
        doctor,
        updater,
        hf,
        hf_token,
        sleep,
        provider_keys,
        OpenRouterConnect(provider_keys, http),
    )


def _connect_page(ok: bool, message: str) -> str:
    """The browser tab OpenRouter's callback leaves open."""
    title = "OpenRouter is connected" if ok else "OpenRouter was not connected"
    after = "You can close this tab and return to Alembra." if ok else "Return to Alembra and try again from Settings."
    return f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>{title} · Alembra</title>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>body{{font-family:system-ui,sans-serif;max-width:36rem;margin:15vh auto;padding:0 1.5rem;
color:#1c1b1f;line-height:1.5}}h1{{font-size:1.4rem}}@media(prefers-color-scheme:dark)
{{body{{background:#1c1b1f;color:#e6e1e5}}}}</style></head>
<body><h1>{title}</h1><p>{escape(message)}</p><p>{after}</p></body></html>"""


def _handle_errors(app: FastAPI, ollama_url: str) -> None:
    @app.exception_handler(OfflineLocked)
    async def locked(_: Request, e: OfflineLocked) -> JSONResponse:
        return JSONResponse({"detail": "Offline Lock is on, so nothing leaves this computer."}, status_code=403)

    @app.exception_handler(KeyCheckFailed)
    async def key_check_failed(_: Request, e: KeyCheckFailed) -> JSONResponse:
        return JSONResponse({"detail": str(e)}, status_code=502)

    @app.exception_handler(UnknownProvider)
    async def unknown_provider(_: Request, e: UnknownProvider) -> JSONResponse:
        return JSONResponse({"detail": f"No provider {e}."}, status_code=404)

    @app.exception_handler(TokenCheckFailed)
    async def token_check_failed(_: Request, e: TokenCheckFailed) -> JSONResponse:
        return JSONResponse({"detail": str(e)}, status_code=502)

    @app.exception_handler(HfNotFound)
    async def hf_not_found(_: Request, e: HfNotFound) -> JSONResponse:
        return JSONResponse({"detail": str(e)}, status_code=404)

    @app.exception_handler(HfUnavailable)
    async def hf_unavailable(_: Request, e: HfUnavailable) -> JSONResponse:
        return JSONResponse({"detail": str(e)}, status_code=502)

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


class HfTokenRequest(BaseModel):
    #: Empty removes the stored token.
    token: str


class ProviderKeyRequest(BaseModel):
    #: Empty removes the stored key.
    key: str


class HostedChatRequest(BaseModel):
    """A hosted model's conversation (D124): the model by its OpenRouter ID."""

    model: str
    messages: list[ChatMessage]
    systemPrompt: str | None = None
    temperature: float | None = None
    topP: float | None = None
    maxTokens: int | None = None


class LoadRequest(BaseModel):
    #: Ollama `keep_alive`: `5m`, `30m`, `-1` (kept loaded) or `0`.
    keepAlive: str | None = None


class ChatMessage(BaseModel):
    #: `system`, `user` or `assistant`.
    role: str
    content: str
    #: Base64 images for a model that can see them (D92); older clients send none.
    images: list[str] | None = None


class ChatRequest(BaseModel):
    """The client's conversation (Consultation K7) and the model's settings."""

    messages: list[ChatMessage]
    systemPrompt: str | None = None
    temperature: float | None = None
    contextWindow: int | None = None
    #: Ollama `keep_alive`, as for [LoadRequest].
    keepAlive: str | None = None
    #: Nucleus sampling, and a lower limit on the answer's length, such as a
    #: Distillation Configuration's (D70). Older clients send neither.
    topP: float | None = None
    maxTokens: int | None = None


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
    def status() -> dict[str, str | int]:
        """`OnDeviceService.status`: the Local Model Gateway's version and
        interface level ([API]), and this machine."""
        return {"version": __version__, "api": API, "deviceId": device_id(device.home), "deviceName": device_name()}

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
                except (OllamaControlError, OfflineLocked, httpx.HTTPError, OSError) as e:
                    yield _sse("error", {"message": str(e)})

        return StreamingResponse(events(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})

    @router.put("/hf-token")
    async def set_hf_token(body: HfTokenRequest) -> dict:
        """`OnDeviceService.setHfToken` (B5, D45): validates the token with
        Hugging Face and keeps it in the secret store; an empty one removes
        it. The answer says only whether it was accepted: the token is never
        sent back, and no route returns it."""
        if body.token.strip() and device.state.offline_lock:
            raise OfflineLocked("Offline Lock is on.")
        return {"accepted": await device.hf_token.set(body.token)}

    @router.get("/providers")
    def providers() -> dict:
        """Each hosted-model provider, OpenRouter first, with whether its key
        is set and accepted (D124). No key is ever returned."""
        return {"providers": device.provider_keys.statuses()}

    @router.put("/providers/{provider}/key")
    async def set_provider_key(provider: str, body: ProviderKeyRequest) -> dict:
        """Validates the key with its provider and keeps it in the secret
        store; an empty one removes it. The answer says only whether it was
        accepted."""
        if body.key.strip() and device.state.offline_lock:
            raise OfflineLocked("Offline Lock is on.")
        return {"accepted": await device.provider_keys.set(provider, body.key)}

    @router.post("/providers/openrouter/connect")
    def connect_openrouter(request: Request) -> dict:
        """Starts connecting OpenRouter with OAuth PKCE: the URL to open in the
        browser, and the `state` to ask about. OpenRouter sends the browser
        back to this Gateway, on the port the client reached, which finishes
        the connection; the key never reaches the client."""
        if device.state.offline_lock:
            raise OfflineLocked("Offline Lock is on.")
        port = request.url.port or (443 if request.url.scheme == "https" else 80)
        callback = f"http://localhost:{port}/api/v1/device/providers/openrouter/callback"
        return device.openrouter_connect.start(callback)

    @router.get("/providers/openrouter/connect")
    def openrouter_connect_progress(state: str) -> dict:
        """`waiting`, `connected`, `failed`, `expired` or `unknown`, with a
        message for the user when it ended without a key."""
        return device.openrouter_connect.progress(state)

    @router.get("/providers/openrouter/callback", response_class=HTMLResponse)
    async def openrouter_callback(state: str | None = None, code: str | None = None) -> HTMLResponse:
        """Where OpenRouter sends the browser after the user approves (or
        does not): a page that says whether OpenRouter is connected."""
        if device.state.offline_lock:
            ok, message = False, "Offline Lock is on, so OpenRouter was not connected."
        else:
            ok, message = await device.openrouter_connect.finish(state, code)
        return HTMLResponse(_connect_page(ok, message), status_code=200 if ok else 400)

    @router.get("/hosted/route")
    async def hosted_route(model: str) -> dict:
        """How the hosted model with this OpenRouter ID is reached now:
        `direct` with its provider's key, `openrouter`, or `none`."""
        if device.state.offline_lock:
            raise OfflineLocked("Offline Lock is on.")
        return await device.provider_keys.route(model)

    @router.post("/hosted/chat")
    async def hosted_chat(body: HostedChatRequest) -> StreamingResponse:
        """`GatewayClient.streamCompletion` for hosted models (D124): a
        `route` event, then the answer as for On Device models. Every failure
        is an `error` event."""

        async def events() -> AsyncIterator[bytes]:
            if device.state.offline_lock:
                yield _sse(
                    "error", {"failure": "other", "message": "Offline Lock is on, so hosted models are not reached."}
                )
                return
            async with aclosing(
                hosted_chat_events(
                    device.provider_keys,
                    device.http,
                    body.model,
                    [m.model_dump(exclude_none=True) for m in body.messages],
                    system_prompt=body.systemPrompt,
                    temperature=body.temperature,
                    top_p=body.topP,
                    max_tokens=body.maxTokens,
                )
            ) as answer:
                async for e in answer:
                    yield _sse(e.pop("event"), e)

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
        # Finishes a Hugging Face pull that Ollama gives up on (ollama/ollama#20912).
        completer = HfPullCompleter(ollama, device.http, auth=device.hf_token.authorization)
        progress = pull_with_completion(ollama.pull(body.model), body.model, completer)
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

    @router.post("/models/{name:path}/validate")
    async def validate_model(name: str, body: LoadRequest | None = None) -> dict:
        """`OnDeviceService.validate`: the smoke test and its metrics (step B4).
        It loads the model, which then stays loaded as `keepAlive` says; a
        failed test is a result, not an HTTP error."""
        return await validate(ollama, name, keep_alive=body.keepAlive if body else None)

    @router.post("/models/{name:path}/chat")
    async def chat(name: str, body: ChatRequest) -> StreamingResponse:
        """`GatewayClient.streamCompletion` for On Device models (Consultation
        C2): the answer as server-sent events (`token`, `thinking`, `usage`,
        `error`; see `chat.py`). Every failure is an `error` event. Closing
        the stream stops the model. It works under Offline Lock: nothing
        leaves this machine."""
        sent = ollama_body(
            [m.model_dump(exclude_none=True) for m in body.messages],
            system_prompt=body.systemPrompt,
            temperature=body.temperature,
            context_window=body.contextWindow,
            keep_alive=body.keepAlive,
            top_p=body.topP,
            max_tokens=body.maxTokens,
        )

        async def events() -> AsyncIterator[bytes]:
            async with aclosing(chat_events(ollama, name, sent, ollama_url=device.ollama_url)) as answer:
                async for e in answer:
                    yield _sse(e.pop("event"), e)

        return StreamingResponse(events(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})

    @router.post("/documents/text")
    async def document_text(request: Request) -> dict[str, object]:
        """The text of a PDF the user adds to a turn (D92), sent as the
        request body: `{text, pages}`. 413 when it is too large, 422 when it
        cannot be read. Works under Offline Lock."""
        data = await request.body()
        if len(data) > MAX_PDF_BYTES:
            detail = f"The PDF is larger than {MAX_PDF_BYTES // (1024 * 1024)} MB."
            return JSONResponse({"detail": detail}, status_code=413)  # type: ignore[return-value]
        try:
            return await asyncio.to_thread(pdf_text, data)
        except DocumentError as e:
            return JSONResponse({"detail": str(e)}, status_code=422)  # type: ignore[return-value]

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


def _hf_router(hf: HuggingFace, offline: Callable[[], bool]) -> APIRouter:
    """The Hugging Face catalog (step B3). Under Offline Lock every route is
    refused, cached answers too, as the client expects."""

    def not_locked() -> None:
        if offline():
            raise OfflineLocked("Offline Lock is on.")

    router = APIRouter(prefix="/api/v1/hf", dependencies=[Depends(not_locked)])

    @router.get("/recommended")
    async def recommended() -> list[dict]:
        """`OnDeviceService.recommended`: the curated starter models."""
        return await hf.recommended()

    @router.get("/search")
    async def search(q: str = "", limit: int = 20) -> list[dict]:
        """`OnDeviceService.search`: GGUF repositories, most downloaded first."""
        return await hf.search(q, limit)

    @router.get("/models/{owner}/{repo}/files")
    async def files(owner: str, repo: str) -> list[dict]:
        """`OnDeviceService.files`: quantizations, with sizes and split flags."""
        return await hf.files(f"{owner}/{repo}")

    return router
