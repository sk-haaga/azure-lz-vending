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
| 6 | Documentation: diagrams, decision records, cleanup script | Done |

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

## Architecture

### How a landing zone is vended

```mermaid
flowchart TB
  team(["Workload team"])
  form["Issue form<br/>lz-request-from-issue drafts the file"]
  pr["Pull request<br/>requests/name.yaml"]
  validate["lz-validate<br/>schema and rules, IP range,<br/>inventory, labels, plan"]
  review{"Platform review"}
  apply["lz-apply<br/>plans again"]
  lz[("Landing zone in Azure")]
  nightly["lz-lifecycle, every night"]
  issues["Issues: Drift, Sandbox expired"]

  team -->|"fills in"| form --> pr
  team -->|"or writes the YAML"| pr
  pr --> validate -->|"plan as a comment"| review -->|"merge"| apply -->|"after approval in<br/>the production environment"| lz
  nightly -.->|"read-only plan"| lz
  nightly -.-> issues
```

Changes go through the same pull request. Setting `status: decommission`
destroys the landing zone, archives its request and releases its range
([ADR-0023](docs/adr/0023-retire-by-status-not-by-deletion.md)).

### Management groups and guardrails

```mermaid
flowchart TB
  root["lzv (intermediate root)<br/>allowed locations, required tags, diagnostics"]
  platform["Platform"]
  mgmt["Management"]
  conn["Connectivity"]
  ident["Identity"]
  sec["Security"]
  lzs["Landing zones<br/>NSG on every subnet, no management ports<br/>from the internet, AKS hardening"]
  corp["Corp<br/>no public IPs on NICs, no hybrid networking"]
  online["Online"]
  aksmig["AKS migration<br/>pod security baseline, audit"]
  sandbox["Sandbox"]
  decom["Decommissioned"]

  root --> platform
  platform --> mgmt
  platform --> conn
  platform --> ident
  platform --> sec
  root --> lzs
  lzs --> corp
  lzs --> online
  corp --> aksmig
  root --> sandbox
  root --> decom
```

Policies start in audit and move to deny after review
([ADR-0012](docs/adr/0012-audit-before-deny.md)). The demo vends resource groups in
one subscription, so each type's rules are also assigned to its resource group
([ADR-0006](docs/adr/0006-resource-group-vending-mode.md)).

### Who can change what

```mermaid
flowchart LR
  subgraph gh["GitHub Actions: OIDC tokens, no secrets"]
    prs["Pull requests and main<br/>validation, plans, nightly drift"]
    prod["production environment<br/>approved landing zone applies"]
    plat["platform environment<br/>approved platform applies"]
    team["lz-legacy-dev environment<br/>the team's image pipeline"]
  end
  subgraph az["Managed identities in Azure"]
    plan["id-lzv-gh-plan<br/>Reader, reads state"]
    apply["id-lzv-gh-apply<br/>Contributor; assigns only 13 listed roles"]
    platformid["id-lzv-gh-platform<br/>Owner"]
    deploy["id-lzv-legacy-dev-plc-deploy<br/>AcrPush"]
  end
  prs --> plan
  prod --> apply
  plat --> platformid
  team --> deploy
```

Each identity trusts only its own token subjects, so writing needs an approved
environment ([ADR-0014](docs/adr/0014-managed-identities-for-pipelines.md)).

### Network and the AKS migration landing zone

```mermaid
flowchart TB
  subgraph hub["Hub 10.100.0.0/22, rg-lzv-connectivity-plc"]
    dns["Private DNS zones<br/>vaultcore, postgres, azurecr, blob"]
    fw["Azure Firewall, DNS resolver<br/>switches, off in the demo"]
  end
  subgraph orders["lz-orders-dev 10.100.16.0/24, corp"]
    ow["snet-workload, snet-private-endpoints"]
  end
  subgraph legacy["lz-legacy-dev 10.100.32.0/23, aks-migration"]
    aks["AKS, 2 nodes<br/>CNI Overlay with Cilium, pods 192.168.0.0/16"]
    ilb["Internal load balancer<br/>customer-a"]
    kv["Key Vault per installation<br/>private endpoint"]
    pg["PostgreSQL per installation<br/>private endpoint, Entra ID sign-in"]
  end
  sandbox["Sandboxes 10.200.0.0/16<br/>not peered"]
  acr["Shared container registry<br/>rg-lzv-shared-plc"]
  git["GitHub, gitops/"]

  hub <-->|"peering"| orders
  hub <-->|"peering"| legacy
  aks --> ilb
  aks -->|"Workload ID"| kv
  aks -->|"Workload ID"| pg
  aks -->|"pulls images"| acr
  aks -->|"Flux pulls manifests"| git
```

All ranges come from [`ipam/allocations.yaml`](ipam/allocations.yaml). The
cluster's outbound traffic leaves through its own load balancer in the demo,
and through the hub firewall in production
([ADR-0007](docs/adr/0007-aks-egress-through-load-balancer.md)).

## Design principles

- **Git is the source of truth.** Every landing zone is a file in `requests/`; every change is a pull request.
- **No secrets.** All pipelines sign in to Azure with OpenID Connect and user-assigned managed identities.
- **Least privilege.** Pull request checks only read; only the approved apply job writes, and it can assign only an allowed list of roles.
- **Guardrails, not gates.** Azure Policy enforces rules; policies start in audit mode and move to deny after review.
- **Small blast radius.** One Terraform state file per landing zone.

## Demo environment

The demo runs on a single Azure for Students subscription in **Poland Central**,
so landing zones are vended as resource groups inside that subscription
("resource group mode"). A real organisation would vend whole subscriptions, new
(alias mode) or from a pool. Those two modes are designed but not built here; see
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
scripts/          Helper scripts: GitHub setup, team environment, migration rehearsal, drift issues, stopped databases, lead time, cleanup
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
8. [docs/adr/README.md](docs/adr/README.md): every design decision with its trade-off; [docs/runbooks/customer-cutover.md](docs/runbooks/customer-cutover.md): moving one customer.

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

## Remove everything

After the demo, in this order ([ADR-0015](docs/adr/0015-shared-tenant-hygiene.md)):

1. Start `lz-legacy-dev`'s database server, then its cluster. Terraform can't
   read a stopped server ([ADR-0024](docs/adr/0024-drift-is-reported-not-corrected.md)),
   so it couldn't destroy it either.
2. In one pull request, set `status: decommission` in every file in `requests/`.
   Merge it and approve each apply: the pipeline destroys each landing zone,
   archives its request and releases its range.
3. Run `bash scripts/destroy-all.sh` in Git Bash, signed in with `az login` as the
   person who ran the bootstrap. It turns off the nightly check, destroys
   `shared-services`, `connectivity`, `platform` and the bootstrap (Terraform asks
   before each), deletes the `sg-lzv-*` groups you confirm, removes the admin IP
   secret and lists anything left.

The repository stays as the record: `docs/inventory.md` then lists every landing
zone under "Retired".
