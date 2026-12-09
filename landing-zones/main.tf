# ---------------------------------------------------------------------------
# One root module for every landing zone. The pipeline runs it once per
# request file, each time with its own state key (ADR-0004).
# ---------------------------------------------------------------------------

locals {
  request = yamldecode(file(var.request_file))
  name    = local.request.metadata.name
  spec    = local.request.spec

  # The range allocated by tools/ipam.py (null if none: the module then fails
  # with a clear message).
  ipam       = yamldecode(file("${path.module}/../ipam/allocations.yaml"))
  allocation = one([for entry in local.ipam.allocations : entry if entry.name == local.name])
  reserved   = { for range in local.ipam.reserved : range.name => range.cidr }

  is_aks = local.spec.type == "aks-migration"

  region_short = {
    polandcentral    = "plc"
    francecentral    = "frc"
    italynorth       = "itn"
    spaincentral     = "spc"
    switzerlandnorth = "chn"
    swedencentral    = "sdc"
  }

  tags = {
    landingZone        = local.name
    type               = local.spec.type
    workload           = local.spec.workload
    environment        = local.spec.environment
    owner              = local.spec.owner.team
    costCenter         = local.spec.costCenter
    dataClassification = local.spec.dataClassification
    managedBy          = "lz-vending"
  }
}

# Hub network and central DNS zones, read from the connectivity state.
data "terraform_remote_state" "connectivity" {
  backend = "azurerm"
  config = {
    subscription_id      = var.state.subscription_id
    resource_group_name  = var.state.resource_group_name
    storage_account_name = var.state.storage_account_name
    container_name       = var.state.container_name
    key                  = "platform/connectivity.tfstate"
    use_azuread_auth     = true
  }
}

module "landing_zone" {
  source = "../modules/landing-zone"

  name            = local.name
  type            = local.spec.type
  location        = local.spec.region
  location_short  = lookup(local.region_short, local.spec.region, local.spec.region)
  prefix          = var.prefix
  subscription_id = var.subscription_id
  cidr            = try(local.allocation.cidr, "")
  tags            = local.tags

  owner_group_object_id = local.spec.owner.entraGroupObjectId
  owner_email           = local.spec.owner.email
  github_subject        = try(local.spec.deployment.githubSubject, null)

  budget = {
    enabled = var.budgets_enabled
    amount  = local.spec.budget.monthlyEur
    start   = try(local.allocation.allocatedOn, "2026-12-01")
  }

  # Terraform doesn't store outputs whose value is null, so the firewall IP is
  # missing from the state while the firewall is off.
  hub = {
    resource_group_name  = data.terraform_remote_state.connectivity.outputs.hub_resource_group_name
    virtual_network_id   = data.terraform_remote_state.connectivity.outputs.hub_virtual_network_id
    private_dns_zone_ids = data.terraform_remote_state.connectivity.outputs.private_dns_zone_ids
    dns_servers          = data.terraform_remote_state.connectivity.outputs.dns_servers
    firewall_private_ip  = try(data.terraform_remote_state.connectivity.outputs.firewall_private_ip, null)
  }

  type_policies_enforced = var.type_policies_enforced
}

# ---------------------------------------------------------------------------
# AKS migration type: the cluster, per-installation identities and vaults,
# and Flux. Only for requests of type aks-migration.
# ---------------------------------------------------------------------------

# Shared registry, read from the shared-services state.
data "terraform_remote_state" "shared_services" {
  count = local.is_aks ? 1 : 0

  backend = "azurerm"
  config = {
    subscription_id      = var.state.subscription_id
    resource_group_name  = var.state.resource_group_name
    storage_account_name = var.state.storage_account_name
    container_name       = var.state.container_name
    key                  = "platform/shared-services.tfstate"
    use_azuread_auth     = true
  }
}

module "aks" {
  source = "../modules/aks-workload"
  count  = local.is_aks ? 1 : 0

  name                = local.name
  base_name           = module.landing_zone.base_name
  location            = local.spec.region
  resource_group_name = module.landing_zone.resource_group_name
  tags                = local.tags

  subnet_ids = {
    nodes             = module.landing_zone.subnet_ids["aks-nodes"]
    ingress           = module.landing_zone.subnet_ids["ingress"]
    private_endpoints = module.landing_zone.subnet_ids["private-endpoints"]
  }
  private_dns_zone_ids = data.terraform_remote_state.connectivity.outputs.private_dns_zone_ids
  pod_cidr             = local.reserved["aks-pods"]
  service_cidr         = local.reserved["aks-services"]

  node_count       = local.spec.aks.nodeCount
  node_size        = local.spec.aks.nodeSize
  installations    = local.spec.aks.installations
  database_enabled = try(local.spec.aks.database, "none") == "postgresql"

  owner_group_object_id = local.spec.owner.entraGroupObjectId
  deployment_identity = {
    enabled      = try(local.spec.deployment.githubSubject, null) != null
    principal_id = module.landing_zone.deployment_identity_principal_id
  }

  container_registry = {
    id           = data.terraform_remote_state.shared_services[0].outputs.container_registry_id
    login_server = data.terraform_remote_state.shared_services[0].outputs.container_registry_login_server
  }

  admin_ip_ranges      = var.admin_ip_ranges
  azure_policy_enabled = var.aks_azure_policy_enabled
  policies_enforced    = var.type_policies_enforced

  gitops = {
    url    = var.gitops_repository_url
    branch = var.gitops_branch
    path   = "./gitops/clusters/${local.name}"
  }
}
