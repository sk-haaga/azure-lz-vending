# modules/aks-workload

The AKS part of the **aks-migration** landing zone type. The `landing-zones`
root module calls it after `modules/landing-zone` has built the spoke, for
requests of type `aks-migration` only.

## What it creates

| Resource | Name | Notes |
| --- | --- | --- |
| Control plane identity | `id-<base>-aks` | Network Contributor on the node and ingress subnets only |
| AKS cluster | `aks-<base>` | Free tier, one system pool, Azure Linux nodes |
| Role assignments | | Kubelet identity: AcrPull on the shared registry. Deployment identity: AcrPush. Owner group: Cluster User and RBAC Cluster Admin |
| Per installation: identity | `id-<base>-<installation>` | Trusts one service account (`<installation>:legacy-app`) on this cluster only |
| Per installation: Key Vault | `kv-<installation>-<hash>` | RBAC mode; private endpoint in the spoke; public endpoint for the admin IP ranges only |
| Per installation: PostgreSQL (if `aks.database: postgresql`) | `psql-<base>-<installation>` | Flexible Server, Entra ID sign-in only with the installation identity as administrator, no public endpoint, private endpoint in the spoke (ADR-0022) |
| Flux extension and configuration | `flux`, `gitops` | Reconciles `gitops/clusters/<landing zone>` from this repository |
| Policy assignments | `aks-allowed-images`, `aks-resource-limits` | On the cluster, audit until enforced |

`<base>` is `lzv-<workload>-<env>-<region>`, for example `lzv-legacy-dev-plc`.

## Security model

- **Sign-in:** Entra ID with Azure RBAC; local accounts are off, so there is no static admin credential.
- **API server:** reachable only from `admin_ip_ranges`. `az aks command invoke` works from anywhere through Azure Resource Manager and still checks Azure RBAC.
- **Pods to Azure:** Workload ID. Each installation's pods get tokens for their own identity, which can read only their own Key Vault.
- **Images:** pulled with the kubelet identity from the shared registry; the image policy allows nothing else except `mcr.microsoft.com`.
- **Network:** Azure CNI Overlay with Cilium network policies. Pod and service ranges come from `ipam/allocations.yaml` (reserved, never routed).

## Platform values in GitOps

Identity client IDs and vault names exist only after apply. Instead of
committing them, Flux substitutes them into the manifests (ADR-0020):

| Variable | Example |
| --- | --- |
| `${tenant_id}` | Entra tenant ID |
| `${registry}` | `acrlzv1a2b3c4d.azurecr.io` |
| `${cluster_name}` | `aks-lzv-legacy-dev-plc` |
| `${customer_a_client_id}` | Client ID of `id-lzv-legacy-dev-plc-customer-a` |
| `${customer_a_key_vault_name}` | `kv-customer-a-1a2b3` |
| `${customer_a_database_host}` | `psql-lzv-legacy-dev-plc-customer-a.postgres.database.azure.com` (with a database) |
| `${customer_a_database_user}` | `id-lzv-legacy-dev-plc-customer-a`, the identity the app signs in as |

Hyphens in installation names become underscores in variable names.

## Demo and production

| Setting | Demo | Production |
| --- | --- | --- |
| Tier and nodes | Free, two 2-vCPU nodes (the system add-ons reserve almost all of one) | Standard (uptime SLA), separate system and user pools across three zones |
| API server | Public, limited to admin IPs | Private cluster or API server VNet integration |
| Egress | Cluster load balancer (ADR-0007) | User-defined route through the hub firewall |
| Key Vault | Purge protection off, 7-day soft delete | Purge protection on, 90 days |
| Team access | RBAC Cluster Admin for the owner group | RBAC Writer per namespace; platform admins through PIM |
| Monitoring | Off (cost) | Container Insights and managed Prometheus |
| Database | Burstable B1ms, 7-day backups, no high availability | General Purpose, zone-redundant high availability, geo-redundant backup |
