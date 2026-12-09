terraform {
  required_version = ">= 1.12, < 2.0"

  required_providers {
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.12"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.50, < 5.0"
    }
  }

  # Partial configuration: backend.hcl holds the storage names, and the
  # pipeline adds key=landing-zones/<name>.tfstate, one state per landing zone.
  backend "azurerm" {}
}
