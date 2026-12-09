# ---------------------------------------------------------------------------
# The cluster: small enough for a student subscription, but with the same
# security model as production (ADR-0009, ADR-0007):
#   - Entra ID sign-in with Azure RBAC, local accounts off
#   - API server limited to the admin IP ranges
#   - Azure CNI Overlay with Cilium (network policies)
#   - OIDC issuer and Workload ID: pods get Azure tokens, not secrets
#   - Secrets Store CSI driver for Key Vault
# ---------------------------------------------------------------------------

data "azurerm_client_config" "current" {}

# A user-assigned control plane identity can be given its subnet rights before
# the cluster exists; a system-assigned one only after.
resource "azurerm_user_assigned_identity" "cluster" {
  name                = "id-${var.base_name}-aks"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# The cluster joins nodes to the node subnet and places internal load
# balancers in the ingress subnet. Nothing wider than those two subnets.
resource "azurerm_role_assignment" "cluster_subnets" {
  for_each = {
    nodes   = var.subnet_ids.nodes
    ingress = var.subnet_ids.ingress
  }

  scope                = each.value
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.cluster.principal_id
  principal_type       = "ServicePrincipal"
}

# Role assignments take a short while to reach the AKS resource provider.
resource "time_sleep" "cluster_rbac" {
  create_duration = "60s"

  triggers = {
    nodes   = azurerm_role_assignment.cluster_subnets["nodes"].id
    ingress = azurerm_role_assignment.cluster_subnets["ingress"].id
  }
}

resource "azurerm_kubernetes_cluster" "this" {
  name                = local.cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = local.cluster_name
  sku_tier            = "Free" # production: Standard, for the uptime SLA
  tags                = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.cluster.id]
  }

  default_node_pool {
    name                        = "system"
    vm_size                     = var.node_size
    node_count                  = var.node_count
    vnet_subnet_id              = var.subnet_ids.nodes
    max_pods                    = var.max_pods
    os_sku                      = "AzureLinux"
    os_disk_type                = "Managed"
    os_disk_size_gb             = 64
    temporary_name_for_rotation = "systemtmp"
    tags                        = var.tags

    # One extra node during upgrades. The request validator keeps
    # (nodes + 1) x vCPUs inside the subscription quota.
    upgrade_settings {
      max_surge = "1"
    }
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    pod_cidr            = var.pod_cidr
    service_cidr        = var.service_cidr
    dns_service_ip      = cidrhost(var.service_cidr, 10)
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer" # production: userDefinedRouting through the hub firewall (ADR-0007)
  }

  # Entra ID only. Who may do what inside the cluster is Azure RBAC, assigned
  # in access.tf; there is no static admin credential to leak.
  role_based_access_control_enabled = true
  local_account_disabled            = true
  azure_active_directory_role_based_access_control {
    azure_rbac_enabled = true
    tenant_id          = data.azurerm_client_config.current.tenant_id
  }

  # Public API server, limited to the admin IP ranges. Production: private
  # cluster or API server VNet integration. "az aks command invoke" still
  # works from anywhere, through Azure Resource Manager.
  dynamic "api_server_access_profile" {
    for_each = nonsensitive(length(var.admin_ip_ranges) > 0) ? ["limited"] : []
    content {
      authorized_ip_ranges = var.admin_ip_ranges
    }
  }

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  key_vault_secrets_provider {
    secret_rotation_enabled  = true
    secret_rotation_interval = "2m"
  }

  azure_policy_enabled = var.azure_policy_enabled

  # Patch versions and node images update on Sunday nights only.
  automatic_upgrade_channel = "patch"
  node_os_upgrade_channel   = "NodeImage"

  maintenance_window_auto_upgrade {
    frequency   = "Weekly"
    interval    = 1
    duration    = 4
    day_of_week = "Sunday"
    start_time  = "01:00"
    utc_offset  = "+02:00"
  }

  maintenance_window_node_os {
    frequency   = "Weekly"
    interval    = 1
    duration    = 4
    day_of_week = "Sunday"
    start_time  = "01:00"
    utc_offset  = "+02:00"
  }

  depends_on = [time_sleep.cluster_rbac]
}
