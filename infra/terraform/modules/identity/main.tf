# Owner: @obs-platform
# User-assigned managed identities + Log Analytics workspace.
# Workload Identity federation to Kubernetes ServiceAccounts happens here;
# the AKS cluster's OIDC issuer URL is wired from the aks module via data.

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "tags" { type = map(string) }

data "azurerm_client_config" "current" {}

resource "azurerm_log_analytics_workspace" "law" {
  name                = "law-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

# One UAMI per SA that needs Azure access. The AKS module binds federated
# credentials to the cluster OIDC issuer after the cluster is created.
resource "azurerm_user_assigned_identity" "wi" {
  for_each = toset([
    "grafana",
    "tempo",
    "loki",
    "mimir",
    "otel-gateway",
    "vllm",
    "eval-worker",
    "external-secrets",
  ])
  name                = "uami-${var.name_prefix}-${each.value}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

output "tenant_id" {
  value = data.azurerm_client_config.current.tenant_id
}

output "subscription_id" {
  value = data.azurerm_client_config.current.subscription_id
}

output "log_analytics_id" {
  value = azurerm_log_analytics_workspace.law.id
}

output "uami" {
  value = { for k, v in azurerm_user_assigned_identity.wi : k => {
    id           = v.id
    principal_id = v.principal_id
    client_id    = v.client_id
  } }
}
