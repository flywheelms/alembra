# Personal Knowledge Cloud on Google Cloud: a Scale-to-Zero GPU Proposal

*A proposal for Q33 (which Google Cloud services the Knowledge Cloud uses), for one user consulting about 2 hours a day. Serving follows D60: the same `llama-server`, base model and LoRA adapters as on a GPU workstation. Cost and the cloud budget follow D61.*

For **2 hours a day (about 60 hours a month)**, the best fit is a **scale-to-zero Cloud Run service with one NVIDIA L4 (24 GB)** running llama.cpp's **`llama-server`** for consultations, and a separate **on-demand Cloud Run Job** for QLoRA training. The Personal Knowledge Cloud's Gateway reports **this month's cost so far**, which the app shows against the user's **cloud budget**.

## Why scale-to-zero beats a VM

| Approach (2 hours a day, 60 hours a month) | Monthly cost | Idle risk | Operational friction |
| --- | --- | --- | --- |
| **Cloud Run + 1× L4, `min-instances=0`** *(recommended)* | **About $63** for the 60 busy hours (about $1.05 an hour), plus **about $1 an hour of idle tail** per session (see below) and about $0.30 of storage | **Low**: scales to zero by itself after at most about 15 idle minutes | **Lowest**: HTTPS and IAM authentication built in; no start or stop scripts |
| Compute Engine `g2-standard-4` Spot VM | About $35–$42 (about $0.42 an hour, plus $10–$17 a month for an always-on disk) | **High**: one forgotten weekend (48 idle hours) costs $20–$34 | **Medium**: manual start and stop, an SSH or TLS proxy, and Spot preemption |
| Compute Engine `g2-standard-4` on demand, always on | About $530 ($0.71 an hour × 730 hours, plus disk) | None | Pays for 22 idle hours every day |

Cloud Run costs roughly $20–$25 a month more than a carefully managed Spot VM, but removes forgotten-instance bills, preemption in the middle of a consultation, and VM maintenance.

### The idle tail

A Cloud Run service with a GPU is billed for the whole life of each instance, not only while requests run. After the last request, the instance stays up, and billed, for up to about 15 minutes before it scales to zero. So **each separate session adds up to about 15 billed minutes**, about $0.26:

* one 2-hour session a day adds about $8 a month;
* four short sessions a day add about $32 a month.

The Gateway's cost estimate counts this time, because it counts billed instance time, not requests.

## The configuration

* **Region:** `us-east4` (Northern Virginia) or `us-central1` (Iowa, often with more L4 quota). Cloud Run GPUs are not offered in every region: the quota check in step 1 below says whether the chosen region has L4s for Cloud Run.
* **GPU:** one NVIDIA L4 (24 GB) with **`--no-gpu-zonal-redundancy`**, which lowers the GPU rate from $0.0002909 to $0.0001867 a second (about 36% less).
* **CPU and memory:** 4 vCPU and 16 GiB, the smallest pair Cloud Run allows with one L4: about $0.38 an hour on top of the GPU's $0.67.
* **Models that fit 24 GB:**
  * **Mistral Small 3.2 24B Instruct 2506** at `Q4_K_M` (about 14.3 GB), leaving 8–9 GB for a 32K–40K-token KV cache;
  * **Gemma 3 12B IT** at `Q4_K_M` or `Q8_0` (7–13 GB), which starts faster from zero and leaves more KV-cache room.
* **Scaling and cold starts:**
  * `--min-instances=0` and `--max-instances=1`: never two instances, so never two bills;
  * `--concurrency=4`: the user's prompt and the Distillation Model's Distillation on one instance;
  * `--cpu-boost`: twice the CPU while the container starts, to load the weights faster;
  * `--timeout=300`: a 5-minute ceiling, so a cold start plus a long Distillation never times out.
* **Weights:** the base GGUF and every adapter live in a **regional Cloud Storage bucket** in the same region, mounted read-only with Cloud Run's Cloud Storage volume (`--add-volume ... type=cloud-storage,readonly=true`). Never pull from Hugging Face on a cold start, and never bake 15 GB of weights into the image.
* **Security:** `--no-allow-unauthenticated`. The Personal Knowledge Cloud's Gateway calls the service with a Google service account's ID token, so nobody else can reach the GPU.

## Serving: `llama-server` with LoRA adapters (D60)

The service runs the official llama.cpp CUDA server image, with the base model loaded once and every adapter at scale 0. This is the same arrangement as on a GPU workstation, from the same files:

* **Versions and adapters:** each trained version (v1, v2…) and each adapter per domain, client or training dataset (P5) is a small GGUF LoRA, megabytes rather than a second copy of the model. Each appears in the Model Inventory as its own model, and one consultation can compare them side by side.
* **Routing:** for each request the Gateway sets that request's adapter scales, 1 for the chosen adapter and 0 for the others. It turns off prompt-cache reuse (`cache_prompt: false`) when the adapter changes.
* **Ready only when loaded:** `llama-server`'s `/health` answers 503 while the model loads and 200 once it is ready. The service's HTTP startup probe uses it, so the first prompt never arrives before the weights are in GPU memory.
* **A new adapter needs a new revision:** `llama-server` loads its adapters when it starts (`POST /lora-adapters` changes only their scales). Training therefore deploys a new revision whose arguments list the new adapter. The next cold start picks it up, and a running instance finishes its requests first.
* **Workstation and cloud share files:** an adapter trained in the cloud runs unchanged on the user's GPU workstation, over the same base GGUF, and the reverse. This answers the export question (Q36) without merging or converting.

