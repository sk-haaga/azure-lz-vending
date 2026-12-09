# Recovery after the interrupted apply on 9 December 2026: these resources were
# created in Azure, but the run was cancelled before Terraform recorded them in
# state. Import blocks adopt them through the normal pull request flow. Once
# imported they do nothing and can be deleted.

import {
  to = module.alz.azapi_resource.policy_definitions["lzv/Deny-MgmtPorts-From-Internet"]
  id = "/providers/Microsoft.Management/managementGroups/lzv/providers/Microsoft.Authorization/policyDefinitions/Deny-MgmtPorts-From-Internet?api-version=2023-04-01"
}

import {
  to = module.alz.azapi_resource.policy_definitions["lzv/Deny-Subnet-Without-Nsg"]
  id = "/providers/Microsoft.Management/managementGroups/lzv/providers/Microsoft.Authorization/policyDefinitions/Deny-Subnet-Without-Nsg?api-version=2023-04-01"
}

import {
  to = module.alz.azapi_resource.subscription_placement["demo"]
  id = "/providers/Microsoft.Management/managementGroups/lzv-landingzones/subscriptions/fe1b0865-4a66-4624-8e1b-d55e2893826d?api-version=2023-04-01"
}
