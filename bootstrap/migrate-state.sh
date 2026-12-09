#!/usr/bin/env bash
# Moves the bootstrap's local state into the storage account it created.
# Run from Git Bash after the first successful `terraform apply`.
set -euo pipefail
cd "$(dirname "$0")"

out() { terraform output -raw "$1"; }

cat > backend.hcl <<HCL
subscription_id      = "$(out subscription_id)"
resource_group_name  = "$(out state_resource_group)"
storage_account_name = "$(out state_storage_account)"
container_name       = "$(out state_container)"
key                  = "bootstrap/bootstrap.tfstate"
use_azuread_auth     = true
HCL

cat > backend.tf <<'HCL'
terraform {
  backend "azurerm" {}
}
HCL

echo "Waiting 90 seconds for the new storage role assignment to take effect..."
sleep 90

terraform init -migrate-state -force-copy -backend-config=backend.hcl

echo
echo "State migrated. Check with: terraform plan   (expect: No changes)"
echo "Then delete the local copies: rm -f terraform.tfstate terraform.tfstate.backup"
