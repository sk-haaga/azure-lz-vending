# Architecture decision records

Each record states a decision, the options weighed and the trade-off accepted.
The design document keeps a summary table; these files are the full text.

| ADR | Decision | Area |
| --- | --- | --- |
| [0001](0001-avm-pattern-modules.md) | Build on Azure Verified Modules pattern modules | Foundation |
| [0002](0002-github-actions-as-the-pipeline.md) | GitHub Actions runs the pipelines; Azure DevOps is not built | Pipelines |
| [0003](0003-request-files-in-git.md) | A request file in Git is the source of truth for each landing zone | Vending |
| [0004](0004-state-per-landing-zone.md) | One Terraform state per landing zone | Vending |
| [0005](0005-reference-existing-groups.md) | Reference existing Entra groups; never create them | Identity |
| [0006](0006-resource-group-vending-mode.md) | Resource group vending mode for the demo | Vending |
| [0007](0007-aks-egress-through-load-balancer.md) | AKS outbound traffic through its load balancer in the demo | AKS migration |
| [0008](0008-managed-postgresql-not-in-cluster.md) | Managed PostgreSQL, not a database inside the cluster | AKS migration |
| [0009](0009-cni-overlay-with-cilium.md) | Azure CNI Overlay with Cilium for AKS | AKS migration |
| [0010](0010-ip-plan-in-git.md) | IP plan in Git for the demo; AVNM IPAM for production | Network |
| [0011](0011-aks-migration-under-corp.md) | AKS migration management group as a child of Corp | Governance |
| [0012](0012-audit-before-deny.md) | Policies start in audit, move to deny after review | Governance |
| [0013](0013-flux-gitops-for-installations.md) | Flux GitOps for installations instead of pipeline pushes | AKS migration |
| [0014](0014-managed-identities-for-pipelines.md) | User-assigned managed identities for pipeline sign-in | Identity |
| [0015](0015-shared-tenant-hygiene.md) | Prefix and clean up everything in a shared tenant | Governance |
| [0016](0016-lean-alz-archetypes.md) | Intermediate root created by a person; lean archetypes from the ALZ library | Governance |
| [0017](0017-hand-built-hub-with-switches.md) | Hub built from resources, with switches for paid services | Network |
| [0018](0018-ip-allocation-in-the-pull-request.md) | The pipeline allocates IP ranges inside the pull request | Network |
| [0019](0019-shared-registry-outside-the-spokes.md) | One shared container registry outside the spokes | AKS migration |
| [0020](0020-platform-values-through-flux-substitution.md) | Platform values reach GitOps manifests through Flux substitution | AKS migration |
| [0021](0021-scan-then-push-by-digest.md) | Images are scanned before they reach the registry and deployed by digest | AKS migration |
| [0022](0022-database-per-installation-without-passwords.md) | One PostgreSQL server per installation, signed in without passwords | AKS migration |
| [0023](0023-retire-by-status-not-by-deletion.md) | Landing zones are retired by a reviewed status change, not by deleting a file | Lifecycle |
| [0024](0024-drift-is-reported-not-corrected.md) | Azure drift is reported every night, not corrected automatically | Lifecycle |
| [0025](0025-self-service-through-an-issue-form.md) | Self-service requests through an issue form that drafts the request file | Lifecycle |

## Adding a record

Copy [0000-template.md](0000-template.md) to the next free number with a short
slug, fill it in, and add it to this table in the same pull request. A record
is never edited to reverse a decision: a new record supersedes it, and the old
one's status says so.
