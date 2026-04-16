# Owner: @obs-platform
# Azure Database for PostgreSQL Flexible Server. Used as the Grafana metadata
# DB and the prompt registry store.

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "subnet_id" { type = string }
variable "private_dns_zone_id" { type = string }
variable "admin_password_kv_id" { type = string }
variable "tags" { type = map(string) }

resource "random_password" "admin" {
  length           = 24
  special          = true
  override_special = "-_=+."
}

resource "azurerm_key_vault_secret" "pg_admin_password" {
  name         = "pg-admin-password"
  value        = random_password.admin.result
  key_vault_id = var.admin_password_kv_id
}

resource "azurerm_postgresql_flexible_server" "pg" {
  name                          = "pg-${var.name_prefix}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = "16"
  delegated_subnet_id           = var.subnet_id
  private_dns_zone_id           = var.private_dns_zone_id
  public_network_access_enabled = false

  administrator_login    = "pgadmin"
  administrator_password = random_password.admin.result

  sku_name   = "GP_Standard_D2ads_v5"
  storage_mb = 32768

  backup_retention_days        = 14
  geo_redundant_backup_enabled = false
  zone                         = "1"

  high_availability {
    mode = "Disabled"
  }

  tags = var.tags
}

resource "azurerm_postgresql_flexible_server_database" "grafana" {
  name      = "grafana"
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

resource "azurerm_postgresql_flexible_server_database" "prompt_registry" {
  name      = "prompt_registry"
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

output "fqdn" { value = azurerm_postgresql_flexible_server.pg.fqdn }
output "server_id" { value = azurerm_postgresql_flexible_server.pg.id }
output "admin_login" { value = azurerm_postgresql_flexible_server.pg.administrator_login }
