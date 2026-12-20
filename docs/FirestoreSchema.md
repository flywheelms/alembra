# Firestore Schema

All configuration data is stored in Firestore (see [TechnologyStack.md](TechnologyStack.md)). Until the real adapter exists, the client uses an in-memory mock of Firestore holding exactly these documents, so the UX can be designed, built, and signed off against the real data model. The schema is defined in code in [`app/lib/data/firestore_schema.dart`](../app/lib/data/firestore_schema.dart); the mock is in [`app/lib/data/mock/mock_firestore.dart`](../app/lib/data/mock/mock_firestore.dart).

Firestore holds **configuration only**. Secrets (provider API keys) stay in the Gateway. Consultations and Preference Pairs live in the backend-owned Preference Store, not in Firestore.

## Paths

| Path | Contents |
| :--- | :--- |
| `users/{uid}/settings/app` | App-wide settings: one document per user |
| `users/{uid}/roster/{modelId}` | The Model Inventory: one document per model; the document id is the model id. Read with `orderBy('order')` |

## `users/{uid}/roster/{modelId}`

| Field | Type | Notes |
| :--- | :--- | :--- |
| `name` | string | Display name |
| `provider` | string | Provider or route, such as `Anthropic via LiteLLM` |
| `LLM_type` | string | The model category: `frontierSaas`, `onDevice`, `personalKnowledgeCloud`, or `sharedKnowledgeCloud` (see [CoreLexicon.md](CoreLexicon.md#model-categories)) |
| `governance` | string | BYOM Governance: `trainingEligible` or `ragOnly` |
| `temperature` | number | |
| `contextWindow` | integer | Tokens |
| `systemPrompt` | string | May be empty |
| `quantization` | string or null | Knowledge Cloud models, such as `Q4_K_M` |
| `vramGb` | number or null | VRAM footprint |
| `inRosterBar` | boolean | Checked in the Roster column of the Model Inventory: in the Model Roster. Only a reachable model can be checked; an offline one is unchecked |
| `active` | boolean | Selected in the Model Roster: in the Active Roster. Only true when `inRosterBar` is true |
| `costPer1kTokens` | number | Estimated cost; 0 for self-hosted models |
| `trainingMode` | string | Whether, and how, the model is trained (D36): `off`, `continuous`, or `batch`. Always `off` for Frontier SaaS. Missing in older documents, which read as `off`. |
| `batchSchedule` | string | When a `batch` model is trained: `nightly`, `weekly`, or `whenEnoughData`. |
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
  "batchSchedule": "nightly",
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
| `voiceInputSeconds` | integer | Voice input turns off after this many seconds (default 10; D39). A document without it reads as 10. |

There is no theme setting: the app is dark only. There is no product or edition setting: there is one version of Alembra.

## Still open

* Where a Shared Knowledge Cloud's model and membership live (an organization-level collection that members' clients read, or copies in each member's roster), and Active Roster presets.
* How a user's Knowledge Cloud connections are recorded (for example, a Gateway URL per Knowledge Cloud), and where the Firestore project lives: in the user's own Google Cloud project, or Alembra's (Q1, Q31).
* Security rules, and the offline and air-gapped questions in [Q1](OutstandingQuestions.md#q1-firestore-vs-sovereignty-and-air-gapped-operation).
