# Runbook — vLLM pod OOM / crashloop

Owner: `@obs-platform` · Alert: `VLLMPodRestarting`, `VLLMQueueDepthHigh`

## Symptoms
- `kube_pod_container_status_restarts_total` increasing on `vllm-*` pods.
- Queue depth climbs in `dashboards/vllm-inference.json`.
- `OOMKilled` in `kubectl describe pod`.

## Quick triage
1. `kubectl -n inference describe pod $POD` — confirm OOMKilled.
2. Check KV-cache utilization: `vllm:gpu_cache_usage_perc` on the dashboard. Near 100% = context length too high for the GPU.
3. Check model load: is `--max-model-len` set higher than GPU memory supports?

## Fix
- If KV cache saturated: drop `--max-model-len` (e.g. 8192 → 4096) or `--gpu-memory-utilization` (0.90 → 0.85) in [k8s/inference/vllm/deployment.yaml](../../k8s/inference/vllm/deployment.yaml), redeploy.
- If memory limit too low: raise `resources.limits.memory` on the container.
- If traffic spike: check KEDA ScaledObject scaled up — if stuck at max, raise `maxReplicaCount` in [k8s/inference/autoscaling/keda-scaledobject.yaml](../../k8s/inference/autoscaling/keda-scaledobject.yaml).

## Prevent
- Set a Mimir alert when `vllm:gpu_cache_usage_perc > 0.85 for 10m` (warn before OOM).
- Add a chaos test that soaks 2× expected peak for 10 minutes before any `--max-model-len` change ships.
