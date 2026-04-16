# Owner: @obs-platform
# Azure Cache for Redis (Standard C1 for dev; bump for prod). Used as query
# cache / rate limit bucket / prompt registry cache.

variable "name_prefix" { type = string }
variable "resource_group_name" { type = string }
variable "location" { type = string }
variable "subnet_id_private_endpoint" { type = string }
variable "tags" { type = map(string) }

resource "azurerm_redis_cache" "redis" {
  name                          = "redis-${var.name_prefix}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  capacity                      = 1
  family                        = "C"
  sku_name                      = "Standard"
  non_ssl_port_enabled          = false
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false

  redis_configuration {
    maxmemory_policy = "allkeys-lru"
  }
  tags = var.tags
}

resource "azurerm_private_endpoint" "redis" {
  name                = "pe-redis-${var.name_prefix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.subnet_id_private_endpoint

  private_service_connection {
    name                           = "psc-redis-${var.name_prefix}"
    private_connection_resource_id = azurerm_redis_cache.redis.id
    subresource_names              = ["redisCache"]
    is_manual_connection           = false
  }
  tags = var.tags
}

output "hostname" { value = azurerm_redis_cache.redis.hostname }
output "port" { value = azurerm_redis_cache.redis.ssl_port }
output "id" { value = azurerm_redis_cache.redis.id }
