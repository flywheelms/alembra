# Preference Store

The **Preference Store** keeps every Roster Consultation for the long term, in the user's Knowledge Cloud. For each consultation it holds:
* every turn, and every response with its provenance;
* the Distillation;
* every Refinement version;
* the Preference Pairs derived from them.

Capture is always on and independent of training (D36). The data can be analyzed, exported, or trained into a model configured later.

The Preference Store is the user's own **Google Drive** (D50). The client reads and writes it directly, on web and desktop, with no Alembra server, and each device keeps a full local copy that works offline and under Offline Lock (Consultation K4; built in [Consultation C4](../SDLC/3-Construction/Consultation_TaskList.md#c4-the-drive-store-and-sync-k4-k10-k11-g1-to-g5-g7)). How it is laid out in Drive, and how devices stay in step, is in [GoogleDrive.md](GoogleDrive.md). Until C4, the client uses an in-memory mock seeded with the sample consultations.

## The contract

The client reaches the Preference Store only through `KnowledgeCloudService` ([`app/lib/data/repositories.dart`](../app/lib/data/repositories.dart)). The same contract is implemented by the mock ([`mock_knowledge_cloud.dart`](../app/lib/data/mock/mock_knowledge_cloud.dart)) and by `DriveKnowledgeCloudService` (C4). In Drive, every change is a record that is only ever added; the fold that builds this contract's objects from the records is described in [GoogleDrive.md](GoogleDrive.md#building-the-state).

