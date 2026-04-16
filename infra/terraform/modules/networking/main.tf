# Owner: @obs-platform
# VNet + subnets + Private DNS zones + NSGs.
# Subnets: aks-nodes, aks-pods (CNI overlay pod CIDR is separate), aks-api
# (private API server delegation), agc (Application Gateway for Containers),
# postgres (Flexible Server delegation), pe (private endpoints).

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "tags" { type = map(string) }

variable "address_space" {
  type    = list(string)
  default = ["10.40.0.0/16"]
}

locals {
  subnets = {
    "aks-nodes" = { cidr = "10.40.0.0/20", delegation = null }
    "aks-api"   = { cidr = "10.40.16.0/28", delegation = "Microsoft.ContainerService/managedClusters" }
    "aks-pods"  = { cidr = "10.40.32.0/19", delegation = null }
    "agc"       = { cidr = "10.40.64.0/24", delegation = "Microsoft.ServiceNetworking/trafficControllers" }
    "postgres"  = { cidr = "10.40.65.0/24", delegation = "Microsoft.DBforPostgreSQL/flexibleServers" }
    "pe"        = { cidr = "10.40.66.0/24", delegation = null }
  }

  private_dns_zones = [
    "privatelink.vaultcore.azure.net",
    "privatelink.blob.core.windows.net",
    "privatelink.dfs.core.windows.net",
    "privatelink.postgres.database.azure.com",
    "privatelink.redis.cache.windows.net",
  ]
}

resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-${var.name_prefix}"
  address_space       = var.address_space
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_subnet" "subnet" {
  for_each             = local.subnets
  name                 = "snet-${each.key}"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [each.value.cidr]

  dynamic "delegation" {
    for_each = each.value.delegation == null ? [] : [each.value.delegation]
    content {
      name = "${each.key}-delegation"
      service_delegation {
        name    = delegation.value
        actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
      }
    }
  }

  private_endpoint_network_policies = "Disabled"
}

resource "azurerm_network_security_group" "default" {
  for_each            = local.subnets
  name                = "nsg-${var.name_prefix}-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_subnet_network_security_group_association" "assoc" {
  for_each                  = local.subnets
  subnet_id                 = azurerm_subnet.subnet[each.key].id
  network_security_group_id = azurerm_network_security_group.default[each.key].id
}

resource "azurerm_private_dns_zone" "zone" {
  for_each            = toset(local.private_dns_zones)
  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "link" {
  for_each              = azurerm_private_dns_zone.zone
  name                  = "vnl-${replace(each.key, ".", "-")}"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = each.value.name
  virtual_network_id    = azurerm_virtual_network.vnet.id
  registration_enabled  = false
  tags                  = var.tags
}

output "vnet_id" {
  value = azurerm_virtual_network.vnet.id
}

output "subnet_ids" {
  value = { for k, s in azurerm_subnet.subnet : k => s.id }
}

output "private_dns_zone_ids" {
  value = {
    keyvault = azurerm_private_dns_zone.zone["privatelink.vaultcore.azure.net"].id
    blob     = azurerm_private_dns_zone.zone["privatelink.blob.core.windows.net"].id
    dfs      = azurerm_private_dns_zone.zone["privatelink.dfs.core.windows.net"].id
    postgres = azurerm_private_dns_zone.zone["privatelink.postgres.database.azure.com"].id
    redis    = azurerm_private_dns_zone.zone["privatelink.redis.cache.windows.net"].id
  }
}
