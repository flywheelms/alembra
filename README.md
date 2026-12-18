<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/branding/alembra-lockup-dark.svg">
    <img alt="Alembra" src="assets/branding/alembra-lockup-light.svg" width="300">
  </picture>
</h1>

> **Models change. You retain and build on what you learn.**

[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE.md)
[![Flutter](https://img.shields.io/badge/UI-Flutter_Desktop_%26_Web-02569B.svg)](https://flutter.dev)
[![Python](https://img.shields.io/badge/Daemon-Python_%7C_FastAPI_%7C_Unsloth-3776AB.svg)](https://github.com/unslothai/unsloth)
[![Local-First](https://img.shields.io/badge/Privacy-100%25_Local--First-2EA44F.svg)](docs/Alembra_ProductVision.md#5-sovereignty--zero-lock-in)

**Alembra** is a local-first Flutter workspace that runs **Roster Consultations** across your **Active Roster** of local and frontier LLMs, captures your winning selections, and continuously trains sovereign, offline open-weight models.

---

## Why Alembra?

Relying exclusively on cloud AI leaves your workflows vulnerable to outages, pricing shifts, and data lock-in. Meanwhile, running local open-weight models today forces an artificial split: chat UIs and GPU fine-tuning pipelines live in completely separate worlds, and any customization baked into a single model is lost the moment a better open-weight release drops.

**Alembra decouples your accumulated intelligence from any single set of model weights.** Your everyday prompting becomes a zero-friction knowledge flywheel—storing your context in local RAG memory and your judgment in a portable preference dataset that automatically distills into your local models overnight.

---

## Core Lexicon

See [docs/CoreLexicon.md](docs/CoreLexicon.md) for the canonical vocabulary used across Alembra. The essential terms:

* **Model Inventory:** Your full configured pool of models, each tagged with an `LLM_type`: **Frontier** (Gemini, Claude, OpenAI, and others via LiteLLM), **Personal Cloud** (your own models on your own remote or cloud backend), **On Device** (open-weight models through Ollama), and **Shared Cloud** (published Team LLMs).
* **Model Roster:** The models you check in the Model Inventory, shown as a row of chips above the prompt.
* **Active Roster:** The models selected in the Model Roster to receive the next prompt in parallel.
* **Roster Consultation:** The core workflow—broadcasting one prompt across your **Active Roster**, reviewing competing responses in a Tabbed or Split-Grid View, and selecting the Winner(s) to grow your training dataset.

## Product Suite

| Product | For | Release |
| :--- | :--- | :--- |
| **AlembraPro** | Solo power users with a 24 GB NVIDIA GPU (local or remote) — desktop or browser client | 27.1–27.3 |
| **AlembraTeam** | Organization members on any laptop or browser, no GPU | 27.4 |
| **AlembraEnterprise** | Self-hosted organizational backend for aggregation, stewardship, and Team LLM training | 27.4 |

All three are 100% open source under the Apache License 2.0. See [docs/AlembraProductSuite.md](docs/AlembraProductSuite.md).

---

## Key Features

*Release tags show when each feature is planned to ship; nothing has shipped yet.*

* **Cross-Platform & Web-Ready UX:** Because Alembra's Flutter client is strictly decoupled from inference, storage, and training, the exact same codebase compiles natively for **Windows, macOS, and Linux** as well as **modern web browsers (WASM / PWA)**. Solo users run **AlembraPro** on the desktop or in a browser against their own GPU backend, while organizations can deploy **AlembraEnterprise** on-prem or in a private VPC and let teams access **AlembraTeam** instantly in a browser with zero desktop installers. Initially tested on **Chrome** and **Linux desktop**. *(27.1)*
* **Model Inventory, Model Roster & Active Roster:** Maintain a unified **Model Inventory** of Frontier models (e.g., Gemini, Claude via **LiteLLM**), Personal Cloud and On Device open-weight models (via **Ollama**), and Shared Cloud Team LLMs, color-coded by `LLM_type`; check the ones you use into your **Model Roster**; and toggle on any subset as your **Active Roster** to receive a prompt in parallel. *(27.1)*
* **Roster Consultation UX (Tabbed & Split-Grid):** Broadcast one prompt across your **Active Roster** and review competing responses in a scalable **Tabbed View** (default for 3+ models, `Alt+1..N` to switch) with a one-click toggle to a **Split-Grid View** on wide monitors. *(27.1)*
* **Zero-Friction Preference Capture:** Select one or multiple Winners (`Alt+W`) during a **Roster Consultation**. Alembra silently logs `(prompt, winner, loser)` Preference Pairs into your backend-owned SQLite Preference Store to grow your **SFT** and **DPO** training dataset. *(27.1)*
* **Automated Overnight Distillation:** A local Python daemon safely unloads active inference weights, runs thermal-aware **QLoRA SFT + DPO** training via **Unsloth**, exports the merged GGUF, and reloads it into Ollama. *(27.2)*
* **Pre-Promotion Regression Gate:** Every newly trained checkpoint is evaluated against a local benchmark suite before promotion to prevent catastrophic forgetting. *(27.2)*
* **One-Click Base Model Re-Hydration:** When a superior open-weight model drops, replay your entire accumulated preference dataset onto the new base weights overnight. *(27.3)*
* **History Ingestion (Local RAG):** Import exported histories (e.g., Gemini Takeout, Claude exports) into a local vector store so any local model immediately inherits your past context. *(27.3)*

---

## Contributing & Maintaining

Alembra is 100% open source under the Apache License 2.0, and we actively welcome **contributors and co-maintainers** who share the vision of sovereign, continuously improving AI. 
* Whether your strength is **Flutter/Dart** (cross-platform & web UX), **Python/ML** (Unsloth QLoRA/DPO pipelines, evaluation suites, vLLM/Ollama integrations), **distributed systems** (AlembraEnterprise RBAC, PII redaction, RAG), or **documentation and testing**, there is meaningful work to own.
* Open an issue to discuss an architectural idea, pick up an item from the [Product Roadmap](SDLC/1-ProductManagement/ProductRoadmap.md), or submit a pull request. Open design decisions are tracked in [docs/OutstandingQuestions.md](docs/OutstandingQuestions.md).
* If you are interested in helping steward the project long-term as a maintainer, [open an issue](https://github.com/flywheelms/alembra/issues/new) to introduce yourself.
* Writing about Alembra or building on it? The logo, colors, and the simple rules for using the name are in [docs/BrandGuidelines.md](docs/BrandGuidelines.md).

---

## Architecture

Alembra strictly separates the **UX / preference-capture layer** (Flutter — **Windows, macOS, Linux, and modern web browsers via WASM / PWA**) from the **inference, storage, and GPU training lifecycle** (Python) so the exact same client serves both **AlembraPro** (desktop or browser, against a local or remote GPU backend) and **AlembraTeam** (against AlembraEnterprise), while inference and training never fight over VRAM. The client talks only to one configurable **Gateway** URL.

```mermaid
flowchart LR
    User["Flutter Client UX<br/>(Desktop + Web WASM / PWA<br/>Roster Consultation)"] -->|Parallel Fetch SSE + REST| Gateway["Gateway<br/>(LiteLLM + FastAPI)"]
    User -->|Configuration| Config[("Firestore<br/>Configuration")]
    Gateway --> Ollama["Ollama<br/>(local models)"]
    Gateway --> Frontier["Frontier APIs<br/>(keys server-side)"]
    Gateway -->|Repository API| DB[("Preference Store<br/>SQLite / PostgreSQL")]
    Gateway -->|Context Retrieval| RAG[("Vector DB<br/>Qdrant / Chroma")]
    DB -->|Scheduled / Overnight| Daemon["Training Daemon<br/>(FastAPI + Unsloth)"]
    Daemon -->|1. Unload Weights| Ollama
    Daemon -->|2. QLoRA SFT + DPO| Eval{"Regression<br/>Eval Gate"}
    Eval -->|Pass: Export GGUF| Ollama
```

### Technology Stack

| Layer | Technology | Role |
| :--- | :--- | :--- |
The full stack, Day-1 web-compatibility constraints, and support matrix are in [docs/TechnologyStack.md](docs/TechnologyStack.md). In short:

| Layer | Technology |
| :--- | :--- |
| **Client UX** | Flutter (Windows, macOS, Linux, Web WASM / PWA) — Chrome and Linux desktop tested first |
| **Gateway** | LiteLLM + FastAPI — the client's only backend endpoint |
| **Local Inference** | Ollama (behind the Gateway) |
| **Preference Store** | SQLite (AlembraPro) / PostgreSQL (AlembraEnterprise), behind the Gateway |
| **Training Engine** | Python + FastAPI + Unsloth |
| **Long-Term Memory** | Qdrant or Chroma (behind the Gateway) |
| **Configuration Store** | Firestore |

---

## Repository Structure

```text
alembra/
├── .github/workflows/    # CI/CD (app.yml: test, Linux + web builds, releases; site.yml: alembra.org)
├── assets/branding/      # Logo, mark, icons, and social preview (generated; see docs/BrandGuidelines.md)
├── app/                  # Flutter client (Linux desktop + Web WASM / PWA); currently a UX review build with mock data
├── daemon/               # Python FastAPI + Unsloth training & eval daemon (planned)
├── config/               # Sample LiteLLM & training YAML configurations (planned)
├── docs/                 # Product Vision, Core Lexicon, Architecture, and schemas
├── SDLC/                 # Product management (roadmap) and lifecycle artifacts
├── LICENSE.md            # Apache License 2.0
└── NOTICE.md             # Attribution notice
```

---

## Hardware Requirements

**AlembraPro backend** (the machine running the Gateway, Ollama, and Training Daemon; a local workstation or a remote/cloud server):

| Requirement | GPU VRAM | System RAM | Capability |
| :--- | :--- | :--- | :--- |
| **Required** | 24 GB NVIDIA GPU | 32 GB | Runs 12B–32B (`Q4_K_M`) models; overnight QLoRA SFT + DPO + GGUF export |
| **Recommended** | 24 GB+ NVIDIA GPU | 64 GB | Larger context windows, faster training, and headroom for future base models |

*Linux (Ubuntu) is the primary backend platform; Windows via WSL2 is best-effort.*

**Client:** Any machine running Chrome or the Linux desktop app (other platforms best-effort). AlembraTeam clients need no GPU.

---