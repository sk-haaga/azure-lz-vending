terraform {
  required_version = ">= 1.12, < 2.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.50, < 5.0"
    }
  }

  # Partial configuration: backend.hcl holds the (non-secret) storage names.
  backend "azurerm" {}
}
