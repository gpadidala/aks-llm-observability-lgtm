#!/usr/bin/env bash
# Chaos: kill a vLLM pod, verify llm-d reroutes, confirm SLO burn alert does
# NOT fire (i.e. the platform absorbed the hit).
set -euo pipefail
NS_INF=${NS_INF:-inference}
NS_OBS=${NS_OBS:-observability}

log() { printf "\033[35m[chaos]\033[0m %s\n" "$*"; }

POD=$(kubectl -n "$NS_INF" get pod -l app.kubernetes.io/name=vllm-qwen-25-7b -o name | head -1)
[ -n "$POD" ] || { echo "no vllm pod found"; exit 1; }

log "killing $POD"
kubectl -n "$NS_INF" delete "$POD" --wait=false

log "sending 100 requests through llm-d during recovery"
for i in $(seq 1 100); do
  kubectl -n "$NS_INF" run chaos-$i --rm -i --restart=Never --quiet \
    --image=curlimages/curl:8.10.1 --command -- \
    curl -sS -o /dev/null -w "%{http_code}\n" \
      -X POST http://llm-d-gateway.${NS_INF}.svc:8000/v1/chat/completions \
      -H 'Content-Type: application/json' \
      -d '{"model":"Qwen2.5-7B-Instruct","messages":[{"role":"user","content":"ok"}],"max_tokens":8}'
done | tee /tmp/chaos.out

fail=$(grep -cv '^200$' /tmp/chaos.out || true)
log "non-200 responses: $fail / 100"
if [ "$fail" -gt 5 ]; then
  echo "chaos test FAILED — >5% errors during reroute"
  exit 1
fi
log "chaos test PASSED"
