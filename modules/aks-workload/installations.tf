# ---------------------------------------------------------------------------
# One block per customer installation (request: aks.installations). Each one
# gets its own namespace (created by Flux), workload identity and Key Vault,
# so customers never share a secret or an identity.
# ---------------------------------------------------------------------------

# The identity the installation's pods use. It trusts exactly one Kubernetes
# service account in one namespace on this cluster.
resource "azurerm_user_assigned_identity" "installation" {
  for_each = local.installations

  name                = each.value.identity_name
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = merge(var.tags, { installation = each.key })
}

resource "azurerm_federated_identity_credential" "installation" {
  for_each = local.installations

  name                      = "aks-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.installation[each.key].id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = azurerm_kubernetes_cluster.this.oidc_issuer_url
  subject                   = "system:serviceaccount:${each.value.namespace}:${var.workload_service_account}"
}

# Demo: soft delete for 7 days and no purge protection, so the environment can
# be destroyed and rebuilt. Production: purge protection on, 90 days.
resource "azurerm_key_vault" "installation" {
  for_each = local.installations

  name                       = each.value.key_vault_name
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = merge(var.tags, { installation = each.key })

  # The cluster reaches the vault through its private endpoint. The public
  # endpoint answers only the admin IP ranges, so the team can set secrets
  # from its own machines.
  public_network_access_enabled = true
  network_acls {
    default_action = "Deny"
    bypass         = "None"
    ip_rules       = local.key_vault_ip_rules
  }
}

resource "azurerm_private_endpoint" "key_vault" {
  for_each = local.installations

  name                          = "pep-${each.value.key_vault_name}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  subnet_id                     = var.subnet_ids.private_endpoints
  custom_network_interface_name = "nic-pep-${each.value.key_vault_name}"
  tags                          = merge(var.tags, { installation = each.key })

  private_service_connection {
    name                           = "vault"
    private_connection_resource_id = azurerm_key_vault.installation[each.key].id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  # The record goes into the central zone in the hub; teams never create zones.
  private_dns_zone_group {
    name                 = "central"
    private_dns_zone_ids = [var.private_dns_zone_ids["privatelink.vaultcore.azure.net"]]
  }
}

# Pods of the installation read secrets; the team writes them.
resource "azurerm_role_assignment" "installation_secrets_user" {
  for_each = local.installations

  scope                = azurerm_key_vault.installation[each.key].id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.installation[each.key].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "owners_secrets_officer" {
  for_each = local.installations

  scope                = azurerm_key_vault.installation[each.key].id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.owner_group_object_id
  principal_type       = "Group"
}
