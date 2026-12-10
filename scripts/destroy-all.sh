#!/usr/bin/env bash
# Removes everything this project created, once the demo is over (ADR-0015).
#
# Before running it, decommission every landing zone through a pull request
# ("Remove everything" in the README), so each one is destroyed by the
# pipeline and archived in Git. This script then removes the rest from your
# computer, signed in with `az login` as the person who ran the bootstrap:
#
#   checks -> nightly drift check off -> shared-services -> connectivity ->
#   platform -> bootstrap (its state copied back to this computer first) ->
#   Entra ID groups -> GitHub secret -> what is left
#
# Terraform shows each plan and asks "yes" before it destroys anything.
# Usage, from the repository root in Git Bash: bash scripts/destroy-all.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1 # Git Bash: keep /subscriptions/... arguments as they are

REPO="${REPO:-sk-haaga/azure-lz-vending}"
PREFIX="${PREFIX:-lzv}"
cd "$(dirname "$0")/.."

say() { printf '\n== %s\n' "$*"; }
stop() { printf 'Stopped: %s\n' "$*" >&2; exit 1; }
confirm() {
  local answer
  read -r -p "$1 Type '$2' to continue: " answer
  [ "$answer" = "$2" ] || stop "nothing more was changed."
}
tsv() { tr -d '\r'; } # az on Windows may end lines with CRLF

say "Checks"
for tool in terraform az gh; do
  command -v "$tool" >/dev/null || stop "$tool is not installed."
done
[ -f bootstrap/terraform.tfvars ] || stop "bootstrap/terraform.tfvars is missing; the bootstrap destroy needs it."

active=$(ls requests/*.y*ml 2>/dev/null || true)
[ -z "$active" ] || stop "decommission these landing zones through a pull request first: $active"

subscription=$(az account show --query id -o tsv | tsv)
subscription_name=$(az account show --query name -o tsv | tsv)
leftover=$(az group list --query "[?starts_with(name, 'rg-${PREFIX}-')].name" -o tsv | tsv \
  | grep -v -E "^rg-${PREFIX}-(tfstate|identities|management|connectivity|shared)-" || true)
[ -z "$leftover" ] || stop "landing zone resource groups still exist: $leftover"

echo "Subscription: $subscription_name ($subscription)"
echo "Removes the $PREFIX management groups, policies, hub, shared registry,"
echo "pipeline identities, state storage and the sg-$PREFIX-* Entra ID groups."
confirm "This can't be undone." "destroy $PREFIX"

say "Nightly drift check off"
gh workflow disable lz-lifecycle.yml --repo "$REPO" || echo "Not disabled; do it in GitHub > Actions."

export ARM_SUBSCRIPTION_ID="$subscription" TF_VAR_subscription_id="$subscription"

# Reverse order of creation: landing zones used the registry and the hub, and
# the platform's management groups hold the policies over all of them.
for stack in shared-services connectivity platform; do
  say "Destroy $stack"
  (
    cd "$stack"
    terraform init -reconfigure -backend-config=backend.hcl >/dev/null
    terraform destroy
  )
done

say "Destroy bootstrap"
# Its state lives in the storage account this step deletes, so it is copied to
# this computer first. backend_override.tf (ignored by Git) switches the
# backend to local without editing backend.tf.
(
  cd bootstrap
  terraform init -reconfigure -backend-config=backend.hcl >/dev/null
  count=$(terraform state list | wc -l)
  [ "$count" -gt 0 ] || stop "the bootstrap state in Azure is empty; check before going on."
  printf 'terraform {\n  backend "local" {}\n}\n' > backend_override.tf
  terraform init -migrate-state -force-copy >/dev/null
  [ "$(terraform state list | wc -l)" -eq "$count" ] || stop "the state copy is incomplete; see bootstrap/terraform.tfstate."
  terraform destroy -parallelism=1 # federated credentials can't be changed in parallel
  rm -f backend_override.tf
)

say "Entra ID groups"
groups=$(az ad group list --filter "startswith(displayName,'sg-${PREFIX}-')" --query "[].displayName" -o tsv | tsv)
for group in $groups; do
  read -r -p "Delete group $group? [y/N] " answer
  if [ "$answer" = "y" ]; then az ad group delete --group "$group" && echo "Deleted $group"; fi
done

say "GitHub"
gh secret delete LZV_ADMIN_IP_RANGES --repo "$REPO" || true
echo "Environments and variables stay; they hold no secrets and point at nothing now."

say "What is left (expect nothing)"
echo "Resource groups:";      az group list --query "[?contains(name, '${PREFIX}')].name" -o tsv | tsv
echo "Management groups:";    az account management-group list --query "[?starts_with(name, '${PREFIX}')].name" -o tsv 2>/dev/null | tsv || true
echo "Deleted key vaults:";   az keyvault list-deleted --query "[].name" -o tsv | tsv
echo "Entra ID groups:";      az ad group list --filter "startswith(displayName,'sg-${PREFIX}-')" --query "[].displayName" -o tsv | tsv
echo
echo "NetworkWatcherRG is created by Azure with the first virtual network in a region;"
echo "delete it only if nothing else in this subscription uses it."
echo "bootstrap/terraform.tfstate is now the only record of the bootstrap; delete it when you're done."
