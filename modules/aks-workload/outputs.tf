output "cluster_id" {
  value = azurerm_kubernetes_cluster.this.id
}

output "summary" {
  description = "What the team receives for the cluster and each installation."
  value = {
    cluster_name        = azurerm_kubernetes_cluster.this.name
    node_resource_group = azurerm_kubernetes_cluster.this.node_resource_group
    oidc_issuer_url     = azurerm_kubernetes_cluster.this.oidc_issuer_url
    registry            = var.container_registry.login_server
    gitops_path         = var.gitops.path
    installations = {
      for inst, cfg in local.installations : inst => {
        namespace          = cfg.namespace
        service_account    = var.workload_service_account
        identity_client_id = azurerm_user_assigned_identity.installation[inst].client_id
        key_vault_name     = azurerm_key_vault.installation[inst].name
        database_host      = try(azurerm_postgresql_flexible_server.installation[inst].fqdn, null)
      }
    }
  }
}
