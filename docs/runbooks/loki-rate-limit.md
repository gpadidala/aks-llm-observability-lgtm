# Runbook — Loki rate-limiting

Owner: `@obs-platform` · Alert: `LokiRateLimited`

## Symptoms
- Log gaps in Explore / LLM Session Timeline.
- `loki_distributor_requests_rate_limited_total` > 0.
- OTel `loki` exporter sending_queue backpressure.

## Triage
1. Identify the noisy stream: `topk(10, sum by (stream) (rate(loki_distributor_bytes_received_total[5m])))`.
2. Is it one app spamming? — check container logs; fix the source.
3. Check tenant limits vs actual ingest rate.

## Fix
- Short-term: raise `limits_config.ingestion_rate_mb` in [k8s/observability/loki/values.yaml](../../k8s/observability/loki/values.yaml).
- Root-cause: add a `drop` processor in the OTel gateway for the offending app, or fix log verbosity at the source.
- If it's an LLM prompt-logging explosion: check that `redaction.summary` in the OTel gateway isn't `debug`; debug mode inflates logs 3-5×.

## Prevent
- Per-app ingestion quotas via Loki overrides.
- Structured JSON logs — allows shard-by-stream and keeps label cardinality bounded.
