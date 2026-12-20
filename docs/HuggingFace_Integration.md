# Alembra — Hugging Face Hub Integration (UX & Architecture Guide)

*Version 1.0 · Status: Proposed · Scope: On Device Knowledge Cloud models; base models for Personal and Shared Knowledge Clouds*

## 1. Purpose & Architectural Role

Hugging Face Hub is integrated into Alembra as the **open-weight model registry and metadata catalog**, **not** as an inference engine.

Hugging Face supports the discovery and installation of local, on-device, open weight LLMs.

This separation keeps Alembra's architecture clean and avoids reinventing model downloads or weight management:

| Layer | Responsibility | Technology |
| :--- | :--- | :--- |
| **Discovery & Metadata** | Search, quant discovery, exact file sizes, license metadata | Hugging Face Hub API (via Alembra Gateway) |
| **On-Device Inference** | Pulling GGUF weights, chat templates, and serving tokens | Local **Ollama** (`hf.co/{user}/{repo}:{quant}`) |
| **Knowledge Cloud Training** | Pulling base `safetensors` weights for Continual Training of a Knowledge Cloud LLM | **Unsloth** Training Pipeline on cloud GPU (SFT / DPO) |
| **Presentation & Control** | Hardware-aware picker, progress UI, Roster activation | **Flutter** client (strictly decoupled from HF/Ollama) |

---

## 2. Brand & `LLM_type` Alignment

* **Primary `LLM_type`:** Models pulled from Hugging Face for local execution are registered as **`onDevice`** (`alembra-local` / Local Emerald `#1FCB95`, dark ink `#0F172A` text when selected).
* **Knowledge Cloud base models:** Hugging Face is also where a Knowledge Cloud gets the open-weight base model it continually trains (Q34). The trained model is registered as **`personalKnowledgeCloud`** (Personal Violet `#7C3AED`) or **`sharedKnowledgeCloud`** (Team Cobalt `#2F62F0`).
* **Offline Lock Compliance:** When **Offline Lock** is toggled ON in the Alembra status bar, the Gateway hard-blocks all outbound requests to `huggingface.co` / `hf.co`. The Flutter UI disables live Hub search and displays an inline Offline Lock banner while keeping already-downloaded `onDevice` models fully operational.

---

## 3. UX Design: Two-Tiered Frictionless Discovery

Raw Hugging Face search exposes thousands of community forks and 15+ quantization variants per model, which creates cognitive overload for new users. The **Add On-Device Model** modal uses progressive disclosure with two tabs:

### Tab 1: Recommended for Your Hardware *(Default View)*
* **Zero-Config Entry:** Displays 4–6 curated, high-signal open-weight models (coding, reasoning, general chat) backed by verified quantizers (e.g., `unsloth`, `bartowski`, official lab repos).
* **Hardware Pre-Filtering:** Automatically highlights models that fit comfortably within the machine's detected GPU VRAM (or Apple Unified Memory).
* **1-Click Action:** Each card shows the model name, specialization, license badge, download size, VRAM fit indicator, and a single **Download & Add** button.

### Tab 2: Search Hugging Face Hub *(Power-User View)*
* **GGUF-Only Search:** Queries the Hub pre-filtered to `library=gguf` so every result is directly runnable by Ollama.
* **Smart Quantization Picker:**
  * Defaults to **`Q4_K_M`** whenever present in the repository (optimal quality-to-VRAM balance).
  * Exposes a dropdown of available single-file `.gguf` quantizations (e.g., `IQ4_XS`, `Q4_K_M`, `Q5_K_M`, `Q6_K`, `Q8_0`), displaying exact file size and a live **VRAM Fit Badge** next to each option.
* **Trust & Governance Signals:** Surfaces repository author, download count, last updated date, and SPDX license tag (e.g., `Apache 2.0`, `MIT`, `Gemma`, `Llama`) before the user initiates a multi-gigabyte download.

### Download & Roster Activation UX
* **Streaming Progress:** Shows live download progress (percentage, MB/s, ETA) in a non-blocking drawer/toast so users can continue running Roster Consultations while weights download.
* **Clean Display Aliases:** Raw Ollama URIs like `hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M` are stored as the underlying `providerModelId`, while Alembra generates a clean human-readable display name (e.g., `Qwen3 Coder 30B (Q4_K_M)`) for Active Roster chips.
* **Post-Download Action:** Automatically registers the model in the Model Inventory with `llmType: onDevice`, runs a quick readiness check, and offers a 1-click toggle to add it to the **Active Roster**.

---

## 4. Hardware Profiling & VRAM Fit Heuristic

Before a user downloads a multi-gigabyte GGUF, Alembra probes local hardware (which component does this, now that the Gateway runs in the Knowledge Cloud, depends on Q32) (NVIDIA CUDA via `nvidia-smi`/NVML, Apple Silicon unified memory, AMD ROCm, or system RAM fallback) and computes a fit status for each quantization:

```text
Estimated Runtime VRAM = GGUF File Size + Context KV-Cache Overhead (default ~20% buffer, min +1.5 GB)