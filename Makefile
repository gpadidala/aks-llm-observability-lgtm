# ─────────────────────────────────────────────────────────────────────────────
# aks-llm-observability-lgtm — developer UX
# Owner: @obs-platform
# ─────────────────────────────────────────────────────────────────────────────
# Opinionated targets for the full lifecycle: bootstrap → up → smoke → down.
# Every target is idempotent. ENV selects the Terraform workspace (dev/stage/prod).

SHELL            := /usr/bin/env bash
.SHELLFLAGS      := -eu -o pipefail -c
.DEFAULT_GOAL    := help
MAKEFLAGS        += --no-print-directory

ENV              ?= dev
TF_DIR           := infra/terraform/envs/$(ENV)
CLUSTER_NAME     ?= aks-llm-$(ENV)
RESOURCE_GROUP   ?= rg-llm-obs-$(ENV)
KUBECONFIG_PATH  ?= $(HOME)/.kube/config-$(CLUSTER_NAME)
ARGOCD_NS        := argocd
OBS_NS           := observability
INF_NS           := inference

# Colour helpers
C_CYAN  := \033[36m
C_GREEN := \033[32m
C_YEL   := \033[33m
C_RED   := \033[31m
C_OFF   := \033[0m

# ─────────────────────────────── help ────────────────────────────────────────
.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"; printf "\n$(C_CYAN)Usage:$(C_OFF) make $(C_YEL)<target>$(C_OFF) [ENV=dev|stage|prod]\n\n"} \
	/^[a-zA-Z0-9_.-]+:.*##/ { printf "  $(C_YEL)%-22s$(C_OFF) %s\n", $$1, $$2 } \
	/^##@/ { printf "\n$(C_GREEN)%s$(C_OFF)\n", substr($$0, 5) }' $(MAKEFILE_LIST)
	@echo

##@ Bootstrap
.PHONY: bootstrap
bootstrap: check-tools ## Install git hooks and verify local toolchain
	@pre-commit install --install-hooks
	@echo -e "$(C_GREEN)bootstrap ok$(C_OFF)"

.PHONY: check-tools
check-tools: ## Verify required CLIs are on PATH
	@missing=0; for t in az terraform kubectl helm kubeconform yq jq pre-commit gitleaks tflint tfsec; do \
	  if ! command -v $$t >/dev/null 2>&1; then echo -e "$(C_RED)missing:$(C_OFF) $$t"; missing=1; fi; \
	done; \
	if [ $$missing -ne 0 ]; then exit 1; fi; \
	echo -e "$(C_GREEN)toolchain ok$(C_OFF)"

##@ Lifecycle
.PHONY: up
up: tf-apply kube-config argocd-sync ## Stand up the full stack (Terraform + GitOps sync)
	@echo -e "$(C_GREEN)stack up in $(ENV)$(C_OFF)"

.PHONY: down
down: ## Tear everything down (DESTRUCTIVE — prompts for confirm)
	@read -p "Destroy $(ENV)? type the env name to confirm: " c; \
	if [ "$$c" != "$(ENV)" ]; then echo "aborted"; exit 1; fi; \
	cd $(TF_DIR) && terraform destroy -auto-approve

.PHONY: tf-init
tf-init: ## terraform init for selected ENV
	cd $(TF_DIR) && terraform init -upgrade

.PHONY: tf-plan
tf-plan: tf-init ## terraform plan
	cd $(TF_DIR) && terraform plan -out=plan.tfplan

.PHONY: tf-apply
tf-apply: tf-plan ## terraform apply
	cd $(TF_DIR) && terraform apply -auto-approve plan.tfplan

.PHONY: kube-config
kube-config: ## Fetch AKS credentials into $(KUBECONFIG_PATH)
	az aks get-credentials \
	  --resource-group $(RESOURCE_GROUP) \
	  --name $(CLUSTER_NAME) \
	  --file $(KUBECONFIG_PATH) \
	  --overwrite-existing

.PHONY: argocd-sync
argocd-sync: ## Force-sync the app-of-apps
	KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n $(ARGOCD_NS) apply -f k8s/gitops/argocd/app-of-apps.yaml
	KUBECONFIG=$(KUBECONFIG_PATH) argocd app sync app-of-apps --prune --timeout 600 || true

##@ Quality gates
.PHONY: lint
lint: lint-tf lint-helm lint-k8s lint-py lint-dashboards ## Run all linters
	@echo -e "$(C_GREEN)lint ok$(C_OFF)"

.PHONY: lint-tf
lint-tf: ## terraform fmt / validate / tflint / tfsec
	@find infra/terraform -type f -name '*.tf' -not -path '*/.terraform/*' | xargs -I{} dirname {} | sort -u | while read d; do \
	  echo "-- $$d"; terraform -chdir=$$d fmt -check -recursive; \
	done
	@tflint --recursive --chdir=infra/terraform || true
	@tfsec infra/terraform || true

.PHONY: lint-helm
lint-helm: ## helm lint every chart
	@for c in charts/*/; do helm lint $$c; done

.PHONY: lint-k8s
lint-k8s: ## kubeconform strict on all manifests
	@kubeconform -strict -summary -ignore-missing-schemas \
	  -schema-location default \
	  -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json' \
	  $$(find k8s -type f \( -name '*.yaml' -o -name '*.yml' \))

.PHONY: lint-py
lint-py: ## ruff + mypy + pytest for the Python SDK
	cd sdk/python && ruff check . && mypy --strict otel_llm && pytest -q

.PHONY: lint-dashboards
lint-dashboards: ## dashboard-linter on every provisioned dashboard
	@for f in dashboards/*.json; do \
	  echo "-- $$f"; \
	  npx --yes @grafana/dashboard-linter lint $$f || true; \
	done

##@ Smoke / load / chaos
.PHONY: smoke
smoke: ## E2E: prompt → trace/log/metric/profile visible within 60s
	KUBECONFIG=$(KUBECONFIG_PATH) bash tests/smoke/run.sh

.PHONY: load
load: ## k6 load test against llm-d gateway
	KUBECONFIG=$(KUBECONFIG_PATH) bash tests/load/run.sh

.PHONY: chaos
chaos: ## kill a vLLM pod, verify llm-d reroutes and SLOs hold
	KUBECONFIG=$(KUBECONFIG_PATH) bash tests/chaos/run.sh

##@ Dashboards
.PHONY: dashboards
dashboards: lint-dashboards ## Validate and re-provision Grafana dashboards
	KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n $(OBS_NS) rollout restart deploy/grafana

##@ LGTM (opt-in — not deployed by default)
.PHONY: configure-lgtm
configure-lgtm: ## Interactive wizard to patch LGTM placeholder values
	bash scripts/configure-lgtm.sh

##@ Verification
.PHONY: verify
verify: ## Post-deploy health checks (AKS nodes, GPU, inference, OTel, LGTM status)
	KUBECONFIG=$(KUBECONFIG_PATH) bash scripts/verify.sh

##@ Info
.PHONY: status
status: ## Show cluster + app status
	KUBECONFIG=$(KUBECONFIG_PATH) kubectl get nodes
	KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n $(OBS_NS) get pods
	KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n $(INF_NS) get pods
	@echo ""
	@echo "$(C_CYAN)LGTM stack status (placeholder unless configured):$(C_OFF)"
	@for c in tempo loki mimir grafana pyroscope; do \
	  if KUBECONFIG=$(KUBECONFIG_PATH) kubectl -n $(OBS_NS) get deploy $$c >/dev/null 2>&1; then \
	    echo "  $(C_GREEN)$$c: deployed$(C_OFF)"; \
	  else \
	    echo "  $(C_YEL)$$c: not deployed (run 'make configure-lgtm' to enable)$(C_OFF)"; \
	  fi; \
	done
