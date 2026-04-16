# aks-llm-observability-lgtm

Production-grade, end-to-end **LLM observability** on **Azure Kubernetes Service (AKS)** using the **LGTM Grafana Stack** (Loki, Grafana, Tempo, Mimir) + Pyroscope + OpenTelemetry, with **vLLM** serving behind the **llm-d** inference gateway.

This repo is the AKS/LGTM counterpart to the EKS + vLLM + llm-d + Langfuse reference architecture. Langfuse is replaced by the LGTM stack; all LLM semantics use **OpenTelemetry GenAI semantic conventions** (`gen_ai.*`).

> Owner: `@obs-platform` · Status: Phase 1 (Bootstrap) · Target region: see `infra/terraform/envs/*/terraform.tfvars`

---

## What you get

| Layer              | Component                                                                 |
| ------------------ | ------------------------------------------------------------------------- |
| Ingress            | Azure Application Gateway for Containers (AGC) + WAF + TLS 1.3            |
| Cluster            | Private AKS, Azure CNI Overlay + Cilium, Workload Identity                |
| Inference          | llm-d gateway → vLLM pods on A100 / H100 GPU node pools (Karpenter)       |
| Model cache        | Azure Managed Lustre (AMLFS), weights pulled from ADLS Gen2               |
| Telemetry pipeline | OTel Collector gateway + agent DaemonSet, tail sampling, PII redaction    |
| Traces             | **Tempo** (Blob backend)                                                  |
| Logs               | **Loki** (Blob backend)                                                   |
| Metrics            | **Mimir** (Blob backend) + kube-prometheus-stack + DCGM exporter          |
| Profiles           | **Pyroscope**                                                             |
| UI                 | **Grafana** (OIDC via Entra ID, Postgres Flexible Server backend)         |
| Evaluation         | KEDA-scaled LLM-as-a-Judge worker, scores back into Mimir/Loki            |
| Delivery           | Terraform (Azure) + Helm + Argo CD app-of-apps                            |

---

## Quickstart

Prerequisites: Azure CLI logged in, `terraform >= 1.8`, `kubectl`, `helm >= 3.14`, `kubeconform`, `yq`, `jq`, `make`, `pre-commit`, `gitleaks`, `tflint`, `tfsec`.

```bash
# 1. One-time: install git hooks and verify toolchain
make bootstrap

# 2. Stand up the full stack in dev
make up ENV=dev

# 3. End-to-end smoke test: prompt -> trace/log/metric/profile visible within 60s
make smoke ENV=dev

# 4. Tear down
make down ENV=dev
```

Fill in the three required values before `make up`:

- `TF_VAR_subscription_id` — Azure subscription
- `TF_VAR_region`          — e.g. `eastus2`
- `TF_VAR_org_domain`      — e.g. `llmops.contoso.ai`

Either export them or edit `infra/terraform/envs/dev/terraform.tfvars`.

---

## Repo layout

See [docs/architecture.md](docs/architecture.md) for the full 4-layer diagram and component wiring. Top-level directories:

```
infra/terraform   Azure IaC (VNet, AKS, ADLS, Postgres, Redis, Key Vault, AGC)
k8s/base          cert-manager, external-secrets, ingress, NetworkPolicies
k8s/inference     llm-d gateway, vLLM, KEDA, GPU scheduling
k8s/observability OTel Collector, Tempo, Loki, Mimir, Pyroscope, Grafana, eval-worker
k8s/gitops        Argo CD app-of-apps
charts            Umbrella Helm charts (llm-platform, lgtm-stack)
dashboards        Provisioned Grafana dashboards (JSON + Scenes)
alerts            Mimir + Loki recording & alerting rules
sdk/python        otel_llm SDK: @observe decorator, gen_ai emitter, cost calculator
eval              LLM-as-a-Judge worker + rubrics
tests             smoke / load (k6) / chaos (litmus)
docs              architecture, runbooks, SLOs, cost model, ADRs
```

---

## SLOs

Defined in [docs/slos.md](docs/slos.md) and encoded as Mimir recording + burn-rate alerts:

- E2E inference latency p95 < **2s** for < 1k output tokens
- TTFT p95 < **400ms**
- Trace ingestion freshness < **10s**
- Log ingestion freshness < **15s**
- Observability plane availability ≥ **99.9%**

---

## Security posture

- Workload Identity (no static creds), federated credentials per ServiceAccount
- Private AKS API server, Private Endpoints for Postgres / Redis / Blob / Key Vault
- External Secrets Operator sourcing from Azure Key Vault
- Default-deny NetworkPolicies; mTLS between OTel collectors and LGTM components
- Kyverno policies: no `:latest`, required resource limits, required `gen_ai.system` label
- Pod Security Admission `restricted` (baseline in GPU namespaces, justified)

---

## Runbooks

- [vLLM pod OOM](docs/runbooks/vllm-pod-oom.md)
- [Tempo ingester lag](docs/runbooks/tempo-ingester-lag.md)
- [Loki rate limit](docs/runbooks/loki-rate-limit.md)
- [GPU node unhealthy](docs/runbooks/gpu-node-unhealthy.md)

---

## Contributing

Conventional Commits required. Every non-trivial file carries an owner header and, where applicable, a link to its runbook. See [.pre-commit-config.yaml](.pre-commit-config.yaml) for the full lint gate.
