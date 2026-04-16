#!/usr/bin/env bash
# Owner: @obs-platform
# Interactive helper to configure the LGTM placeholder values. Prompts for
# endpoints and patches the Helm values files + OTel gateway config.
set -euo pipefail

log() { printf "\033[36m[configure-lgtm]\033[0m %s\n" "$*"; }

echo "=== LGTM Stack Configuration ==="
echo "This script patches placeholder values in the observability Helm charts"
echo "and OTel Collector config. Leave blank to keep the placeholder."
echo ""

read -rp "Tempo OTLP endpoint [tempo-distributor.observability.svc:4317]: " TEMPO_ENDPOINT
TEMPO_ENDPOINT="${TEMPO_ENDPOINT:-tempo-distributor.observability.svc:4317}"

read -rp "Loki push endpoint [http://loki-gateway.observability.svc]: " LOKI_ENDPOINT
LOKI_ENDPOINT="${LOKI_ENDPOINT:-http://loki-gateway.observability.svc}"

read -rp "Mimir remote write endpoint [http://mimir-nginx.observability.svc]: " MIMIR_ENDPOINT
MIMIR_ENDPOINT="${MIMIR_ENDPOINT:-http://mimir-nginx.observability.svc}"

read -rp "Pyroscope endpoint [http://pyroscope.observability.svc:4040]: " PYRO_ENDPOINT
PYRO_ENDPOINT="${PYRO_ENDPOINT:-http://pyroscope.observability.svc:4040}"

read -rp "Grafana root URL [https://grafana.llmops.contoso.ai]: " GRAFANA_URL
GRAFANA_URL="${GRAFANA_URL:-https://grafana.llmops.contoso.ai}"

read -rp "Azure Storage Account for Tempo: " TEMPO_SA
read -rp "Azure Storage Account for Loki: " LOKI_SA
read -rp "Azure Storage Account for Mimir: " MIMIR_SA
read -rp "Workload Identity Client ID (Tempo): " TEMPO_CLIENT_ID
read -rp "Workload Identity Client ID (Loki): " LOKI_CLIENT_ID
read -rp "Workload Identity Client ID (Mimir): " MIMIR_CLIENT_ID
read -rp "Workload Identity Client ID (Grafana): " GRAFANA_CLIENT_ID
read -rp "Postgres FQDN: " PG_FQDN

log "patching OTel gateway config"
OTEL_CFG="k8s/observability/otel-collector/gateway-configmap.yaml"
sed -i.bak "s|tempo-distributor.observability.svc:4317|${TEMPO_ENDPOINT}|g" "$OTEL_CFG"
sed -i.bak "s|http://loki-gateway.observability.svc|${LOKI_ENDPOINT}|g" "$OTEL_CFG"
sed -i.bak "s|http://mimir-nginx.observability.svc|${MIMIR_ENDPOINT}|g" "$OTEL_CFG"
sed -i.bak "s|http://pyroscope.observability.svc:4040|${PYRO_ENDPOINT}|g" "$OTEL_CFG"

log "patching Tempo values"
sed -i.bak "s/REPLACE_BY_TF_OUTPUT/${TEMPO_SA:-REPLACE_BY_TF_OUTPUT}/g; s/azure.workload.identity\/client-id: REPLACE_BY_TF_OUTPUT/azure.workload.identity\/client-id: ${TEMPO_CLIENT_ID:-REPLACE_BY_TF_OUTPUT}/g" k8s/observability/tempo/values.yaml

log "patching Loki values"
sed -i.bak "s/REPLACE_BY_TF_OUTPUT/${LOKI_SA:-REPLACE_BY_TF_OUTPUT}/g; s/azure.workload.identity\/client-id: REPLACE_BY_TF_OUTPUT/azure.workload.identity\/client-id: ${LOKI_CLIENT_ID:-REPLACE_BY_TF_OUTPUT}/g" k8s/observability/loki/values.yaml

log "patching Mimir values"
sed -i.bak "s/REPLACE_BY_TF_OUTPUT/${MIMIR_SA:-REPLACE_BY_TF_OUTPUT}/g; s/azure.workload.identity\/client-id: REPLACE_BY_TF_OUTPUT/azure.workload.identity\/client-id: ${MIMIR_CLIENT_ID:-REPLACE_BY_TF_OUTPUT}/g" k8s/observability/mimir/values.yaml

log "patching Grafana values"
GRAF_VALUES="k8s/observability/grafana/values.yaml"
sed -i.bak "s|REPLACE_BY_TF_OUTPUT|${GRAFANA_URL#https://}|g" "$GRAF_VALUES"
sed -i.bak "s|azure.workload.identity/client-id: REPLACE_BY_TF_OUTPUT|azure.workload.identity/client-id: ${GRAFANA_CLIENT_ID:-REPLACE_BY_TF_OUTPUT}|g" "$GRAF_VALUES"
[ -n "${PG_FQDN:-}" ] && sed -i.bak "s|REPLACE_BY_TF_OUTPUT:5432|${PG_FQDN}:5432|g" "$GRAF_VALUES"

find k8s/observability -name '*.bak' -delete

log "done — review the patched files then:"
log "  git diff k8s/observability"
log "  make argocd-sync ENV=dev"
