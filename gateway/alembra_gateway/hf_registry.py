"""Finishes a Hugging Face pull that Ollama gave up on.

Ollama 0.40.25 and 0.40.26 stop some `hf.co` pulls with `http: no Location
header in response` after the main GGUF has downloaded: Hugging Face serves a
small file, such as the repository's `system` prompt, without the redirect that
Ollama's downloader expects (ollama/ollama#20912). The Gateway then does what
the pull would have done: it reads the same manifest, fetches each file Ollama
lacks, checks it against its SHA-256 digest, hands it to Ollama, and creates the
model under the name that was pulled, so nothing else changes for the client.
"""

from __future__ import annotations

import hashlib
import json
import re
import tempfile
from collections.abc import AsyncIterator, Callable
from contextlib import aclosing
from typing import Any

import httpx

from .ollama import OllamaClient, OllamaError, OllamaUnavailable

#: Ollama's message for the failure this module works around.
NO_LOCATION = "no Location header in response"

REGISTRY = "https://huggingface.co/v2"
MANIFEST_TYPES = "application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.manifest.v1+json"

MODEL = "application/vnd.ollama.image.model"
PROJECTOR = "application/vnd.ollama.image.projector"
TEMPLATE = "application/vnd.ollama.image.template"
SYSTEM = "application/vnd.ollama.image.system"
PARAMS = "application/vnd.ollama.image.params"
LICENSE = "application/vnd.ollama.image.license"
#: Read as text, so no larger than this.
TEXT_LIMIT = 1 << 20

_NAME = re.compile(r"^(?:hf\.co|huggingface\.co)/(?P<repo>[^/:\s]+/[^/:\s]+)(?::(?P<tag>[^/\s]+))?$")
_DIGEST = re.compile(r"^sha256:[0-9a-f]{64}$")


class CompletionFailed(Exception):
    """The pull could not be finished this way either."""


def repo_and_tag(name: str) -> tuple[str, str] | None:
    """`(owner/repo, tag)` of a Hugging Face model name, or None for any other."""
    m = _NAME.match(name)
    return (m["repo"], m["tag"] or "latest") if m else None


def needs_completion(name: str, error: Exception) -> bool:
    return isinstance(error, OllamaError) and NO_LOCATION in str(error) and repo_and_tag(name) is not None


