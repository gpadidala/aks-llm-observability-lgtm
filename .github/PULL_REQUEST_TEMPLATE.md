## What

<!-- 1–3 sentences. What changed and in which layer (terraform / k8s / sdk / dashboards / eval / docs). -->

## Why

<!-- The motivating context. Link to the issue, incident, ADR, or runbook. -->

## Risk & blast radius

- [ ] Touches production state (Terraform apply, Argo sync wave)
- [ ] Changes SLO-relevant code paths (inference latency, trace/log/metric ingestion)
- [ ] Modifies security posture (NetworkPolicy, IAM/Workload Identity, Key Vault)
- [ ] Adds a new external dependency (see `docs/decisions/`)

## Rollback

<!-- Exact commands or Argo revisions to revert. -->

## Verification

- [ ] `make lint` clean
- [ ] `make smoke ENV=dev` green
- [ ] Dashboards validated (`make lint-dashboards`)
- [ ] Alerts still fire in synthetic outage (where applicable)

## Screenshots / trace links

<!-- Grafana explore links, trace IDs, dashboard diffs. -->