vLLM stays the better fit for a **Shared Knowledge Cloud** (27.4), where many members consult at once and continuous batching pays off.

## Training: a separate Cloud Run Job

Consultations run on the service above. QLoRA training (SFT, then DPO) runs as a **Cloud Run Job with one L4**, or on a `g2-standard-8` Spot VM that shuts itself down when it finishes:

* A 20-minute run costs about **$0.35–$0.50**.
* It writes a **new LoRA adapter version** to the bucket.
* It deploys a new service revision with that adapter only when the version passes the Eval Gate (T7).

## Cost and the cloud budget (D61)

### What the app shows

* **The cloud budget** is a setting: in **Settings > Personal Knowledge Cloud**, what the user plans to spend in their Google Cloud account each calendar month, in dollars. Empty means no budget.
* **This month's cost so far** is shown in the status bar against the budget, such as **Cloud $30.48 / $80.00**. The amount turns **red** once it is over the budget. Its details dialog shows how much is left, or by how much the budget is exceeded, and when the amount was updated. Settings shows the same amount under the budget field.
* **Kept up to date:** the app asks the Gateway again every 5 minutes while it is open, and whenever its window comes back to the front. Under Offline Lock it does not ask, and the last amount stays, with its time.

### Where the amount comes from

The Personal Knowledge Cloud's Gateway answers `GET /knowledge-cloud/cost`:

```json
{ "monthToDate": 30.48, "currency": "USD", "asOf": "2026-12-16T14:05:00Z" }
```

It works the amount out from two sources:

1. **Google's billing data:** the project's Cloud Billing export to BigQuery, summed for the current invoice month. This is the real bill, but it arrives some hours late.
2. **The Gateway's own estimate since then:** Cloud Run's billable instance time (the `run.googleapis.com/container/billable_instance_time` metric) since the export's last entry, times the GPU, CPU and memory rates above. This covers the hours the export has not reached yet, idle tails included.

Until Personal Knowledge Clouds exist (27.2), the app shows a sample amount: the month so far at the $63-a-month pace estimated above.

### Enforcing the budget in Google Cloud

The setting is the app's own until the Gateway exists. Then the Gateway keeps a **Cloud Billing budget** for the project in step with it, with alerts at 50%, 90% and 100%.

**A budget alert does not stop spending:** it only sends an email and a Pub/Sub message. To cap spending, a small function subscribed to the budget's Pub/Sub topic can set the service's `--max-instances` to 0 at 100%. That stops new GPU time while keeping the project, its data and its billing account. Turning billing off for the whole project would also stop spending, but would stop everything else in it too.

## Deploying it (`gcloud`)

```bash
PROJECT_ID="your-gcp-project-id"
REGION="us-east4"
BUCKET="alembra-models-${PROJECT_ID}"

# 1. Check the Cloud Run L4 quota in the region
gcloud beta quotas info list \
  --service=run.googleapis.com \
  --project="$PROJECT_ID" \
  --filter="metric:nvidia_l4"

# 2. A regional bucket for the base GGUF and its adapters
gcloud storage buckets create "gs://${BUCKET}" \
  --project="$PROJECT_ID" \
  --location="$REGION" \
  --uniform-bucket-level-access

# 3. The scale-to-zero service: llama-server, the base model once, adapters at scale 0
gcloud run deploy alembra-personal-knowledge-cloud \
  --project="$PROJECT_ID" \
  --region="$REGION" \
  --image="ghcr.io/ggml-org/llama.cpp:server-cuda" \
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
  --port=8080 \
  --add-volume="name=models,type=cloud-storage,bucket=${BUCKET},readonly=true" \
  --add-volume-mount="volume=models,mount-path=/mnt/models" \
  --startup-probe="httpGet.path=/health,httpGet.port=8080,initialDelaySeconds=10,periodSeconds=5,failureThreshold=60" \
  --args="-m,/mnt/models/base.gguf,--lora-scaled,/mnt/models/adapters/v1.gguf:0,-ngl,99,-fa,on,-c,32768,--jinja,--host,0.0.0.0,--port,8080"

# 4. A budget for the project, with alerts (the Gateway keeps it in step with the app's cloud budget)
gcloud billing budgets create \
  --billing-account="$(gcloud billing projects describe "$PROJECT_ID" --format='value(billingAccountName)' | sed 's|billingAccounts/||')" \
  --display-name="Alembra Personal Knowledge Cloud" \
  --budget-amount=80USD \
  --filter-projects="projects/${PROJECT_ID}" \
  --threshold-rule=percent=0.5 \
  --threshold-rule=percent=0.9 \
  --threshold-rule=percent=1.0
```

*Upload the base GGUF and its adapters to `gs://${BUCKET}` once, from the workstation or with a one-off Cloud Run Job, so every cold start reads from regional storage. A new adapter version is a new `--args` list in a new revision.*

*To verify before relying on it: the startup-probe flag syntax and the image tag on the current `gcloud` and llama.cpp releases, and how long the first load of a 14 GB GGUF from a Cloud Storage volume takes on a cold start.*
