# ---------------------------------------------------------------------------
# Hub network: the only place shared network services live. Every corp, online
# and AKS migration spoke peers to it; spokes never peer to each other.
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "connectivity" {
  name     = "rg-${var.prefix}-connectivity-${local.loc}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-${var.prefix}-hub-${local.loc}"
  location            = azurerm_resource_group.connectivity.location
  resource_group_name = azurerm_resource_group.connectivity.name
  address_space       = [local.ipam.hub.cidr]
  tags                = local.tags
}

# Subnets come straight from ipam/allocations.yaml. Empty subnets cost
# nothing, so the firewall and gateway subnets exist even when switched off.
resource "azurerm_subnet" "hub" {
  for_each = local.hub_subnets

  name                 = each.key
  resource_group_name  = azurerm_resource_group.connectivity.name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [each.value]

  dynamic "delegation" {
    for_each = startswith(each.key, "snet-dns-") ? ["dns"] : []
    content {
      name = "dns-resolver"
      service_delegation {
        name    = "Microsoft.Network/dnsResolvers"
        actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
      }
    }
  }
}

# The DNS resolver subnets get a network security group like every other
# workload subnet; Azure-reserved subnets (firewall, gateway) cannot have one.
resource "azurerm_network_security_group" "dns" {
  name                = "nsg-${var.prefix}-hub-dns-${local.loc}"
  location            = azurerm_resource_group.connectivity.location
  resource_group_name = azurerm_resource_group.connectivity.name
  tags                = local.tags
}

resource "azurerm_subnet_network_security_group_association" "dns" {
  for_each = { for name, subnet in azurerm_subnet.hub : name => subnet if startswith(name, "snet-dns-") }

  subnet_id                 = each.value.id
  network_security_group_id = azurerm_network_security_group.dns.id
}
