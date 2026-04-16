# Owner: @obs-platform
# Application Gateway for Containers (AGC) — the new Azure-native Gateway API
# implementation that replaces AGIC for greenfield deploys. The Kubernetes-side
# Gateway/HTTPRoute objects live in k8s/base/ingress/.

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "subnet_id" { type = string }
variable "tags" { type = map(string) }

resource "azurerm_application_load_balancer" "agc" {
  name                = "alb-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_application_load_balancer_frontend" "default" {
  name                         = "fe-${var.name_prefix}"
  application_load_balancer_id = azurerm_application_load_balancer.agc.id
  tags                         = var.tags
}

resource "azurerm_application_load_balancer_subnet_association" "assoc" {
  name                         = "assoc-${var.name_prefix}"
  application_load_balancer_id = azurerm_application_load_balancer.agc.id
  subnet_id                    = var.subnet_id
  tags                         = var.tags
}

output "alb_id" { value = azurerm_application_load_balancer.agc.id }
output "frontend_id" { value = azurerm_application_load_balancer_frontend.default.id }
