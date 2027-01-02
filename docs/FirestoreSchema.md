# Firestore Schema

> **Firestore in the user's own Google Cloud project (D75).** Settings and the Model Library are kept in Firestore in the user's project, so they follow the user to every device. This replaces D50's plan to keep them in Drive `config.set` records. Consultations stay in Google Drive.

**Where it is kept.** Each device keeps its own copy of these documents (the stand-in in [`app/lib/data/mock/mock_firestore.dart`](../app/lib/data/mock/mock_firestore.dart), saved in shared preferences), so settings work offline and under Offline Lock. [`ConfigSync`](../app/lib/data/firestore/config_sync.dart) keeps that copy in step with Firestore through its REST API ([`firestore_client.dart`](../app/lib/data/firestore/firestore_client.dart)), with the user's Google access token and the `datastore` scope, the same way on web and desktop. On the device the documents sit at the stand-in's `users/mock-user/...`; in Firestore at `users/<Google account id>/...`. The schema is defined in code in [`app/lib/data/firestore_schema.dart`](../app/lib/data/firestore_schema.dart).

**How it syncs.** After each change on the device, every 30 seconds and when Offline Lock is lifted. Each document is compared three ways: the device's copy, the version last synced (kept per account), and Firestore's. A change made on the device is sent; one made elsewhere is applied; when both changed, the other device's wins, so every device ends up the same. The first time an account syncs on a device, its Firestore configuration replaces the device's copy, or, when Firestore has none, the device's copy is sent (moving existing settings). A copy holding another account's configuration is never sent.

**Device-only settings** never leave the device: `gatewayUrl`, `localModelGatewayUrl`, `zoomLevel` and `wipeLocalCopyOnSignOut`. In each roster document, `inRosterBar` and `active` stay on the device too: only a model the device can reach can be in its Model Roster, so another device's roster never replaces it, and a model added elsewhere starts outside it. Connection health is never stored; a change from another device keeps this device's.

**Setup.** The project ID is entered in the Account view's **Firestore** section and kept in shared preferences. Turning Firestore on is described in [FirestoreConfiguration_TaskList.md](../SDLC/3-Construction/FirestoreConfiguration_TaskList.md) (FC1).

Firestore holds **configuration only**. Secrets (provider API keys) stay in the Gateway. Consultations and Preference Pairs live in the Preference Store, not in Firestore (see [PreferenceStore.md](PreferenceStore.md)).

## Paths

| Path | Contents |
| :--- | :--- |
| `users/{uid}/settings/app` | App-wide settings: one document per user |
| `users/{uid}/roster/{modelId}` | The Model Library: one document per model; the document id is the model id. Read with `orderBy('order')` |

## `users/{uid}/roster/{modelId}`

