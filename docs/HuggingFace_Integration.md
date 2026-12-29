# Alembra — Hugging Face Hub Integration (UX & Architecture Guide)

*Version 1.0 · Status: Proposed · Scope: On Device Knowledge Cloud models; base models for Personal and Shared Knowledge Clouds*

## 1. Purpose & Architectural Role

Hugging Face Hub is integrated into Alembra as the **open-weight model registry and metadata catalog**, **not** as an inference engine.

Hugging Face supports the discovery and installation of local, on-device, open weight LLMs.

This separation keeps Alembra's architecture clean and avoids reinventing model downloads or weight management:

| Layer | Responsibility | Technology |
| :--- | :--- | :--- |
| **Discovery & Metadata** | Search, quant discovery, exact file sizes, license metadata | Hugging Face Hub API (via the Local Model Gateway, D41) |
| **On-Device Inference** | Pulling GGUF weights, chat templates, and serving tokens | Local **Ollama** (`hf.co/{user}/{repo}:{quant}`) |
| **Training Pipelines** | Pulling base `safetensors` weights for Continual Training of a Knowledge Cloud LLM | **Unsloth** Training Pipeline on cloud GPU (SFT / DPO) |
| **Presentation & Control** | Hardware-aware picker, progress UI, Roster activation | **Flutter** client (strictly decoupled from HF/Ollama) |

---

## 2. Brand & `LLM_type` Alignment

* **Primary `LLM_type`:** Models pulled from Hugging Face for local execution are registered as **`onDevice`** (`alembra-local` / Local Emerald `#1FCB95`, dark ink `#0F172A` text when selected).
* **Knowledge Cloud base models:** Hugging Face is also where a Knowledge Cloud gets the open-weight base model it continually trains (Q34). The trained model is registered as **`personalKnowledgeCloud`** (Personal Violet `#7C3AED`) or **`sharedKnowledgeCloud`** (Team Cobalt `#2F62F0`).
* **Offline Lock Compliance:** When **Offline Lock** is toggled ON in the Alembra status bar, the Local Model Gateway hard-blocks all outbound requests, including every download from `huggingface.co` / `hf.co` and from the Ollama library. Every request it would send to the internet is refused before it leaves the machine, and the catalog routes answer 403 even when they have a cached answer. Each tab of the Add model dialog shows an inline Offline Lock banner instead of its content while keeping already-downloaded `onDevice` models fully operational.

---

## 3. UX Design: Two-Tiered Frictionless Discovery

Raw Hugging Face search exposes thousands of community forks and 15+ quantization variants per model, which creates cognitive overload for new users. The **Add model** button on the On Device Knowledge Cloud management page opens the **Add On Device Knowledge Cloud model** dialog, which uses progressive disclosure with three tabs: **Recommended**, **Search Hugging Face** and **Ollama library**. The Ollama library tab keeps the tag field and suggested tags, because `ollama.com/library` has no search API.

### Tab 1: Recommended for Your Hardware *(Default View)*
* **Zero-Config Entry:** Displays 4–6 curated, high-signal open-weight models (coding, reasoning, general chat) backed by verified quantizers (e.g., `unsloth`, `bartowski`, official lab repos). The list is a versioned file (`gateway/alembra_gateway/data/recommended.json`), published on alembra.org and shipped with the Local Model Gateway as the fallback; each model's downloads, date and license come from Hugging Face.
* **Hardware Pre-Filtering:** Leaves out models whose default quantization is too large for the machine's GPU memory (or Apple Unified Memory), and sorts those that fit comfortably first. Without a hardware profile nothing is left out; without a GPU, models are shown, marked as running on the CPU.
* **Nothing Already Installed:** Leaves out models already in the Model Inventory on this device, in any quantization, matched by the Hugging Face repository in their Ollama name (`hf.co/{owner}/{repo}:{quant}`). A line under the list counts what was left out and why; when nothing is left, it points to the other two tabs.
* **Updating the List:** The list is published on alembra.org (`/local-model-gateway/recommended.json`) whenever `recommended.json` changes on main, so it can change without a release. The Local Model Gateway checks it every 6 hours (5 minutes after a failure) and uses the highest `version` among the published copy, the last one it downloaded, and the one it shipped with. A copy it cannot read, or with no valid models, is ignored; Offline Lock contacts nothing; the Hugging Face token is never sent to alembra.org. Every release bundles the latest published list as its fallback: CI replaces the commit's copy with the published one before packaging when that one has a higher `version`. The list is still chosen by people: it does not follow new or popular models on Hugging Face by itself.
* **1-Click Action:** Each card shows the model name, specialization, license badge, download size, VRAM fit indicator, and a single **Download & Add** button.

