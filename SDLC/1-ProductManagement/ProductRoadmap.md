# Alembra — Product Roadmap

> **Models change. You retain and build on what you learn.**

## Release Strategy
Alembra is delivered in four progressive phases using `YY.N` release numbering, licensed 100% under **Apache License 2.0**. **Release 27.1 (Day 1)** ships the **AlembraPro** MVP with clean gateway, repository, and streaming abstractions so the exact same Flutter client stays web-compatible from Day 1 and seamlessly powers **AlembraTeam** and **AlembraEnterprise** in Release 27.4.

> **Cross-Platform & Web-Ready UX:** Because Alembra's Flutter client is strictly decoupled from inference, storage, and training, the exact same codebase compiles natively for **Windows, macOS, and Linux** as well as **modern web browsers (WASM / PWA)**. Solo users run **AlembraPro** on the desktop or in a browser against their own GPU backend, while organizations can deploy **AlembraEnterprise** on-prem or in a private VPC and let teams access **AlembraTeam** instantly in a browser with zero desktop installers.

---

## Release 27.1 — Day 1: AlembraPro MVP (Roster Consultation & Preference Engine)
**Goal:** Deliver a fast, daily-driver cross-platform Flutter client (**Windows, macOS, Linux, and modern web browsers via Flutter Web / WASM PWA**) to configure local and frontier models, run parallel Roster Consultations, capture Winners, and review/curate the resulting training dataset.

**Support matrix:** **Chrome** (web) and **Linux desktop** are thoroughly tested release targets; other platforms and browsers are best-effort. **Hardware:** the AlembraPro backend requires a 24 GB NVIDIA GPU (local workstation or remote/cloud server).

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-001** | **Frontier Model Inventory Configuration** | Add, edit, and test frontier LLM providers (Gemini, Claude, OpenAI, etc.) routed through the configured Gateway (LiteLLM/FastAPI, local or remote) to handle CORS and keep API keys server-side; encrypted gateway key configuration; connection health checks; per-model governance toggle (RAG-only vs. training-eligible). These models have `LLM_type` **Frontier**. |
| **EP-002** | **Local Open-Weight Model Inventory Configuration** | Gateway model-management API wrapping Ollama to discover, pull, and configure local GGUF models (identical on desktop and web); per-model parameter presets (temperature, context window, system prompt); live VRAM footprint and quantization visibility. These models have `LLM_type` **On Device**, or **Personal Cloud** when the AlembraPro backend runs on a remote or cloud server. |
| **EP-003** | **Roster Consultation UX & Parallel Execution** | Single prompt composer that fans out concurrent SSE streams through the Gateway to the **Active Roster** using a browser-safe Fetch streaming adapter so tokens render live across desktop and all modern browsers; default **Tabbed View** (`Alt+1..N`) for 3+ models with a one-click **Split-Grid View** toggle; live streaming status, latency, and token counters per model; Active Roster chips color-coded by `LLM_type`. |
| **EP-004** | **Zero-Friction Preference Capture** | One-click or keyboard (`Alt+W`) selection of one or more Winners per consultation turn; automatic background logging through clean client repository interfaces to the backend-owned Preference Store (SQLite behind the Gateway; identical on desktop and web) as structured SFT `(prompt, winner)` and DPO `(prompt, winner, loser)` records. |
| **EP-005** | **Training Data Review & Curation UX** | Dedicated dataset workspace to browse, search, and filter captured preference pairs; inline editing of prompts/responses; approve, exclude, tag, or delete records before training; dataset readiness counters and standard JSONL export. |

---

## Release 27.2 — Day 2: AlembraPro Overnight Distillation Flywheel
**Goal:** Close the loop between daily Roster Consultations and local open-weight model improvement with zero manual ML engineering.

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-006** | **Python Training Daemon & Safe VRAM Handoff** | Local FastAPI/WebSocket daemon bridging Flutter and Unsloth; automatic Ollama weight unloading prior to training; thermal- and power-aware QLoRA SFT + DPO execution on a single GPU; live loss curves and training progress in the Flutter UI. |
| **EP-007** | **Pre-Promotion Regression Eval Gate** | Automated local benchmark suite executed against every newly trained checkpoint to detect catastrophic forgetting; side-by-side score comparison against the active model; automated GGUF export and `ollama create` registration only upon passing the gate. |
| **EP-008** | **Scheduled Orchestration & Rollback** | Configurable overnight or idle-time training triggers (e.g., auto-run every 250 approved pairs); one-click "Train Now" override; versioned local model checkpoints with instant rollback. |

---

## Release 27.3 — Day 3: Long-Term Memory & Base Model Re-Hydration
**Goal:** Make accumulated context and personal judgment completely immune to model churn.

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-009** | **External History Ingestion** | Local importers for Gemini (Google Takeout) and Claude data exports; automated normalization into ShareGPT JSONL; local PII scrubbing and quality filtering prior to indexing or training. |
| **EP-010** | **Local-First RAG Memory Store** | Embedded local vector database (Qdrant/Chroma) indexing past Roster Consultations and imported histories; per-prompt RAG retrieval toggle with inline source citations so any newly loaded model immediately inherits prior context. |
| **EP-011** | **One-Click Base Model Re-Hydration** | Local feed tracking new open-weight model releases compatible with user VRAM; one-click workflow to replay the entire approved SFT + DPO dataset onto a new base model overnight. |

---

## Release 27.4 — Day 4: AlembraTeam, AlembraEnterprise & Outage Readiness
**Goal:** Scale the sovereign flywheel to consultancies and companies, and make fully air-gapped operation a supported mode.

| Epic-ID | Epic | Scope & Key Deliverables |
| :--- | :--- | :--- |
| **EP-012** | **AlembraTeam Lightweight Client Mode (Desktop & Web WASM / PWA)** | Configuration profile for the Flutter client (native desktop or zero-install browser PWA served from `AlembraEnterprise`) that hides local GPU/Ollama modules, runs on standard laptops or any modern browser, syncs approved Roster Consultation pairs upstream to `AlembraEnterprise`, and auto-populates published Team LLM(s) into the user's Model Inventory. |
| **EP-013** | **AlembraEnterprise Aggregation, PII Scrubbing & Stewardship** | Centralized PostgreSQL preference store and curation hub; automated PII and client-entity redaction before weight training; role-based **Data Steward** approval workflow to prevent weight poisoning; RBAC-scoped RAG to isolate client-specific facts from shared weights. |
| **EP-014** | **Team LLM Training & Concurrent Publishing** | Centralized Unsloth/GPU training pipeline triggered on steward-approved organizational datasets; automated publishing of updated Team LLM(s) to high-concurrency serving infrastructure (vLLM / SGLang + LiteLLM gateway). |
| **EP-015** | **Air-Gapped Outage Mode & Parity Analytics** | One-click "Offline Lock" disabling external network calls; offline backup packager for weights and preference databases; blind side-by-side Roster Consultation mode tracking local/Team LLM win rates against frontier models over time. |