| Group | Operations |
| :--- | :--- |
| The Knowledge Cloud | `info`: kind (On Device, Personal or Shared), device, where the store lives, storage used, and counts of consultations, turns, Refinements and pairs |
| Lists | `listConsultations`: one page of a Panel 2 tab (Active, Pinned, History or Archived; Consultation K8), or of `removed`, the consultations deleted from the lists with their data kept, which only the Dataset view lists (D82), with a cursor for the next page. `loadConsultation`: a whole consultation with its turns |
| A consultation | `createConsultation` (only once a consultation is described or sent a prompt), `renameConsultation`, `setActive`, `setPinOrder` (pin at a fractional order key, move a pin, or unpin with null), `setTag` (add or remove one tag), `removeTurn` (Stop, or Delete turn in the Dataset view), `archive`, `restore`, `remove` (from the lists, keeping its data; D71), `delete` (with its data; its Drive folder goes to the Trash for 30 days, or with `skipTrash` is deleted at once, D72; every device's local copy is erased and compacted, D73) |
| A turn | `appendTurn` (when the prompt is sent), `recordResponse` (when a response ends), `recordSummary`, `saveRefinement` (a new version), `deleteRefinement` |
| Finding and exporting | `search` (prompts, responses and Refinements; archived ones when asked), `exportConsultations` (JSONL, one consultation per line) |
| Preference Pairs | `listPairs`, `updatePair` (review status and tags), `deletePair`, `exportPairs` (training JSONL: `prompt`, `chosen`, `rejected`, and for a turn with images `images`, data URIs in the order the prompt's `<image name="…"/>` markers name them, D93) |

These rules apply to every implementation:

* **Writes are safe to repeat.** Records are named by client-generated ids, so sending a write again changes nothing.
* **Archived means read-only.** An archived consultation can be read, but not continued, opened or pinned until it is restored. It stays captured, exportable and usable for training.
* **The store derives Preference Pairs itself** (D47), whenever a Refinement is saved or deleted, a Distillation is recorded or a response is recorded. It uses the same rule as the client, `preferencePairsFor` in [`app/lib/domain/consultation.dart`](../app/lib/domain/consultation.dart):
  * the latest saved Refinement is the chosen side; without one, the Distilled Response of a finished, up-to-date Distillation whose model is training-eligible (D81; the turn records that model's `governance`, so an OpenRouter Model's Distillation never trains);
  * every response that finished from a model that was training-eligible when it answered is a rejected side (D122): the response records that model's `governance`, so a RAG-only model's response, such as an OpenRouter Model's by default, is never in training data, not even as the rejected side. A response without recorded governance is treated as RAG-only. The Dataset view lists each RAG-only model under the turn's pairs with a note that no pair is generated from its response;
  * pair ids are `<turnId>~<modelId>`, so the client and the store name each pair the same way.
* **Sample responses are never training material** (Consultation K10). A response from the review build's mock Gateway, which still serves OpenRouter Models, is captured with `sample: true`. Its pairs are marked `sample`. Exports leave sample responses and pairs out unless asked for.

## What each model is sent

A follow-up prompt sends every model the same thread (D51, Consultation K7; `chatHistoryFor` in [`app/lib/domain/consultation.dart`](../app/lib/domain/consultation.dart)):
* each earlier turn's prompt;
* then what that turn carries forward: the user's saved Refinement or, without one, its finished Distillation;
* a turn with neither (the Distillation failed, or had not finished when the next prompt was sent) gives the model's own answer, and is left out for a model that did not answer it.

So a model new to a consultation sees the same thread as the others. The model's own settings (system prompt, temperature, context window, `keep_alive`) are applied by the Gateway that serves it. Cancelling the response stream stops the answer.

## The capture format, version 1

Defined in [`app/lib/data/consultation_json.dart`](../app/lib/data/consultation_json.dart). It is the same in the client, the Knowledge Cloud's API and the JSONL export (Consultation K11).
* **Times** are UTC ISO 8601 strings.
* **Enumerations** are written by name. A name this client does not know reads as a safe default.
* **Versions:** documents carry `schemaVersion`. A document from a newer version is refused rather than misread.

### Consultation

| Field | Type | Notes |
| :--- | :--- | :--- |
| `schemaVersion` | integer | `1` |
| `id` | string | Client-generated |
| `title` | string | The description the user gave it, or the first prompt's opening words; may be empty |
| `createdAt`, `updatedAt` | string | `updatedAt` changes with every turn, response, Distillation and Refinement |
| `activeSince` | string or null | When it was opened in the Active tab; null when closed |
| `pinnedOrder` | number or null | Its place in the Pinned tab, a fractional order key: pins sort by it, then by id. Moving a pin sets only its own key, between its new neighbours'; a new pin goes after the last. Null when not pinned (D77) |
| `archivedAt` | string or null | When it was archived; null when not |
| `removedAt` | string or null | When it was deleted from Alembra's lists with its data kept (D71); null when not. Such a consultation is in no tab or search, but its turns, Refinements and Preference Pairs stay and are exported |
| `blindMode` | boolean | Blind Mode in this consultation (D53); false when missing |
| `tags` | array of strings | Its tags (D79): trimmed, single-spaced, lower case, each once, alphabetical. Edited in the Dataset view; searched in Dataset Panel 2. Empty when missing |
| `importedFrom` | object or absent | Who shared an imported consultation (D80): `name`, `email`, `sharedAt`. Absent for the user's own. Searched by Dataset Panel 2's **Import Source** and **All** (D83); set by Import (EP-016) |
| `turns` | array of turns | Oldest first |

### Turn

| Field | Type | Notes |
| :--- | :--- | :--- |
| `schemaVersion` | integer | `1` |
| `id`, `prompt`, `createdAt` | string | |
| `files` | array | The files added to the turn (D91, D92), in the order added; absent reads as none. Each has `name`, `kind` (`text`, `pdf` or `image`; absent reads as `text`) and `text` (a text file's contents or a PDF's text); an image also has `image` (its bytes in base64) and `mimeType`, and a PDF `pages`. The models, the Distillation Model and training see a text file or PDF's text between `<file name="…">` and `</file>` and an image as `<image name="…"/>`, ahead of the prompt; only models that can see get the images themselves |
| `responses` | array of responses | In the Active Roster order when the prompt was sent |
| `summary` | object | `text`, `status` (`waiting`, `streaming`, `done`, `error`), `modelId` (the Distillation Model picked for this turn; D67), `templateVersion` (the version of the Distillation Model settings it was given, such as `v2`), `governance` (`trainingEligible` or `ragOnly`: the governance of the model that wrote it, which decides whether it can train, D81; absent reads as `ragOnly`), `outOfDate` (a response arrived or was retried after it ran) |
| `refinementVersions` | array of Refinements | Oldest first; only the latest is training material |

### Response

| Field | Type | Notes |
| :--- | :--- | :--- |
| `modelId`, `blindLabel` | string | The Model Library id, and the A, B, C… label used in Blind Mode and by the Distillation |
| `text`, `status` | string | `status`: `waiting`, `streaming`, `done` or `error` |
| `tokens` | integer | The model's own count when it reports one, otherwise the number of streamed pieces |
| `latencyMs` | integer or null | Time to the first token, measured by the client from when the prompt was sent, so it includes loading the model |
| `promptTokens` | integer or null | Tokens in the conversation the model read, when the model reports it (On Device models do) |
| `tokensPerSecond` | number or null | Generation speed, when the model reports it |
| `durationMs` | integer or null | The whole answer's time as the model reports it, loading included |
| `failure`, `errorDetail` | string or null | Why it failed (`outOfMemory`, `timeout`, `template`, `other`), and the provider's own message |
| `sample` | boolean | Sample text, never training material |
| `provenance` | object or null | The model as it was when the prompt was sent: `modelName`, `provider`, `llmType`, `governance`, `temperature`, `contextWindow`, `providerModelId` and `quantization` (On Device) |

### Refinement

| Field | Type | Notes |
| :--- | :--- | :--- |
| `version` | integer | 1, 2, 3… |
| `text`, `savedAt` | string | |
| `contributions` | array | Unused and always empty; kept so files written so far still read (D89). |

### Preference Pair

| Field | Type | Notes |
| :--- | :--- | :--- |
| `schemaVersion` | integer | `1` |
| `id` | string | `<turnId>~<rejectedModelId>` |
| `turnId`, `prompt` | string | `prompt` is the turn's prompt with its files ahead of it (D91), as the models saw it |
| `chosen` | string | The user's Refinement or, without one, the Distilled Response |
| `source` | string | `refinement` or `distillation` (D81); absent reads as `refinement` |
| `rejectedModelId`, `rejected` | string | A response that finished |
| `createdAt` | string | When the Refinement was saved; for a pair from the Distillation, when the turn was asked |
| `status` | string | `pending`, `approved` or `excluded` |
| `tags` | array of strings | |
| `sample` | boolean | The rejected side is a sample response |

**Training export.** A pair exports as one JSONL line with the common DPO fields only: `{"prompt": …, "chosen": …, "rejected": …}`.
