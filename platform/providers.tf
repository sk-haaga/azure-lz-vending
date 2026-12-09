# Locally, all three providers use your Azure CLI sign-in. In GitHub Actions
# they use OIDC through the ARM_* environment variables set by the workflow.

provider "azurerm" {
  features {}
  subscription_id                 = var.subscription_id
  storage_use_azuread             = true
  resource_provider_registrations = "none" # registered during bootstrap; the plan identity is read-only
}

provider "azapi" {}

# The ALZ library supplies policy definitions and assignments; lib/ adds this
# project's architecture, archetypes and guardrails on top of it.
provider "alz" {
  library_references = [
    {
      path = "platform/alz"
      ref  = "2026.11.0"
    },
    {
      custom_url = "${path.root}/lib"
    },
  ]
}
