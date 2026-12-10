# Azure Landing Zone Vending

Self-service Azure landing zones from a reviewed request file. A workload team
submits a short YAML request in a pull request; automated checks validate it,
a Terraform plan is posted for review, and after approval a pipeline builds a
governed landing zone: placement under the right management group, a spoke
network peered to the hub, role assignments, a budget, tags, logging and a
deployment identity for the team's own pipeline.

The project also includes an **AKS migration** landing zone type that moves an
existing (VM-based) installation onto AKS with Helm and GitOps.

## Status

| Phase | Scope | Status |
| --- | --- | --- |
| 0 | Bootstrap: state storage, pipeline identities (OIDC), GitHub environments | Done |
| 1 | Platform governance: management groups, policies, logging | Done |
| 2 | Connectivity: hub network, private DNS | Done |
| 3 | Vending engine: request schema, validation, IPAM, plan and apply pipelines | Done |
| 4 | AKS migration landing zone type and sample installation | Done |
| 5 | Lifecycle: drift detection, decommission, self-service, inventory, lead time | Done |
| 6 | Documentation and demo | Planned |

### Measured lead time

From opening a request's pull request to the applied landing zone, from GitHub's own
timestamps (`scripts/lead-time.sh`):

| Landing zone | Type | Review | Provisioning | Lead time |
| --- | --- | --- | --- | --- |
| `lz-scratch-dev` | sandbox, requested through the issue form | 4 min | 2 min | **6 min** |
| `lz-orders-dev` | corp | 9 min | 3 min | **12 min** |
| `lz-legacy-dev` | aks-migration | 7 min | 6 h 56 min | **7 h 4 min** |

`lz-legacy-dev` counts until its first successful apply. That took most of a day because
the AKS type was still being built: a policy assignment error, a second node and a missing
role were fixed in between. `lz-scratch-dev` was also decommissioned through a pull request
and is listed under "Retired" in the [inventory](docs/inventory.md).

## Design principles

- **Git is the source of truth.** Every landing zone is a file in `requests/`; every change is a pull request.
- **No secrets.** All pipelines sign in to Azure with OpenID Connect and user-assigned managed identities.
- **Least privilege.** Pull request checks only read; only the approved apply job writes, and it can assign only an allowed list of roles.
- **Guardrails, not gates.** Azure Policy enforces rules; policies start in audit mode and move to deny after review.
- **Small blast radius.** One Terraform state file per landing zone.

## Demo environment

The demo runs on a single Azure for Students subscription in **Poland Central**,
so landing zones are vended as resource groups inside that subscription
("resource group mode"). The same code supports subscription pool mode and
subscription alias mode for real organisations; see
[ADR-0006](docs/adr/0006-resource-group-vending-mode.md).

## Repository layout

```text
bootstrap/        One-time setup, run locally: state storage, pipeline identities, root management group
platform/         Governance: management groups, policy, logging (avm-ptn-alz)
connectivity/     Hub network and central private DNS, with switches for firewall and DNS resolver
shared-services/  Platform services every landing zone uses: the shared container registry
ipam/             IP plan: the single source of truth for every address range
requests/         One YAML file per landing zone (the source of truth)
tools/            Request schema, validator and IP allocation, with tests
modules/          landing-zone: wraps avm-ptn-alz-sub-vending; aks-workload: the AKS migration type
landing-zones/    Root module, run once per request with its own state
gitops/           What Flux runs inside AKS migration clusters: one folder per cluster and per installation
apps/             Sample application moved by the AKS migration type (legacy-app)
scripts/          Helper scripts: GitHub setup, team environment, migration rehearsal, drift issues, stopped databases, lead time
docs/adr/         Architecture decision records
docs/runbooks/    Operating procedures, such as a customer cutover
docs/inventory.md Every landing zone, live and retired (generated)
requests/archive/ Requests of retired landing zones
.github/workflows Pipelines
```

`apps/legacy-app/` is the sample application that the AKS migration type moves: Go service, Dockerfile, Helm chart, and its own image pipeline (`.github/workflows/legacy-app.yml`).

## Getting started

1. [bootstrap/README.md](bootstrap/README.md): run once, locally.
2. [platform/README.md](platform/README.md): governance, deployed by the `platform` pipeline.
3. [connectivity/README.md](connectivity/README.md): hub network, deployed by the `connectivity` pipeline.
4. [shared-services/README.md](shared-services/README.md): shared container registry, deployed by the `shared-services` pipeline.
5. [requests/README.md](requests/README.md): how a team requests a landing zone.
6. [modules/aks-workload/README.md](modules/aks-workload/README.md) and [gitops/README.md](gitops/README.md): the AKS migration type.
7. [apps/legacy-app/README.md](apps/legacy-app/README.md): the migrated application, its chart and image pipeline.

## Pipelines

| Workflow | Runs on | What it does |
| --- | --- | --- |
| `platform`, `connectivity`, `shared-services` | Pull request; merge to `main` | Plan the platform stack; after approval (`platform` environment) apply it |
| `lz-validate` | Pull request changing requests, tools or modules | Unit tests, IP allocation and inventory (committed to the branch), request checks and review labels, Terraform plan per landing zone, destroy guard |
| `lz-apply` | Merge to `main` | Plan again and apply after approval (`production` environment); for a decommission: destroy, archive the request, release the range |
| `lz-lifecycle` | Every night | Drift check of every landing zone and stack (issues `Drift: <name>`); expired sandboxes (issues) |
| `lz-request-from-issue` | Landing zone request issue form | Drafts the request file on a branch and comments the pull request link or the problems |
| `legacy-app` | Changes to the sample app | Tests (with PostgreSQL), image and chart scans, push by digest, deployment pull request |
| `oidc-smoke-test` | By hand | Checks that the pipeline identities can sign in |

`scripts/lead-time.sh` reports, per landing zone, the time from opening the request's pull request
to the applied landing zone, split into review and provisioning.
