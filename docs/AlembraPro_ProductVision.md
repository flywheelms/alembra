# AlembraPro — Product Vision

***Models change. You retain and build on what you learn.***

## 1. The Problem

Today’s AI landscape forces individuals and professionals into an unsustainable trade-off:

- **Cloud Dependency & Fragility:** Relying solely on frontier cloud APIs exposes critical workflows to outages, rate limits, pricing shifts, and privacy compromises.
- **The Local AI Gap:** While open-weight models now rival frontier capabilities, local inference apps (chat UIs) and local training toolkits (QLoRA/DPO pipelines) live in completely separate worlds. Almost no individual has the time to manually curate JSONL datasets, manage VRAM handoffs, and write YAML training configs.
- **Model Churn:** Open-weight models leapfrog each other every few months. Any customization baked directly into a single model is lost the moment a better base model is released.

## 2. The Vision

**AlembraPro** is the standalone, single-user product in the [Alembra suite](AlembraProductSuite.md): a sovereign, local-first AI workspace that turns everyday prompting into a permanent, continuously improving offline intelligence.

Built as a high-performance **Flutter** client that runs on the desktop or in a web browser, paired with the user's own GPU backend (Gateway + Training Daemon, on a local workstation or a remote/cloud server), AlembraPro decouples a user’s accumulated knowledge and judgment from any single set of model weights. Every daily interaction becomes a zero-friction training signal—ensuring that when the network goes down, or when a new open-weight model drops, the user’s local AI remains sharp, personalized, and completely under their control.

## 3. Core Architectural Pillars

### 1. Decoupled, Model-Agnostic Permanence

Your intelligence is your dataset, not your current weights. Alembra separates:

- **Long-Term Memory (Local RAG):** Past conversations, documents, and imported histories (e.g., Gemini and Claude exports) live in a local vector store so any newly downloaded model immediately inherits your context.
- **Personal Judgment (Preference Store):** Every winning response selected during a **Roster Consultation** is stored in a portable, standardized SQLite Preference Store (exportable as JSONL) ready for Supervised Fine-Tuning (SFT) and Direct Preference Optimization (DPO).

### 2. High-Velocity Roster Consultation UX

AlembraPro replaces single-chatbot interfaces with a Flutter workspace (desktop or browser) built around **Roster Consultations**:

- **Model Inventory, Model Roster & Active Roster:** Maintain a configured **Model Inventory** of Frontier models (Gemini, Claude via LiteLLM) and the user's own Personal Cloud and On Device open-weight models (Ollama), check the ones in daily use into the **Model Roster**, and toggle on the exact **Active Roster** subset to receive a prompt in parallel.
- **Hybrid Layout:** Review competing responses from your **Active Roster** in a clean, scalable **Tabbed View** (default for 3+ models, `Alt+1..N` to switch), with a one-click toggle to a **Split-Grid View** for side-by-side scanning on wide monitors.
- **Zero-Friction Winner Selection:** Select one or multiple Winners via a single click or keyboard shortcut (`Alt+W`). AlembraPro silently logs `(prompt, winner, loser)` Preference Pairs in the background to compound your local training dataset.

### 3. Automated Overnight Distillation & Safety Gates

AlembraPro bridges the gap between daily use and local weight training without requiring ML engineering:

- **Safe VRAM Handoff:** During idle or scheduled overnight hours, the local daemon automatically unloads active inference weights, runs thermal-aware **QLoRA SFT + DPO** training on a single GPU, exports the merged GGUF, and reloads it into local inference.
- **Pre-Promotion Eval Gate:** To prevent catastrophic forgetting, every newly trained checkpoint is automatically tested against a local regression suite before being promoted into daily use.

### 4. One-Click Base Model Re-Hydration

When a superior open-weight model is released, users do not start from scratch. Alembra replays their accumulated preference dataset onto the new base weights overnight—carrying months of tailored reasoning and style onto the latest open-source architecture.

### 5. Outage-Ready Sovereignty

- **Zero Telemetry, Local-First:** All prompts, Preference Pairs, vector indexes, and model weights reside strictly on hardware the user owns or controls.
- **Bring-Your-Own-Model (BYOM) Governance:** Users maintain full control over which models in their **Model Inventory** feed local RAG archiving versus automated weight training.

## 4. Target Audience

Independent professionals, software architects, executives, researchers, and resilience-minded power users with a 24 GB NVIDIA GPU, either in a local workstation or on a remote/cloud server they control, who demand sovereign, offline-capable AI that adapts to their standards.

Initial supported clients: **Chrome** (web) and **Linux desktop**, both thoroughly tested. Other desktop platforms and browsers are built from the same codebase on a best-effort basis.

## 5. North Star Metric

The seamless transition from **cloud-dependent daily work** to **sovereign parity**—*measured by how often the user’s locally trained model wins blind side-by-side **Roster Consultations** against frontier models on their own domain tasks*.