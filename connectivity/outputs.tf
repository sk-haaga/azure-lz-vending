# Read by every landing zone through terraform_remote_state (read-only).

output "hub_resource_group_name" {
  value = azurerm_resource_group.connectivity.name
}

output "hub_virtual_network_id" {
  value = azurerm_virtual_network.hub.id
}

output "hub_virtual_network_name" {
  value = azurerm_virtual_network.hub.name
}

output "private_dns_zone_ids" {
  description = "Central private DNS zone IDs by zone name."
  value       = { for name, zone in azurerm_private_dns_zone.central : name => zone.id }
}

output "dns_servers" {
  description = "DNS servers for spokes: the resolver's inbound IP when it is on, otherwise empty (Azure-provided DNS)."
  value       = var.enable_dns_resolver ? [azurerm_private_dns_resolver_inbound_endpoint.hub[0].ip_configurations[0].private_ip_address] : []
}

output "firewall_private_ip" {
  description = "Next hop for spoke route tables, or null when the firewall is off."
  value       = var.enable_firewall ? azurerm_firewall.hub[0].ip_configuration[0].private_ip_address : null
}
