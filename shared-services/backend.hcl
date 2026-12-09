# State for shared platform services. Landing zones read its outputs (read-only).
subscription_id      = "fe1b0865-4a66-4624-8e1b-d55e2893826d"
resource_group_name  = "rg-lzv-tfstate-plc"
storage_account_name = "stlzvtfstateqzlgf"
container_name       = "tfstate"
key                  = "platform/shared-services.tfstate"
use_azuread_auth     = true
