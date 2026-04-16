# Owner: @obs-platform
# dev env root — wires every module together. Stage/prod mirror this file.

locals {
  name_prefix = "llm-obs-${var.env}"
  rg_name     = "rg-${local.name_prefix}"
}

resource "azurerm_resource_group" "rg" {
  name     = local.rg_name
  location = var.region
  tags     = var.tags
}

module "networking" {
  source              = "../../modules/networking"
  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.region
  tags                = var.tags
}

module "identity" {
  source              = "../../modules/identity"
  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.region
  tags                = var.tags
}

module "keyvault" {
  source                     = "../../modules/keyvault"
  name_prefix                = local.name_prefix
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = var.region
  subnet_id_private_endpoint = module.networking.subnet_ids["pe"]
  tenant_id                  = module.identity.tenant_id
  tags                       = var.tags
}

module "storage" {
  source                     = "../../modules/storage"
  name_prefix                = local.name_prefix
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = var.region
  subnet_id_private_endpoint = module.networking.subnet_ids["pe"]
  tags                       = var.tags
}

module "postgres" {
  source                     = "../../modules/postgres"
  name_prefix                = local.name_prefix
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = var.region
  subnet_id                  = module.networking.subnet_ids["postgres"]
  private_dns_zone_id        = module.networking.private_dns_zone_ids["postgres"]
  admin_password_kv_id       = module.keyvault.id
  tags                       = var.tags
}

module "redis" {
  source                     = "../../modules/redis"
  name_prefix                = local.name_prefix
  resource_group_name        = azurerm_resource_group.rg.name
  location                   = var.region
  subnet_id_private_endpoint = module.networking.subnet_ids["pe"]
  tags                       = var.tags
}

module "aks" {
  source                    = "../../modules/aks"
  name_prefix               = local.name_prefix
  resource_group_name       = azurerm_resource_group.rg.name
  location                  = var.region
  kubernetes_version        = var.kubernetes_version
  subnet_id_nodes           = module.networking.subnet_ids["aks-nodes"]
  subnet_id_pods            = module.networking.subnet_ids["aks-pods"]
  subnet_id_apiserver       = module.networking.subnet_ids["aks-api"]
  admin_group_object_ids    = var.admin_group_object_ids
  gpu_node_pools            = var.gpu_node_pools
  log_analytics_workspace_id = module.identity.log_analytics_id
  tags                      = var.tags
}

module "appgw" {
  source              = "../../modules/appgw"
  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.region
  subnet_id           = module.networking.subnet_ids["agc"]
  tags                = var.tags
}

output "cluster_name" {
  value = module.aks.cluster_name
}

output "resource_group" {
  value = azurerm_resource_group.rg.name
}

output "kv_uri" {
  value = module.keyvault.vault_uri
}

output "storage_accounts" {
  value = module.storage.account_names
}
