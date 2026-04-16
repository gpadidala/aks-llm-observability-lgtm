# SLOs — LLM platform

Owner: `@obs-platform`

| SLO                              | Target  | Window | Measurement                                                      |
| -------------------------------- | ------- | ------ | ---------------------------------------------------------------- |
| E2E inference latency p95        | < 2s    | 30d    | `vllm:request_duration_seconds_bucket{le="2"}` ratio             |
| Time-to-first-token (TTFT) p95   | < 400ms | 30d    | `vllm:time_to_first_token_seconds_bucket{le="0.4"}` ratio        |
| Trace ingestion freshness        | < 10s   | 30d    | `tempo_ingester_trace_push_duration_seconds p99 < 10`            |
| Log ingestion freshness          | < 15s   | 30d    | `loki_distributor_push_latency_seconds p99 < 15`                 |
| Observability plane availability | ≥ 99.9% | 30d    | `avg_over_time(up{job=~"tempo\|loki\|mimir\|grafana"}[30d])`     |

Error budgets and multi-window burn rates are encoded in `alerts/mimir-rules.yaml` as `slo:llm_latency_*` / `slo:llm_ttft_*` recording rules. Fast-burn alerts use the Google SRE workbook constants: `(14.4, 6)` at 1h / 6h windows.

## Out of scope
- Quality (hallucination) — tracked via `llm.eval.score` metrics, not SLO'd yet.
- Cost ceiling — tracked via `llm.cost.usd` dashboard and Mimir alerts, but not enforced.
