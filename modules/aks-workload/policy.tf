# ---------------------------------------------------------------------------
# Kubernetes rules that need this landing zone's own values (the registry),
# assigned on the cluster itself. The pod security baseline is assigned on
# the resource group by the landing-zone module. The Azure Policy add-on
# evaluates them inside the cluster; report-only until enforced (ADR-0012).
# ---------------------------------------------------------------------------

locals {
  # Namespaces run by Azure or the platform, not by the installations.
  policy_excluded_namespaces = [
    "kube-system",
    "gatekeeper-system",
    "azure-arc",
    "azure-extensions-usage-system",
    "flux-system",
    "cluster-config",
  ]

  kubernetes_policies = {
    aks-allowed-images = {
      display_name = "Containers use images from the platform registry or mcr.microsoft.com only"
      definition   = "/providers/Microsoft.Authorization/policyDefinitions/febd0533-8e55-448f-b837-bd0e06f16469"
      parameters = {
        allowedContainerImagesRegex = {
          value = "^(${replace(var.container_registry.login_server, ".", "\\.")}|mcr\\.microsoft\\.com)/.+$"
        }
      }
      message = "Images come from the platform registry, where they were scanned, or from mcr.microsoft.com."
    }
    aks-resource-limits = {
      display_name = "Containers set CPU and memory limits within 1 vCPU and 1 GiB"
      definition   = "/providers/Microsoft.Authorization/policyDefinitions/e345eecc-fa47-480f-9e88-67dcc122b164"
      parameters = {
        cpuLimit    = { value = "1000m" }
        memoryLimit = { value = "1Gi" }
      }
      message = "Containers set CPU and memory limits, so one installation can't starve another."
    }
  }
}

resource "azurerm_resource_policy_assignment" "kubernetes" {
  for_each = local.kubernetes_policies

  name                 = each.key
  display_name         = each.value.display_name
  resource_id          = azurerm_kubernetes_cluster.this.id
  policy_definition_id = each.value.definition
  enforce              = var.policies_enforced

  parameters = jsonencode(merge(each.value.parameters, {
    effect             = { value = "Audit" }
    excludedNamespaces = { value = local.policy_excluded_namespaces }
  }))

  non_compliance_message {
    content = each.value.message
  }
}
