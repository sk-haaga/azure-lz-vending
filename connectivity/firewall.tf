# ---------------------------------------------------------------------------
# Switch: Azure Firewall Basic. With it on, landing zones route 0.0.0.0/0 and
# spoke-to-spoke traffic through it. Production would use the Premium SKU with
# TLS inspection and IDPS (designed, not deployed).
# ---------------------------------------------------------------------------

resource "azurerm_public_ip" "firewall" {
  for_each = var.enable_firewall ? toset(["data", "mgmt"]) : toset([])

  name                = "pip-${var.prefix}-fw-${each.key}-${local.loc}"
  location            = azurerm_resource_group.connectivity.location
  resource_group_name = azurerm_resource_group.connectivity.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

resource "azurerm_firewall_policy" "hub" {
  count = var.enable_firewall ? 1 : 0

  name                = "afwp-${var.prefix}-hub-${local.loc}"
  location            = azurerm_resource_group.connectivity.location
  resource_group_name = azurerm_resource_group.connectivity.name
  sku                 = "Basic"
  tags                = local.tags
}

# Starter rules: spokes may reach each other through the hub on web and
# database ports. Everything else is denied by the firewall's default.
resource "azurerm_firewall_policy_rule_collection_group" "spokes" {
  count = var.enable_firewall ? 1 : 0

  name               = "spokes"
  firewall_policy_id = azurerm_firewall_policy.hub[0].id
  priority           = 200

  network_rule_collection {
    name     = "spoke-to-spoke"
    priority = 100
    action   = "Allow"

    rule {
      name                  = "web-and-postgres"
      protocols             = ["TCP"]
      source_addresses      = local.peered_pools
      destination_addresses = local.peered_pools
      destination_ports     = ["443", "5432"]
    }
  }
}

resource "azurerm_firewall" "hub" {
  count = var.enable_firewall ? 1 : 0

  name                = "afw-${var.prefix}-hub-${local.loc}"
  location            = azurerm_resource_group.connectivity.location
  resource_group_name = azurerm_resource_group.connectivity.name
  sku_name            = "AZFW_VNet"
  sku_tier            = "Basic"
  firewall_policy_id  = azurerm_firewall_policy.hub[0].id
  tags                = local.tags

  ip_configuration {
    name                 = "data"
    subnet_id            = azurerm_subnet.hub["AzureFirewallSubnet"].id
    public_ip_address_id = azurerm_public_ip.firewall["data"].id
  }

  # The Basic SKU always needs a separate management configuration.
  management_ip_configuration {
    name                 = "mgmt"
    subnet_id            = azurerm_subnet.hub["AzureFirewallManagementSubnet"].id
    public_ip_address_id = azurerm_public_ip.firewall["mgmt"].id
  }
}

resource "azurerm_monitor_diagnostic_setting" "firewall" {
  count = var.enable_firewall ? 1 : 0

  name                           = "to-law"
  target_resource_id             = azurerm_firewall.hub[0].id
  log_analytics_workspace_id     = local.log_analytics_workspace_id
  log_analytics_destination_type = "Dedicated"

  enabled_log {
    category_group = "allLogs"
  }
}
