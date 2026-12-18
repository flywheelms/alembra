# Alembra — Product Vision

> **Models change. You retain and build on what you learn.**

## 1. The Problem
Today’s AI landscape forces individuals and organizations into an unsustainable trade-off:
* **Cloud Dependency & Fragility:** Relying solely on frontier cloud APIs exposes critical workflows to outages, rate limits, pricing shifts, and data lock-in.
* **The Local AI & Hardware Gap:** Local chat UIs and local GPU fine-tuning pipelines live in completely separate worlds. Furthermore, most professionals and teams do not have high-VRAM workstations on every desk to train models locally.
* **Fragmented Organizational Knowledge:** Across a company or consultancy, team members use different frontier models (Gemini, Claude, OpenAI) with no shared memory of what worked. When an employee leaves—or when a new base model drops—their accumulated prompts, reasoning standards, and institutional judgment vanish.

## 2. The Vision
**Alembra** is a 100% open-source (Apache 2.0), sovereign AI ecosystem that turns everyday prompting into permanent, continuously improving intelligence—both for solo power users and entire organizations.

Alembra decouples accumulated knowledge and judgment from any single set of model weights. Every daily **Roster Consultation** becomes a zero-friction training signal, ensuring that when the network goes down, when team members rotate, or when a superior open-weight model is released, your sovereign AI remains sharp, personalized, and completely under your control.

## 3. Core Lexicon
The canonical vocabulary is maintained in [CoreLexicon.md](CoreLexicon.md). The essential terms:
* **Model Inventory:** The full configured pool of models, each with an `LLM_type`: Frontier (LiteLLM, bring-your-own-key), Personal Cloud and On Device open-weight models (Ollama), and Shared Cloud (published Team LLMs).
* **Model Roster:** The models checked in the Model Inventory, shown as a row of chips above the prompt composer.
* **Active Roster:** The models selected in the Model Roster to receive the next prompt in parallel.
* **Roster Consultation:** The core workflow—broadcasting one prompt across the Active Roster, reviewing competing responses in a Tabbed or Split-Grid View, and selecting the Winner(s) to grow the training dataset.

## 4. The Open-Source Product Suite
Built from a single decoupled Flutter client codebase targeting **Windows, macOS, Linux, and all modern web browsers (via Flutter Web / WASM PWA)** alongside a modular Python backend, Alembra scales seamlessly from a single workstation to an enterprise cluster:

| Product | Target User & Hardware | Role |
| :--- | :--- | :--- |
| **AlembraPro** | Solo power users, architects, & executives with a 24 GB NVIDIA GPU (local workstation or remote/cloud server) | **Standalone end-to-end flywheel.** Runs Roster Consultations from the desktop app or a web browser, captures preferences in a backend-owned SQLite store, and executes overnight QLoRA/DPO training and Ollama deployment on the user's own GPU machine. |
| **AlembraTeam** | Employees & consultants on standard laptops or modern web browsers (zero desktop installers; no local GPU required) | **Lightweight Roster Consultation UX.** Lets team members access approved frontier and Team LLMs via native desktop or instant browser (WASM / PWA) delivery while syncing winning preference selections upstream. |
| **AlembraEnterprise** | IT, AI Platform teams, & consultancies (on-prem GPU server or private VPC) | **Centralized aggregation, curation, training, and publishing.** Hosts browser-accessible `AlembraTeam` delivery, collects preference pairs, applies PII scrubbing and Data Steward approval gates, trains shared Team LLM(s), and republishes them to everyone's Model Inventory. |

## 5. Core Architectural Pillars

### 1. Decoupled, Model-Agnostic Permanence
Your intelligence is your dataset, not your current weights:
* **Long-Term Memory (RAG):** Past conversations, documents, and imported histories live in a local or RBAC-scoped vector store so any newly loaded model immediately inherits context.
* **Personal & Institutional Judgment (Preference Store):** Every winning selection is stored as a `(prompt, winner, loser)` Preference Pair in a portable, backend-owned SQLite (AlembraPro) or PostgreSQL (AlembraEnterprise) Preference Store, exportable as JSONL and ready for Supervised Fine-Tuning (SFT) and Direct Preference Optimization (DPO).

### 2. High-Velocity Roster Consultation UX
* **Cross-Platform & Web-Ready UX:** Because Alembra's Flutter client is strictly decoupled from inference, storage, and training, the exact same codebase compiles natively for **Windows, macOS, and Linux** as well as **modern web browsers (WASM / PWA)**. Solo users run **AlembraPro** on the desktop or in a browser against their own GPU backend, while organizations can deploy **AlembraEnterprise** on-prem or in a private VPC and let teams access **AlembraTeam** instantly in a browser with zero desktop installers.
* **Parallel Fan-Out:** Submit one prompt simultaneously to your Active Roster of local, frontier, and Team models.
* **Hybrid Layout:** Defaults to a clean **Tabbed View** (`Alt+1..N`) for 3+ models, with a one-click toggle to a **Split-Grid View** on wide monitors.
* **Zero-Friction Voting:** Select one or multiple Winners (`Alt+W`). Alembra silently logs `(prompt, winner, loser)` Preference Pairs in the background.

### 3. Automated Distillation, Stewardship & Safety Gates
* **Safe VRAM Handoff (`AlembraPro`):** During idle or scheduled overnight hours, the local daemon automatically unloads active inference weights, runs thermal-aware **QLoRA SFT + DPO** training via Unsloth, exports the merged GGUF, and reloads it into Ollama.
* **Stewardship & Confidentiality (`AlembraEnterprise`):** Before team-wide training, automated PII/entity redaction strips client-specific secrets (which remain isolated in RBAC-scoped RAG), and Data Stewards review/approve pairs to prevent weight poisoning.
* **Pre-Promotion Eval Gate:** Every newly trained checkpoint is tested against a regression benchmark suite before being promoted into daily use.

### 4. One-Click Base Model Re-Hydration
When a superior open-weight model is released, neither individuals nor teams start from scratch. Alembra replays the accumulated preference dataset onto the new base weights overnight—carrying months of tailored reasoning forward onto the latest open-source architecture.

### 5. Sovereignty & Zero Lock-In
* **100% Open Source (Apache 2.0):** Zero telemetry, zero license-gating, and full hardware ownership—whether running air-gapped on a personal workstation or on-prem in a corporate VPC.
* **BYOM Governance:** Explicit per-model controls govern which outputs feed RAG archiving versus automated weight training.

## 6. North Star Metric
The seamless transition from **cloud-dependent daily work** to **sovereign parity**—measured by how often the locally trained or Team LLM wins blind side-by-side Roster Consultations against frontier models on real domain tasks.