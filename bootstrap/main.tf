data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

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
    managedBy          = "terraform-bootstrap"
  }, var.tags)
}

resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

# ---------------------------------------------------------------------------
# Terraform state storage
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "state" {
  name     = "rg-${var.prefix}-tfstate-${local.loc}"
  location = var.location
  tags     = local.tags
}

resource "azurerm_storage_account" "state" {
  name                     = substr("st${var.prefix}tfstate${random_string.suffix.result}", 0, 24)
  resource_group_name      = azurerm_resource_group.state.name
  location                 = azurerm_resource_group.state.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "LRS"

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false # Entra ID only; no account keys
  default_to_oauth_authentication = true

  # GitHub-hosted runners need to reach the account, so public network
  # access stays on. Production: private endpoint plus self-hosted runners.
  public_network_access_enabled = true

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 7
    }

    container_delete_retention_policy {
      days = 7
    }
  }

  tags = local.tags
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
}

# The person running the bootstrap needs data-plane access to migrate state.
resource "azurerm_role_assignment" "operator_state" {
  scope                = azurerm_storage_account.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}
