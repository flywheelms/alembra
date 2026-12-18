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
| `LLM_type` | string | `frontier`, `personalCloud`, `onDevice`, or `sharedCloud` (see [CoreLexicon.md](CoreLexicon.md)) |
| `governance` | string | BYOM Governance: `trainingEligible` or `ragOnly` |
| `temperature` | number | |
| `contextWindow` | integer | Tokens |
| `systemPrompt` | string | May be empty |
| `quantization` | string or null | On Device and Personal Cloud models, such as `Q4_K_M` |
| `vramGb` | number or null | VRAM footprint |
| `inRosterBar` | boolean | Checked in the Roster column of the Model Inventory: in the Model Roster. Only a reachable model can be checked; an offline one is unchecked |
| `active` | boolean | Selected in the Model Roster: in the Active Roster. Only true when `inRosterBar` is true |
| `costPer1kTokens` | number | Estimated cost; 0 for self-hosted models |
| `order` | integer | Position in the roster |

Connection health is runtime state from the Gateway and is not stored.

Example:

```json
{
  "name": "Claude",
  "provider": "Anthropic via LiteLLM",
  "LLM_type": "frontier",
  "governance": "ragOnly",
  "temperature": 0.7,
  "contextWindow": 200000,
  "systemPrompt": "",
  "quantization": null,
  "vramGb": null,
  "inRosterBar": true,
  "active": true,
  "costPer1kTokens": 0.015,
  "order": 3
}
```

## `users/{uid}/settings/app`

| Field | Type | Notes |
| :--- | :--- | :--- |
| `product` | string | `alembraPro`, `alembraTeam`, or `alembraEnterprise` |
| `isDataSteward` | boolean | |
| `gatewayUrl` | string | |
| `blindModeDefault` | boolean | Start new sessions in Blind Mode |
| `keybindings` | map of string to array of strings | The user's shortcut changes, in VS Code `keybindings.json` key format |
| `zoomLevel` | integer | Steps of 10%; 0 is 100% |

There is no theme setting: the app is dark only.

## Still open

* Where an organization's published Team LLMs live (an organization-level collection that AlembraTeam clients read, or copies in each user's roster), and Active Roster presets.
* Security rules, and the offline and air-gapped questions in [Q1](OutstandingQuestions.md#q1-firestore-vs-sovereignty-and-air-gapped-operation).
