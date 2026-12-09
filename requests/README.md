# Requesting a landing zone

**Easiest:** open a new issue with the **Landing zone request** form. A bot turns your answers into
the request file on a branch and comments a link to open the pull request (or the problems to fix).
Then continue at step 2.

**By hand:**

1. Copy [`lz-orders-dev.yaml`](lz-orders-dev.yaml) to `lz-<workload>-<env>.yaml` and fill it in.
   The file name and `metadata.name` must match.
2. Open a pull request. The `lz-validate` pipeline then:
   - allocates an IP range from the pool for your type and commits it to your branch, with the
     updated [inventory](../docs/inventory.md) (pull the branch before you push again). GitHub
     holds the checks of that commit until someone with write access clicks **Approve workflows
     to run** in the merge box; merge after they pass;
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
| `spec.deployment.githubSubject` | Optional: OIDC subject of your pipeline, which gets Contributor on your resource group (and AcrPush on the shared registry for aks-migration) |
| `spec.aks.nodeCount` | aks-migration only: 1–3, but (nodes + 1 upgrade node) × vCPUs must fit the 6-vCPU regional quota, so at most 2 in the demo. One 2-vCPU node is fully reserved by the system add-ons. |
| `spec.aks.nodeSize` | `Standard_B2s_v2` or `Standard_D2s_v5` |
| `spec.aks.installations` | One entry per customer installation: lowercase, at most 15 characters, not a system namespace |
| `spec.aks.database` | `postgresql`: one PostgreSQL server per installation, signed in to with the installation's identity (no password). Default `none` |

For an AKS migration landing zone, see [`lz-legacy-dev.yaml`](lz-legacy-dev.yaml). Besides the
spoke, it gets a cluster with Flux, and per installation a namespace, a workload identity and a
Key Vault (see [`modules/aks-workload`](../modules/aks-workload/README.md)).

The full schema is [`tools/schema/request.schema.json`](../tools/schema/request.schema.json).

## Changing and retiring a landing zone

- **Change:** edit the request in a pull request. The plan shows what changes; anything that deletes or
  replaces resources needs the `allow-destroy` label from the platform team.
- **Retire:** set `spec.status: decommission` in a pull request. It gets the `decommission` label and a
  destroy plan. After merge and approval the pipeline destroys the landing zone, moves the request to
  [`archive/`](archive/) with the date and released range, frees the range and updates the inventory.
  Deleting a request file instead fails the checks (ADR-0023).
- **Sandboxes** past their `expiry` get an issue "Sandbox expired: <name>" from the nightly
  `lz-lifecycle` workflow: retire them, or move the date forward (at most 30 days) in a pull request.
- **Drift:** the same nightly run plans every landing zone; if Azure no longer matches Git, an issue
  "Drift: <name>" lists the differences and closes itself once they are gone (ADR-0024).
