terraform {
  required_version = ">= 1.11.4, < 2.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }
}

provider "azurerm" {
  resource_providers_to_register = ["Microsoft.Batch"]

  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

## Section to provide a random Azure region for the resource group
# This allows us to randomize the region for the resource group.
module "regions" {
  source  = "Azure/avm-utl-regions/azurerm"
  version = "0.15.0"

  location         = "eastus"
  enable_telemetry = var.enable_telemetry
  is_recommended   = true
}

# This allows us to randomize the region for the resource group.
resource "random_integer" "region_index" {
  max = length(module.regions.regions) - 1
  min = 0
}

## End of section to provide a random Azure region for the resource group

# This ensures we have unique CAF compliant names for our resources.
module "naming" {
  source  = "Azure/avm-utl-naming/azure"
  version = "0.3.0"
}

# This is required for resource modules
resource "azurerm_resource_group" "this" {
  location = module.regions.regions[random_integer.region_index.result].name
  name     = module.naming.resource_group.name_unique
}

module "avm_res_storage_storageaccount" {
  source  = "Azure/avm-res-storage-storageaccount/azurerm"
  version = "0.11.0"

  location                      = azurerm_resource_group.this.location
  name                          = module.naming.storage_account.name_unique
  parent_id                     = azurerm_resource_group.this.id
  account_replication_type      = "ZRS"
  enable_telemetry              = var.enable_telemetry
  public_network_access_enabled = false
  shared_access_key_enabled     = false
  tags = {
    "environment" = "test"
  }
}

# This is the module call
# Do not specify location here due to the randomization above.
# Leaving location as `null` will cause the module to use the resource group location
# with a data source.
# Assuming the module is two levels up in the directory structure
module "azure_batch_account" {
  source = "../.."

  location = azurerm_resource_group.this.location
  # Basic configuration
  name                = module.naming.batch_account.name_unique
  resource_group_name = azurerm_resource_group.this.name
  storage_account_id  = module.avm_res_storage_storageaccount.resource.id
  enable_telemetry    = var.enable_telemetry
  # Add system identity to access the key
  identity = [
    {
      type = "SystemAssigned"
    }
  ]
  pool_allocation_mode                = "BatchService"
  public_network_access_enabled       = true
  storage_account_authentication_mode = "BatchAccountManagedIdentity"
  tags = {
    "environment" = "test"
  }
}
