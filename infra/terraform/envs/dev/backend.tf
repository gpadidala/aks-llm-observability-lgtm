# Owner: @obs-platform
# Remote state in an Azure Storage Account. The bootstrap script creates the
# account + container out-of-band; we only reference it here.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "sttfstatellmobsdev"
    container_name       = "tfstate"
    key                  = "aks-llm-obs/dev.tfstate"
    use_azuread_auth     = true
  }
}
