# Architecture — AKS + LGTM LLM Observability

Owner: `@obs-platform` · Status: draft (Phase 1 bootstrap) · Will be expanded in Phase 14.

Four layers, matching the EKS reference but re-mapped onto Azure + LGTM.

```mermaid
flowchart LR
  subgraph L1["① Client & Ingress"]
    U[Clients / apps / notebooks]
    SDK["otel_llm Python SDK<br/>@observe decorator"]
    AGC[Azure Application Gateway<br/>for Containers + WAF + TLS 1.3]
    U --> SDK --> AGC
  end

  subgraph L2["② AKS — Inference plane (namespace: inference)"]
    GW[llm-d Inference Gateway<br/>prefix-cache routing]
    V1[vLLM pod · A100]
    V2[vLLM pod · H100]
    CACHE[(AMLFS model cache)]
    BLOBW[(ADLS Gen2 · models)]
    AGC --> GW --> V1 & V2
    BLOBW --> CACHE --> V1
    BLOBW --> CACHE --> V2
  end

  subgraph L3["③ Observability data flow (namespace: observability)"]
    AGENT[OTel agent DaemonSet<br/>logs · metrics · host]
    GWC[OTel gateway<br/>tail sampling · PII redact · cost calc]
    TEMPO[(Tempo · Blob)]
    LOKI[(Loki · Blob)]
    MIMIR[(Mimir · Blob)]
    PYRO[(Pyroscope)]
    EVAL[Eval worker<br/>LLM-as-a-Judge · KEDA]
    V1 -- OTLP --> AGENT --> GWC
    V2 -- OTLP --> AGENT
    SDK -- OTLP --> GWC
    GWC --> TEMPO
    GWC --> LOKI
    GWC --> MIMIR
    GWC --> PYRO
    TEMPO --> EVAL --> MIMIR
    EVAL --> LOKI
  end

  subgraph L4["④ Grafana UI capabilities"]
    G[Grafana · OIDC via Entra ID<br/>Postgres Flexible Server backend]
    D1[LLM overview]
    D2[Cost & tokens]
    D3[Session timeline<br/>Grafana Scenes]
    D4[Trace explorer]
    D5[Prompt registry]
    D6[vLLM inference / llm-d gateway]
    D7[GPU utilisation]
    D8[SLO burn]
    TEMPO --> G
    LOKI --> G
    MIMIR --> G
    PYRO --> G
    G --> D1 & D2 & D3 & D4 & D5 & D6 & D7 & D8
  end

  classDef inference fill:#0b5394,stroke:#0b5394,color:#fff
  classDef obs fill:#38761d,stroke:#38761d,color:#fff
  classDef ui fill:#bf9000,stroke:#bf9000,color:#fff
  class L2,GW,V1,V2,CACHE,BLOBW inference
  class L3,AGENT,GWC,TEMPO,LOKI,MIMIR,PYRO,EVAL obs
  class L4,G,D1,D2,D3,D4,D5,D6,D7,D8 ui
```

**Colour key:** blue = inference, green = observability, yellow = UI.

Full component wiring, data contracts (`gen_ai.*` semantic conventions), and sync-wave ordering will be filled in during Phase 14. Phase 1 only scaffolds this file so downstream phases have a canonical diagram to extend.
