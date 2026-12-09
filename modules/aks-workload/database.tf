# ---------------------------------------------------------------------------
# One PostgreSQL server per installation (request: aks.database), so
# customers never share data, a backup or a maintenance window (ADR-0022).
#
# No password exists: the server accepts Entra ID sign-in only, and its
# administrator is the installation's managed identity, which the
# installation's pods use through Workload ID. The server has no public
# endpoint; the pods reach it through a private endpoint in the spoke.
# ---------------------------------------------------------------------------

locals {
  databases = var.database_enabled ? local.installations : {}
}

resource "azurerm_postgresql_flexible_server" "installation" {
  for_each = local.databases

  name                          = each.value.database_server_name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = "17"
  sku_name                      = var.database_sku
  storage_mb                    = 32768
  storage_tier                  = "P4"
  backup_retention_days         = 7
  geo_redundant_backup_enabled  = false # production: true, or a cross-region replica
  public_network_access_enabled = false
  tags                          = merge(var.tags, { installation = each.key })

  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = data.azurerm_client_config.current.tenant_id
  }

  # Sunday night, with the AKS maintenance windows.
  maintenance_window {
    day_of_week  = 0
    start_hour   = 1
    start_minute = 0
  }

  lifecycle {
    # Azure picks the zone; moving it later would mean a failover.
    ignore_changes = [zone]
  }
}

# The installation's identity administers its own server. Production adds a
# separate, least-privileged role for the app, created by a migration job.
resource "azurerm_postgresql_flexible_server_active_directory_administrator" "installation" {
  for_each = local.databases

  server_name         = azurerm_postgresql_flexible_server.installation[each.key].name
  resource_group_name = var.resource_group_name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  object_id           = azurerm_user_assigned_identity.installation[each.key].principal_id
  principal_name      = azurerm_user_assigned_identity.installation[each.key].name
  principal_type      = "ServicePrincipal"
}

resource "azurerm_postgresql_flexible_server_database" "installation" {
  for_each = local.databases

  name      = "legacyapp"
  server_id = azurerm_postgresql_flexible_server.installation[each.key].id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

resource "azurerm_private_endpoint" "database" {
  for_each = local.databases

  name                          = "pep-${each.value.database_server_name}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  subnet_id                     = var.subnet_ids.private_endpoints
  custom_network_interface_name = "nic-pep-${each.value.database_server_name}"
  tags                          = merge(var.tags, { installation = each.key })

  private_service_connection {
    name                           = "postgresql"
    private_connection_resource_id = azurerm_postgresql_flexible_server.installation[each.key].id
    subresource_names              = ["postgresqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "central"
    private_dns_zone_ids = [var.private_dns_zone_ids["privatelink.postgres.database.azure.com"]]
  }
}
