# Owner: @obs-platform
# ADLS Gen2 storage. Separate accounts for models, tempo, loki, mimir — keeps
# lifecycle, throughput limits, and blast radius independent. Also AMLFS for
# model weight caching (optional — gated by var.enable_amlfs).

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "subnet_id_private_endpoint" { type = string }
variable "tags" { type = map(string) }
variable "enable_amlfs" {
  type    = bool
  default = false
}

locals {
  purposes = {
    models = { hns = true, tier = "Hot" }
    tempo  = { hns = true, tier = "Hot" }
    loki   = { hns = true, tier = "Hot" }
    mimir  = { hns = true, tier = "Hot" }
    raw    = { hns = true, tier = "Cool" }
  }
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  numeric = true
  special = false
}

resource "azurerm_storage_account" "sa" {
  for_each                 = local.purposes
  name                     = substr(replace("st${var.name_prefix}${each.key}${random_string.suffix.result}", "-", ""), 0, 24)
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "ZRS"
  account_kind             = "StorageV2"
  access_tier              = each.value.tier
  is_hns_enabled           = each.value.hns

  min_tls_version               = "TLS1_2"
  public_network_access_enabled = false
  shared_access_key_enabled     = false

  blob_properties {
    versioning_enabled  = true
    change_feed_enabled = true
    delete_retention_policy { days = 14 }
    container_delete_retention_policy { days = 14 }
  }

  tags = merge(var.tags, { purpose = each.key })
}

resource "azurerm_storage_container" "default" {
  for_each              = azurerm_storage_account.sa
  name                  = each.key
  storage_account_id    = each.value.id
  container_access_type = "private"
}

resource "azurerm_storage_management_policy" "lifecycle" {
  for_each           = azurerm_storage_account.sa
  storage_account_id = each.value.id

  rule {
    name    = "tier-then-archive"
    enabled = true
    filters {
      blob_types = ["blockBlob"]
    }
    actions {
      base_blob {
        tier_to_cool_after_days_since_modification_greater_than    = 7
        tier_to_archive_after_days_since_modification_greater_than = 180
      }
    }
  }
}

resource "azurerm_private_endpoint" "blob" {
  for_each            = azurerm_storage_account.sa
  name                = "pe-blob-${each.key}-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_id_private_endpoint

  private_service_connection {
    name                           = "psc-blob-${each.key}"
    private_connection_resource_id = each.value.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }
  tags = var.tags
}

output "account_ids" {
  value = { for k, v in azurerm_storage_account.sa : k => v.id }
}

output "account_names" {
  value = { for k, v in azurerm_storage_account.sa : k => v.name }
}

output "primary_endpoints" {
  value = { for k, v in azurerm_storage_account.sa : k => v.primary_blob_endpoint }
}