class HfPullCompleter:
    def __init__(
        self,
        ollama: OllamaClient,
        http: httpx.AsyncClient,
        auth: Callable[[], dict[str, str]] = dict,
    ) -> None:
        self._ollama = ollama
        self._http = http
        #: The Hugging Face token's header, when one is set, for gated repositories.
        #: httpx drops it on a redirect to another host, such as the file CDN.
        self._auth = auth

    async def complete(self, name: str) -> AsyncIterator[dict[str, Any]]:
        """Finishes pulling [name], yielding `PullProgress`, the last one `done`."""
        parsed = repo_and_tag(name)
        if parsed is None:
            raise CompletionFailed(f"{name} is not a Hugging Face model.")
        repo, tag = parsed
        layers = await self._manifest(repo, tag)
        total = sum(int(layer.get("size", 0)) for layer in layers)
        done = 0
        body: dict[str, Any] = {"model": name, "files": {}}
        for i, layer in enumerate(layers):
            digest, kind, size = layer["digest"], layer.get("mediaType", ""), int(layer.get("size", 0))
            if kind in (MODEL, PROJECTOR):
                if not await self._ollama.has_blob(digest):
                    async for got in self._copy(repo, digest):
                        yield {"phase": "downloading", "completedBytes": done + got, "totalBytes": total}
                body["files"][f"{'projector' if kind == PROJECTOR else 'model'}-{i}.gguf"] = digest
            elif kind in (TEMPLATE, SYSTEM, PARAMS, LICENSE):
                if size > TEXT_LIMIT:
                    raise CompletionFailed(f"The model's {kind.rsplit('.', 1)[-1]} file is too large to read.")
                text = await self._text(repo, digest)
                if kind == TEMPLATE:
                    body["template"] = text
                elif kind == SYSTEM:
                    body["system"] = text
                elif kind == LICENSE:
                    body["license"] = text
                else:
                    try:
                        body["parameters"] = json.loads(text)
                    except ValueError as e:
                        raise CompletionFailed("The model's parameters file is not valid JSON.") from e
            done += size
            yield {"phase": "downloading", "completedBytes": done, "totalBytes": total}
        if not body["files"]:
            raise CompletionFailed("The model's manifest lists no GGUF file.")
        yield {"phase": "verifying", "completedBytes": total, "totalBytes": total}
        await self._ollama.create(body)
        yield {"phase": "done", "completedBytes": total, "totalBytes": total}

    async def _get(self, url: str, headers: dict[str, str] | None = None) -> httpx.Response:
        try:
            r = await self._http.get(
                url, headers={**self._auth(), **(headers or {})}, follow_redirects=True, timeout=60
            )
        except httpx.TransportError as e:
            raise CompletionFailed(f"Hugging Face did not answer: {e}") from e
        if r.status_code >= 400:
            raise CompletionFailed(f"Hugging Face answered {r.status_code} for {url}.")
        return r

    async def _manifest(self, repo: str, tag: str) -> list[dict[str, Any]]:
        r = await self._get(f"{REGISTRY}/{repo}/manifests/{tag}", {"Accept": MANIFEST_TYPES})
        try:
            layers = r.json()["layers"]
        except (ValueError, KeyError, TypeError) as e:
            raise CompletionFailed("Hugging Face sent a manifest Alembra cannot read.") from e
        for layer in layers:
            if not isinstance(layer, dict) or not _DIGEST.match(str(layer.get("digest", ""))):
                raise CompletionFailed("Hugging Face sent a manifest with an invalid file digest.")
        return layers

    async def _text(self, repo: str, digest: str) -> str:
        data = (await self._get(f"{REGISTRY}/{repo}/blobs/{digest}")).content
        if "sha256:" + hashlib.sha256(data).hexdigest() != digest:
            raise CompletionFailed("A file from Hugging Face did not match its digest.")
        return data.decode("utf-8", errors="replace")

    async def _copy(self, repo: str, digest: str) -> AsyncIterator[int]:
        """Downloads a file Ollama lacks, checks it, and hands it to Ollama,
        yielding the bytes downloaded so far."""
        url = f"{REGISTRY}/{repo}/blobs/{digest}"
        sha = hashlib.sha256()
        got = 0
        with tempfile.TemporaryFile() as spool:
            try:
                async with self._http.stream(
                    "GET", url, headers=self._auth(), follow_redirects=True, timeout=httpx.Timeout(60, read=300)
                ) as r:
                    if r.status_code >= 400:
                        raise CompletionFailed(f"Hugging Face answered {r.status_code} for {url}.")
                    async with aclosing(r.aiter_bytes(1 << 20)) as chunks:
                        async for chunk in chunks:
                            sha.update(chunk)
                            spool.write(chunk)
                            got += len(chunk)
                            yield got
            except httpx.TransportError as e:
                raise CompletionFailed(f"Hugging Face did not answer: {e}") from e
            if "sha256:" + sha.hexdigest() != digest:
                raise CompletionFailed("A file from Hugging Face did not match its digest.")
            spool.seek(0)

            async def read() -> AsyncIterator[bytes]:
                while chunk := spool.read(1 << 20):
                    yield chunk

            await self._ollama.push_blob(digest, read())


async def pull_with_completion(
    pulling: AsyncIterator[dict[str, Any]], name: str, completer: HfPullCompleter
) -> AsyncIterator[dict[str, Any]]:
    """Yields [pulling]'s progress; when Ollama stops with the known Hugging Face
    failure, finishes the pull with [completer]. If that fails too, Ollama's
    error stands, with why the second try failed."""
    try:
        async with aclosing(pulling) as progress:  # type: ignore[type-var]
            async for p in progress:
                yield p
        return
    except OllamaError as e:
        if not needs_completion(name, e):
            raise
        original = e
    try:
        async with aclosing(completer.complete(name)) as progress:
            async for p in progress:
                yield p
    except (CompletionFailed, OllamaError, OllamaUnavailable) as e:
        raise OllamaError(f"{original} (finishing it from Hugging Face failed too: {e})") from e