### Tab 2: Search Hugging Face Hub *(Power-User View)*
* **GGUF-Only Search:** Queries the Hub pre-filtered to `library=gguf` so every result is directly runnable by Ollama.
* **Smart Quantization Picker:**
  * Defaults to **`Q4_K_M`** whenever present in the repository (optimal quality-to-VRAM balance).
  * Lists the available single-file `.gguf` quantizations (e.g., `IQ4_XS`, `Q4_K_M`, `Q5_K_M`, `Q6_K`, `Q8_0`), displaying exact file size and a live **VRAM Fit Badge** next to each option. Split GGUFs (`*-00001-of-0000N.gguf`) are shown as **Not supported yet** and cannot be chosen: Hugging Face's Ollama registry refuses them (*Ollama does not yet support pulling sharded GGUF via the registry*, [ollama#5245](https://github.com/ollama/ollama/issues/5245); confirmed in step B3). A split GGUF is listed once, with all its parts' size, and a quantization a repository holds twice is listed once. Vision projectors (`mmproj-*`) are not listed.
* **Trust & Governance Signals:** Surfaces repository author, download count, last updated date, and SPDX license tag (e.g., `Apache 2.0`, `MIT`, `Gemma`, `Llama`) before the user initiates a multi-gigabyte download.

### Download & Roster Activation UX
* **Pre-flight:** Before **Download and add**, the free disk space where Ollama keeps its models must be at least the file's size plus 10%; otherwise the download is blocked, with the space needed and free. A **Too large** fit badge only warns: Ollama runs part of the model in system memory, much more slowly, and the user may still download it.
* **Editable Display Name:** Raw Ollama URIs like `hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M` are stored as the underlying `providerModelId`, while Alembra generates a human-readable display name from the repository and quantization (e.g., `Qwen3 Coder 30B A3B Instruct (Q4_K_M)`). The name follows the chosen quantization until the user edits it, can be reset to the generated one, and must be unique in the Model Inventory.
* **Streaming Progress:** Each download keeps its tile in Panel 2, with percent, size, speed (MB/s) and time left, and a **Cancel** button. Cancelling asks first and says that Ollama keeps the partial download and resumes it on the next pull of the same model, even after Ollama restarts: it does not prune partial downloads (confirmed in step B1 with Ollama 0.32.1). While any download runs, the status bar shows **Downloading 1 model · 42%**, whose details list each download with **Cancel**, so users can keep consulting.
* **Failed downloads:** a download that fails stays in the list as *Could not download …*, with Ollama's reason in plain words, **Try again** (which goes on from what Ollama kept) and **Dismiss**. * **Finishing pulls Ollama gives up on:** Ollama 0.40.25 and 0.40.26 fail some `hf.co` pulls with `http: no Location header in response` after the main GGUF has downloaded, when Hugging Face serves a small file such as `system` directly instead of by redirect ([ollama/ollama#20912](https://github.com/ollama/ollama/issues/20912)). The Local Model Gateway then finishes the pull itself, so the user sees an ordinary download: it reads the same manifest from Hugging Face's registry, downloads each file Ollama lacks (such as a vision projector), checks every file against its SHA-256 digest, gives it to Ollama (`/api/blobs`), and creates the model under the name that was pulled (`/api/create`, with the GGUF files, template, system prompt and parameters from the manifest). The Hugging Face token, when set, is sent only to Hugging Face. If that fails too, the download fails with both reasons. Verified on a real device with Ollama 0.40.25 and `unsloth/Mistral-Small-3.2-24B-Instruct-2506-GGUF:Q4_K_M`: the model was created with completion, vision and tools.
* **Post-Download Action:** Registers the model in the Model Inventory with `llmType: onDevice` and what Ollama reports (size on disk, quantization), plus its source and license; runs the smoke test (step A9); and, in the model's details, offers **Add to the Model Roster** and **Add to the Active Roster** once the test passes, or **Test again** if it fails.
* **The Model Inventory follows Ollama:** Every model in this device's Ollama is in its Model Inventory. A model already there, such as one pulled with the `ollama` CLI, is added on its own with what Ollama reports and source `imported`, without opening it, smoke testing it (which would load it) or offering it to the Model Roster. Ollama is scanned again at startup, when the window comes back to the front, and every 30 seconds while the app is open, so changes made outside Alembra show up. Models downloading now, and entries for other devices, do not count. A model whose weights were deleted outside Alembra (`ollama rm`) stays in the Model Inventory with its settings, shown as *Not in Ollama on this device* and offline, so it cannot be consulted; its details offer **Download again**, or it can be removed.
* **Remove:** **Remove from Model Inventory** on an On Device model deletes its weights from Ollama on this device too, after asking, and the confirmation says how much space that frees: the Model Inventory mirrors Ollama, so weights left behind would add the model again at the next scan. The weights stay only when another Model Inventory entry on this device uses them (the same `providerModelId`), when they are on another device (where Alembra adds the model again unless they are deleted there), or when they are already gone from Ollama. While Ollama cannot be reached, a model whose weights must be deleted cannot be removed. If the weights cannot be deleted, the model stays. The model leaves the Model Roster and the Active Roster, and the confirmation warns first when its Training Mode is not **Not training**.
* **Test connection and the smoke test:** **Test connection** on an On Device model checks its connection and, when this device can run it, runs `validate`: whether it is in Ollama; a short deterministic prompt (*Reply with exactly this sentence and nothing else: The smoke test passed.*, at temperature 0 and at most 256 tokens, with thinking off for thinking models) that checks that the answer streams, stops cleanly (a broken chat template does not) and is complete; load time, time to first token, tokens per second and resident GPU memory; and its capabilities from Ollama `/api/show` (chat, tools, vision, thinking), with no extra prompts. The model's details show the result under **Test results**, marked with the time of the test, and a failed test says why. **Test** in that section runs the same check: it loads the model if it is not loaded, tests it, and leaves it loaded as **Keep loaded when idle** says (the test sends that setting as Ollama's `keep_alive`, so a model set to stay loaded is not cut back to Ollama's five-minute default). The same test runs after a download or an import.
* **Loaded models and GPU memory:** A model's details show whether it is in GPU memory now, with **Load now** or **Unload now**. **Load now** keeps it loaded as long as its **Keep loaded when idle** setting says (Ollama's default of five minutes when that is *unload after each answer*). The status bar's GPU item shows the memory Ollama reports in use against the GPU's total (for example **GPU 19.8 / 24 GB**), and its details list each loaded model, with its size and when it unloads if idle, each with **Unload**. The On Device management page's **GPU memory** section lists the GPU's memory and what the On Device models in the Model Inventory would use if all were loaded at once, so the user can see whether they fit; what is loaded now is left to the status bar and each model's details. When the Active Roster's On Device models need more GPU memory together than the GPU has (from each model's estimate at its context window), the composer shows one line: *These models will take turns on the GPU, so answers will be slower.*
* **Failures in a Roster Consultation:** When an On Device model's response fails, its Model tab says why in plain words, with Ollama's own message below, and offers quick actions. **Out of memory**: the GPU memory the model needs at its context window against what the GPU has, with **Lower the context window** (to the largest smaller option whose estimate fits the GPU) and **Choose a smaller quantization** (opening the model's quantizations on Hugging Face). **Timeout**: **Run the Local Device Doctor**. **Template error**, an answer that runs on past its end: **Run the smoke test**. What streamed before the failure is kept, the other models' responses are unaffected, and the Distillation Model runs over what arrived. Every failed response, On Device or not, also offers **Try again** (D90).

---

## 4. Hardware Profiling & VRAM Fit Heuristic

Before a user downloads a multi-gigabyte GGUF, the Local Model Gateway (D41) probes local hardware (NVIDIA CUDA via `nvidia-smi`/NVML, Apple Silicon unified memory, AMD ROCm, or system RAM fallback) and computes a fit status for each quantization:

```text
Estimated Runtime VRAM = GGUF File Size + Context KV-Cache Overhead (default ~20% buffer, min +1.5 GB)
```

The overhead is taken at a context window of 8192 tokens, the default for a new model, and grows in proportion to a longer one; a shorter one does not count as smaller. When the Local Model Gateway knows a model's KV cache per token (from its architecture in Ollama `/api/show`: layers × KV heads × head size × 2 × 2 bytes), an installed model's estimate uses it instead:

```text
Estimated Runtime VRAM = GGUF File Size + Runtime Buffers (10%, min 1.5 GB) + KV Cache per Token × Context Window
```

A model's details show the estimate and fit badge at its context window, and both follow the context window as it is changed (step A7).

**Starting at the largest context window that fits (D90):** an On Device model is given the largest context window option whose estimate fits the GPU when it is put to work (checked into the Model Roster, selected in it, sent a prompt, or picked as the Distillation Model). The options stop at the longest context the model was trained for, `<architecture>.context_length` in Ollama `/api/show`, which the Local Model Gateway reports as `maxContextWindow`. A window the user picks is kept until **Fit the GPU** in the model's details; it grows only when a Distillation needs more. The file-size heuristic overestimates long contexts for models with few KV heads, which is why the architecture is used when it is known.

The estimate is compared with the GPU's **total** memory, or three quarters of RAM on unified memory. Free VRAM is not used, because it changes whenever a model loads or unloads. The badges are monochrome, with the status shapes (D40):

| Estimate ÷ GPU memory | Badge |
| :--- | :--- |
| below 85% | ● **Fits GPU** |
| 85% to 100% | ▲ **Tight fit**: a longer context window may not fit |
| over 100% | ■ **Too large**: Ollama splits it across CPU and GPU, which is slow but works |
| no usable GPU | ▲ **No GPU: runs on the CPU** |

---

## 5. Local Model Gateway API

The client reaches Ollama, the machine's hardware, and Hugging Face only through the Local Model Gateway on the user's machine (D41), the same on web and desktop. The contract is `OnDeviceService` in [`app/lib/data/repositories.dart`](../app/lib/data/repositories.dart). `HttpOnDeviceService` (`app/lib/data/local_model_gateway/`) implements it over `dio`: dart:io's client on desktop, and in a browser the Fetch API, so server-sent events stream in both. The app uses it when a Local Model Gateway answers at the URL in Settings when the app starts, and otherwise the sample one (`app/lib/data/mock/mock_on_device.dart`); the sample-data build at alembra.org/app always uses the sample one, so it never asks a visitor's browser for access to their computer.

| Method | Route | Returns |
| :--- | :--- | :--- |
| `status` | `GET /api/v1/device` | Local Model Gateway version, and this machine's id and name (D42) |
| `hardwareProfile` | `GET /api/v1/device/hardware` | OS, CPU, RAM, GPU and VRAM (or unified memory), free disk space |
| `listInstalled` | `GET /api/v1/device/models` | Every model in Ollama, including ones not in the Model Inventory, with its KV cache per token and longest context (`kvBytesPerToken`, `maxContextWindow`) when its architecture says, and its `capabilities` (such as `vision`) |
| `documentText` | `POST /api/v1/device/documents/text` | A PDF's text and page count (D92), read with `pypdf`; works under Offline Lock |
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
| `updateOllama` | `POST /api/v1/device/ollama/update` | Streams downloading (while Ollama keeps running), stopping, installing and starting the latest Ollama; on failure the old version runs again |
| `setHfToken` | `PUT /api/v1/device/hf-token` | Validates a Hugging Face token with the Hub and keeps it in the operating system's credential store (or a file only this user can read); `{"accepted": …}` only, the token is never returned (D45) |
| `ollamaPublicKey` | `GET /api/v1/device/ollama/public-key` | The key Ollama signs private-repository pulls with |
| `setOfflineLock` | `PUT /api/v1/device/offline-lock` | While on, every request that leaves the machine is refused, including every pull |

Errors reach the app as the domain's exceptions: `LocalModelGatewayUnreachableException` when nothing answers (in Chrome, with `localNetworkDenied` when the user refused Local Network Access, read from the Permissions API), `OfflineLockedException` for the Local Model Gateway's 403 under Offline Lock, `OllamaUpdateException` when an update does not finish, and otherwise `LocalModelGatewayException` with the Local Model Gateway's explanation (FastAPI's `detail`, or a stream's `error` event). Cancelling a pull's subscription aborts its request, and Ollama stops the download where it is; the next pull resumes it.

The desktop app starts its bundled copy when it opens, unless a Local Model Gateway already answers at the URL in Settings, and stops it when it closes (`LocalModelGatewayLauncher`, step B7); if port 4001 is taken it listens on a free port and the app uses that URL. The web app shows how to install it: on Linux, one command that installs it as a user service (`https://alembra.org/local-model-gateway/`). The client and the Local Model Gateway share one version number; the Doctor warns when they are of different releases.
