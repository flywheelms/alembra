<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/branding/alembra-lockup-dark.svg">
    <img alt="Alembra" src="assets/branding/alembra-lockup-light.svg" width="300">
  </picture>
</h1>

> **Models change. You retain and build on what you learn.**

[![License](https://img.shields.io/badge/License-BSL_1.1-blue.svg)](LICENSE.md)
[![Flutter](https://img.shields.io/badge/UI-Flutter_Desktop_%26_Web-02569B.svg)](https://flutter.dev)
[![Python](https://img.shields.io/badge/Backend-Python_%7C_FastAPI_%7C_Unsloth-3776AB.svg)](https://github.com/unslothai/unsloth)
[![Your Accounts](https://img.shields.io/badge/Data-Your_Own_Accounts-2EA44F.svg)](docs/Alembra_ProductVision.md#5-ownership--zero-lock-in)

**Alembra** is the **consumer-grade Knowledge Distillation & Refinement Environment**: any person, team or organization can create and train a **special-purpose model of their own** that captures and refines their **intellectual property**, with no ML team, no labeling project and no GPU cluster. Your everyday work is the training data.

**Useful from the first question.** Many individuals will benefit immediately from Alembra's accelerated research and document generation features, long before implementing a personal or team **Knowledge Cloud**. Ask several models at once, read one Distillation of their best elements instead of every answer in turn, then refine it into a finished document you can download as Markdown or PDF.

What an IDE is to code, Alembra is to knowledge. It is a Flutter app, for desktop and the web, that runs **Roster Consultations** across your **Active Roster** of OpenRouter Models, On Device Knowledge Cloud, and Knowledge Cloud LLMs, distills the best elements of their answers, and lets you, the Human in the Loop, refine that Distillation into **Refined Knowledge**, which continually trains the models you choose to train in your own **Knowledge Cloud**: your **Distillation Model**, which writes the Distillations, and any other models you configure there.

---

## Why Alembra?

Relying exclusively on frontier SaaS AI leaves your workflows vulnerable to outages, pricing shifts, and data lock-in, and every chat starts from zero: the knowledge you create when you weigh the answers, correct them and add what only you know is thrown away.

**Alembra's objective is the discovery and creation of Refined Knowledge, leveraging the experience and wisdom of the Human in the Loop (HITL).** Several models propose answers; your model distills the best elements of each into a Distillation; you refine it with your own knowledge and judgment. The result is better than any model's answer, and it is what your own model learns from, so its next Distillation starts closer to what you would write. A turn you do not refine trains your model on its Distillation instead, unless an OpenRouter Model wrote it: OpenRouter Model answers are always reference-only.

**Consumer-grade means anyone can build a model that knows what they know.** Training a model has meant data scientists, labeling projects and GPU clusters, so the knowledge that makes a person, team or organization valuable stayed in people's heads and in rented chats. In Alembra you ask, compare and refine; each saved Refinement becomes Preference Pairs you review, and your Knowledge Cloud trains, tests and deploys a special-purpose model on them, in accounts you own. Training arrives with Knowledge Clouds (see the roadmap); today's build already captures your Refinements and Preference Pairs.

**Alembra decouples your accumulated intelligence from any single vendor or set of model weights.** Your everyday prompting becomes a zero-friction knowledge flywheel: your context goes into RAG memory and your judgment into a portable preference dataset, which continually trains your **Knowledge Cloud LLM**, for you alone or shared across your team.

---

## One Alembra, Four Model Categories

There is one version of Alembra, with every feature available to everyone. What you get depends on the model categories you configure:

| Category | What it is | Learns from your Consultations? |
| :--- | :--- | :--- |
| **OpenRouter Models** | Third-party hosted models (OpenAI, Anthropic, Google, Meta, and others) through your own accounts | No |
| **On Device Knowledge Cloud** | LLMs running on your own GPU workstation through Ollama, trained LLMs and plain open-weight models alike; works offline | **Yes**: on your own GPU workstation (where it trains is open, Q42) |
| **Personal Knowledge Cloud** | A hosted LLM of your own, continually trained with the knowledge acquired during your Roster Consultations | **Yes** |
| **Shared Knowledge Cloud** | A hosted LLM shared by your team or organization, continually trained with the knowledge acquired during its members' Roster Consultations | **Yes** |

A Personal or Shared **Knowledge Cloud** runs in your own cloud account (Google Cloud first) using the source-available Alembra backend, or as an Alembra-hosted option; no GPU workstation is required for them. An On Device Knowledge Cloud runs on your own GPU workstation. One Roster Consultation can train more than one Knowledge Cloud. See the [Product Vision](docs/Alembra_ProductVision.md).

## Core Lexicon

See [docs/CoreLexicon.md](docs/CoreLexicon.md) for the canonical vocabulary used across Alembra. The essential terms:

* **Model Library:** Your full configured pool of models, grouped by model category.
* **Model Roster:** The models you check in the Model Library, shown as a row of chips above the prompt.
* **Active Roster:** The models selected in the Model Roster to receive the next prompt in parallel.
* **Roster Consultation:** The core workflow: broadcasting one prompt across your **Active Roster**, reviewing competing responses in a Tabbed or Split-Grid View and the Distillation of their best elements, and refining it. Your Refinements are the personal knowledge that trains your Knowledge Cloud LLM.
* **Refined Knowledge:** What a Refinement holds: knowledge you create from the models' answers with your own experience and wisdom, better than any of them. Discovering and creating it is what Alembra is for.
* **Refinement:** Your own answer, refined with your own knowledge and judgment. It usually refines the AI-written Distillation, and can draw on elements of any answer, or reference neither. It holds **Refined Knowledge**, better than any model's answer. No answer is marked best. Only your saved **Refinement** is training material, so your Knowledge Cloud LLM learns from human-in-the-loop knowledge refinement rather than raw model output. For now, a Refinement qualifies unless it is identical to an answer or to the Distillation.

All of Alembra is free and source-available under the Business Source License 1.1 (BSL 1.1), for individuals, organizations, and commercially hosted Knowledge Clouds. Only a commercial competing user interface or white-labeled client needs a separate Commercial License (`licensing@alembra.org`). See [License Considerations](docs/LicenseConsiderations.md).

---

## Key Features

*Release tags show when each feature is planned to ship; nothing has shipped yet.*

* **Cross-Platform & Web-Ready UX:** Because Alembra's Flutter client is strictly decoupled from inference, storage, and training, the exact same codebase compiles natively for **Windows, macOS, and Linux** as well as **modern web browsers (WASM / PWA)**. Initially tested on **Chrome** and **Linux desktop**. *(27.1)*
* **Model Library, Model Roster & Active Roster:** Maintain one **Model Library** of OpenRouter Models (e.g., Claude, Gemini, GPT, Muse via **LiteLLM**), On Device Knowledge Cloud open-weight models (via **Ollama**), and Personal and Shared Knowledge Cloud LLMs, color-coded by category; check the ones you use into your **Model Roster**; and toggle on any subset as your **Active Roster** to receive a prompt in parallel. *(27.1)*
* **Roster Consultation UX (Tabbed & Split-Grid):** Broadcast one prompt across your **Active Roster**: a **Model tab** for each model's response, a **Distillation tab** where the **Distillation Model**, any healthy model you pick for that turn (your own Knowledge Cloud model is a natural choice), compares and analyzes them and distills the best elements of each, and a **Refinement tab** where you refine the Distillation with your own knowledge and judgment, each behind its own vertical tab on the right: **Models**, **Distillation** and **Refinement**. Review them in a scalable **Tabbed View** (default for 3+ models, `Alt+1..N` to switch) with a one-click toggle to a **Split-Grid View** on wide monitors. *(27.1)*
* **Keyboard-First, High-Velocity Navigation:** Every view, panel, tab and response is a keystroke away, so professionals and everyday users alike can move through consultations without reaching for the mouse or trackpad. VS Code's shortcuts are used wherever the action is analogous, so developers keep their habits: a **command palette** (`Ctrl+Shift+P`) runs any command by name, **quick open** (`Ctrl+P`) jumps to any consultation, `Ctrl+2` and `Ctrl+3` focus a panel, `Alt+1..9` show a response, and the arrow keys walk through every turn. Every key can be changed, conflicts show at once, and VS Code `keybindings.json` files can be imported. *(In the preview)*
* **Zero-Friction Preference Capture:** Refine the Distillation, or any response, into your own answer during a **Roster Consultation**. Each saved Refinement becomes an SFT record and DPO Preference Pairs (against every response that finished) in your Preference Store, kept in your own Google Drive. *(27.1)*
* **Personal Knowledge Cloud with Continual Training:** Deploy the source-available backend into your own Google Cloud account. Approved Refinements continually train your hosted LLM with **QLoRA SFT + DPO** via **Unsloth** on cloud GPU compute. *(27.2)*
* **Pre-Promotion Regression Gate:** Every newly trained checkpoint is evaluated against a benchmark suite before promotion, to prevent catastrophic forgetting. *(27.2)*
* **One-Click Base Model Re-Hydration:** When a superior open-weight model drops, replay your entire accumulated preference dataset onto the new base weights. *(27.3)*
* **History Ingestion (RAG):** Import exported histories (e.g., Gemini Takeout, Claude exports) into your Knowledge Cloud's vector store so any model immediately inherits your past context. *(27.3)*
* **Shared Knowledge Cloud:** A team's or organization's shared LLM, continually trained on its members' Roster Consultations. *(27.4)*

---

## Contributing & Maintaining

Alembra is free and source-available under BSL 1.1, and we actively welcome **contributors and co-maintainers** who share the vision of continuously improving AI that you own.
* Whether your strength is **Flutter/Dart** (cross-platform & web UX), **Python/ML** (Unsloth QLoRA/DPO pipelines, evaluation suites, vLLM/Ollama integrations), **cloud infrastructure** (Google Cloud deployment, GPU training and serving), **distributed systems** (Shared Knowledge Cloud access control, PII redaction, RAG), or **documentation and testing**, there is meaningful work to own.
* Open an issue to discuss an architectural idea, pick up an item from the [Product Roadmap](SDLC/1-ProductManagement/ProductRoadmap.md), or submit a pull request. Design decisions (D1, D2, …) and open questions (Q1, Q2, …) are numbered in the maintainer's decision log, which is kept outside the repository; the docs cite them by number. Open an issue to ask about one.
* If you are interested in helping steward the project long-term as a maintainer, [open an issue](https://github.com/flywheelms/alembra/issues/new) to introduce yourself.
* Writing about Alembra or building on it? The logo, colors, and the simple rules for using the name are in [docs/BrandGuidelines.md](docs/BrandGuidelines.md).

---

## Architecture

Alembra strictly separates the **UX / preference-capture layer** (Flutter: **Windows, macOS, Linux, and modern web browsers via WASM / PWA**) from **inference and training** (Python, in the Knowledge Cloud). You sign in with Google, and your consultations, Preference Pairs and configuration are kept in your own Google Drive, which the client reads and writes directly. For models, the client talks only to one configurable **Gateway** URL, so the same build works with any mix of model categories.

```mermaid
flowchart LR
    User["Flutter Client UX<br/>(Desktop + Web WASM / PWA<br/>Roster Consultation)"] -->|Parallel Fetch SSE + REST| Gateway
    User -->|Sign-in, configuration, consultations| Drive[("Your Google Drive<br/>Preference Store + Configuration")]
    subgraph KC["Knowledge Cloud (your cloud account or Alembra-hosted)"]
        Gateway["Gateway<br/>(LiteLLM + FastAPI)"]
        Gateway -->|Context Retrieval| RAG[("Vector DB<br/>Qdrant / Chroma")]
        Gateway --> Serve["Knowledge Cloud LLM<br/>(vLLM / SGLang)"]
        Drive -->|Continual Training| Train["Training Pipeline<br/>(Unsloth on cloud GPU)"]
        Train --> Eval{"Regression<br/>Eval Gate"}
        Eval -->|Pass: promote| Serve
    end
    Gateway --> Frontier["OpenRouter Model APIs<br/>(keys server-side)"]
    User -->|Fetch SSE + REST| DGW["Local Model Gateway<br/>(on your machine)"]
    DGW --> Ollama["Ollama<br/>(On Device Knowledge Cloud models)"]
```

### Technology Stack

The full stack, Day-1 web-compatibility constraints, and support matrix are in [docs/TechnologyStack.md](docs/TechnologyStack.md). In short:

| Layer | Technology |
| :--- | :--- |
| **Client UX** | Flutter (Windows, macOS, Linux, Web WASM / PWA); Chrome and Linux desktop tested first |
| **Gateway** | LiteLLM + FastAPI: the client's only backend endpoint |
| **Knowledge Cloud hosting** | The user's own Google Cloud account, or Alembra-hosted |
| **Knowledge Cloud serving** | vLLM or SGLang on cloud GPU |
| **On Device Knowledge Cloud inference** | Ollama on the user's machine |
| **Identity** | Google sign-in, the only account Alembra needs |
| **Preference Store** | Your own Google Drive, read and written directly by the client |
| **Training Pipeline** | Python + FastAPI + Unsloth on cloud GPU |
| **Long-Term Memory** | Qdrant or Chroma (behind the Gateway) |
| **Configuration Store** | Your own Google Drive |

---

## Repository Structure

```text
alembra/
├── .github/workflows/    # CI/CD (app.yml: test, Linux + web builds, releases; gateway.yml: Gateway tests; site.yml: alembra.org)
├── assets/branding/      # Logo, mark, icons, and social preview (generated; see docs/BrandGuidelines.md)
├── app/                  # Flutter client (Linux desktop + Web WASM / PWA); currently a UX review build with mock data
├── gateway/              # Python Gateway (FastAPI); with --device, the Local Model Gateway on your machine (in progress)
├── daemon/               # Python Knowledge Cloud backend: training and eval pipeline (planned)
├── config/               # Sample LiteLLM, training, and cloud deployment configurations (planned)
├── docs/                 # Product Vision, Core Lexicon, Architecture, and schemas
├── SDLC/                 # Product management (roadmap) and lifecycle artifacts
├── LICENSE.md            # Business Source License 1.1
└── NOTICE.md             # Attribution notice
```

---

## Requirements

**Client:** Any machine running Chrome or the Linux desktop app (other platforms best-effort). No GPU is needed.

**OpenRouter Models:** An account with each provider you want to use (see [docs/FrontierModelLibrary.md](docs/FrontierModelLibrary.md)).

**Knowledge Clouds:** A Google Cloud account with access to GPU compute for training and serving, or the Alembra-hosted option. The Google Cloud services used are still being chosen (an open question).

**On Device Knowledge Cloud models (optional):** A local GPU with enough memory for the models you run:

| GPU VRAM | System RAM | Capability |
| :--- | :--- | :--- |
| 8–12 GB | 16 GB | Small open-weight models (about 4B–8B at `Q4_K_M`) |
| 24 GB | 32 GB | 12B–32B models at `Q4_K_M` |

---
