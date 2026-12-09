# Read by AKS migration landing zones through terraform_remote_state (read-only).

output "resource_group_name" {
  value = azurerm_resource_group.shared.name
}

output "container_registry_id" {
  value = azurerm_container_registry.shared.id
}

output "container_registry_name" {
  value = azurerm_container_registry.shared.name
}

output "container_registry_login_server" {
  description = "For example acrlzv1a2b3c4d.azurecr.io; the only registry the AKS image policy allows besides mcr.microsoft.com."
  value       = azurerm_container_registry.shared.login_server
}
