# ---------------------------------------------------------------------------
# Role assignments for the pipeline identities.
#
# Subscription and state-storage scopes. Management group scopes are in
# management-group.tf.
# ---------------------------------------------------------------------------

locals {
  # Roles the apply identity may hand out when it builds a landing zone.
  # Anything else (Owner, User Access Administrator, ...) is refused by the
  # condition on its Role Based Access Control Administrator assignment.
  # AcrPush and Key Vault Secrets Officer (Phase 4): an AKS migration team
  # pushes its own images and manages its own secrets.
  apply_assignable_roles = [
    "Reader",
    "Contributor",
    "AcrPull",
    "AcrPush",
    "Key Vault Secrets User",
    "Key Vault Secrets Officer",
    "Network Contributor",
    "Private DNS Zone Contributor",
    "Log Analytics Contributor",
    "Monitoring Contributor",
    "Azure Kubernetes Service Cluster User Role",
    "Azure Kubernetes Service RBAC Writer",
    "Azure Kubernetes Service RBAC Cluster Admin",
  ]
}

data "azurerm_role_definition" "assignable" {
  for_each = toset(local.apply_assignable_roles)

  name  = each.value
  scope = data.azurerm_subscription.current.id
}

locals {
  assignable_role_ids = join(", ", sort([
    for r in data.azurerm_role_definition.assignable : basename(r.id)
  ]))

  # Role assignment condition (ABAC, version 2.0): allow creating or deleting
  # role assignments only for the roles listed above.
  rbac_admin_condition = <<-EOT
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})
     )
     OR
     (
      @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.assignable_role_ids}}
     )
    )
    AND
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})
     )
     OR
     (
      @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.assignable_role_ids}}
     )
    )
  EOT

  subscription_scope = data.azurerm_subscription.current.id
  state_scope        = azurerm_storage_account.state.id

  role_assignments = {
    # plan: read everything, read state (plans run with -lock=false)
    plan-reader = { identity = "plan", role = "Reader", scope = local.subscription_scope }
    plan-state  = { identity = "plan", role = "Storage Blob Data Reader", scope = local.state_scope }

    # Terraform reads every AKS cluster's user kubeconfig when it refreshes the
    # cluster. Vended clusters use Entra ID sign-in with local accounts off, so
    # that file holds no credential: inside the cluster, AKS RBAC still decides.
    plan-aks-kubeconfig = { identity = "plan", role = "Azure Kubernetes Service Cluster User Role", scope = local.subscription_scope }

    # apply: build landing zones, assign policies to them, write state
    apply-contributor = { identity = "apply", role = "Contributor", scope = local.subscription_scope }
    apply-policy      = { identity = "apply", role = "Resource Policy Contributor", scope = local.subscription_scope }
    apply-state       = { identity = "apply", role = "Storage Blob Data Contributor", scope = local.state_scope }

    # platform: hub, logging, policy assignments with managed identities
    platform-owner = { identity = "platform", role = "Owner", scope = local.subscription_scope }
    platform-state = { identity = "platform", role = "Storage Blob Data Contributor", scope = local.state_scope }
  }
}

resource "azurerm_role_assignment" "pipelines" {
  for_each = local.role_assignments

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.github[each.value.identity].principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "apply_rbac_admin" {
  scope                = local.subscription_scope
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.github["apply"].principal_id
  principal_type       = "ServicePrincipal"
  condition            = local.rbac_admin_condition
  condition_version    = "2.0"
}
