# ---------------------------------------------------------------------------
# Who and what can reach the cluster and the shared registry. Every role here
# is on the apply identity's allowed list (bootstrap/roles.tf); anything else
# would be refused by Azure, not just by review.
# ---------------------------------------------------------------------------

# Nodes pull images from the shared registry with the kubelet identity, which
# AKS creates in the node resource group. No pull secrets in the cluster.
resource "azurerm_role_assignment" "kubelet_acr_pull" {
  scope                = var.container_registry.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.this.kubelet_identity[0].object_id
  principal_type       = "ServicePrincipal"
}

# The team's image pipeline pushes with its deployment identity. Production:
# repository-scoped permissions, so a team can push only to its own prefix.
resource "azurerm_role_assignment" "deploy_acr_push" {
  count = var.deployment_identity.enabled ? 1 : 0

  scope                = var.container_registry.id
  role_definition_name = "AcrPush"
  principal_id         = var.deployment_identity.principal_id
  principal_type       = "ServicePrincipal"
}

# The team's group: kubeconfig download and admin inside its own cluster.
# Production: AKS RBAC Writer per installation namespace for the team, and
# cluster admin for the platform team through PIM.
resource "azurerm_role_assignment" "owners_cluster" {
  for_each = toset([
    "Azure Kubernetes Service Cluster User Role",
    "Azure Kubernetes Service RBAC Cluster Admin",
  ])

  scope                = azurerm_kubernetes_cluster.this.id
  role_definition_name = each.value
  principal_id         = var.owner_group_object_id
  principal_type       = "Group"
}
