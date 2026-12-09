#!/usr/bin/env bash
# Configures the GitHub repository after the bootstrap:
#  - environments "production" and "platform", each with you as required
#    reviewer and deployments allowed only from main
#  - repository variables read by the workflows (none of them are secrets)
#
# Usage: scripts/github-setup.sh [owner/repo]
set -euo pipefail

REPO="${1:-sk-haaga/azure-lz-vending}"
BOOTSTRAP_DIR="$(cd "$(dirname "$0")/../bootstrap" && pwd)"
out() { (cd "$BOOTSTRAP_DIR" && terraform output -raw "$1"); }

ME_ID="$(gh api user --jq .id)"

for env in production platform; do
  gh api -X PUT "repos/$REPO/environments/$env" --input - >/dev/null <<JSON
{
  "reviewers": [{ "type": "User", "id": $ME_ID }],
  "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true }
}
JSON
  gh api -X POST "repos/$REPO/environments/$env/deployment-branch-policies" \
    -f name=main -f type=branch >/dev/null 2>&1 || true
  echo "Environment '$env': required reviewer set, deployments from main only"
done

set_var() { gh variable set "$1" --repo "$REPO" --body "$2" && echo "Variable $1 set"; }

set_var AZURE_TENANT_ID          "$(out tenant_id)"
set_var AZURE_SUBSCRIPTION_ID    "$(out subscription_id)"
set_var AZURE_LOCATION           "$(out location)"
set_var LZV_PREFIX               "$(out prefix)"
set_var AZURE_CLIENT_ID_PLAN     "$(out client_id_plan)"
set_var AZURE_CLIENT_ID_APPLY    "$(out client_id_apply)"
set_var AZURE_CLIENT_ID_PLATFORM "$(out client_id_platform)"
set_var TF_STATE_RESOURCE_GROUP  "$(out state_resource_group)"
set_var TF_STATE_STORAGE_ACCOUNT "$(out state_storage_account)"
set_var TF_STATE_CONTAINER       "$(out state_container)"

echo
echo "Done. Run the sign-in test: gh workflow run oidc-smoke-test.yml --repo $REPO"
