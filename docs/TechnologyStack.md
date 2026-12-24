# Technology Stack

| Layer | Technology | Role |
| :--- | :--- | :--- |
| **Client UX** | Flutter (Dart — Windows, macOS, Linux, Web WASM / PWA) | 60/120fps parallel Roster Consultation streaming via browser-safe Fetch SSE, Active Roster toggles, tabbed/grid UX, keyboard-first Refinement. Talks only to the configured Gateway. |
| **Gateway** | LiteLLM + FastAPI; client-side `dio` with a Fetch-based streaming adapter | Single OpenAI-compatible endpoint, running in the Knowledge Cloud, that routes inference across the Model Inventory (Frontier SaaS, Knowledge Cloud LLMs, and On Device Knowledge Cloud models), keeps API keys server-side, handles CORS, and exposes the Preference Store, Long-Term Memory, model-management, and training APIs. On Device Knowledge Cloud models are reached through the Local Model Gateway (D41). |
| **Knowledge Cloud Hosting** | The user's or organization's own **Google Cloud** account (first, and possibly only, target), or Alembra-hosted | Where the Gateway, Preference Store, Long-Term Memory, Training Pipeline, and Knowledge Cloud LLM serving run. The specific Google Cloud services, deployment tooling, and cost controls are open (Q33). |
| **Knowledge Cloud Serving** | vLLM or SGLang on cloud GPU | Serves each Knowledge Cloud LLM behind the Gateway's OpenAI-compatible API, with continuous batching for Shared Knowledge Clouds. |
| **Local Model Gateway** | The same FastAPI codebase ([`gateway/`](../gateway/README.md)), run on the user's machine in device mode (`--device`), bound to loopback only | Serves On Device Knowledge Cloud models: their consultation answers, streamed from Ollama's chat API as server-sent events (Consultation C2), this machine's hardware, the Local Device Doctor, Ollama model management (pull, remove, load, test), and the Hugging Face catalog. Keeps the Hugging Face token in the operating system's credential store (`keyring`), never returning it. Works with no network under Offline Lock, and refuses Hugging Face requests while the lock is on. Packaged with PyInstaller as a standalone program (no Python needed), which the desktop app bundles, starts and stops, and which web users install once as a user service (Linux first); the web app reaches it at `http://127.0.0.1:4001` from alembra.org (CORS, and Chrome's one-time Local Network Access permission, which Chrome asks for only on HTTPS pages), after the user installs it once (D41). The client reaches it with `HttpOnDeviceService` over `dio`: dart:io's client on desktop, the Fetch API in a browser, so pull and update progress stream as server-sent events on both. |
| **On Device Knowledge Cloud** | Ollama on the user's machine | Local GGUF execution and local model lifecycle (discover, pull, configure). How its LLMs are trained (on the local GPU, or in a cloud Knowledge Cloud and exported as GGUF) is open (Q42). |
| **Identity** | Google sign-in (Google Identity Services on web, through `google_sign_in_web`; system browser, loopback redirect and PKCE on desktop) | The only authentication (D49), built in Consultation C3 (`app/lib/data/auth/`). Scopes `openid`, `email`, `profile` and `drive.file`. On desktop the refresh token is kept in the OS credential store (`flutter_secure_storage`; libsecret on Linux); the browser never keeps one. Alembra's OAuth client ids are given to the build with `--dart-define`; a build without them has no sign-in. See [GoogleDrive.md](GoogleDrive.md#signing-in). |
| **Preference Store** | The user's Google Drive, read and written directly by the client (`googleapis`), behind the client `KnowledgeCloudService` interface; a full local copy and outbox on each device (proposed: `sembast`, on IndexedDB on web) | Long-term storage of every consultation, Refinement version, Contribution Record and `(prompt, chosen, rejected)` Preference Pair, as records that are only ever added, in a versioned capture format; identical client code on desktop and web (D50). See [PreferenceStore.md](PreferenceStore.md) and [GoogleDrive.md](GoogleDrive.md). |
| **Training Pipeline** | Python + FastAPI + Unsloth on cloud GPU compute | Continual QLoRA SFT/DPO training of the Knowledge Cloud LLM, the Eval Gate, and promotion of passing checkpoints to serving. Cadence is open (Q34). |
| **Long-Term Memory** | Qdrant or Chroma (behind the Gateway) | Vector index in the Knowledge Cloud for past consultations and imported histories |
| **Configuration Store** | The user's Google Drive (D50), with the same records and local copy as the Preference Store | The configuration that follows the user (Model Inventory definitions, Model Roster and Active Roster selections, settings, governance toggles); device settings stay on the device. Secrets such as provider API keys stay in the Gateway, never in Drive. Document fields: [FirestoreSchema.md](FirestoreSchema.md). The UX review build uses an in-memory mock with the same documents. |

## Day-1 Web-Compatibility Constraints

So that the same Flutter client runs on **Windows, macOS, Linux, and modern web browsers (Flutter Web / WASM PWA)** from Day 1 without rework:

1. **Gateway-Only Backend Access:** Apart from Google sign-in and reading and writing the user's Google Drive (whose REST API supports browsers through CORS), the client never calls Ollama, Frontier SaaS providers, databases, or vector stores directly. Every call goes through the configured Gateway URL, or for On Device Knowledge Cloud models the Local Model Gateway URL (D41); both handle CORS and keep secrets server-side. This also lets the Knowledge Cloud run in any cloud account with no client changes.
2. **Drive-Owned Preference Storage:** All preference storage sits behind clean client repository interfaces backed by the user's Google Drive. Browser storage is never the only lasting copy of the dataset; only changes still waiting in the outbox exist only on the device.
3. **Browser-Safe Parallel Streaming:** Use a Fetch-based streaming adapter for parallel Active Roster SSE streams so tokens render live in every supported browser.

## Initial Support Matrix

| Target | Status |
| :--- | :--- |
| **Chrome (web)** | Primary — thoroughly tested |
| **Linux desktop** | Primary — thoroughly tested |
| Windows, macOS, other browsers | Built from the same codebase; best-effort until promoted to primary |
| **Google Cloud** (Knowledge Clouds) | First, and possibly only, cloud target |
