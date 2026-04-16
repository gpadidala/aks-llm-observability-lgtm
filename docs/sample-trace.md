# Sample trace — end-to-end LLM request

Owner: `@obs-platform`

Below is a text description of a full trace through the platform. Each indented block is a span. The trace starts at the SDK and terminates at the eval-worker writing scores back.

```
Trace ID: 4bf92f3577b34da6a3ce929d0e0e4736

──── vllm.chat (client SDK)  ────────────────────────────────────────────
  service.name    = example-chat
  gen_ai.system   = vllm
  gen_ai.request.model = Qwen2.5-7B-Instruct
  gen_ai.prompt   = [{"role":"user","content":"Explain PagedAttention…"}]
  gen_ai.completion = "PagedAttention is a memory management…"
  gen_ai.usage.input_tokens  = 42
  gen_ai.usage.output_tokens = 187
  gen_ai.response.latency_ms = 823
  gen_ai.response.finish_reasons = ["stop"]
  gen_ai.response.model = Qwen2.5-7B-Instruct
  llm.cost.usd    = 0.000302
  llm.session.id  = sess-abc-123
  llm.user.id     = user-7

  ──── llm-d.route ──────────────────────────────────────────────────────
    service.name  = llm-d-gateway
    routing.algorithm = prefix-cache-aware
    routing.backend   = qwen-25-7b
    routing.queue_depth = 3
    duration_ms   = 1.2

    ──── vllm.generate ──────────────────────────────────────────────────
      service.name = vllm-qwen-25-7b
      gen_ai.system = vllm
      vllm.kv_cache_usage = 0.34
      vllm.prefix_cache_hit = true
      ttft_ms = 112
      inter_token_latency_ms_p95 = 3.8
      duration_ms = 820

──── Linked Loki log (traceID = 4bf92f…) ────────────────────────────────
  {
    "timestamp": "2026-04-16T10:32:01.234Z",
    "trace_id": "4bf92f3577b34da6a3ce929d0e0e4736",
    "level": "info",
    "gen_ai.prompt": "[REDACTED — email found]",
    "gen_ai.completion": "PagedAttention is a memory management…",
    "gen_ai.usage.input_tokens": 42,
    "gen_ai.usage.output_tokens": 187,
    "llm.cost.usd": 0.000302
  }

──── Linked Mimir metric (exemplar → traceID) ──────────────────────────
  vllm:request_duration_seconds_bucket{le="2", model="Qwen2.5-7B-Instruct"}
    exemplar: {traceID="4bf92f…"} value=0.823

──── Linked Pyroscope profile ───────────────────────────────────────────
  service_name = vllm-qwen-25-7b
  profile_type = cpu
  Top frames:
    vllm.engine.async_llm_engine:step          42%
    torch.cuda.amp.autocast_mode:forward       28%
    vllm.worker.model_runner:execute_model      18%

──── Eval-worker scores (written ~2 min later) ──────────────────────────
  llm.eval.score{rubric="faithfulness"} = 9
  llm.eval.score{rubric="helpfulness"}  = 8
  llm.eval.score{rubric="toxicity"}     = 0
```

This trace demonstrates the full pipeline:
1. SDK `@observe` emits gen_ai.* span + prompt/completion via OTLP.
2. OTel gateway enriches with k8s attrs, redacts PII, computes cost, applies tail sampling.
3. Trace lands in **Tempo** (placeholder — configure endpoint later).
4. Structured log lands in **Loki** (placeholder) linked by `traceID`.
5. Histogram metric with exemplar lands in **Mimir** (placeholder).
6. Continuous profile in **Pyroscope** (placeholder).
7. Eval-worker reads from Tempo, runs LLM-as-a-Judge, writes scores back.

All four signals are correlated in **Grafana** (placeholder) via the provisioned datasource cross-links.
