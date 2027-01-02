# Alembra Gateway

The Python backend the Flutter client talks to (FastAPI). It runs in two modes from one codebase ([docs/TechnologyStack.md](../docs/TechnologyStack.md)):

* **Gateway** (default, port 4000): the Knowledge Cloud's single endpoint. Not built yet.
* **Local Model Gateway** (`--device`, port 4001): runs on the user's machine and serves On Device Knowledge Cloud models: this machine's hardware, the Local Device Doctor, Ollama and the Hugging Face catalog (D41). It is built step by step in [OnDeviceModel_TaskList.md](../SDLC/3-Construction/OnDeviceModel_TaskList.md), Track B, behind the client's `OnDeviceService` contract ([docs/HuggingFace_Integration.md](../docs/HuggingFace_Integration.md#5-local-model-gateway-api)).

**Status:** device mode serves these routes, and the client uses them whenever a Local Model Gateway answers; `GET /healthz` works in both modes. Since Consultation C2, On Device models answer consultations through the chat route.

| Route | What it does |
| :--- | :--- |
| `GET /api/v1/device` | Version, interface level (`api`, see below), and this machine's id and name |
| `GET /api/v1/device/models` | Every model in Ollama, with its size, quantization, parameter size, family, KV cache per token, longest context and capabilities (such as `vision`) |
| `POST /api/v1/device/models/pull` | `{"model": "…"}`. Progress as server-sent events (`progress`, then `error` if it fails); closing the stream cancels the pull, and Ollama resumes it next time. A model that does not exist is a 404. When Ollama stops an `hf.co` pull with `http: no Location header in response` (ollama/ollama#20912), the Gateway finishes it from Hugging Face's registry: missing files are downloaded, checked against their SHA-256 digests, given to Ollama and the model created under the pulled name |
| `DELETE /api/v1/device/models/{name}` | Deletes the weights |
| `GET /api/v1/device/ps` | Models in memory, with GPU memory and when each unloads if idle (none when kept loaded) |
| `POST /api/v1/device/models/{name}/load` | Optional `{"keepAlive": "5m"}` (`30m`, `-1` to keep it loaded, `0`) |
| `POST /api/v1/device/documents/text` | A PDF's text, from the request body (`application/pdf`, up to 20 MB): `{"text", "pages"}`, read with `pypdf` (D92). 413 when too large, 422 when it is not a PDF or is protected with a password. Works under Offline Lock |
| `POST /api/v1/device/models/{name}/unload` | Answers once Ollama no longer lists the model: Ollama answers an unload a moment before the model leaves `/api/ps` |
| `POST /api/v1/device/models/{name}/validate` | The smoke test: in Ollama, streams, stops cleanly, complete; load time, time to first token, tokens per second, GPU memory (`loadTimeMs`, `timeToFirstTokenMs`, `tokensPerSecond`, `residentVramGb`); capabilities. Loads the model; with `{"keepAlive": "30m"}` (or `-1`, `0`) it then stays loaded that long when idle, else Ollama's default. A failed test is a 200 with an `error` |
| `POST /api/v1/device/models/{name}/chat` | A consultation answer (Consultation C2). `{"messages": [{"role": "user", "content": "…", "images": ["<base64>"]}, …], "systemPrompt", "temperature", "topP", "maxTokens", "contextWindow", "keepAlive"}` (all but `messages` optional; `maxTokens` lowers the 8,192-token limit, as the Distillation Configuration's output budget does, and never raises it). Server-sent events: `token` (`text`), `thinking` (a thinking model's reasoning, kept apart), `usage` when Ollama finishes (`promptTokens`, `tokens`, `loadMs`, `promptMs`, `evalMs`, `totalMs`, `tokensPerSecond`, `doneReason`), or `error` (`failure`: `outOfMemory`, `timeout`, `template` or `other`, and `message`). Every failure is an event, never an HTTP error. An answer is stopped as a `template` failure when a chat-template marker appears in it or it runs past 8,192 tokens (an answer cut off by a lower `maxTokens` is an `other` failure that names the limit); a model that sends nothing within 5 minutes is a `timeout`. Closing the stream stops the model. Works under Offline Lock |
| `GET /api/v1/device/hardware` | OS, processor, cores, RAM, GPU and its memory (or Apple unified memory), free disk space where Ollama keeps models |
| `GET /api/v1/device/doctor` | Every Local Device Doctor check: status, measured value, message, fix, and for Ollama a newer release |
| `POST /api/v1/device/doctor/{checkId}` | One check, run again |
| `PUT /api/v1/device/offline-lock` | `{"on": true}`: nothing leaves this machine; pulls, updates and the update lookup are refused, the Hub check is skipped |
| `POST /api/v1/device/ollama/start` | Starts Ollama as this user. A Linux system service needs `sudo`, so the answer is a 409 with the command to copy |
| `POST /api/v1/device/ollama/update` | Progress as server-sent events: downloading (Ollama keeps running), stopping, installing, starting, done; or an `error` event, with the old version running again |
| `GET /api/v1/device/ollama/public-key` | The key Ollama signs private-repository pulls with |
| `GET /api/v1/device/providers` | Each hosted-model provider, OpenRouter first (`openrouter`, `anthropic`, `openai`, `google`, `mistral`): `label`, `keyUrl`, `status` (`set`, `rejected` or null) and `checkedAt`. Never a key (D124) |
| `PUT /api/v1/device/providers/{id}/key` | `{"key": "…"}`: checked with the provider (its model list; OpenRouter's `/api/v1/key`) and kept if accepted; a refused key does not replace one that works; `""` removes it. `{"accepted": true}` or `false`. Refused under Offline Lock |
| `GET /api/v1/device/hosted/route?model=` | How the hosted model with this OpenRouter ID is reached now: `direct` with its provider's key (`model` is the provider's own ID, matched from the account's model list), `openrouter` (with a `note` when a provider key is set but its account doesn't list the model), or `none` with a `reason`. Refused under Offline Lock |
| `POST /api/v1/device/providers/openrouter/connect` | Starts connecting OpenRouter with OAuth PKCE (D124): `{"url", "state"}`. `url` is OpenRouter's authorization page, whose callback is this Gateway on `localhost` and the port the client reached. 403 under Offline Lock |
| `GET /api/v1/device/providers/openrouter/connect?state=` | How that connection is going: `{"status": "waiting" \| "connected" \| "failed" \| "expired" \| "unknown", "message"}`. A connection waits 10 minutes, as long as OpenRouter's code lasts |
| `GET /api/v1/device/providers/openrouter/callback?code=&state=` | Where OpenRouter sends the browser back: matches `state`, exchanges the code and verifier for a key (`POST https://openrouter.ai/api/v1/auth/keys`), checks it and keeps it like a pasted key, and answers a short page saying whether OpenRouter is connected. The key never reaches the client |
| `POST /api/v1/device/hosted/chat` | A hosted model's answer: `{"model": "<OpenRouter ID>", "messages", "systemPrompt", "temperature", "topP", "maxTokens"}`. A `route` event, then the events of `/models/{name}/chat` (`token`, `thinking`, `usage`, `error`; `usage` also has `cost`, the US dollars OpenRouter charged, or null when reached directly). Through OpenRouter, a model its catalog says reasons by default gets up to 16,384 tokens past `maxTokens`, since OpenRouter counts reasoning toward the limit. All through the provider's OpenAI-compatible endpoint. Every failure (no key, a refused key, no credit, rate limits, Offline Lock) is an `error` event |
| `PUT /api/v1/device/hf-token` | `{"token": "hf_…"}`: checked with Hugging Face and kept if accepted; `""` removes it. Answers `{"accepted": true}` or `false`; the token is never sent back |
| `GET /api/v1/hf/recommended` | The curated starter models, with downloads, date and license from Hugging Face. The list is [data/recommended.json](alembra_gateway/data/recommended.json); the site publishes it at `https://alembra.org/local-model-gateway/recommended.json`, and the Gateway uses the highest `version` among that copy (checked every 6 hours, 5 minutes after a failure), the last one it downloaded (`recommended.json` in its config folder) and its own |
| `GET /api/v1/hf/search?q=&limit=` | GGUF repositories, most downloaded first |
| `GET /api/v1/hf/models/{owner}/{repo}/files` | Quantizations, with sizes and split flags (Ollama cannot pull split GGUFs) |

To change the Recommended list, edit `data/recommended.json`, bump its `version`, and merge to main: the site publishes it, and every Gateway picks it up within 6 hours. A copy with a lower `version` than a Gateway's own is ignored, so a new release never goes back to an older list. Before packaging, CI runs `packaging/refresh_recommended.py`, which bundles the published list when its `version` is higher than the commit's, so every release ships the latest list as its fallback, even one tagged on an older commit. If alembra.org cannot be reached, the build keeps the commit's list and shows a warning.

Under Offline Lock nothing leaves the machine: every request to the internet is refused before it is sent, and the `/api/v1/hf` routes answer 403.

Names may hold slashes, as in `hf.co/unsloth/phi-4-GGUF:Q4_K_M`. While Ollama does not answer, every Ollama route returns 503.

## Run it

Python 3.11 or later:

```bash
cd gateway
python3 -m venv .venv
.venv/bin/pip install -e '.[dev]'
.venv/bin/alembra-gateway --device        # the Local Model Gateway, at http://127.0.0.1:4001
curl http://127.0.0.1:4001/api/v1/device
```

| Option | Default | |
| :--- | :--- | :--- |
| `--device` | off | Run as the Local Model Gateway |
| `--host` | `127.0.0.1` | Loopback only. Another address needs `--allow-remote`, and device mode refuses it |
| `--port` | 4000, or 4001 with `--device` | `0` for any free port |
| `--port-fallback` | off | If the port is taken, listen on a free one |
| `--parent-pid` | | Exit when this process exits (the desktop app that started it) |
| `--ollama-url` | `http://127.0.0.1:11434` | This machine's Ollama |
| `--allow-origin` | | Another web origin to allow (repeatable) |
| `--version` | | Print the version and exit |

Once it listens it prints its URL on one line, such as `ALEMBRA_LOCAL_MODEL_GATEWAY_URL=http://127.0.0.1:4001`, which is how the desktop app learns the port it got.

The device id is made once and kept in `~/.config/alembra/local-model-gateway/device-id` (on macOS under `~/Library/Application Support`, on Windows under `%APPDATA%`); set `ALEMBRA_GATEWAY_HOME` to keep it elsewhere.

## Updating Ollama

`POST /api/v1/device/ollama/update` installs the latest release from GitHub after checking its SHA-256 against the release's `sha256sum.txt`:

* **Linux:** one `pkexec` prompt for the password. A script moves the old Ollama aside, unpacks the release into the same prefix (`/usr/local` for the official installer), checks that the new one runs (and, for the systemd service, answers), and puts the old one back if anything fails. Needs `zstd`.
* **macOS:** quits the Ollama app, replaces `/Applications/Ollama.app`, and opens it; the old app comes back if the new one does not answer.
* **Windows:** quits Ollama and runs `OllamaSetup.exe /VERYSILENT`, which rolls itself back if it fails.

The update itself has not yet been run against a real installation; that is step B8.

## Secrets

The Hugging Face token (D45) is kept in the operating system's credential store through [`keyring`](https://pypi.org/project/keyring/): Secret Service (GNOME Keyring, KWallet) on Linux, the Keychain on macOS, Credential Manager on Windows, under the service name `alembra-local-model-gateway`. Where none works, as on a headless Linux machine, it is kept in `secrets/` in the Gateway's folder, readable only by this user. Beside it, `hf-token-status.json` holds only whether the token was accepted and when. No route returns the token. Hosted-model keys (D124) are kept the same way, as `provider-key-<id>`, with `provider-keys-status.json` beside them.

## Packaging

`packaging/build.py` packages the Local Model Gateway with PyInstaller as a standalone program, so the user's machine needs no Python (step B7):

```bash
.venv/bin/pip install -e '.[package]'
.venv/bin/python packaging/build.py --archive
```

A desktop build of the app copies whatever `dist/` holds, so package again after changing the Gateway, then build the app again. `bin/alembra.sh` does both: it packages again first whenever the Gateway's source is newer than `dist/`.

**Interface level.** `GET /api/v1/device` reports `api`, the interface this Local Model Gateway offers (`API` in `alembra_gateway/__init__.py`). Raise it, and `localModelGatewayApi` in `app/lib/version.dart` with it, whenever the client comes to need a route or field an older Local Model Gateway lacks. A Local Model Gateway that reports a lower level, or none (one from before Consultation C2, which has no chat route), fails the Doctor's Local Model Gateway check, and the app explains in a modal how to update it. That depends on where it came from: the bundle of a build from source (package it again and build the app again), the bundle of a release (install Alembra again), or one installed on its own (run the install command again). A higher level warns that Alembra needs updating. Unlike the version, the level is known in a build from source, which does not know its own version and so does not compare releases.

It writes `dist/alembra-local-model-gateway/`, a program of that name with its libraries (about 50 MB; always in device mode), and with `--archive` the standalone download `dist/alembra-local-model-gateway-<os>-<arch>.tar.gz` (`linux-x64`, `macos-arm64`; on Windows `windows-x64.zip`) with its `.sha256`. PyInstaller does not cross-compile, so each system's program is built on that system. On Windows it is a windowed program, so starting it at sign-in or from the app opens no console window; started without pipes, its output goes to `local-model-gateway.log` in its settings folder. The version comes from the git tag (`git describe`), as the client's does, so a release's client and Local Model Gateway carry one version number; a source checkout is `0.1.0`, as in `app/pubspec.yaml` (a test keeps them in step).

* **Desktop:** when `dist/alembra-local-model-gateway/` exists, the Linux and Windows builds bundle it in `lib/` beside the app ([app/linux/CMakeLists.txt](../app/linux/CMakeLists.txt), [app/windows/CMakeLists.txt](../app/windows/CMakeLists.txt)); CI copies it into the macOS app's `Contents/Resources` and signs the app again (ad hoc). The app starts it when it opens, unless a Local Model Gateway already answers at the URL in Settings, with `--port 4001 --port-fallback --parent-pid <the app>`, uses the URL it reports, and stops it when it closes; should the app be killed, it exits within a second on its own.
* **Web:** the install scripts, served beside the install page ([install/index.html](install/index.html)) at `https://alembra.org/local-model-gateway/`, download the latest release's archive for this system, check its SHA-256, install it for this user only and start it at login. No root or administrator. Run one again to update; each has an uninstall option.
  * [install/install.sh](install/install.sh), Linux (x86_64) and macOS (Apple silicon): on Linux in `~/.local/share/alembra/local-model-gateway`, as the systemd user service `alembra-local-model-gateway`; on macOS in `~/Library/Application Support/alembra/local-model-gateway-program`, as the LaunchAgent `ai.alembra.local-model-gateway` (log in `~/Library/Logs/Alembra`). `sh -s -- --uninstall` removes it.
  * [install/install.ps1](install/install.ps1), Windows (x64, or Arm running x64): `irm https://alembra.org/local-model-gateway/install.ps1 | iex` installs it in `%LOCALAPPDATA%\Alembra\local-model-gateway` and registers the scheduled task *Alembra Local Model Gateway*, run at sign-in; `-Uninstall` removes it.

CI packages it on Ubuntu 22.04 (so it runs on older glibc too), macOS 15 (Apple silicon) and Windows Server 2025, starts each packaged program as a smoke test, installs and removes it with that system's install script, bundles it into that system's desktop build, starts each macOS and Windows app to check that it starts its Local Model Gateway and that the Gateway exits when the app is killed, and attaches the archives and their checksums to each release ([.github/workflows/app.yml](../.github/workflows/app.yml)). The Gateway's tests also run on macOS and Windows ([.github/workflows/gateway.yml](../.github/workflows/gateway.yml)). No macOS job runs for pull requests, only on main and for releases, since macOS runners are often unavailable and a job that never gets one blocks the pull request. The macOS and Windows builds are not signed yet: installed with the scripts they run without a warning, but a download by hand meets Gatekeeper or SmartScreen.

## Web access

The web app at `https://alembra.org` reaches the Local Model Gateway on `127.0.0.1`:

* **CORS** allows `https://alembra.org`, `https://www.alembra.org`, and local builds on `http://localhost`, `http://127.0.0.1` or `http://[::1]` at any port.
* **Chrome's Local Network Access:** the first time alembra.org reaches the Local Model Gateway, Chrome asks the user to allow access to this device (the loopback network permission). Chrome asks only on HTTPS pages; a local build on `http://localhost` is not a public site and is not asked. The user can change the choice in Chrome's site settings. The deprecated Private Network Access preflight (`Access-Control-Request-Private-Network`) is still answered, for older Chrome releases.
* **DNS rebinding:** bound to loopback, the Gateway answers only requests addressed to `127.0.0.1`, `localhost` or `[::1]`.

## Check it

```bash
.venv/bin/ruff format --check .
.venv/bin/ruff check .
.venv/bin/pytest
```

CI runs the same steps on every pull request that changes `gateway/` ([.github/workflows/gateway.yml](../.github/workflows/gateway.yml)).
