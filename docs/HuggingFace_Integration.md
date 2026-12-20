# Alembra — Hugging Face Hub Integration (UX & Architecture Guide)

*Version 1.0 · Status: Proposed · Scope: On Device Knowledge Cloud models; base models for Personal and Shared Knowledge Clouds*

## 1. Purpose & Architectural Role

Hugging Face Hub is integrated into Alembra as the **open-weight model registry and metadata catalog**, **not** as an inference engine.

Hugging Face supports the discovery and installation of local, on-device, open weight LLMs.

This separation keeps Alembra's architecture clean and avoids reinventing model downloads or weight management:

| Layer | Responsibility | Technology |
| :--- | :--- | :--- |
| **Discovery & Metadata** | Search, quant discovery, exact file sizes, license metadata | Hugging Face Hub API (via the Device Gateway, D41) |
| **On-Device Inference** | Pulling GGUF weights, chat templates, and serving tokens | Local **Ollama** (`hf.co/{user}/{repo}:{quant}`) |
| **Knowledge Cloud Training** | Pulling base `safetensors` weights for Continual Training of a Knowledge Cloud LLM | **Unsloth** Training Pipeline on cloud GPU (SFT / DPO) |
| **Presentation & Control** | Hardware-aware picker, progress UI, Roster activation | **Flutter** client (strictly decoupled from HF/Ollama) |

---

## 2. Brand & `LLM_type` Alignment

* **Primary `LLM_type`:** Models pulled from Hugging Face for local execution are registered as **`onDevice`** (`alembra-local` / Local Emerald `#1FCB95`, dark ink `#0F172A` text when selected).
* **Knowledge Cloud base models:** Hugging Face is also where a Knowledge Cloud gets the open-weight base model it continually trains (Q34). The trained model is registered as **`personalKnowledgeCloud`** (Personal Violet `#7C3AED`) or **`sharedKnowledgeCloud`** (Team Cobalt `#2F62F0`).
* **Offline Lock Compliance:** When **Offline Lock** is toggled ON in the Alembra status bar, the Device Gateway hard-blocks all outbound requests to `huggingface.co` / `hf.co`. The Flutter UI disables live Hub search and displays an inline Offline Lock banner while keeping already-downloaded `onDevice` models fully operational.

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

Before a user downloads a multi-gigabyte GGUF, the Device Gateway (D41) probes local hardware (NVIDIA CUDA via `nvidia-smi`/NVML, Apple Silicon unified memory, AMD ROCm, or system RAM fallback) and computes a fit status for each quantization:

```text
Estimated Runtime VRAM = GGUF File Size + Context KV-Cache Overhead (default ~20% buffer, min +1.5 GB)
```

---

## 5. Device Gateway API

The client reaches Ollama, the machine's hardware, and Hugging Face only through the Device Gateway on the user's machine (D41), the same on web and desktop. The contract is `OnDeviceService` in [`app/lib/data/repositories.dart`](../app/lib/data/repositories.dart); the UX review build uses a mock of it (`app/lib/data/mock/mock_on_device.dart`).

| Method | Route | Returns |
| :--- | :--- | :--- |
| `status` | `GET /api/v1/device` | Device Gateway version, and this machine's id and name (D42) |
| `hardwareProfile` | `GET /api/v1/device/hardware` | OS, CPU, RAM, GPU and VRAM (or unified memory), free disk space |
| `listInstalled` | `GET /api/v1/device/models` | Every model in Ollama, including ones not in the Model Inventory |
| `runDoctor` | `GET /api/v1/device/doctor` | Every Local Device Doctor check: status, measured value, message, fix |
| `recheck` | `POST /api/v1/device/doctor/{checkId}` | One check, run again |
| `recommended` | `GET /api/v1/hf/recommended` | Curated starter models |
| `search` | `GET /api/v1/hf/search?q=&limit=` | GGUF repositories, most downloaded first |
| `files` | `GET /api/v1/hf/models/{owner}/{repo}/files` | Quantizations, with sizes and split flags |
| `pull` | `POST /api/v1/device/models/pull` (SSE) | Progress; closing the stream cancels the pull |
| `remove` | `DELETE /api/v1/device/models/{name}` | Deletes the weights |
| `validate` | `POST /api/v1/device/models/{name}/validate` | Smoke test result and metrics |
| `loaded` | `GET /api/v1/device/ps` | Models loaded in memory now |
| `load` / `unload` | `POST /api/v1/device/models/{name}/load` · `…/unload` | |
| `startOllama` | `POST /api/v1/device/ollama/start` | Starts Ollama as the user; fails when Ollama runs as a system service |
| `setHfToken` | `PUT /api/v1/device/hf-token` | Validates a Hugging Face token and keeps it; never returned (D45) |
| `ollamaPublicKey` | `GET /api/v1/device/ollama/public-key` | The key Ollama signs private-repository pulls with |
| `setOfflineLock` | `PUT /api/v1/device/offline-lock` | While on, every Hugging Face request is refused |

When the Device Gateway does not answer, the desktop app starts its bundled copy (`DeviceGatewayLauncher`); the web app shows how to install it.
