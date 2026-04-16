# Cost model

Owner: `@obs-platform`

## Infra (dev, steady-state)

| Component              | SKU                              | Monthly USD |
| ---------------------- | -------------------------------- | ----------- |
| AKS control plane      | Standard tier                    | ~$75        |
| system node pool       | 2× Standard_D4ds_v5              | ~$280       |
| cpu node pool          | 2× Standard_D8ds_v5              | ~$560       |
| a100 gpu pool          | 1× Standard_NC24ads_A100_v4      | ~$2600      |
| ADLS Gen2 (5 accounts) | ZRS hot, lifecycle to cool       | ~$90        |
| Postgres Flexible      | GP_Standard_D2ads_v5 32GB        | ~$150       |
| Redis Standard         | C1                               | ~$75        |
| App Gateway (AGC)      | frontend + rules                 | ~$125       |
| Log Analytics          | 30d, 1 GB/day ingest             | ~$80        |
| Blob egress            | negligible in-VNet               | ~$20        |
| **Total (dev)**        |                                  | **~$4 000** |

Prod adds: HA Postgres (+$150), Redis Premium (+$350), 3-AZ AKS (+$800), larger LGTM (+$400), and 2× H100 instead of 1× A100 (+$18 000). Prod steady-state floor ≈ $25k/month.

## Per-request (self-hosted Qwen2.5-7B)

The OTel gateway writes `llm.cost.usd` per span using prices from `config/model-pricing.yaml`. Self-hosted models are priced at amortized GPU $/token: Qwen2.5-7B on an A100 at 80% utilization produces ~900 output tok/s, so an A100-hour (~$3.60) produces ~3.2M tokens → **$0.0000011/token** output, **$0.0000005/token** input. The price book rounds to 1.5e-6 / 5e-7.

## Knobs that move the dial

- **Prefix caching** on vLLM — drops effective TTFT by ~30% on chatty sessions, which reduces how aggressively we need to scale GPU pools.
- **Tail sampling** — keeps only ~15% of traces and ~100% of errors/slow spans. Without it the Tempo Blob spend grows 5×.
- **Lifecycle policies** — hot → cool at 7d, archive at 180d. Keeps the 5-account ADLS bill inside $100/mo even with 30d traces.

Full per-model spend is surfaced in [dashboards/llm-cost-and-tokens.json](../dashboards/llm-cost-and-tokens.json).
