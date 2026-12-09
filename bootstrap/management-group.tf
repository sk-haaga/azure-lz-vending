# ---------------------------------------------------------------------------
# Intermediate root management group (Phase 1).
#
# A person creates this group, not a pipeline, so no pipeline ever needs
# rights at the tenant root. Whoever creates a management group becomes its
# Owner, and grants the pipeline identities the access they need below it.
# Everything under this group is managed by platform/ through the pipeline.
# ---------------------------------------------------------------------------

resource "azurerm_management_group" "root" {
  name         = var.prefix
  display_name = "LZ Vending (${var.prefix})"
}

# The creator's Owner role on a brand-new group takes a moment to apply.
resource "time_sleep" "management_group_rbac" {
  create_duration = "60s"

  triggers = {
    management_group_id = azurerm_management_group.root.id
  }
}

locals {
  management_group_role_assignments = {
    # platform: builds the hierarchy, policies and policy identities below the root
    platform-mg-owner = { identity = "platform", role = "Owner" }
    # plan and apply: read the hierarchy and its policy definitions
    plan-mg-reader  = { identity = "plan", role = "Reader" }
    apply-mg-reader = { identity = "apply", role = "Reader" }
  }
}

resource "azurerm_role_assignment" "pipelines_management_group" {
  for_each = local.management_group_role_assignments

  scope                = time_sleep.management_group_rbac.triggers["management_group_id"]
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.github[each.value.identity].principal_id
  principal_type       = "ServicePrincipal"
}
