# Alembra — OpenRouter Model Library

*Last updated: 2026-12-18*

This document defines how Alembra fills and maintains the **OpenRouter Models** (`LLM_type: frontierSaas`) section of a new user's default Model Library. It sets the rules: the activation routes, the catalog data model, how models are placed and retired, and the first-run experience. The models themselves are **data in a remote catalog**, not text in this document or code in the app, so the list can keep up with new models without a release. The tables in [Seed Catalog](#seed-catalog-as-of-2026-12-18) are a dated starting point for that catalog.

Every OpenRouter Model exposes a programmatic HTTP API (native or OpenAI-compatible) that the Gateway invokes directly or through LiteLLM. Its open design questions are Q25 to Q30.

---

## Engineering Priorities

Rapid, frictionless adoption is a primary design goal for Alembra.

| # | Priority | Measurable target |
| :--- | :--- | :--- |
| E1 | A new user can start their first Roster Consultation within 2 minutes | From first launch to the first streamed token, with no install beyond the app and no credit card |
| E2 | A user can quickly bring the OpenRouter Model vendor accounts they already have | Connecting an existing vendor account takes one browser round trip, with Alembra opening the right page and testing the key |
| E3 | A user has easy access to a broad, constantly evolving range of LLMs with no outside research | New models appear in the catalog within days of release, each with plain-language role, price, and context length |

### How each priority is met

