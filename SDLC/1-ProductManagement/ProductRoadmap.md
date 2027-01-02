# Alembra — Product Roadmap

> **Models change. You retain and build on what you learn.**

## Release Strategy
Alembra is **one product** delivered in four progressive phases using `YY.N` release numbering, free and source-available under the **Business Source License 1.1 (BSL 1.1)**. Each release adds model categories and capabilities to the same Flutter client; there are no editions.

| Release | Adds | Model categories available |
| :--- | :--- | :--- |
| **27.1** | Roster Consultation & Preference Engine | OpenRouter Models, On Device Knowledge Cloud |
| **27.2** | Personal Knowledge Cloud & Continual Training | + Personal Knowledge Cloud |
| **27.3** | Long-Term Memory & Base Model Re-Hydration | (all of the above) |
| **27.4** | Shared Knowledge Cloud & Outage Readiness | + Shared Knowledge Cloud |

> **Cross-Platform & Web-Ready UX:** Because Alembra's Flutter client is strictly decoupled from inference, storage, and training, the exact same codebase compiles natively for **Windows, macOS, and Linux** as well as **modern web browsers (WASM / PWA)**. Knowledge Clouds run in the user's or organization's own **Google Cloud** account, or as an Alembra-hosted option.

---

## Release 27.1 — Day 1: Roster Consultation & Preference Engine
**Goal:** Deliver a fast, daily-driver cross-platform Flutter client (**Windows, macOS, Linux, and modern web browsers via Flutter Web / WASM PWA**) to configure OpenRouter Models and On Device Knowledge Cloud models, run parallel Roster Consultations, write and capture Refinements, and review and curate the resulting training dataset, ready for the Personal Knowledge Cloud in 27.2.

**Support matrix:** **Chrome** (web) and **Linux desktop** are thoroughly tested release targets; other platforms and browsers are best-effort. **Hardware:** no GPU is required; On Device Knowledge Cloud models need a local GPU sized for the models chosen. Where the 27.1 Gateway runs before a Knowledge Cloud exists is open (Q25).

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-001** | **OpenRouter Model Library Configuration** | Add, edit, and test OpenRouter Model providers (Claude, Gemini, GPT, Muse, etc.) routed through the Local Model Gateway to handle CORS and keep API keys server-side: each model is reached directly with the user's own provider key when it can be, so the provider's credits pay, and otherwise through OpenRouter (D124); provider keys kept in the Gateway's secret store; connection health checks; per-model governance toggle (RAG-only vs. training-eligible); the remote OpenRouter Model catalog ([FrontierModelLibrary.md](../../docs/FrontierModelLibrary.md)). These models have `LLM_type` **OpenRouter Models**. |
| **EP-002** | **On Device Knowledge Cloud Model Library Configuration** | The full lifecycle of local GGUF models in Ollama on the user's machine, planned step by step in [OnDeviceModel_TaskList.md](../3-Construction/OnDeviceModel_TaskList.md): a **Local Device Doctor** that checks the device and gates On Device models when the Local Model Gateway or Ollama is down; finding models among **Recommended** models, a GGUF-only **Hugging Face** search and the **Ollama catalog**, with VRAM fit badges for each quantization; installing with a disk-space pre-flight, an editable name, live progress and **Cancel**; importing models already in Ollama; per-model configuration (temperature, context window, system prompt, keep-alive) with a GPU memory estimate that follows the context window; removing with or without the weights; a smoke test with metrics and capabilities; loaded models and GPU memory; plain-word failures in a Roster Consultation; and license reminders under BYOM Governance. The whole flow, from adding a model to a captured Refinement, works offline under **Offline Lock**. These models have `LLM_type` **On Device Knowledge Cloud**. The client reaches them through the Local Model Gateway on the user's machine, on web and desktop (D41). |
| **EP-003** | **Roster Consultation UX & Parallel Execution** | Single prompt composer that fans out concurrent SSE streams through the Gateway to the **Active Roster** using a browser-safe Fetch streaming adapter so tokens render live across desktop and all modern browsers; default **Tabbed View** (`Alt+1..N`) for 3+ models with a one-click **Split-Grid View** toggle; three kinds of tab: a **Model tab** per Active Roster model, a **Distillation tab** where the **Distillation Model**, any healthy model picked for each turn and recorded with it, compares and analyzes the responses and distills the best elements of each, using one Distillation Configuration with its own Panel 1 view (D70), and writes a **Turn Distillation**: an audit of every response that ends in a standalone **Distilled Response** ([specification](DistillationModelConfigurationDialog.md); D67, D68; when it runs: Q38), and a **Refinement tab** where the user refines it into Refined Knowledge; live streaming status, latency, and token counters per model; Active Roster chips color-coded by model category. |
| **EP-004** | **Zero-Friction Preference Capture** | **Refinement** in the Refinement tab: the user writes their own answer, refined with their own knowledge and judgment: no answer is marked best, and the Refinement can build on the Distillation or not reference it at all; a saved Refinement becomes the turn's training material, and without one the Distilled Response does, unless a RAG-only model such as an OpenRouter Model wrote it (D81); for now a Refinement qualifies unless it is identical to a response or the Distillation; automatic background logging through clean client repository interfaces to the backend-owned Preference Store (identical on desktop and web) as structured SFT `(prompt, refinement)` and DPO `(prompt, chosen, rejected)` records, against every response that finished. |
| **EP-005** | **Training Data Review & Curation UX** | Dedicated dataset workspace to browse, search, and filter captured preference pairs; inline editing of prompts/responses; approve, exclude, tag, or delete records before training; dataset readiness counters (counting Refinements) and standard JSONL export. |

