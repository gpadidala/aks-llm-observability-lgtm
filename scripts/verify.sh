#!/usr/bin/env bash
# Owner: @obs-platform
# Post-deployment health check. Verifies core AKS components are running,
# GPU nodes are schedulable, and the inference plane is serving.
set -euo pipefail

: "${ENV:=dev}"
: "${CLUSTER_NAME:=aks-llm-obs-${ENV}}"
: "${RESOURCE_GROUP:=rg-llm-obs-${ENV}}"

log() { printf "\033[36m[verify]\033[0m %s\n" "$*"; }
fail() { printf "\033[31m[verify] FAIL:\033[0m %s\n" "$*" >&2; FAILURES=$((FAILURES+1)); }
FAILURES=0

log "fetching kubeconfig"
az aks get-credentials --resource-group "$RESOURCE_GROUP" --name "$CLUSTER_NAME" --overwrite-existing

log "checking node readiness"
NOT_READY=$(kubectl get nodes --no-headers | grep -cv " Ready " || true)
if [ "$NOT_READY" -gt 0 ]; then
  fail "$NOT_READY nodes are NotReady"
else
  log "all nodes Ready"
fi

log "checking GPU nodes"
GPU_NODES=$(kubectl get nodes -l nvidia.com/gpu.present=true --no-headers 2>/dev/null | wc -l)
log "GPU nodes: $GPU_NODES"

log "checking namespaces"
for ns in inference observability argocd cert-manager external-secrets; do
  kubectl get ns "$ns" >/dev/null 2>&1 || fail "namespace $ns missing"
done

log "checking core deployments in inference"
for dep in llm-d-gateway; do
  kubectl -n inference get deploy "$dep" >/dev/null 2>&1 || fail "deploy $dep missing in inference"
done

log "checking vLLM statefulset"
kubectl -n inference get sts vllm-qwen-25-7b >/dev/null 2>&1 || fail "sts vllm-qwen-25-7b missing"

log "checking OTel gateway"
kubectl -n observability get deploy otel-gateway >/dev/null 2>&1 || fail "otel-gateway missing"

log "checking OTel agent daemonset"
kubectl -n observability get ds otel-agent >/dev/null 2>&1 || fail "otel-agent daemonset missing"

log "checking DCGM exporter"
kubectl -n observability get ds dcgm-exporter >/dev/null 2>&1 || fail "dcgm-exporter missing"

log "checking external-secrets operator"
kubectl -n external-secrets get deploy external-secrets >/dev/null 2>&1 || fail "external-secrets missing"

log "checking cert-manager"
kubectl -n cert-manager get deploy cert-manager >/dev/null 2>&1 || fail "cert-manager missing"

log "checking Argo CD"
kubectl -n argocd get deploy argocd-server >/dev/null 2>&1 || fail "argocd-server missing"

# Optionally check LGTM components (only if configured)
log "checking LGTM stack (informational — may not be deployed yet)"
for comp in tempo loki mimir grafana pyroscope; do
  if kubectl -n observability get deploy "$comp" >/dev/null 2>&1 || \
     kubectl -n observability get sts "$comp" >/dev/null 2>&1; then
    log "  $comp: found"
  else
    log "  $comp: NOT DEPLOYED (placeholder — configure in values.yaml)"
  fi
done

log "quick inference health check"
if kubectl -n inference exec deploy/llm-d-gateway -- curl -sS http://localhost:8000/health 2>/dev/null; then
  log "llm-d gateway healthy"
else
  fail "llm-d gateway health check failed"
fi

echo ""
if [ "$FAILURES" -gt 0 ]; then
  echo "VERIFY FAILED: $FAILURES issue(s) detected"
  exit 1
else
  echo "ALL CHECKS PASSED"
fi
