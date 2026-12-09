# ---------------------------------------------------------------------------
# One landing zone, built with the Azure Verified Module for subscription
# vending. In resource group mode (ADR-0006) the module uses the existing demo
# subscription: it creates the landing zone's resource group, spoke network,
# hub peering, access, deployment identity and budget, but no subscription.
# ---------------------------------------------------------------------------

module "vending" {
  source  = "Azure/avm-ptn-alz-sub-vending/azure"
  version = "0.4.0"

  location         = var.location
  enable_telemetry = false

  # Resource group mode: no new subscription and no management group move.
  subscription_alias_enabled                        = false
  subscription_id                                   = var.subscription_id
  subscription_management_group_association_enabled = false

  resource_group_creation_enabled = true
  resource_groups = {
    workload = {
      name     = "rg-${local.base}"
      location = var.location
      tags     = var.tags
    }
  }

  network_security_group_enabled = true
  network_security_groups = {
    spoke = {
      name               = "nsg-${local.base}"
      location           = var.location
      resource_group_key = "workload"
      tags               = var.tags
      security_rules     = {}
    }
  }

  route_table_enabled = local.route_to_hub_fw
  route_tables        = local.route_tables

  virtual_network_enabled = true
  virtual_networks = {
    spoke = {
      name               = "vnet-${local.base}"
      address_space      = [var.cidr]
      location           = var.location
      resource_group_key = "workload"
      dns_servers        = var.hub.dns_servers
      tags               = var.tags

      subnets = {
        for name, subnet in local.subnets : name => {
          name                   = "snet-${name}"
          address_prefixes       = [subnet.prefix]
          network_security_group = { key_reference = "spoke" }
          route_table            = local.route_to_hub_fw && subnet.via_firewall ? { key_reference = "spoke" } : null
        }
      }

      # Peer to the hub only; there is no gateway in the demo hub, so no transit.
      hub_peering_enabled      = local.peered
      hub_network_resource_id  = local.peered ? var.hub.virtual_network_id : null
      hub_peering_name_tohub   = "peer-${local.short}-to-hub"
      hub_peering_name_fromhub = "peer-hub-to-${local.short}"
      hub_peering_options_tohub = {
        use_remote_gateways = false
      }
      hub_peering_options_fromhub = {
        allow_gateway_transit = false
      }
    }
  }

  # The team's Entra group, never individual users (ADR-0005).
  role_assignment_enabled = true
  role_assignments = {
    owners = {
      principal_id             = var.owner_group_object_id
      definition               = local.role_ids.contributor
      resource_group_scope_key = "workload"
      principal_type           = "Group"
    }
  }

  # Deployment identity for the team's own pipeline: no secrets, one subject.
  umi_enabled             = var.github_subject != null
  user_managed_identities = local.deployment_identities

  budget_enabled = var.budget.enabled
  budgets = {
    monthly = {
      name               = "budget-${local.base}"
      amount             = var.budget.amount
      time_grain         = "Monthly"
      time_period_start  = local.budget_start
      time_period_end    = local.budget_end
      resource_group_key = "workload"
      notifications = {
        actual80 = {
          enabled        = true
          operator       = "GreaterThan"
          threshold      = 80
          threshold_type = "Actual"
          contact_emails = [var.owner_email]
        }
        forecast100 = {
          enabled        = true
          operator       = "GreaterThan"
          threshold      = 100
          threshold_type = "Forecasted"
          contact_emails = [var.owner_email]
        }
      }
    }
  }
}

# Without the DNS resolver, each peered spoke links the central private DNS
# zones directly, so private endpoints resolve the same way everywhere (ADR-0017).
resource "azurerm_private_dns_zone_virtual_network_link" "spoke" {
  for_each = local.link_dns_zones ? var.hub.private_dns_zone_ids : {}

  name                  = "link-${local.base}"
  resource_group_name   = var.hub.resource_group_name
  private_dns_zone_name = each.key
  virtual_network_id    = module.vending.virtual_network_resource_ids["spoke"]
  registration_enabled  = false
  tags                  = var.tags
}
