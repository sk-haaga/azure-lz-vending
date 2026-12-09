# ---------------------------------------------------------------------------
# Flux: the cluster pulls its desired state from Git (ADR-0013). No pipeline
# holds cluster credentials, and drift inside the cluster is corrected.
#
# Values that only exist after apply (identity client IDs, vault names, the
# registry) are passed to the manifests through Flux post-build substitution,
# so no generated ID is ever committed to Git (ADR-0020).
# ---------------------------------------------------------------------------

resource "azurerm_kubernetes_cluster_extension" "flux" {
  name           = "flux"
  cluster_id     = azurerm_kubernetes_cluster.this.id
  extension_type = "microsoft.flux"

  configuration_settings = {
    # The default, written down: Flux objects may only reference sources in
    # their own namespace, and apply changes as the flux-applier account.
    "multiTenancy.enforce" = "true"
  }
}

locals {
  flux_substitutions = merge(
    {
      tenant_id    = data.azurerm_client_config.current.tenant_id
      registry     = var.container_registry.login_server
      cluster_name = local.cluster_name
    },
    merge([
      for inst, cfg in local.installations : {
        "${cfg.var_prefix}_client_id"      = azurerm_user_assigned_identity.installation[inst].client_id
        "${cfg.var_prefix}_key_vault_name" = azurerm_key_vault.installation[inst].name
      }
    ]...),
    # The database the app signs in to, and as whom (its identity's name).
    merge([
      for inst, cfg in local.databases : {
        "${cfg.var_prefix}_database_host" = azurerm_postgresql_flexible_server.installation[inst].fqdn
        "${cfg.var_prefix}_database_user" = azurerm_user_assigned_identity.installation[inst].name
      }
    ]...)
  )
}

resource "azurerm_kubernetes_flux_configuration" "gitops" {
  name       = "gitops"
  cluster_id = azurerm_kubernetes_cluster.this.id
  namespace  = "cluster-config"
  scope      = "cluster"

  # Public repository: no credentials. A private one would use a GitHub App
  # or a deploy key stored as a protected setting.
  git_repository {
    url                      = var.gitops.url
    reference_type           = "branch"
    reference_value          = var.gitops.branch
    sync_interval_in_seconds = 120
  }

  kustomizations {
    name                       = "cluster"
    path                       = var.gitops.path
    sync_interval_in_seconds   = 120
    retry_interval_in_seconds  = 60
    garbage_collection_enabled = true

    post_build {
      substitute = local.flux_substitutions
    }
  }

  depends_on = [azurerm_kubernetes_cluster_extension.flux]
}