### EP-002 progress and priorities
*As of 2026-12-21.* EP-002 is built in two tracks, in order; both are complete for Linux and Chrome ([OnDeviceModel_TaskList.md](../3-Construction/OnDeviceModel_TaskList.md)). **Track A** builds the whole experience in the Flutter client against sample data, deployed to alembra.org/app for review; **Track B** then builds the real Local Model Gateway and swaps the sample data for it behind the same interface (`OnDeviceService`). Each step is one pull request.

| Priority | Step | Status |
| :--- | :--- | :--- |
| 1 | **A0–A3** Status shapes (D40), the `OnDeviceService` contract and schema, the Local Device Doctor, readiness gating | Done |
| 2 | **A4–A6** Browse Recommended, Hugging Face and the Ollama catalog with fit badges; choose and install; import models already in Ollama | Done |
| 3 | **A7–A9** Modify (name, keep-alive, context-aware GPU estimate); remove with or without the weights; Test connection and the smoke test | Done |
| 4 | **A10** Loaded models and GPU memory: Load and Unload, resident GPU memory in the status bar, a warning when the Active Roster's models must take turns on the GPU | Done |
| 5 | **A11** Plain-word failures in a Roster Consultation, with quick actions | Done |
| 6 | **A12** Governance and license reminders on the BYOM Governance toggle | Done |
| 7 | **A13** End-to-end review under Offline Lock on web and desktop, and the docs sync | Done |
| 8 | **B0–B5** The Local Model Gateway: scaffold, Ollama adapter, the Doctor's real checks (including the Ollama version check and one-click update), Hugging Face proxy, validation endpoint, and the Hugging Face token in its secret store | Done |
| 9 | **B6** The client adapter: the real Local Model Gateway over HTTP, streaming on web and desktop, chosen when one answers; the sample data stays for alembra.org/app | Done |
| 10 | **B7** Packaging for Linux: the Local Model Gateway bundled with the desktop app and started and stopped with it, a one-command install as a user service for the web app, and one version number for both | Done |
| 11 | **B8** Verification on Linux desktop and in Chrome against a real Ollama, and the four bugs it found ([verification](../3-Construction/OnDeviceModel_Verification.md)) | Done |
| 12 | Packaging for macOS (Apple silicon) and Windows: built, smoke tested and installed in CI, bundled with those desktop apps, unsigned | Done |
| 13 | The checks that need a person: the macOS and Windows builds on real machines, Chrome's permission prompt on alembra.org, the install command from a release, and an Ollama update on a real installation; then signing for macOS and Windows | Next |
| 14 | Recommended leaves out models too large for the GPU and those already in the Model Library, and its list is published on alembra.org so it can change without a release, with every release bundling the latest as its fallback | Done |

Alongside the task list, the review build now keeps its sample data between launches, with **Reset sample data** in the command palette, and the Doctor's Simulator can show the states under review, including an Ollama update, low disk space, a failed smoke test and failed On Device answers. Training on the device stays deferred until Q42 is decided.

---

