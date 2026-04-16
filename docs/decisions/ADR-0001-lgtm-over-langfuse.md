# ADR-0001: LGTM stack over Langfuse for LLM observability

- **Status**: Accepted
- **Date**: 2026-04-16
- **Deciders**: @obs-platform

## Context

The reference architecture uses Langfuse (OSS) for LLM trace ingestion, ClickHouse for OLAP storage, and Postgres for metadata. Our platform already runs the Grafana LGTM stack (Loki, Grafana, Tempo, Mimir) for infrastructure observability. Running Langfuse adds ClickHouse operational overhead and creates a second UI that on-call engineers must learn.

## Decision

Replace Langfuse with the LGTM stack. Use OpenTelemetry GenAI semantic conventions (`gen_ai.*`) as the canonical data model so that:

- **Traces** (Tempo) capture full LLM span trees: prompt, completion, tokens, cost, latency, model, session, user, tool calls.
- **Logs** (Loki) store PII-redacted prompt/completion payloads linked to traces.
- **Metrics** (Mimir) store token throughput, cost, latency histograms with exemplars.
- **Profiles** (Pyroscope) store continuous CPU/GPU profiles.

## Consequences

- **Pro**: single pane of glass in Grafana for infra + LLM observability.
- **Pro**: no ClickHouse to operate; Azure Blob as unified object store.
- **Pro**: OTel collector pipeline handles PII redaction, cost calc, and tail sampling — features that were custom Langfuse workers.
- **Con**: no built-in prompt management UI; we build a lightweight one in Grafana + Postgres.
- **Con**: session timeline requires a Grafana Scenes app or Loki-based workaround instead of Langfuse's native timeline.
- **Con**: community dashboards for Langfuse are more mature; we author our own.

## Notes

LGTM components are deployed as **configurable placeholders** in this repo. The Helm values under `k8s/observability/{tempo,loki,mimir,grafana,pyroscope}/` contain upstream chart references with `REPLACE_BY_TF_OUTPUT` markers. Teams can swap in Grafana Cloud or self-hosted instances by updating the values + Argo CD Application sources.
