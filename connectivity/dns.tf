# ---------------------------------------------------------------------------
# Central private DNS. Every private endpoint in every landing zone registers
# in these zones, so names resolve the same way everywhere.
# ---------------------------------------------------------------------------

resource "azurerm_private_dns_zone" "central" {
  for_each = toset(var.private_dns_zones)

  name                = each.value
  resource_group_name = azurerm_resource_group.connectivity.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "hub" {
  for_each = azurerm_private_dns_zone.central

  name                  = "link-${var.prefix}-hub"
  resource_group_name   = azurerm_resource_group.connectivity.name
  private_dns_zone_name = each.value.name
  virtual_network_id    = azurerm_virtual_network.hub.id
  registration_enabled  = false
  tags                  = local.tags
}

# Switch: with the resolver on, spokes (and on-premises) use its inbound IP as
# their DNS server and resolve the central zones through the hub. With it off,
# the vending pipeline links the zones to each spoke instead (ADR-0017).
resource "azurerm_private_dns_resolver" "hub" {
  count = var.enable_dns_resolver ? 1 : 0

  name                = "dnspr-${var.prefix}-hub-${local.loc}"
  location            = azurerm_resource_group.connectivity.location
  resource_group_name = azurerm_resource_group.connectivity.name
  virtual_network_id  = azurerm_virtual_network.hub.id
  tags                = local.tags
}

resource "azurerm_private_dns_resolver_inbound_endpoint" "hub" {
  count = var.enable_dns_resolver ? 1 : 0

  name                    = "in-${var.prefix}-hub-${local.loc}"
  private_dns_resolver_id = azurerm_private_dns_resolver.hub[0].id
  location                = azurerm_resource_group.connectivity.location
  tags                    = local.tags

  ip_configurations {
    subnet_id                    = azurerm_subnet.hub["snet-dns-inbound"].id
    private_ip_allocation_method = "Dynamic"
  }
}
