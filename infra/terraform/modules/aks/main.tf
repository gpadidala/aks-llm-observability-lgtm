# Owner: @obs-platform
# Private AKS cluster with Azure CNI Overlay + Cilium dataplane, Workload
# Identity, OIDC issuer, Microsoft Entra RBAC. Separate node pools for
# system (CriticalAddonsOnly taint), general cpu, a100, h100.

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "kubernetes_version" { type = string }
variable "subnet_id_nodes" { type = string }
variable "subnet_id_pods" { type = string }
variable "subnet_id_apiserver" { type = string }
variable "admin_group_object_ids" { type = list(string) }
variable "log_analytics_workspace_id" { type = string }
variable "tags" { type = map(string) }

variable "gpu_node_pools" {
  type = map(object({
    vm_size      = string
    min_count    = number
    max_count    = number
    spot_enabled = bool
    taints       = list(string)
  }))
}

resource "azurerm_kubernetes_cluster" "aks" {
  name                = "aks-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = "aks-${var.name_prefix}"
  kubernetes_version  = var.kubernetes_version
  sku_tier            = "Standard"

  private_cluster_enabled             = true
  private_cluster_public_fqdn_enabled = false

  oidc_issuer_enabled       = true
  workload_identity_enabled = true
  azure_policy_enabled      = true
  image_cleaner_enabled     = true

  default_node_pool {
    name                   = "system"
    vm_size                = "Standard_D4ds_v5"
    vnet_subnet_id         = var.subnet_id_nodes
    pod_subnet_id          = var.subnet_id_pods
    orchestrator_version   = var.kubernetes_version
    auto_scaling_enabled   = true
    min_count              = 2
    max_count              = 5
    max_pods               = 60
    only_critical_addons_enabled = true
    temporary_name_for_rotation  = "systemtmp"
    upgrade_settings {
      max_surge = "33%"
    }
    tags = var.tags
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_dataplane   = "cilium"
    network_policy      = "cilium"
    pod_cidr            = "10.244.0.0/16"
    service_cidr        = "10.240.0.0/16"
    dns_service_ip      = "10.240.0.10"
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
  }

  azure_active_directory_role_based_access_control {
    azure_rbac_enabled     = true
    admin_group_object_ids = var.admin_group_object_ids
  }

  oms_agent {
    log_analytics_workspace_id      = var.log_analytics_workspace_id
    msi_auth_for_monitoring_enabled = true
  }

  monitor_metrics {}

  key_vault_secrets_provider {
    secret_rotation_enabled = true
  }

  tags = var.tags
}

resource "azurerm_kubernetes_cluster_node_pool" "cpu" {
  name                  = "cpu"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.aks.id
  vm_size               = "Standard_D8ds_v5"
  vnet_subnet_id        = var.subnet_id_nodes
  pod_subnet_id         = var.subnet_id_pods
  orchestrator_version  = var.kubernetes_version
  auto_scaling_enabled  = true
  min_count             = 2
  max_count             = 10
  max_pods              = 60
  mode                  = "User"
  node_labels = {
    "workload-type" = "general"
  }
  tags = var.tags
}

resource "azurerm_kubernetes_cluster_node_pool" "gpu" {
  for_each              = var.gpu_node_pools
  name                  = substr(each.key, 0, 12)
  kubernetes_cluster_id = azurerm_kubernetes_cluster.aks.id
  vm_size               = each.value.vm_size
  vnet_subnet_id        = var.subnet_id_nodes
  pod_subnet_id         = var.subnet_id_pods
  orchestrator_version  = var.kubernetes_version
  auto_scaling_enabled  = true
  min_count             = each.value.min_count
  max_count             = each.value.max_count
  max_pods              = 30
  mode                  = "User"
  priority              = each.value.spot_enabled ? "Spot" : "Regular"
  eviction_policy       = each.value.spot_enabled ? "Delete" : null
  spot_max_price        = each.value.spot_enabled ? -1 : null
  node_taints           = each.value.taints
  node_labels = {
    "workload-type"                  = "inference"
    "nvidia.com/gpu.present"         = "true"
    "agentpool-kind"                 = each.key
    "karpenter.sh/capacity-type"     = each.value.spot_enabled ? "spot" : "on-demand"
  }
  tags = var.tags
}

output "cluster_name" { value = azurerm_kubernetes_cluster.aks.name }
output "cluster_id" { value = azurerm_kubernetes_cluster.aks.id }
output "oidc_issuer_url" { value = azurerm_kubernetes_cluster.aks.oidc_issuer_url }
output "kubelet_identity" { value = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id }