## Release 27.2 — Day 2: Personal Knowledge Cloud & Continual Training
**Goal:** Close the loop between daily Roster Consultations and a hosted LLM of the user's own, with zero manual ML engineering.

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-006** | **Personal Knowledge Cloud Deployment** | Guided deployment of the source-available backend (Gateway, Preference Store, Training Pipeline, serving) into the user's own Google Cloud account; GPU quota and cost checks; the Alembra-hosted alternative (scope in Q31); the Personal Knowledge Cloud LLM appears in the user's Model Library. |
| **EP-007** | **Continual Training Pipeline** | Unsloth QLoRA SFT + DPO training on cloud GPU compute, triggered on a schedule or after enough new approved Refinements (for example, every 250); one-click "Train Now" override; live loss curves and training progress in the Flutter UI; GPU compute released when idle to control cost. |
| **EP-008** | **Pre-Promotion Regression Eval Gate & Rollback** | Automated benchmark suite run against every newly trained checkpoint to detect catastrophic forgetting; side-by-side score comparison against the serving model; promotion to serving only upon passing the gate; versioned checkpoints with instant rollback. |
| **EP-016** | **Consultation Sharing ("Pass the Ball")** | Alembra users share a consultation to pass on new knowledge they have distilled, so associates can learn from it, refine it further and train their own models with it; or to take turns on it, passing it back and forth on a challenging topic: one adds turns and refines them, passes it on, and the other imports it, continues and passes it back (D66). **Standard file format:** a versioned, documented JSON file, `alembra-consultation_<title>.json`, built on the Preference Store's capture format (turns, responses with provenance, the Distillation, Refinement versions) and adding who shared it, when, and who wrote each turn and Refinement; stable consultation and turn IDs, so importing a later copy adds the new turns instead of a duplicate; a published JSON Schema so other tools can read and write it. **Share** in Panel 3 for the selected consultation: save the file locally, or send it by email or text message, with choices of what to include (responses, the Distillation, Refinements) and whether to keep Blind Mode labels; the desktop save dialog and share sheet, and on the web a download or the Web Share API. **Import** in the Panel 2 header of the Consultation view: open an `alembra-consultation_<title>.json` file (file picker, or drag and drop), check it against the schema, preview it (who shared it, the turns and models), then add it to History or merge it into the consultation it continues. **An imported consultation is the importer's own (D80):** it is treated like any of their consultations, with one added attribute, `importedFrom`, recording who shared it (name and email) and when, shown in Panel 2 and the heading; the importer can add turns, add and remove tags, and train their models on it, the sharer's Refinements included; an OpenRouter Model's answer is always reference-only (RAG), in any consultation. The next turn goes to the importer's own Active Roster, and earlier turns carry forward as usual (D51). Open: how email and text messages carry the file, privacy, and turns added by both people at once (Q46). *Progress:* **Share** and **Import** are in place, each opening a dialog that says the feature is not yet implemented and explains its use cases. Works the same on web and desktop. |
| **EP-017** | **Direct Routes through Cloud Platforms** | *Not before April 2027; no rush.* Extends per-model routing (D124) so a frontier model can also be reached through **Google Vertex AI**, **Amazon Bedrock** and **Azure AI Foundry**, where many promotional and committed-spend credits are held: the user connects a cloud account in Settings' **Hosted model keys** (kept only in the Local Model Gateway's secret store, like provider keys); the Gateway lists the models that account can call, maps OpenRouter IDs to the platform's own, and prefers the route the user chooses when more than one reaches a model; **How it's reached** and **Reached** name the platform. Tracked in [Consultation_TaskList.md](../3-Construction/Consultation_TaskList.md) (C14c). |

---

## Release 27.3 — Day 3: Long-Term Memory & Base Model Re-Hydration
**Goal:** Make accumulated context and personal judgment completely immune to model churn.

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-009** | **External History Ingestion** | Importers for Gemini (Google Takeout) and Claude data exports; automated normalization into ShareGPT JSONL; PII scrubbing and quality filtering prior to indexing or training. |
| **EP-010** | **RAG Memory Store** | Vector database (Qdrant/Chroma) in the Knowledge Cloud indexing past Roster Consultations and imported histories; per-prompt RAG retrieval toggle with inline source citations so any newly loaded model immediately inherits prior context. |
| **EP-011** | **One-Click Base Model Re-Hydration** | Feed tracking new open-weight model releases suitable for the Knowledge Cloud; one-click workflow to replay the entire approved SFT + DPO dataset onto a new base model. |

---

## Release 27.4 — Day 4: Shared Knowledge Cloud & Outage Readiness
**Goal:** Extend the flywheel to teams and organizations, and make working without a network a supported mode.

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-012** | **Shared Knowledge Cloud Membership** | Create a Shared Knowledge Cloud in an organization's Google Cloud account (or Alembra-hosted); invite and remove members; each member's Roster Consultations contribute according to the rules decided in Q35; the shared LLM appears automatically in every member's Model Library. |
| **EP-013** | **Shared Knowledge Cloud Guardrails** | *Scope to be decided (Q35).* Candidates: centralized Preference Store and curation hub; automated PII and client-entity redaction before shared training; a **Data Steward** approval workflow or role-weighted voting to prevent weight poisoning; access-controlled RAG that keeps client-specific facts out of shared weights. |
| **EP-014** | **Shared Training & Concurrent Serving** | Continual training of the shared LLM on approved organizational data; serving on high-concurrency infrastructure (vLLM / SGLang behind the Gateway). |
| **EP-015** | **Outage Readiness & Parity Analytics** | One-click **Offline Lock** that disables external network calls so only On Device Knowledge Cloud models are consulted; export of Knowledge Cloud weights and preference data for backup and, if Q36 allows, for running On Device Knowledge Cloud; blind side-by-side Roster Consultation mode tracking Knowledge Cloud LLM win rates against OpenRouter Models over time. |
