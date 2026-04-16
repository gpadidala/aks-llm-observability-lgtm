variable "subscription_id" {
  description = "Azure subscription ID."
  type        = string
}

variable "region" {
  description = "Azure region."
  type        = string
  default     = "eastus2"
}

variable "org_domain" {
  description = "Org DNS root used for Grafana / ingress hostnames."
  type        = string
  default     = "llmops.contoso.ai"
}

variable "env" {
  description = "Environment slug."
  type        = string
  default     = "dev"
}

variable "kubernetes_version" {
  description = "AKS control-plane Kubernetes version."
  type        = string
  default     = "1.30"
}

variable "admin_group_object_ids" {
  description = "Entra ID group object IDs granted cluster-admin via AAD RBAC."
  type        = list(string)
  default     = []
}

variable "gpu_node_pools" {
  description = "Map of GPU node pools. Keys are pool names."
  type = map(object({
    vm_size      = string
    min_count    = number
    max_count    = number
    spot_enabled = bool
    taints       = list(string)
  }))
  default = {
    a100 = {
      vm_size      = "Standard_NC24ads_A100_v4"
      min_count    = 0
      max_count    = 4
      spot_enabled = false
      taints       = ["nvidia.com/gpu=true:NoSchedule"]
    }
    h100 = {
      vm_size      = "Standard_ND96isr_H100_v5"
      min_count    = 0
      max_count    = 2
      spot_enabled = false
      taints       = ["nvidia.com/gpu=true:NoSchedule"]
    }
  }
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
  default = {
    owner       = "obs-platform"
    project     = "aks-llm-observability-lgtm"
    cost_center = "genai-platform"
  }
}
