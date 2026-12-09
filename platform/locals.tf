locals {
  region_short = {
    polandcentral    = "plc"
    francecentral    = "frc"
    italynorth       = "itn"
    spaincentral     = "spc"
    switzerlandnorth = "chn"
    swedencentral    = "sdc"
  }
  loc = lookup(local.region_short, var.location, var.location)

  tags = merge({
    workload           = "lz-vending"
    environment        = "platform"
    owner              = "platform-team"
    costCenter         = "CC-0001"
    dataClassification = "internal"
    managedBy          = "terraform-platform"
  }, var.tags)

  # Management group IDs, as written in lib/architecture_definitions.
  mg = {
    root           = var.prefix
    platform       = "${var.prefix}-platform"
    management     = "${var.prefix}-management"
    connectivity   = "${var.prefix}-connectivity"
    identity       = "${var.prefix}-identity"
    security       = "${var.prefix}-security"
    landing_zones  = "${var.prefix}-landingzones"
    corp           = "${var.prefix}-corp"
    online         = "${var.prefix}-online"
    aks_migration  = "${var.prefix}-aks-migration"
    sandbox        = "${var.prefix}-sandbox"
    decommissioned = "${var.prefix}-decommissioned"
  }

  management_resource_group_name = "rg-${var.prefix}-management-${local.loc}"
  log_analytics_workspace_name   = "log-${var.prefix}-management-${local.loc}"

  # Built from known values: the alz provider must not receive values that
  # are unknown at plan time, or it plans to replace every policy assignment.
  log_analytics_workspace_id = "/subscriptions/${var.subscription_id}/resourceGroups/${local.management_resource_group_name}/providers/Microsoft.OperationalInsights/workspaces/${local.log_analytics_workspace_name}"
}
