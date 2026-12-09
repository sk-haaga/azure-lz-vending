# ---------------------------------------------------------------------------
# Shared platform services: things every landing zone uses but no single team
# owns. For now, one container registry: images are built once and pulled by
# every AKS migration cluster, so the registry sits outside the spokes
# (ADR-0019).
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "shared" {
  name     = "rg-${var.prefix}-shared-${local.loc}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_container_registry" "shared" {
  name                = local.registry_name
  resource_group_name = azurerm_resource_group.shared.name
  location            = azurerm_resource_group.shared.location
  sku                 = var.registry_sku
  tags                = local.tags

  # Entra ID only: no admin user, so no shared password exists. Clusters pull
  # with their kubelet identity (AcrPull) and team pipelines push with their
  # deployment identity (AcrPush); both are assigned per landing zone.
  admin_enabled = false
}
