output "landing_zone" {
  description = "What the team receives."
  value = {
    name                          = local.name
    type                          = local.spec.type
    address_space                 = try(local.allocation.cidr, null)
    resource_group_id             = module.landing_zone.resource_group_id
    virtual_network_id            = module.landing_zone.virtual_network_id
    subnet_ids                    = module.landing_zone.subnet_ids
    deployment_identity_client_id = module.landing_zone.deployment_identity_client_id
    aks                           = one(module.aks[*].summary)
  }
}
