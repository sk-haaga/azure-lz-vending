# Platform governance (Phase 1)

Management groups, Azure Policy and central logging, deployed by the
`platform` pipeline with the Azure Verified Module
[`Azure/avm-ptn-alz/azurerm`](https://registry.terraform.io/modules/Azure/avm-ptn-alz/azurerm)
and the [ALZ library](https://github.com/Azure/Azure-Landing-Zones-Library).

## Management group hierarchy

```text
Tenant Root Group
└── lzv                      LZ Vending (created by the bootstrap)
    ├── lzv-platform
    │   ├── lzv-management
    │   ├── lzv-connectivity
    │   ├── lzv-identity
    │   └── lzv-security
    ├── lzv-landingzones     ← the demo subscription sits here
    │   ├── lzv-corp
    │   │   └── lzv-aks-migration
    │   └── lzv-online
    ├── lzv-sandbox
    └── lzv-decommissioned
```

The intermediate root `lzv` is created by a person in `bootstrap/`, so the
pipeline never needs rights at the tenant root ([ADR-0016](../docs/adr/0016-lean-alz-archetypes.md)).
The AKS migration group sits under Corp so it inherits the corporate rules
and adds only AKS rules ([ADR-0011](../docs/adr/0011-aks-migration-under-corp.md)).

## Policy

| Scope | Assignment | Effect in the demo |
| --- | --- | --- |
| lzv | Deny-Locations, Deny-RG-Locations: only approved regions (`polandcentral`) | **Enforced (Deny)** |
| lzv | Require-RG-Tags: `rg-lzv-*` groups need `owner` and `costCenter` | **Enforced (Deny)** |
| lzv | Audit-ResourceRGLocation: resource and group in the same region | Audit |
| lzv | Deploy-MCSB2-Monitoring: Microsoft cloud security benchmark | Report only |
| lzv | Deploy-Diag-LogsCat: resource logs to Log Analytics | Report only |
| lzv-landingzones | IP forwarding, management ports from the internet, subnets without NSG, storage over HTTP, AKS HTTPS and privileged containers | Report only |
| lzv-corp | Public IPs on NICs, hybrid networking outside the hub | Report only |
| lzv-aks-migration | Kubernetes pod security baseline | Audit |

"Report only" means the assignment exists with enforcement mode
`DoNotEnforce`: Azure evaluates compliance but blocks nothing and deploys
nothing. To enforce an assignment, delete its line from
`policy_assignments_to_modify` in `governance.tf` after reviewing its results
([ADR-0012](../docs/adr/0012-audit-before-deny.md)).

The demo uses a lean selection from the ALZ library instead of the full ALZ
archetypes (about 120 assignments and 150 definitions), to keep a shared
student tenant clean and the demo fast to deploy and remove. In a real tenant
the architecture would use the ALZ archetypes directly.

## Logging

`rg-lzv-management-plc` holds one Log Analytics workspace with a 0.5 GB daily
cap and 30 days of retention. The subscription activity log is sent to it.

## Pipeline

| Event | Identity | What happens |
| --- | --- | --- |
| Pull request touching `platform/` | plan (read-only) | fmt, validate, plan; the plan is posted on the pull request |
| Merge to `main` | plan, then platform | plan, then apply of exactly that plan after approval in the `platform` environment |

The steps live in the reusable workflow `.github/workflows/terraform-stack.yml`,
which `connectivity` uses as well.

## Run locally (optional)

```bash
export MSYS_NO_PATHCONV=1   # Git Bash on Windows only
cd platform
terraform init -backend-config=backend.hcl
terraform plan -var subscription_id=<subscription-id>
```

Changes reach Azure only through the pipeline.

## Remove

`terraform destroy` removes the hierarchy and policies and moves the
subscription back to the tenant's default management group. Destroy this layer
before `bootstrap/`, because the bootstrap owns the `lzv` group.
