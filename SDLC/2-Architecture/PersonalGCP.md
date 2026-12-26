# Personal Knowledge Cloud on Google Cloud: a Scale-to-Zero GPU Proposal

*A proposal for Q33 (GCP product bindings), for a single user consulting about 2 hours a day.*

For **2 hours a day (~60 hours/month)**, the best configuration is a **scale-to-zero Cloud Run service with 1× NVIDIA L4 (24 GB)** for daily consultations, paired with a separate **on-demand Cloud Run Job** for periodic QLoRA fine-tuning.

### Why This Beats an Always-On or Manually Stopped VM

| **Approach (at 2 hrs/day = 60 hrs/mo)** | **Monthly Cost** | **Idle Risk** | **Operational Friction** |
| --- | --- | --- | --- |
| **Cloud Run + 1× L4 (`min=0`)** *(Recommended)* | **~$63/mo** (~$1.05/hr active + ~$0.30 GCS storage) | **Zero** — scales to `0` automatically after ~15 min of inactivity | **Lowest** — HTTPS + IAM auth out of the box; no start/stop scripts |
| **Compute Engine `g2-standard-4` Spot VM** | **~$35–$42/mo** (~$0.42/hr active + ~$10–$17/mo 24/7 SSD disk) | **High** — one forgotten weekend (48 idle hrs) burns ~$20–$34 | **Medium** — requires manual start/stop, SSH/TLS proxy, and Spot preemption handling |
| **Compute Engine `g2-standard-4` On-Demand (24/7)** | **~$530/mo** ($0.71/hr × 730 hrs + disk) | N/A | Overpaying for 22 idle hours every day |

At 2 hours a day, Cloud Run costs roughly **$20–$25/month more** than a tightly managed Spot VM, but completely eliminates forgotten-instance bills, Spot interruptions mid-consultation, and VM maintenance.

### Optimal Personal Configuration Spec

- **Region:** `us-east4` (Northern Virginia — lowest East Coast latency, Tier-1 pricing) or `us-central1` (Iowa, often has the deepest L4 quota availability).
- **GPU & Redundancy:** `1 × NVIDIA L4 (24 GB VRAM)` with **`--no-gpu-zonal-redundancy`** (drops the GPU rate from `$0.0002909/s` to `$0.0001867/s`, saving ~36%).
- **CPU & Memory:** `4 vCPU` + `16 GiB RAM` (the minimum pair required for 1× L4 on Cloud Run; keeps hourly compute down to `~$0.38/hr` on top of the `~$0.67/hr` GPU).
- **Model Sizing on 24 GB VRAM:**
    - **`Mistral Small 3.2 24B Instruct 2506` (`Q4_K_M`, ~14.3 GB):** Fits comfortably with ~8–9 GB left for a 32K–40K token KV cache.
    - **`Gemma 3 12B IT` (`Q4_K_M` or `Q8_0`, ~7–13 GB):** Boots faster from cold zero and leaves generous KV-cache headroom.
- **Scaling & Cold-Start Tuning:**
    - `--min-instances=0` and `--max-instances=1` (prevents accidental parallel cold starts from doubling your bill).
    - `--concurrency=4` (handles your prompt + Consultation synthesis call on one instance).
    - `--cpu-boost` (doubles vCPU during container startup to speed up weight loading).
    - `--timeout=300` (5-minute request ceiling so a ~20–30s cold start + long synthesis never times out).
- **Weight Storage (Fast Cold Starts):**
    - Pre-download your quantized weights into a **regional Cloud Storage bucket** in the same region and mount it read-only via Cloud Run's native **Cloud Storage volume mount** (`--add-volume ... type=cloud-storage,readonly=true`). Never pull from Hugging Face or bake 15 GB weights into the container image.
- **Security & Billing Guardrails:**
    - `--no-allow-unauthenticated` — Alembra's Gateway authenticates via Google IAM service-account ID tokens so nobody else can hit your GPU endpoint.
    - Set a **Billing Budget Alert** at **$25 / $50 / $80** per month.

### Two Important Setup Details for Alembra

1. **Fix Ollama's Early TCP Probe on Cloud Run:**
Ollama opens TCP port `11434` *before* model weights finish loading into VRAM, which causes Cloud Run's default TCP startup probe to route your first prompt too early. Set `OLLAMA_MODELS=/mnt/models`, `OLLAMA_KEEP_ALIVE=-1` (keep weights pinned in VRAM until Cloud Run scales the container down), and configure an **HTTP startup probe** against a lightweight `/ready` check (or vLLM's `/health` endpoint, which only returns `200` after weights are loaded).
2. **Keep QLoRA Training Separate from Serving:**
Run interactive consultations on this Cloud Run service, and run weekly/threshold QLoRA distillation as a **Cloud Run Job with 1× L4** (or a `g2-standard-8` Spot VM that shuts itself down on exit). A 20-minute QLoRA training burst costs **~$0.35–$0.50 per run**, writes the updated model back to your GCS bucket, and updates the Cloud Run service only if it passes your eval gate.

### Ready-to-Run `gcloud` Setup (Test Quota & Deploy)

```bash
PROJECT_ID="your-gcp-project-id"
REGION="us-east4"
BUCKET="alembra-models-${PROJECT_ID}"

# 1. Verify Cloud Run L4 quota in your target region
gcloud beta quotas info list \
  --service=run.googleapis.com \
  --project="$PROJECT_ID" \
  --filter="metric:nvidia_l4"

# 2. Create regional bucket for pre-quantized weights (avoids slow HF pulls on cold start)
gcloud storage buckets create "gs://${BUCKET}" \
  --project="$PROJECT_ID" \
  --location="$REGION" \
  --uniform-bucket-level-access

# 3. Deploy scale-to-zero Cloud Run GPU endpoint (IAM-authenticated)
gcloud run deploy alembra-personal-cloud \
  --project="$PROJECT_ID" \
  --region="$REGION" \
  --image="ollama/ollama:latest" \
  --gpu=1 \
  --gpu-type=nvidia-l4 \
  --no-gpu-zonal-redundancy \
  --cpu=4 \
  --memory=16Gi \
  --min-instances=0 \
  --max-instances=1 \
  --concurrency=4 \
  --timeout=300 \
  --cpu-boost \
  --no-allow-unauthenticated \
  --set-env-vars="OLLAMA_MODELS=/mnt/models,OLLAMA_KEEP_ALIVE=-1,OLLAMA_HOST=0.0.0.0:8080" \
  --port=8080 \
  --add-volume="name=models,type=cloud-storage,bucket=${BUCKET},readonly=true" \
  --add-volume-mount="volume=models,mount-path=/mnt/models"
```

*(Tip: Pre-populate `gs://${BUCKET}` once by pulling your chosen model locally—or via a one-off Cloud Run Job—and syncing `~/.ollama/models/` up to the bucket, so every daily cold start reads straight from regional GCS.)*