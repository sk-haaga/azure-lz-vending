locals {
  short = trimprefix(var.name, "lz-")
  base  = "${var.prefix}-${local.short}-${var.location_short}"

  peered          = var.type != "sandbox"
  route_to_hub_fw = local.peered && var.hub.firewall_private_ip != null
  link_dns_zones  = local.peered && length(var.hub.dns_servers) == 0

  # Subnet layout per type. Ranges are carved from the allocated spoke range.
  subnet_layout = {
    corp = {
      workload          = { prefix = cidrsubnet(var.cidr, 1, 0), via_firewall = true }  # first half
      private-endpoints = { prefix = cidrsubnet(var.cidr, 2, 2), via_firewall = false } # third quarter
    }
    online = {
      workload          = { prefix = cidrsubnet(var.cidr, 1, 0), via_firewall = true }
      private-endpoints = { prefix = cidrsubnet(var.cidr, 2, 2), via_firewall = false }
    }
    sandbox = {
      workload = { prefix = cidrsubnet(var.cidr, 1, 0), via_firewall = false }
    }
    aks-migration = {
      # AKS egress uses its load balancer in the demo (ADR-0007), so no firewall route.
      aks-nodes         = { prefix = cidrsubnet(var.cidr, 1, 0), via_firewall = false } # /24 of the /23
      ingress           = { prefix = cidrsubnet(var.cidr, 3, 4), via_firewall = false } # /26
      private-endpoints = { prefix = cidrsubnet(var.cidr, 3, 5), via_firewall = false } # /26
    }
  }
  subnets = local.subnet_layout[var.type]

  role_ids = {
    contributor = "/providers/Microsoft.Authorization/roleDefinitions/b24988ac-6180-42a0-ab88-20f7382dd24c"
  }

  # Budget period: from the first day of the allocation month, for ten years.
  budget_start = "${substr(var.budget.start, 0, 7)}-01T00:00:00Z"
  budget_end   = "${tonumber(substr(var.budget.start, 0, 4)) + 10}-${substr(var.budget.start, 5, 2)}-01T00:00:00Z"
}
