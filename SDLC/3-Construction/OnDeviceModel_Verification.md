# On Device Knowledge Cloud Models — Real-Device Verification (B8)

*2026-12-21. Step B8 of [OnDeviceModel_TaskList.md](OnDeviceModel_TaskList.md).*

The whole On Device flow was run in the real app, on Linux desktop and in a browser, against the real Local Model Gateway and a real Ollama. Three bugs that sample data could not show were found and fixed; the rest passed as designed.

## How it was run

* **Test:** [`app/integration_test/on_device_real_test.dart`](../../app/integration_test/on_device_real_test.dart) drives the app's own widgets (taps, text entry, dialogs) with the real `HttpOnDeviceService`. It is skipped unless `ALEMBRA_LMG_URL` is set, and its header says how to run it on each platform.
* **Desktop:** `flutter test integration_test/on_device_real_test.dart -d linux`: the app in a Linux window, over dart:io.
* **Browser:** `flutter drive -d chrome` with Chromium 159 and its ChromeDriver: the web build over the Fetch adapter, from `http://localhost`.
* **Local Model Gateway:** from source (`alembra-gateway --device`), on port 4120.
* **Ollama:** 0.32.1 as a separate instance (its own port and models folder), so the test's downloads and deletions never touched the models in the machine's own Ollama. `gemma3:270m` was pulled into it beforehand with the Ollama command line, as a model pulled outside Alembra.
* **Machine:** NVIDIA GeForce RTX 5090 Laptop GPU (25.7 GB), driver 595.99.02, CUDA 13.2, 24 cores, Ubuntu.

The models: `qwen3:0.6b` (Ollama library), `unsloth/gemma-3-270m-it-GGUF` Q4_K_M (Hugging Face search), `bartowski/Meta-Llama-3.1-8B-Instruct-GGUF` Q4_K_M (Recommended, 4.92 GB), and `gemma3:270m` (import).

## Results

| Step | Desktop | Browser |
| :--- | :--- | :--- |
| **First run with no Local Model Gateway** | Fail: *Not reachable*; the other checks skipped; **Start** offered and the install command shown | Same, with the web app's install steps |
| **Doctor** | Every check ran: Local Model Gateway, OS, GPU, disk, Ollama and Hugging Face pass; the token *Not set (optional)* | Same |
| **Install from the Ollama library** | `qwen3:0.6b`, 0.52 GB in 54 s; smoke test passed; added to the Model Roster | 0.52 GB in 54 s; smoke test passed; added to the Model Roster |
| **Install from a Hugging Face search** | 9 results; the default Q4_K_M chosen; 0.25 GB in 27 s; smoke test passed | 9 results; Q4_K_M chosen; 0.25 GB in 29 s; smoke test passed |
| **Install from Recommended, cancelled** | Cancelled at 206 MB; nothing installed | Cancelled at 204 MB; nothing installed |
| **…and resumed** | Resumed from 236 MB, not from zero; 4.92 GB in 428 s; smoke test passed | Resumed from 238 MB; 4.92 GB in 437 s; smoke test passed (failed before the fix below) |
| **Import a model pulled outside Alembra** | `gemma3:270m` (Q8_0), with this device's id | Same |
| **Modify** | Renamed; **Keep loaded when idle** set to keep loaded | Same |
| **Smoke test** (Test connection) | Passed: load 923 ms, first token 81 ms, 182 tokens/s, 4.31 GB; completion, tools, thinking | Passed: load 916 ms, first token 102 ms, 158 tokens/s, 4.31 GB; completion, tools, thinking |
| **Load and unload** | Loaded at 4.31 GB, kept loaded (no expiry); unloaded | Same |
| **Remove from Alembra only** | Gone from the Model Inventory; back under **Already in Ollama** | Same |
| **Remove and delete the weights** | Gone from Ollama too | Same |
| **Roster Consultation under Offline Lock** | Two On Device models only; the Local Model Gateway refused a Hugging Face search and a pull (403); every response done | Same |

The answers in the Roster Consultation are still sample text: inference through the Gateway comes later. What was verified is that only On Device models take part and that Offline Lock reaches the Local Model Gateway.

## Bugs found and fixed

1. **The browser cut off slow answers.** The Fetch adapter timed the 3-second connect timeout up to the answer's headers, which `fetch` waits for, so in a browser any request answered after 3 seconds failed as *not reachable*. The smoke test of the 8B model, which loads it first, took 4.8 s. On desktop the timeout covers only the connection. Now the browser bounds the wait only by the receive timeout, as desktop does. A live test (`ALEMBRA_LMG_VALIDATE`) fails without the fix and passes with it.
2. **Unload now left the model shown as loaded.** Ollama answers an unload a moment before the model leaves `/api/ps` (about a quarter of a second here), so the listing right after still showed it, with **Unload now**, until something refreshed. The Local Model Gateway now answers only once Ollama no longer lists the model.
3. **Load now ignored Keep loaded when idle.** The client never sent the model's setting, so a model set to keep loaded unloaded after Ollama's five minutes. **Load now** now sends it (Ollama's default when the setting is *unload after each answer*, which would unload it at once). The sample data always used five minutes, so it could not show this.

And one found by the real catalog: **the chosen quantization was out of sight.** A repository can list two dozen quantizations, smallest first; the default, Q4_K_M, was preselected but below the fold, and the list built only the rows in view. The list now scrolls the chosen one into view.

## Observations, not changed

* **The first smoke test after a model is first loaded can report a low speed.** `qwen3:0.6b` measured 1.3 tokens/s on its first run and 655–752 after: Ollama's own timing of the first generation includes the GPU's warm-up. The smoke test reports what Ollama measures.
* **The disk check names Ollama's default models folder** (`/usr/share/ollama/.ollama/models`) when Ollama was started by hand with another `OLLAMA_MODELS`: the Local Model Gateway cannot see another process's environment. It reads the folder correctly for Ollama's own service.
* **Downloads ran at about 10 MB/s** here, so the Recommended model took about seven minutes.

## Not verified here

These need a person, a release, or both:

* **Chrome's Local Network Access prompt** on `https://alembra.org`: Chrome asks only on HTTPS pages, and the browser run was on `http://localhost`. Needs the site deployed and a click on **Allow**, and once on **Block** to see the Doctor's *Blocked by the browser*.
* **The one-command install from a release** (`install.sh` downloading `alembra-local-model-gateway-linux-x64.tar.gz`): tested against a local archive in B7; needs a `v*` tag.
* **Updating Ollama on a real installation:** it replaces the machine's Ollama and asks for the password (`pkexec`), so it was not run here; the install script was tested on a temporary folder in B2.
* **Closing the window:** the Local Model Gateway exits with the app's process (tested in B7); the app's own exit request was not exercised.
* **macOS and Windows:** not packaged yet (B7).
