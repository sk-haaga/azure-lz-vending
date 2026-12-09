output "resource_group_id" {
  value = module.vending.resource_group_resource_ids["workload"]
}

output "virtual_network_id" {
  value = module.vending.virtual_network_resource_ids["spoke"]
}

output "subnet_ids" {
  value = module.vending.virtual_network_subnet_resource_ids["spoke"]
}

output "deployment_identity_client_id" {
  description = "Client ID for the team's pipeline (azure/login client-id), or null."
  value       = var.github_subject != null ? try(module.vending.umi_client_ids["deploy"], null) : null
}

output "resource_group_name" {
  value = element(split("/", module.vending.resource_group_resource_ids["workload"]), 4)
}

output "base_name" {
  description = "Name stem for resources in this landing zone, for example lzv-orders-dev-plc."
  value       = local.base
}

output "deployment_identity_principal_id" {
  description = "Object ID of the team's deployment identity, or null."
  value       = var.github_subject != null ? try(module.vending.umi_principal_ids["deploy"], null) : null
}
