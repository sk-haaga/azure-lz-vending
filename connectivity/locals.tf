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
    managedBy          = "terraform-connectivity"
  }, var.tags)

  # The IP plan is the single source of truth for every range (ADR-0010).
  ipam        = yamldecode(file("${path.module}/../ipam/allocations.yaml"))
  hub_subnets = tomap(local.ipam.hub.subnets)

  # Spoke pools that are peered to the hub (sandbox is isolated).
  peered_pools = [for name, pool in local.ipam.pools : pool.cidr if try(pool.peered, true)]

  # Built from known names, like in platform/, so nothing waits on that stack.
  log_analytics_workspace_id = "/subscriptions/${var.subscription_id}/resourceGroups/rg-${var.prefix}-management-${local.loc}/providers/Microsoft.OperationalInsights/workspaces/log-${var.prefix}-management-${local.loc}"
}
