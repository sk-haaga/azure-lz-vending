# Bootstrap (Phase 0)

One-time setup, run locally with your own Azure CLI sign-in. It creates:

| Resource | Name pattern | Purpose |
| --- | --- | --- |
| Resource group | `rg-<prefix>-tfstate-<region>` | Terraform state |
| Storage account | `st<prefix>tfstate<random>` | State files; shared keys disabled, versioning and soft delete on |
| Resource group | `rg-<prefix>-identities-<region>` | Pipeline identities |
| Managed identity | `id-<prefix>-gh-plan` | Read-only: validation, plan, drift |
| Managed identity | `id-<prefix>-gh-apply` | Writes landing zones (production environment only) |
| Managed identity | `id-<prefix>-gh-platform` | Writes the platform (platform environment only) |

Each identity trusts only specific GitHub OIDC token subjects, so no secrets
are stored anywhere. The apply identity can assign roles, but a role
assignment condition limits it to the list in `roles.tf`.

## Run it

```bash
export MSYS_NO_PATHCONV=1          # Git Bash on Windows only
az login
cd bootstrap
cp terraform.tfvars.example terraform.tfvars   # then edit subscription_id
terraform init
terraform plan -out tfplan
terraform apply -parallelism=1 tfplan          # federated credentials must be created one at a time
./migrate-state.sh                              # move state into the new storage account
terraform plan                                  # expect: No changes
rm -f terraform.tfstate terraform.tfstate.backup
```

Then configure GitHub: `../scripts/github-setup.sh`.

## Notes

- Pull request plans run with `-lock=false` because the plan identity has read-only access to state.
- In the demo, the environment approval is the human gate; in a team, CODEOWNERS reviews on pull requests are required as well (you cannot approve your own pull request).
