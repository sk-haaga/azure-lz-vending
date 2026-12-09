# shared-services

Platform services that every landing zone uses but no single team owns.
Deployed by the `shared-services` pipeline, like `connectivity/`.

| Resource | Name | Purpose |
| --- | --- | --- |
| Resource group | `rg-lzv-shared-plc` | Holds the shared services |
| Container registry | `acrlzv<8 hex>` | Images built once and pulled by every AKS migration cluster |

The registry has no admin user. Access is given per landing zone by the
vending pipeline: **AcrPull** for each cluster's kubelet identity and
**AcrPush** for the team's deployment identity. The AKS image policy allows
only this registry and `mcr.microsoft.com` (ADR-0019).

## Demo and production

| Setting | Demo | Production |
| --- | --- | --- |
| SKU | Basic | Premium |
| Network access | Public endpoint, Entra ID sign-in only | Private endpoint in the hub, public access off |
| Push rights | AcrPush on the registry per team | Repository-scoped permissions (one repository prefix per team) |
| Retention | Manual clean-up | Retention policy for untagged manifests |

## Run locally (optional)

```bash
cd shared-services
terraform init -backend-config=backend.hcl
terraform plan -var "subscription_id=$(az account show --query id -o tsv)"
```
