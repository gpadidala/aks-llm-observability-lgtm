#!/usr/bin/env bash
# Owner: @obs-platform
# E2E smoke test. Sends a single prompt through llm-d → vLLM and verifies
# within 60s that a Tempo trace, a Loki log line, a Mimir metric, and a
# Pyroscope profile are visible for the request.
set -euo pipefail

NS_INF=${NS_INF:-inference}
NS_OBS=${NS_OBS:-observability}
TIMEOUT=${TIMEOUT:-60}

log() { printf "\033[36m[smoke]\033[0m %s\n" "$*"; }
fail() { printf "\033[31m[smoke] FAIL:\033[0m %s\n" "$*" >&2; exit 1; }

log "fetching cluster endpoints"
kubectl -n "$NS_INF" get svc llm-d-gateway -o name >/dev/null || fail "llm-d-gateway missing"
kubectl -n "$NS_OBS" get svc tempo-query-frontend -o name >/dev/null || fail "tempo missing"
kubectl -n "$NS_OBS" get svc loki-gateway -o name >/dev/null || fail "loki missing"
kubectl -n "$NS_OBS" get svc mimir-nginx -o name >/dev/null || fail "mimir missing"

TRACE_MARKER="smoke-$(date +%s)-$RANDOM"
log "sending prompt with marker: $TRACE_MARKER"

kubectl -n "$NS_INF" run smoke-client --rm -i --restart=Never \
  --image=curlimages/curl:8.10.1 --command -- sh -c "
  curl -sS -X POST http://llm-d-gateway.${NS_INF}.svc:8000/v1/chat/completions \
    -H 'Content-Type: application/json' \
    -H 'x-session-id: ${TRACE_MARKER}' \
    -d '{
      \"model\": \"Qwen2.5-7B-Instruct\",
      \"messages\": [{\"role\":\"user\",\"content\":\"Say hi with marker ${TRACE_MARKER}\"}],
      \"max_tokens\": 32
    }'
"

deadline=$(( $(date +%s) + TIMEOUT ))

check() { # name, curl args
  local name=$1; shift
  while [ "$(date +%s)" -lt "$deadline" ]; do
    if "$@" >/dev/null 2>&1; then
      log "$name — OK"
      return 0
    fi
    sleep 2
  done
  fail "$name not visible within ${TIMEOUT}s"
}

log "waiting for Tempo trace with marker"
check "tempo" kubectl -n "$NS_OBS" exec deploy/tempo-query-frontend -- sh -c "
  curl -sS 'http://localhost:3200/api/search?q=%7B+span.llm.session.id%3D%22${TRACE_MARKER}%22+%7D' | grep -q traceID
"

log "waiting for Loki log with marker"
check "loki" kubectl -n "$NS_OBS" exec deploy/loki-read -- sh -c "
  curl -sS \"http://loki-gateway.${NS_OBS}.svc/loki/api/v1/query_range\" \
    --data-urlencode \"query={app=~\\\"vllm.*\\\"} |= \\\"${TRACE_MARKER}\\\"\" | grep -q values
"

log "waiting for Mimir metric (vllm:request_duration_seconds_count)"
check "mimir" kubectl -n "$NS_OBS" exec deploy/mimir-nginx -- sh -c "
  curl -sS \"http://mimir-nginx.${NS_OBS}.svc/prometheus/api/v1/query?query=vllm:request_duration_seconds_count\" | grep -q result
"

log "waiting for Pyroscope profile"
check "pyroscope" kubectl -n "$NS_OBS" exec deploy/pyroscope -- sh -c "
  curl -sS 'http://localhost:4040/api/apps' | grep -q vllm
"

log "ALL CHECKS PASSED"