| Field | Type | Notes |
| :--- | :--- | :--- |
| `name` | string | Display name |
| `provider` | string | Provider or route, such as `Anthropic via LiteLLM` |
| `LLM_type` | string | The model category: `frontierSaas`, `onDevice`, `personalKnowledgeCloud`, or `sharedKnowledgeCloud` (see [CoreLexicon.md](CoreLexicon.md#model-categories)) |
| `governance` | string | BYOM Governance: `trainingEligible` or `ragOnly` |
| `temperature` | number | |
| `contextWindow` | integer | Tokens. An OpenRouter Model has the context length in OpenRouter's catalog when it was added, or 8192 when it isn't listed |
| `contextWindowChosen` | boolean | The user picked `contextWindow`, so it is not sized to the GPU when the model is put to work (D90). Missing reads as false |
| `systemPrompt` | string | May be empty |
| `quantization` | string or null | Knowledge Cloud and On Device models, such as `Q4_K_M`; for On Device, as Ollama reports it |
| `vramGb` | number or null | Estimated GPU memory in GB. For an On Device model it is recomputed when its context window changes, from its size and context window (see [HuggingFace_Integration.md](HuggingFace_Integration.md#4-hardware-profiling--vram-fit-heuristic)) |
| `inRosterBar` | boolean | Checked in the Roster column of the Model Library: in the Model Roster. Only a reachable model can be checked; an offline one is unchecked |
| `active` | boolean | Selected in the Model Roster: in the Active Roster. Only true when `inRosterBar` is true |
| `costPer1kTokens` | number | Estimated cost; 0 for self-hosted models |
| `trainingMode` | string | Whether, and how, the model is trained (D36): `off`, `continuous`, or `periodic`. Always `off` for OpenRouter Models. Missing or unknown reads as `off`. |
| `trainingSchedule` | map | Its Training Pipeline's schedule when `periodic` (D84), as a Google Calendar recurring event: `start` (ISO 8601 date and time of the first run, and every run's time of day), `interval` (1 or more), `unit` (`day`, `week`, `month` or `year`), `weekdays` (1 = Monday to 7 = Sunday, for weeks), `monthlyBy` (`dayOfMonth` or `weekdayOfMonth`), `end` (`never`, `onDate` or `afterCount`), `until` (ISO 8601, when `onDate`), `count` (when `afterCount`). Missing reads as daily at 2:00 AM from tomorrow. |
| `trainingTags` | array of strings | The tags whose consultations its Training Pipeline trains on, lower case; empty means all data. |
| `lastTrainingRun` | map or null | Its last training run: `at`, and `oldestTurnAt` and `newestTurnAt`, the oldest and newest data dates of the pairs it trained on (a pair's data date is when its turn was made or its Refinement last saved; ISO 8601; absent when it had none). |
| `trainedPairs` | array of strings | Every Preference Pair its Training Pipeline has trained on, over all runs, as content keys: the first 32 hex digits of SHA-256 over prompt, chosen and rejected joined by NUL (D86), followed by the pair's image data URIs, each after a NUL, when it has any (D93). A pair is selected only while its key is absent, so changed content is trained again. Missing reads as empty. |
| `source` | string or null | On Device only: where the model came from: `ollamaCatalog`, `huggingFace`, or `imported` (already in Ollama, added by the scan). Null for other categories. An On Device document without it, or with a value the client doesn't know (such as `ollamaLibrary`, its name before D121), reads as `imported`. |
| `providerModelId` | string or null | On Device only: the exact Ollama name, such as `gemma3:12b` or `hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M` |
| `fileSizeBytes` | integer or null | On Device only: size on disk |
| `license` | string or null | On Device only: the license as Hugging Face or Ollama reports it; an SPDX id such as `apache-2.0` when there is one, otherwise a name such as `gemma` |
| `keepAlive` | string or null | On Device only: Ollama `keep_alive`, how long the model stays loaded when idle: `5m` (Ollama's default), `30m`, `-1` (keep loaded), or `0` (unload after each answer). Missing reads as `5m` |
| `deviceId` | string or null | On Device only: the machine whose Ollama holds the weights (D42). Missing in older documents: such a model counts as each device's own until the first device whose Ollama has it records itself here; a device without it leaves it unrecorded |
| `deviceName` | string or null | On Device only: that machine's name, such as `workstation` |
| `openWeight` | bool | OpenRouter Models only: an open-weight model (the Open-weight Models tab) rather than a frontier model. Missing reads as false |
| `promptPrice`, `completionPrice` | number or null | OpenRouter Models only: US dollars per token, in and out, from OpenRouter's catalog when the model was added. Estimates an answer's cost when OpenRouter doesn't report the charge. Null or missing when not known |
| `order` | integer | Position in the roster |

Connection health is runtime state from the Gateway and is not stored.

Example:

```json
{
  "name": "Claude",
  "provider": "Anthropic via LiteLLM",
  "LLM_type": "frontierSaas",
  "governance": "ragOnly",
  "temperature": 0.7,
  "contextWindow": 200000,
  "systemPrompt": "",
  "quantization": null,
  "vramGb": null,
  "inRosterBar": true,
  "active": true,
  "costPer1kTokens": 0.015,
  "trainingMode": "off",
  "trainingSchedule": {"start": "2026-12-29T02:00:00.000", "interval": 1, "unit": "day", "weekdays": [2], "monthlyBy": "dayOfMonth", "end": "never", "count": 10},
  "trainingTags": [],
  "lastTrainingRun": null,
  "trainedPairs": [],
  "order": 3
}
```

## `users/{uid}/settings/app`

| Field | Type | Notes |
| :--- | :--- | :--- |
| `isDataSteward` | boolean | Data Steward of a Shared Knowledge Cloud (scope depends on Q35) |
| `gatewayUrl` | string | |
| `blindModeDefault` | boolean | Start new sessions in Blind Mode |
| `keybindings` | map of string to array of strings | The user's shortcut changes, in VS Code `keybindings.json` key format |
| `zoomLevel` | integer | Steps of 10%; 0 is 100% |
| `localModelGatewayUrl` | string | The Local Model Gateway on the user's machine (D41). Default `http://127.0.0.1:4001`; a document without it reads the earlier name, `deviceGatewayUrl`, or else the default. Empty means none. |
| `voiceInputSeconds` | integer | Voice input turns off after this many seconds (default 10; D39). A document without it reads as 10. |
| `cloudBudget` | number or null | What the user plans to spend on their Personal Knowledge Cloud in Google Cloud each calendar month, in US dollars (D61). Null, or missing in older documents, means no budget. |
| `gettingStartedDismissed` | boolean | **Don't show this again** was chosen in Getting started, which is offered each time Alembra opens until then; it follows the user, so no device offers it again. Missing reads as false. |

There is no theme setting: the app is dark only. There is no product or edition setting: there is one version of Alembra.

## Still open

* Where a Shared Knowledge Cloud's model and membership live (an organization-level collection that members' clients read, or copies in each member's roster), and Active Roster presets.
* How a user's Knowledge Cloud connections are recorded (for example, a Gateway URL per Knowledge Cloud).
* Which settings follow the user and which stay on the device ([GoogleDrive.md](GoogleDrive.md#what-is-stored-where), G7).
