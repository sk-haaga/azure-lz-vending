output "tenant_id" {
  value = data.azurerm_client_config.current.tenant_id
}

output "subscription_id" {
  value = data.azurerm_subscription.current.subscription_id
}

output "location" {
  value = var.location
}

output "prefix" {
  value = var.prefix
}

output "state_resource_group" {
  value = azurerm_resource_group.state.name
}

output "state_storage_account" {
  value = azurerm_storage_account.state.name
}

output "state_container" {
  value = azurerm_storage_container.tfstate.name
}

output "client_id_plan" {
  value = azurerm_user_assigned_identity.github["plan"].client_id
}

output "client_id_apply" {
  value = azurerm_user_assigned_identity.github["apply"].client_id
}

output "client_id_platform" {
  value = azurerm_user_assigned_identity.github["platform"].client_id
}

output "principal_ids" {
  description = "Object IDs, used in Phase 1 for management group role assignments."
  value       = { for k, v in azurerm_user_assigned_identity.github : k => v.principal_id }
}

output "management_group_id" {
  description = "Intermediate root management group; platform/ builds the hierarchy below it."
  value       = azurerm_management_group.root.id
}
