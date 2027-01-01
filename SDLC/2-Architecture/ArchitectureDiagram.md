### 1.2 End-to-End Hybrid System Context

```mermaid
flowchart TB
    subgraph ClientTier["Client Tier - Identical Flutter Codebase for Desktop and Web WASM PWA"]
        UI["Flutter Workbench UX - Consultation, Roster, Dataset, Training, Analytics"]
        Auth["Google Auth Module - Desktop PKCE Loopback or Web GIS"]
        Sync["DriveKnowledgeCloudService - HLC, CRDT Fold, Outbox"]
        LocalDB[("LocalStore - Sembast - Desktop File or Web IndexedDB")]
        GWClient["HttpGatewayClient and HttpOnDeviceService - dio + Fetch SSE"]
        UI --> Auth
        UI --> Sync
        Sync <--> LocalDB
        UI --> GWClient
    end

    subgraph GoogleUserPlane["Google Identity and User-Owned Storage Plane"]
        OAuth["Google Auth Platform - OAuth 2.0 openid, email, profile, drive.file"]
        Drive[("User Google Drive - Alembra Folder - Preference and Config Store")]
    end

    subgraph Workstation["GPU Workstation - On Device Knowledge Cloud 127.0.0.1"]
        LGW["Local Model Gateway - FastAPI device mode, port 4001, OfflineLockTransport"]
        Ollama["Ollama - 127.0.0.1:11434 - Untrained GGUF Models"]
        LlamaSrv["llama-server - Planned TR5 - Base GGUF + Multi-LoRA Adapters"]
        LocalTrain["Local Training Worker - Planned TR1-TR8 - Unsloth QLoRA + Eval Gate"]
        LocalGPU[("Workstation GPU - CUDA, ROCm, or Apple Unified Memory")]
        LGW --> Ollama
        LGW --> LlamaSrv
        LGW --> LocalTrain
        Ollama --> LocalGPU
        LlamaSrv --> LocalGPU
        LocalTrain -.->|GPU VRAM Handoff| LocalGPU
    end

    subgraph GCP["Google Cloud Platform - Personal and Shared Knowledge Cloud 27.2 - 27.4"]
        CGW["Cloud Gateway - LiteLLM + FastAPI - CORS and Server-Side Secrets"]
        CloudServe["Cloud LLM Serving - llama-server + LoRA on Cloud Run L4 (Personal), vLLM (Shared)"]
        RAG[("Long-Term Memory - Qdrant or Chroma Vector DB - 27.3")]
        CloudStage[("Training Staging and Checkpoint Store - Cloud Storage")]
        CloudTrain["Cloud Training Pipeline - Unsloth QLoRA SFT + DPO + Eval Gate"]
        Steward["Shared KC Guardrails - Planned 27.4 - PII Redaction + Data Stewards"]
        CGW --> CloudServe
        CGW --> RAG
        CGW --> Steward
        CloudStage --> CloudTrain
        CloudTrain --> CloudServe
    end

    Frontier["OpenRouter Model APIs - OpenAI, Anthropic, Google, Meta, xAI, Mistral, DeepSeek, OpenRouter"]
    HF["Hugging Face Hub and Ollama Catalog - Blocked under Offline Lock"]

    Auth <--> OAuth
    Sync -->|Direct REST v3 and Changes Feed| Drive
    Drive -->|Incremental Changes Poll| Sync
    GWClient -->|Fetch SSE and REST via Loopback| LGW
    GWClient -->|Parallel Fetch SSE and REST| CGW
    LGW -.->|Catalog and Weights Pull| HF
    CGW -->|Server-Side BYOK Keys| Frontier
    Drive -.->|Training Dataset Sync 27.2+| CloudStage
```

---
