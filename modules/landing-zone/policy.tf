# ---------------------------------------------------------------------------
# Type-specific rules. With one subscription (resource group mode), a landing
# zone can't inherit Corp or AKS migration rules from its management group, so
# the same rules are assigned to its resource group here. In subscription mode
# they come from the hierarchy instead. Report-only until enforced (ADR-0012).
# ---------------------------------------------------------------------------

locals {
  type_policies = {
    deny-public-ip-on-nic = {
      types        = ["corp", "aks-migration"]
      display_name = "Network interfaces should not have public IPs"
      definition   = "/providers/Microsoft.Authorization/policyDefinitions/83a86a26-fd1f-447c-b59d-e51f44264114"
      parameters   = {}
      message      = "Corp landing zones have no public IPs on network interfaces."
    }
    deny-hybrid-networking = {
      types        = ["corp", "aks-migration"]
      display_name = "No VPN, ExpressRoute or Virtual WAN in the landing zone"
      definition   = "/providers/Microsoft.Authorization/policyDefinitions/6c112d4e-5bc7-47ae-a041-ea2d9dccd749"
      parameters = {
        listOfResourceTypesNotAllowed = {
          value = [
            "microsoft.network/expressroutecircuits",
            "microsoft.network/expressroutegateways",
            "microsoft.network/expressrouteports",
            "microsoft.network/virtualwans",
            "microsoft.network/virtualhubs",
            "microsoft.network/vpngateways",
            "microsoft.network/p2svpngateways",
            "microsoft.network/vpnsites",
            "microsoft.network/virtualnetworkgateways",
          ]
        }
      }
      message = "Hybrid connectivity goes through the platform hub only."
    }
    audit-pod-baseline = {
      types        = ["aks-migration"]
      display_name = "Kubernetes pod security baseline (audit)"
      definition   = "/providers/Microsoft.Authorization/policySetDefinitions/a8640138-9b0a-4a28-b8cb-1666c838647d"
      parameters = {
        effect = { value = "Audit" }
      }
      message = "Pods should meet the Kubernetes pod security baseline."
    }
  }
}

resource "azurerm_resource_group_policy_assignment" "type" {
  for_each = { for key, policy in local.type_policies : key => policy if contains(policy.types, var.type) }

  name                 = each.key
  display_name         = each.value.display_name
  resource_group_id    = module.vending.resource_group_resource_ids["workload"]
  policy_definition_id = each.value.definition
  parameters           = length(each.value.parameters) > 0 ? jsonencode(each.value.parameters) : null
  enforce              = var.type_policies_enforced

  non_compliance_message {
    content = each.value.message
  }
}
