# ADR-0019: One shared container registry outside the spokes

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

A migrated application is built once and deployed to many installations,
possibly on several clusters. Images must come from a place the platform
controls and scans.

## Options considered

1. **A registry per landing zone** – full isolation; the same image is pushed many times, and every registry needs its own policies.
2. **One shared registry in a platform stack** – build once, deploy anywhere; one place to scan and restrict; teams share it.
3. **Public registries** – nothing to run; no control over what is pulled.

## Decision

A `shared-services` stack holds one registry. The vending pipeline gives each
AKS migration cluster's kubelet identity AcrPull and the team's deployment
identity AcrPush. The image policy on each cluster allows only this registry
and `mcr.microsoft.com`.

## Consequences

- No pull secrets in clusters and no admin user on the registry.
- In the demo any team with AcrPush can overwrite another team's repositories.
  Production uses Premium with repository-scoped permissions, a private
  endpoint in the hub and a retention policy.
- The apply identity's allowed role list gains AcrPush (bootstrap/roles.tf).
