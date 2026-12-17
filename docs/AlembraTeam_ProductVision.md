# AlembraTeam & AlembraEnterprise — Product Vision

> **Models change. You retain and build on what you learn.**

AlembraTeam and AlembraEnterprise extend Alembra from a single-user tool into an **organizational intelligence platform**. Like AlembraPro, both are 100% open source under the Apache License 2.0 and are self-hosted on-prem or in a private VPC.

Because the Flutter client is decoupled from storage, inference, and training from Day 1, supporting teams needs no client rewrite: the client's Gateway URL points to AlembraEnterprise instead of a personal AlembraPro backend.

## AlembraPro vs. AlembraTeam + AlembraEnterprise

| Layer | AlembraPro *(Single User)* | AlembraTeam + AlembraEnterprise *(Organization)* |
| --- | --- | --- |
| **Client** | Flutter desktop or web browser | Flutter desktop or web browser (hosted by AlembraEnterprise); any standard laptop, no GPU |
| **Backend Hardware** | 24 GB NVIDIA GPU (local workstation or remote/cloud server) | Central GPU server(s), on-prem or private VPC |
| **Preference Store** | SQLite behind the Gateway | PostgreSQL + object storage behind the Gateway |
| **Inference Engine** | Ollama | vLLM / SGLang cluster serving **Team LLMs**, plus frontier models via LiteLLM |
| **Training** | Overnight Unsloth on the user's GPU | Scheduled Unsloth training on steward-approved data |
| **Long-Term Memory** | Local Qdrant / Chroma | Centralized, RBAC-scoped vector DB |

---

## Why This Matters to Consultancies & Companies

* **Removes the Hardware Bottleneck:** A 30-person consultancy does not need 30 GPU workstations. Everyone runs AlembraTeam on their existing machine or in a browser, while a central AlembraEnterprise GPU server handles overnight training and serves the resulting **Team LLM** in everyone's Active Roster.
* **Captures Institutional Judgment:** When a senior partner or principal engineer leaves, their prompts, reasoning standards, and formatting preferences normally leave with them. With Alembra, their Roster Consultation Winners stay behind and build up inside the Team LLM.
* **Unifies Fragmented Frontier Usage:** If half the team prefers Claude for code and the other half prefers Gemini for strategy, everyone keeps their preferred frontier models while the winning outputs train one shared organizational model. (See the frontier terms-of-service question in [OutstandingQuestions.md](OutstandingQuestions.md).)

---

## Three Guardrails for Multi-User Operation

1. **Curation & Stewardship (Preventing Weight Poisoning):** For a single user, their click is ground truth. On a team, a junior hire's preferences should not automatically override a principal's standards. AlembraEnterprise provides a **Data Steward** review gate (or weighted voting by role) before Preference Pairs are approved for training.
2. **Client Confidentiality (Weights vs. RAG):** Consultancies cannot let Client A's proprietary data leak into a shared Team LLM's weights and surface during Client B's session. The architectural boundary is strict:
   * **Client-specific facts** stay in **RBAC-scoped RAG** (isolated per project or client).
   * **De-identified reasoning, methodology, and style** feed the **Team LLM weights**, after a PII/entity-redaction pass.
3. **Concurrent Serving:** Ollama is designed for single-user workloads. When 20 team members query the **Team LLM** at once, AlembraEnterprise serves it with a continuous-batching server such as **vLLM** or **SGLang**. Both expose the same OpenAI-compatible API through the Gateway, so the client is unchanged.

---

## Day-1 Design Discipline

**Release 27.1** stays focused on the single-user AlembraPro MVP while keeping the path to AlembraTeam open with one rule: **the client reaches storage, inference, memory, and training only through repository interfaces backed by the configured Gateway.** Pointing a client at AlembraEnterprise in Release 27.4 is then a configuration change, not a rewrite.
