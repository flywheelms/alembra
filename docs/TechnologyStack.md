# Technology Stack

| Layer | Technology | Role |
| :--- | :--- | :--- |
| **Client UX** | Flutter (Dart — Windows, macOS, Linux, Web WASM / PWA) | 60/120fps parallel Roster Consultation streaming via browser-safe Fetch SSE, Active Roster toggles, tabbed/grid UX, keyboard-first Refinement. Talks only to the configured Gateway. |
| **Gateway** | LiteLLM + FastAPI; client-side `dio` with a Fetch-based streaming adapter | Single OpenAI-compatible endpoint, running in the Knowledge Cloud, that routes inference across the Model Inventory (Frontier SaaS, Knowledge Cloud LLMs, and On Device Knowledge Cloud models), keeps API keys server-side, handles CORS, and exposes the Preference Store, Long-Term Memory, model-management, and training APIs. On Device Knowledge Cloud models are reached through the Local Model Gateway (D41). |
| **Knowledge Cloud Hosting** | The user's or organization's own **Google Cloud** account (first, and possibly only, target), or Alembra-hosted | Where the Gateway, Preference Store, Long-Term Memory, Training Pipeline, and Knowledge Cloud LLM serving run. The specific Google Cloud services, deployment tooling, and cost controls are open (Q33). |
| **Knowledge Cloud Serving** | vLLM or SGLang on cloud GPU | Serves each Knowledge Cloud LLM behind the Gateway's OpenAI-compatible API, with continuous batching for Shared Knowledge Clouds. |
| **Local Model Gateway** | The same FastAPI codebase ([`gateway/`](../gateway/README.md)), run on the user's machine in device mode (`--device`), bound to loopback only | Serves On Device Knowledge Cloud models: this machine's hardware, the Local Device Doctor, Ollama model management (pull, remove, load, test), and the Hugging Face catalog. Keeps the Hugging Face token in the operating system's credential store (`keyring`), never returning it. Works with no network under Offline Lock, and refuses Hugging Face requests while the lock is on. Packaged with PyInstaller as a standalone program (no Python needed), which the desktop app bundles, starts and stops, and which web users install once as a user service (Linux first); the web app reaches it at `http://127.0.0.1:4001` from alembra.org (CORS, and Chrome's one-time Local Network Access permission, which Chrome asks for only on HTTPS pages), after the user installs it once (D41). The client reaches it with `HttpOnDeviceService` over `dio`: dart:io's client on desktop, the Fetch API in a browser, so pull and update progress stream as server-sent events on both. |
| **On Device Knowledge Cloud** | Ollama on the user's machine | Local GGUF execution and local model lifecycle (discover, pull, configure). How its LLMs are trained (on the local GPU, or in a cloud Knowledge Cloud and exported as GGUF) is open (Q42). |
| **Preference Store** | Client `KnowledgeCloudService` interface → the Knowledge Cloud's API → its database: in 27.1 the On Device Knowledge Cloud's, run by the Local Model Gateway; a Personal Knowledge Cloud's later (its database product is part of Q33) | Backend-owned, long-term storage of every consultation, Refinement version, Contribution Record and `(prompt, chosen, rejected)` Preference Pair, in a versioned capture format; identical client code on desktop and web. See [PreferenceStore.md](PreferenceStore.md). |
| **Training Pipeline** | Python + FastAPI + Unsloth on cloud GPU compute | Continual QLoRA SFT/DPO training of the Knowledge Cloud LLM, the Eval Gate, and promotion of passing checkpoints to serving. Cadence is open (Q34). |
| **Long-Term Memory** | Qdrant or Chroma (behind the Gateway) | Vector index in the Knowledge Cloud for past consultations and imported histories |
| **Configuration Store** | Firestore | All configuration data (Model Inventory definitions, Model Roster and Active Roster selections, user and UI settings, governance toggles). Secrets such as provider API keys stay in the Gateway, never in Firestore. Document layout: [FirestoreSchema.md](FirestoreSchema.md). The UX review build uses an in-memory mock of Firestore with the same documents. Offline and air-gapped behavior is an open question; see [OutstandingQuestions.md](OutstandingQuestions.md). |

## Day-1 Web-Compatibility Constraints

So that the same Flutter client runs on **Windows, macOS, Linux, and modern web browsers (Flutter Web / WASM PWA)** from Day 1 without rework:

1. **Gateway-Only Backend Access:** Apart from reading and writing configuration in Firestore (whose Flutter SDK supports web), the client never calls Ollama, Frontier SaaS providers, databases, or vector stores directly. Every call goes through the configured Gateway URL, or for On Device Knowledge Cloud models the Local Model Gateway URL (D41); both handle CORS and keep secrets server-side. This also lets the Knowledge Cloud run in any cloud account with no client changes.
2. **Backend-Owned Preference Storage:** All preference storage sits behind clean client repository interfaces backed by the Gateway API. Browser storage is never the only copy of the dataset.
3. **Browser-Safe Parallel Streaming:** Use a Fetch-based streaming adapter for parallel Active Roster SSE streams so tokens render live in every supported browser.

## Initial Support Matrix

| Target | Status |
| :--- | :--- |
| **Chrome (web)** | Primary — thoroughly tested |
| **Linux desktop** | Primary — thoroughly tested |
| Windows, macOS, other browsers | Built from the same codebase; best-effort until promoted to primary |
| **Google Cloud** (Knowledge Clouds) | First, and possibly only, cloud target |
