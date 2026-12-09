locals {
  cluster_name = "aks-${var.base_name}"

  # Per installation: a Key Vault name that is short (max 24), global and
  # stable, and the names Flux substitutes into the GitOps manifests.
  installations = {
    for inst in var.installations : inst => {
      namespace      = inst
      identity_name  = "id-${var.base_name}-${inst}"
      key_vault_name = "kv-${inst}-${substr(sha1("${var.name}/${inst}"), 0, 5)}"
      var_prefix     = replace(inst, "-", "_")

      database_server_name = "psql-${var.base_name}-${inst}"
    }
  }

  # Key Vault firewall rules take plain addresses; "/32" would show as drift.
  key_vault_ip_rules = [for range in var.admin_ip_ranges : trimsuffix(range, "/32")]
}
