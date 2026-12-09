# ADR-0013: Flux GitOps for installations instead of pipeline pushes

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Each customer installation is the same application with its own settings. A
migration factory adds installations often, and what runs in a cluster must
match what was reviewed.

## Options considered

1. **Pipeline runs `helm upgrade` against the cluster** – simple and familiar; the pipeline needs cluster-admin credentials and API server access, and drift inside the cluster stays until the next run.
2. **Flux, installed as the AKS GitOps extension** – the cluster pulls from Git; no pipeline holds cluster credentials; drift is corrected every few minutes; Microsoft-supported.
3. **Argo CD** – strong UI; one more component to install, upgrade and secure, outside the AKS extension model.

## Decision

The vending pipeline installs the Flux extension and one Flux configuration per
cluster, pointing at `gitops/clusters/<landing zone>` in this repository.
Installations are folders under `gitops/installations/`.

## Consequences

- The API server can stay restricted to admin IPs; no pipeline needs to reach it.
- A change to an installation is a pull request, reviewed like a landing zone request.
- The AKS extension enforces Flux multi-tenancy: Flux objects reference sources only in their own namespace (`cluster-config`) and use `targetNamespace` to deploy elsewhere.
- One more component to learn and operate; its status is visible in the portal and with `az k8s-configuration flux show`.
