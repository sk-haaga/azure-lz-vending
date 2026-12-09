# Locally the provider uses your Azure CLI sign-in; in GitHub Actions it uses
# OIDC through the ARM_* environment variables set by the workflow.
provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  storage_use_azuread             = true
  resource_provider_registrations = "none" # registered during bootstrap; the plan identity is read-only
}
