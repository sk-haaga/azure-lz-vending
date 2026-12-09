output "management_group_ids" {
  description = "Management groups by name."
  value       = module.alz.management_group_resource_ids
}

output "policy_assignment_ids" {
  description = "Policy assignments by management group and name."
  value       = module.alz.policy_assignment_resource_ids
}

output "log_analytics_workspace_id" {
  value = azurerm_log_analytics_workspace.management.id
}
