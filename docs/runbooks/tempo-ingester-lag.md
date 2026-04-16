# Runbook — Tempo ingester lag

Owner: `@obs-platform` · Alert: `TempoIngesterLag`

## Symptoms
- Traces missing or delayed in the Trace Explorer dashboard.
- `tempo_ingester_trace_push_duration_seconds` p99 > 5s.
- OTel gateway `otelcol_exporter_queue_size{exporter="otlp/tempo"}` climbing.

## Triage
1. `kubectl -n observability top pods -l app.kubernetes.io/component=ingester` — CPU/mem saturated?
2. Check Blob write errors: `increase(tempo_ingester_blocks_flushed_failed_total[5m])`.
3. Check Azure Blob throttling: `X-Ms-Request-Id` error rate in gateway logs, or Azure Storage metrics.

## Fix
- Scale ingesters: raise `ingester.replicas` in [k8s/observability/tempo/values.yaml](../../k8s/observability/tempo/values.yaml) by 1.
- If Blob throttled: enable a second storage account and rotate the `storage.trace.azure.storage_account_name` value, or request ingestion capacity quota bump.
- Drop ingestion rate limit temporarily: `overrides.defaults.ingestion.rate_limit_bytes`.
- As a last resort, shed low-priority traces by bumping tail-sampling head rate from 10% to 5% in [k8s/observability/otel-collector/gateway-configmap.yaml](../../k8s/observability/otel-collector/gateway-configmap.yaml).

## Prevent
- Keep ingester replicas = 3 minimum in prod.
- Set an alert on exporter queue size growing monotonically.
