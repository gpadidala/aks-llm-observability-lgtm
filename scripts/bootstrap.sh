#!/usr/bin/env bash
# Owner: @obs-platform
# One-time bootstrap: creates the remote-state storage account, resource group
# for tfstate, and verifies the local toolchain. Run BEFORE `make up`.
set -euo pipefail

: "${SUBSCRIPTION_ID:?Set SUBSCRIPTION_ID}"
: "${REGION:=eastus2}"
: "${ENV:=dev}"

RG_TF="rg-tfstate"
SA_TF="sttfstatellmobs${ENV}"
CONTAINER="tfstate"

log() { printf "\033[36m[bootstrap]\033[0m %s\n" "$*"; }

log "setting subscription"
az account set --subscription "$SUBSCRIPTION_ID"

log "creating tfstate resource group"
az group create --name "$RG_TF" --location "$REGION" -o none

log "creating tfstate storage account"
az storage account create \
  --name "$SA_TF" \
  --resource-group "$RG_TF" \
  --location "$REGION" \
  --sku Standard_LRS \
  --kind StorageV2 \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --https-only true \
  -o none

log "creating tfstate container"
az storage container create \
  --name "$CONTAINER" \
  --account-name "$SA_TF" \
  --auth-mode login \
  -o none

log "granting current user Storage Blob Data Contributor on tfstate"
CURRENT_USER=$(az ad signed-in-user show --query id -o tsv)
az role assignment create \
  --assignee "$CURRENT_USER" \
  --role "Storage Blob Data Contributor" \
  --scope "/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${RG_TF}/providers/Microsoft.Storage/storageAccounts/${SA_TF}" \
  -o none 2>/dev/null || log "role assignment already exists"

log "registering required resource providers"
for rp in Microsoft.ContainerService Microsoft.Compute Microsoft.Network \
          Microsoft.Storage Microsoft.KeyVault Microsoft.DBforPostgreSQL \
          Microsoft.Cache Microsoft.ServiceNetworking Microsoft.ManagedIdentity \
          Microsoft.Monitor Microsoft.OperationalInsights; do
  az provider register --namespace "$rp" --wait -o none &
done
wait

log "verifying toolchain"
make check-tools

log "installing pre-commit hooks"
pre-commit install --install-hooks

log "bootstrap complete — update infra/terraform/envs/${ENV}/backend.tf if account name differs"
log "next: export TF_VAR_subscription_id=$SUBSCRIPTION_ID && make up ENV=$ENV"
