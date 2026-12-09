#!/usr/bin/env bash
# Prints the resource ID of each PostgreSQL server in the current Terraform
# state that is stopped (or stopping or starting). Azure refuses to read a
# stopped server's databases and Entra administrators, so a plan of that
# landing zone fails until the server runs again. A stopped AKS cluster
# doesn't matter: Terraform can read it.
# Run in the stack's directory after terraform init, logged in with az.
# Usage: bash ../scripts/stopped-databases.sh
set -euo pipefail

terraform show -json \
  | jq -r '.. | objects | select(.mode? == "managed" and .type? == "azurerm_postgresql_flexible_server") | .values.id' \
  | while read -r id; do
      # A server that can't be read (deleted by hand, say) is left to the
      # plan, which then shows it as drift.
      state=$(az resource show --ids "$id" --query properties.state -o tsv 2>/dev/null || true)
      case "$state" in
        Stopped | Stopping | Starting) echo "$id" ;;
      esac
    done
