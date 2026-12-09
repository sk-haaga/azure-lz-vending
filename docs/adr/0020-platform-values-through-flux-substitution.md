# ADR-0020: Platform values reach GitOps manifests through Flux substitution

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

An installation's manifests need values that exist only after the landing zone
is built: the workload identity's client ID, the Key Vault name, the tenant
and the registry. Git is the source of truth, but generated IDs are not
decisions anyone reviews.

## Options considered

1. **Commit the values to Git after apply** – visible in review; a second pull request for every new installation, and the IDs go stale after a rebuild.
2. **Terraform writes a ConfigMap into the cluster** – no Git change; the pipeline then needs API server access and Kubernetes credentials, which ADR-0013 avoids.
3. **Flux post-build substitution** – Terraform passes the values to the Flux configuration through Azure Resource Manager; manifests use `${customer_a_client_id}` and similar.

## Decision

Option 3. The Flux configuration's kustomization carries the values; Flux
substitutes them when it applies the manifests.

## Consequences

- A rebuilt landing zone gets new IDs without any change in Git.
- Manifests show where each value comes from by name, not by value.
- A literal `$` in a manifest must be written as `$$`.
- The list of variables is part of the platform's interface and documented in `modules/aks-workload/README.md`.
