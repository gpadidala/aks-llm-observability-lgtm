# ADR-0002: LGTM as configurable placeholders, not pre-deployed

- **Status**: Accepted
- **Date**: 2026-04-16
- **Deciders**: @obs-platform

## Context

Different teams may use Grafana Cloud, self-hosted LGTM, or Azure Managed Grafana. Baking one deployment model into this repo forces everyone onto the same path.

## Decision

The LGTM components (Tempo, Loki, Mimir, Grafana, Pyroscope) are shipped as **Helm values files with `REPLACE_BY_TF_OUTPUT` markers** and Argo CD Application manifests, but are **not auto-deployed by `make up`**. Teams enable them by:

1. Populating the `REPLACE_BY_TF_OUTPUT` markers in values files (storage account names, UAMI client IDs, Postgres FQDN, Entra ID OAuth).
2. Uncommenting the relevant Argo CD Application in `k8s/gitops/applications/applications.yaml`.
3. Running `argocd app sync <component>`.

For Grafana Cloud users: point the OTel gateway exporters at Grafana Cloud endpoints and skip the self-hosted charts entirely.

## Consequences

- **Pro**: repo works for both self-hosted and cloud-hosted LGTM.
- **Pro**: `make up` brings up Azure infra + AKS + inference plane without waiting for LGTM.
- **Con**: initial setup requires a manual step to wire LGTM endpoints.
- **Mitigation**: `scripts/configure-lgtm.sh` will prompt for endpoints and patch values files (Phase 2 iteration).
