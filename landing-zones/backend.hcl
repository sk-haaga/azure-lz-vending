# Shared by every landing zone; the state key is passed per landing zone:
#   terraform init -backend-config=backend.hcl -backend-config="key=landing-zones/<name>.tfstate"
subscription_id      = "fe1b0865-4a66-4624-8e1b-d55e2893826d"
resource_group_name  = "rg-lzv-tfstate-plc"
storage_account_name = "stlzvtfstateqzlgf"
container_name       = "tfstate"
use_azuread_auth     = true