| Priority | Mechanism | Blocked by |
| :--- | :--- | :--- |
| E1 | A starter Gateway that needs no install, plus a single primary first-run action ([First-Run UX](#first-run-ux)) | Q25, Q29 |
| E2 | Activation routes the vendors permit: OAuth where offered, otherwise a guided deep link to the key page with an instant connection test | Q26, Q30 |
| E3 | A remote catalog, refreshed automatically from provider model lists and reviewed before publishing ([The Catalog](#the-catalog)) | Q27 |

### Consumer subscriptions are not API access

Most frontier vendors bill **consumer chat subscriptions** (such as ChatGPT Plus or Claude Pro) separately from **developer API usage**, and some restrict third-party apps from using a consumer login. Alembra only uses routes a vendor officially permits, so a user is never put at risk of losing their account. E2 is therefore about the vendor *accounts* a user already has, not their chat subscriptions. Whether any vendor permits subscription-based access is tracked in Q26 and recorded per provider in the catalog's `subscriptionAccess` field.

---

## Activation Routes

Each provider in the catalog is tagged with the routes it supports. The first-run UX offers them in this order.

| Route | What the user does | What Alembra receives | Status |
| :--- | :--- | :--- | :--- |
| **Starter Gateway** | Nothing: it works on first launch | Access to a small set of free or Alembra-funded models through an Alembra-hosted Gateway | Proposed (Q25, Q31) |
| **OAuth (1-click)** | Signs in through the browser with OAuth PKCE (for example, OpenRouter) | A scoped API key, sent straight to the Gateway | Available where the vendor offers it |
| **Free API tier** | Signs in with an existing account and creates a free-tier key, with no credit card (for example, Google AI Studio, Z.AI, OpenRouter `:free` models) | A free-tier API key | Free tiers are rate-limited and may change at any time. Some may use prompts for training (Q28) |
| **Guided key deep link (BYOK)** | Alembra opens the vendor's exact "Create API key" page. The user pastes the key, and Alembra tests it immediately | A paid API key | Always available |

**Aggregators are a route, not a tier.** One OpenRouter sign-in reaches models from OpenAI, Anthropic, Google, xAI, Mistral, DeepSeek, and others, plus its `:free` models. A model may be reachable both directly and through an aggregator. Which route Alembra prefers, and how the two appear in the Model Library, is Q30.

**Keys never touch Firestore or the client.** Whatever the route, the key is sent to the Gateway and stored only there (decision D7).

---

## The Catalog

### Where it lives

*Proposed, pending Q27.* The catalog is a set of global, read-only Firestore documents that Alembra publishes:

| Path | Contents |
| :--- | :--- |
| `catalog/frontier` | Catalog metadata: `version`, `publishedAt` |
| `catalog/frontier/models/{catalogId}` | One document per catalog model |

When a user adds a catalog model, a `users/{uid}/roster/{modelId}` document is created from it (see [FirestoreSchema.md](FirestoreSchema.md)), recording the `catalogId` it came from. A user's own changes, such as temperature or system prompt, are never overwritten by a catalog update. [FirestoreSchema.md](FirestoreSchema.md) is updated when Q27 is decided.

### Fields

| Field | Type | Notes |
| :--- | :--- | :--- |
| `name` | string | Display name, such as `Claude Sonnet 5.5` |
| `provider` | string | `OpenAI`, `Anthropic`, `Google`, `Meta`, … |
| `providerModelId` | string | The exact model id the provider's API expects |
| `tier` | string | `core` or `challenger` (see [Placement Rules](#placement-rules)) |
| `role` | string | Plain-language role, such as `Flagship (Reasoning / Agentic)` |
| `protocol` | string | `openai`, `anthropic`, `gemini`, or `openaiCompatible` |
| `routes` | array of string | `starter`, `oauth`, `freeTier`, `byok`, `aggregator` |
| `keyUrl` | string | The vendor's "Create API key" page, for the guided deep link |
| `contextWindow` | integer | Tokens |
| `pricePer1MInput` | number or null | US dollars; null if unknown |
| `pricePer1MOutput` | number or null | US dollars; null if unknown |
| `freeTier` | boolean | A free API tier exists |
| `freeTierTrainsOnPrompts` | boolean or null | The free tier's terms allow the vendor to use prompts for training (Q28); null if unknown |
| `subscriptionAccess` | string | `none`, `permitted`, or `unknown`: whether the vendor permits third-party access through a consumer subscription (Q26) |
| `source` | string | Where the price and context length came from (provider models API, OpenRouter models API, or a pricing page URL) |
| `verifiedAt` | timestamp | When a person last confirmed the entry |
| `deprecated` | boolean | Hidden from new users. Existing users see a notice (see [Retirement](#retirement)) |
| `order` | integer | Position within its tier |

### Sources and refresh

1. **Automatic.** A scheduled job reads each provider's models endpoint and OpenRouter's models API, which reports pricing and context length, and produces a proposed change set.
2. **Reviewed.** A person approves the change set: the new models, their tier and role, and any price changes. Approval sets `verifiedAt`, increments `version`, and publishes.
3. **Delivered.** Clients read the catalog on startup and pick up changes without an app release.

Prices are always **indicative**, show their `source`, and are never presented as a quote.

### Placement rules

* **Core (default visible).** Each core provider's current flagship, everyday workhorse, and fast/budget model. These are shown at the top of the OpenRouter Model picker.
* **Challenger (expandable).** High-performing alternatives that add diversity to a Roster Consultation, often at much lower cost. These sit behind "Show more".
* A model is promoted or demoted when the reviewer changes its `tier`. No app change is needed.

### Retirement

When a provider retires a model, the catalog marks it `deprecated` and names a successor. Users who have it in their Model Library see the model as offline once the provider stops serving it (see [UX_Layout.md](UX_Layout.md#connection-health)), and Panel 3 offers the successor.

---

## First-Run UX

1. **One primary action.** The first-run screen offers a single primary action that reaches E1 without a credit card: the Starter Gateway if Q25 adopts it, otherwise **"Connect with OpenRouter (1-click)"**. Everything else is a secondary choice.
2. **Pre-selected free models.** The free models are pre-checked in the Roster column with a `Free Tier` badge, so the first Roster Consultation fans out across several models straight away. Free tiers are rate-limited, so a full Active Roster may hit a limit on the first prompt. The app shows a clear "free limit reached" state instead of a generic error (Q29).
3. **Direct vendor accounts.** A **"Get key →"** button beside each vendor opens the exact API key page, and **"Test connection"** runs as soon as a key is pasted.
4. **Subscription note.** Direct vendor cards say: *"API access is billed separately from ChatGPT Plus / Claude Pro subscriptions."*
5. **Privacy badge.** Models whose free tier allows training on prompts carry a visible badge (Q28).

---

## Seed Catalog (as of 2026-12-18)

The first catalog will be loaded from these tables. **Model names, prices, and free-tier terms are unverified:** confirm each entry against the vendor's own pages and set `verifiedAt` before publishing. Cells marked *to confirm* are incomplete.

### Core providers

| Provider | Model | Role | Protocol | Indicative price (in / out per 1M) | Routes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **OpenAI** | GPT-6.3 Astra | Flagship (Reasoning / Agentic) | OpenAI | ~$8.00 / $40.00 | BYOK, aggregator |
| **OpenAI** | GPT-6.2 Sol | Workhorse (Coding / Research) | OpenAI | $2.00 / $10.00 | BYOK, aggregator |
| **OpenAI** | GPT-6 Luna | Fast / Budget | OpenAI | $0.10 / $0.50 | BYOK, aggregator |
| **Anthropic** | Claude Fable 5.2 | Flagship (Deep Reasoning / Agentic) | Anthropic | $8.00 / $40.00 | BYOK, aggregator |
| **Anthropic** | Claude Opus 5.5 | Flagship (Long-Horizon Coding) | Anthropic | $4.00 / $20.00 | BYOK, aggregator |
| **Anthropic** | Claude Sonnet 5.5 | Workhorse (Everyday / Coding) | Anthropic | $2.00 / $10.00 | BYOK, aggregator |
| **Anthropic** | Claude Haiku 5.5 | Fast / Routing / Budget | Anthropic | $0.10 / $0.50 | BYOK, aggregator |
| **Google** | Gemini 4 Neon | Flagship (Overall / Coding) | Gemini / OpenAI-compatible | $3.00 / $15.00 | BYOK (Google AI Studio), aggregator |
| **Google** | Gemini 4 Carbon | Flagship (Multimodal / Long Context) | Gemini / OpenAI-compatible | $4.00 / $20.00 | BYOK (Google AI Studio), aggregator |
| **Google** | Gemini Helium | Value Flagship (1M Context) | Gemini / OpenAI-compatible | $1.50 / $7.50 | BYOK (Google AI Studio), aggregator |
| **Google** | Gemini 4 Hydrogen | Fast / Free-Tier Entry | Gemini / OpenAI-compatible | $1.50 / $7.50; free tier | **Free API tier** (Google sign-in), BYOK, aggregator |
| **Meta** | Muse Spark 1.1 | Flagship (Multimodal / Reasoning) | OpenAI-compatible (`api.meta.ai/v1`) | $1.25 / $4.25 | BYOK (Meta Model API; public preview, US only) |

### Challengers

| Provider | Model | Role | Protocol | Indicative price (in / out per 1M) | Routes |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **xAI** | Grok 4.7 | Flagship (Reasoning / Search) | OpenAI-compatible | $2.00 / $6.00 | BYOK (xAI Console), aggregator |
| **xAI** | Grok 4.3 | Value (1M Context) | OpenAI-compatible | $1.25 / $2.50 | BYOK (xAI Console), aggregator |
| **Mistral AI** | Mistral 5 Flash | Frontier Open-Weight MoE (1M Context) | OpenAI-compatible | $0.21 / $0.60 | BYOK (La Plateforme), aggregator |
| **Mistral AI** | Mistral 5 Nano | Fast / High-Volume MoE (1M Context) | OpenAI-compatible | $0.105 / $0.30 | BYOK (La Plateforme), aggregator |
| **Mistral AI** | Mistral Large 4 | Coding / Cyber Defense | OpenAI-compatible | *to confirm* | BYOK (La Plateforme), aggregator |
| **DeepSeek** | DeepSeek V4 Pro | Flagship Reasoning | OpenAI-compatible | $1.32 / *to confirm* (peak) | BYOK (DeepSeek Platform), aggregator |
| **DeepSeek** | DeepSeek V4.1 Flash | Ultra-Low-Cost Coding / Chat | OpenAI-compatible | $0.30 / $1.20 | BYOK (DeepSeek Platform), aggregator |
| **Moonshot AI** | Kimi K3.1 Pro | Frontier Value / Long Context | OpenAI-compatible | $2.00 / $10.00 | BYOK (Moonshot Console), aggregator |
| **Z.AI** | GLM-5.4 | Flagship | OpenAI-compatible | $1.40 / *to confirm* | BYOK, aggregator |
| **Z.AI** | GLM-4.7-Flash | Free-Tier Entry | OpenAI-compatible | $0.00; free tier | **Free API tier** |

### Aggregators

| Provider | Reaches | Protocol | Routes |
| :--- | :--- | :--- | :--- |
| **OpenRouter** | OpenAI, Anthropic, Google, xAI, Mistral, DeepSeek, and others, plus `:free` models | OpenAI-compatible | **OAuth PKCE (1-click)**, free API tier (`:free` models) |
