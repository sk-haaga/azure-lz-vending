# Requesting a landing zone

1. Copy [`lz-orders-dev.yaml`](lz-orders-dev.yaml) to `lz-<workload>-<env>.yaml` and fill it in.
   The file name and `metadata.name` must match.
2. Open a pull request. The `lz-validate` pipeline then:
   - allocates an IP range from the pool for your type and commits it to your branch
     (`ipam/allocations.yaml`; pull the branch before you push again);
   - checks the request and comments the result;
   - adds `needs-security` or `needs-finance` when the request needs those reviews;
   - posts the Terraform plan for your landing zone.
3. After review, merge. The `lz-apply` pipeline plans again and applies after the
   platform team approves the `production` environment. The run summary shows what
   you received: resource group, network, subnets and your deployment identity.

| Field | Rule |
| --- | --- |
| `metadata.name` | `lz-<workload>-<env>`, lowercase, 6–30 characters, unique |
| `spec.type` | `corp`, `online`, `aks-migration` or `sandbox` |
| `spec.owner.entraGroupObjectId` | Object ID of an existing Entra group; individual users are not accepted |
| `spec.region` | `polandcentral` (the region policy denies everything else) |
| `spec.network.size` | 24 for corp, online and sandbox; 23 for aks-migration |
| `spec.budget.monthlyEur` | Above 500 needs finance review; sandbox at most 100 |
| `spec.dataClassification` | `confidential` needs security review (online and aks-migration always do) |
| `spec.expiry` | Required for sandbox, at most 30 days ahead; empty otherwise |
| `spec.deployment.githubSubject` | Optional: OIDC subject of your pipeline, which gets Contributor on your resource group |

The full schema is [`tools/schema/request.schema.json`](../tools/schema/request.schema.json).
