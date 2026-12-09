# ---------------------------------------------------------------------------
# Governance: management group hierarchy, policy definitions and assignments,
# and placement of the demo subscription, from the ALZ library plus lib/.
#
# The intermediate root management group was created by the bootstrap (a
# person), so this pipeline never needs rights at the tenant root.
# ---------------------------------------------------------------------------

data "azapi_client_config" "current" {}

locals {
  do_not_enforce = "DoNotEnforce"

  # Staged rollout. Two guardrails are enforced from day one: allowed regions
  # and required tags. Every other assignment starts in DoNotEnforce, which
  # reports compliance without blocking or deploying anything. To enforce one,
  # delete its line here after reviewing its compliance results.
  policy_assignments_to_modify = {
    (local.mg.root) = {
      policy_assignments = {
        Deny-Locations = {
          parameters = { listOfAllowedLocations = jsonencode({ value = var.allowed_locations }) }
        }
        Deny-RG-Locations = {
          parameters = { listOfAllowedLocations = jsonencode({ value = var.allowed_locations }) }
        }
        Require-RG-Tags = {
          parameters = {
            tagNames                 = jsonencode({ value = var.required_tags })
            resourceGroupNamePattern = jsonencode({ value = "rg-${var.prefix}-*" })
          }
        }
        Deploy-MCSB2-Monitoring = { enforcement_mode = local.do_not_enforce }
        Deploy-Diag-LogsCat     = { enforcement_mode = local.do_not_enforce }
      }
    }
    (local.mg.landing_zones) = {
      policy_assignments = {
        Deny-IP-forwarding      = { enforcement_mode = local.do_not_enforce }
        Deny-MgmtPorts-Internet = { enforcement_mode = local.do_not_enforce }
        Deny-Subnet-Without-Nsg = { enforcement_mode = local.do_not_enforce }
        Deny-Storage-http       = { enforcement_mode = local.do_not_enforce }
        Enforce-AKS-HTTPS       = { enforcement_mode = local.do_not_enforce }
        Deny-Privileged-AKS     = { enforcement_mode = local.do_not_enforce }
        Deny-Priv-Esc-AKS       = { enforcement_mode = local.do_not_enforce }
      }
    }
    (local.mg.corp) = {
      policy_assignments = {
        Deny-Public-IP-On-NIC = { enforcement_mode = local.do_not_enforce }
        Deny-HybridNetworking = { enforcement_mode = local.do_not_enforce }
      }
    }
  }
}

module "alz" {
  source  = "Azure/avm-ptn-alz/azurerm"
  version = "0.24.0"

  architecture_name  = "lzv"
  parent_resource_id = data.azapi_client_config.current.tenant_id
  location           = var.location
  enable_telemetry   = false

  policy_default_values = {
    log_analytics_workspace_id = jsonencode({ value = local.log_analytics_workspace_id })
  }
  policy_assignments_to_modify = local.policy_assignments_to_modify

  # Deploy-Diag-LogsCat points at the workspace, so create it first.
  policy_assignments_dependencies = [
    azurerm_log_analytics_workspace.management.id,
  ]

  # One subscription in resource group mode: it sits under Landing zones, and
  # the vending pipeline assigns type-specific policies at resource group
  # scope. On destroy it returns to the tenant's default management group.
  subscription_placement = {
    demo = {
      subscription_id       = var.subscription_id
      management_group_name = var.subscription_management_group
    }
  }
  subscription_placement_destroy_behavior = "default"
}
