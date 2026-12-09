# Optional parts of the vending module input. They are built with a filter
# ("for ... if condition") rather than "condition ? { ... } : {}", which
# Terraform rejects when the two sides have different object types.

locals {
  route_tables = {
    for key, table in {
      spoke = {
        name                          = "rt-${local.base}"
        location                      = var.location
        resource_group_key            = "workload"
        bgp_route_propagation_enabled = false
        tags                          = var.tags
        routes = {
          default = {
            name                   = "default-via-hub-firewall"
            address_prefix         = "0.0.0.0/0"
            next_hop_type          = "VirtualAppliance"
            next_hop_in_ip_address = var.hub.firewall_private_ip
          }
        }
      }
    } : key => table if local.route_to_hub_fw
  }

  deployment_identities = {
    for key, identity in {
      deploy = {
        name               = "id-${local.base}-deploy"
        location           = var.location
        resource_group_key = "workload"
        tags               = var.tags
        role_assignments = {
          contributor = {
            definition               = local.role_ids.contributor
            resource_group_scope_key = "workload"
            principal_type           = "ServicePrincipal"
          }
        }
        federated_credentials_advanced = {
          github = {
            name               = "github"
            subject_identifier = coalesce(var.github_subject, "unused")
            issuer_url         = "https://token.actions.githubusercontent.com"
          }
        }
      }
    } : key => identity if var.github_subject != null
  }
}
