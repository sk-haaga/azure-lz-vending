#!/usr/bin/env bash
# Sets up the GitHub environment that a landing zone team's own pipeline signs
# in through, after the landing zone has been vended:
#  - environment "<landing zone>", deployments from main only, no reviewer:
#    it is the team's pipeline, and the landing zone limits what it can touch
#  - environment variables: the deployment identity's client ID and, for
#    AKS migration landing zones, the shared registry's login server
# The identity's federated credential trusts exactly this environment
# (request: spec.deployment.githubSubject). In production the vending
# pipeline would do this itself through a GitHub App.
#
# Usage: scripts/team-environment.sh lz-legacy-dev [owner/repo]
set -euo pipefail

LZ="${1:?landing zone name, for example lz-legacy-dev}"
REPO="${2:-sk-haaga/azure-lz-vending}"
BASE="lzv-${LZ#lz-}-plc"     # name stem used by modules/landing-zone in Poland Central

gh api -X PUT "repos/$REPO/environments/$LZ" --input - >/dev/null <<JSON
{
  "deployment_branch_policy": { "protected_branches": false, "custom_branch_policies": true }
}
JSON
gh api -X POST "repos/$REPO/environments/$LZ/deployment-branch-policies" \
  -f name=main -f type=branch >/dev/null 2>&1 || true
echo "Environment '$LZ': deployments from main only"

client_id="$(az identity show -g "rg-$BASE" -n "id-$BASE-deploy" --query clientId -o tsv)"
gh variable set AZURE_CLIENT_ID --repo "$REPO" --env "$LZ" --body "$client_id"
echo "Variable AZURE_CLIENT_ID set (id-$BASE-deploy)"

registry="$(az acr list -g rg-lzv-shared-plc --query "[0].loginServer" -o tsv 2>/dev/null || true)"
if [ -n "$registry" ]; then
  gh variable set REGISTRY --repo "$REPO" --env "$LZ" --body "$registry"
  echo "Variable REGISTRY set ($registry)"
fi
