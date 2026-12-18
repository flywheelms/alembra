# The Alembra Product Suite

Alembra is a suite of three products built on one underlying codebase. All three are 100% open source under the Apache License 2.0.

| Product | Target User & Hardware | Core Function | Architecture |
| --- | --- | --- | --- |
| **AlembraPro** | Solo power users, architects, and executives with a 24 GB NVIDIA GPU (local workstation or remote/cloud server) | **Standalone end-to-end flywheel.** Configure local and frontier models, run Roster Consultations, capture preferences, and train local weights overnight. | Flutter client (desktop or web browser) + Gateway + SQLite Preference Store + Ollama + Python/Unsloth Training Daemon. |
| **AlembraTeam** | Employees and consultants on standard laptops or in a web browser (no local GPU required) | **Lightweight Roster Consultation UX.** Use an approved Model Inventory, compare frontier models and Team LLMs, and select Winners. | Same Flutter client with local training and model-management modules hidden; connects to the AlembraEnterprise Gateway. |
| **AlembraEnterprise** | IT, AI platform teams, and consultancies (on-prem GPU server or private VPC) | **Centralized aggregation, curation, training, and publishing.** Collects Preference Pairs from AlembraTeam, scrubs PII, runs steward-approved QLoRA/DPO training and Eval Gates, and republishes updated Team LLMs. | Gateway + PostgreSQL Preference Store + PII/Data Steward curation UI + Unsloth training + vLLM/SGLang serving + hosted web client. |

---

## One Client Codebase

AlembraPro and AlembraTeam are not separate apps. They are the **same Flutter client** (desktop and web), configured by a single setting: which Gateway URL to talk to and which modules to show.

* **AlembraPro configuration:** The Gateway URL points to the user's own backend, `localhost` or a remote GPU server. Model management and training controls are visible.
* **AlembraTeam configuration:** Local training and model-management controls are hidden. The Gateway URL points to the organization's AlembraEnterprise endpoint, which receives winning consultation pairs and adds the latest published Team LLMs to the user's Model Inventory automatically.

Because the client never talks to inference, storage, or training directly, the same build runs on the desktop or in a browser against either backend.
