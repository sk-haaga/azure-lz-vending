# ---------------------------------------------------------------------------
# Management: one Log Analytics workspace for platform and landing zone logs.
# Production would use Azure/avm-ptn-alz-management (data collection rules and
# an identity for the Azure Monitor agent); the demo keeps one workspace with
# a daily cap so the student credit is safe.
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "management" {
  name     = local.management_resource_group_name
  location = var.location
  tags     = local.tags
}

resource "azurerm_log_analytics_workspace" "management" {
  name                = local.log_analytics_workspace_name
  location            = azurerm_resource_group.management.location
  resource_group_name = azurerm_resource_group.management.name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  daily_quota_gb      = var.log_daily_quota_gb
  tags                = local.tags
}

# Subscription activity log (who changed what, policy decisions, service
# health) into the workspace. Small volume, so it stays on even in the demo.
resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "${var.prefix}-activity-log"
  target_resource_id         = "/subscriptions/${var.subscription_id}"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.management.id

  dynamic "enabled_log" {
    for_each = toset([
      "Administrative",
      "Security",
      "ServiceHealth",
      "Alert",
      "Recommendation",
      "Policy",
      "Autoscale",
      "ResourceHealth",
    ])
    content {
      category = enabled_log.value
    }
  }
}
