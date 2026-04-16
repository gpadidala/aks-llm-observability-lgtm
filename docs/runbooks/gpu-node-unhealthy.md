# Runbook — GPU node unhealthy

Owner: `@obs-platform` · Alert: `GPUNodeUnhealthy`, `GPUSaturated`

## Symptoms
- DCGM exporter down: `up{job="dcgm"} == 0`.
- GPU utilization pegged > 95% for 10+ minutes.
- Xid errors in node dmesg (`DCGM_FI_DEV_XID_ERRORS`).
- vLLM pods on affected node crashloop or respond slowly.

## Triage
1. Identify the node: `kubectl get nodes -l nvidia.com/gpu.present=true -o wide`.
2. SSH or `kubectl debug node/<name>` → `dmesg | grep -i nv` for Xid errors.
3. `nvidia-smi` on the node — look for `ERR!` or hung processes.
4. Check Azure portal: VM health events, scheduled maintenance.

## Fix — Xid / hardware fault
1. Cordon: `kubectl cordon <node>`.
2. Drain: `kubectl drain <node> --ignore-daemonsets --delete-emptydir-data`.
3. If VMSS: terminate the instance → autoscaler replaces it.
4. Verify new node: DCGM exporter comes up, GPU metrics appear.

## Fix — saturation (not broken, just overloaded)
1. Check KEDA — did it hit `maxReplicaCount`?
2. Raise `maxReplicaCount` or add a new GPU SKU pool.
3. If cost-constrained: enable spot nodes for overflow via `gpu_node_pools` variable.

## Prevent
- Keep at least 1 spare GPU node (min_count ≥ max active pods + 1) for rolling replacement.
- Xid error alert at rate > 0 for immediate cordon.
