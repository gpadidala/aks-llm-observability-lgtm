# Owner: @obs-platform
# Azure Monitor workspace (Prometheus) and data collection rules — optional
# bridge so Container Insights coexists with the LGTM stack without double-
# paying on metric ingest.

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "tags" { type = map(string) }

resource "azurerm_monitor_workspace" "mon" {
  name                = "amw-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

output "workspace_id" { value = azurerm_monitor_workspace.mon.id }
