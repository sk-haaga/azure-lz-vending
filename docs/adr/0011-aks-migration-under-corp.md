# ADR-0011: AKS migration management group as a child of Corp

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Workloads moving from virtual machines to AKS are internal applications that
need private connectivity to the hub and to on-premises systems. They also
need rules that only make sense for Kubernetes.

## Options considered

1. **A sibling of Corp and Online** – clean separation; every corporate rule must be assigned twice.
2. **A child of Corp** – inherits the corporate rules; adds only Kubernetes rules.
3. **No separate group, Kubernetes rules on Corp** – fewer groups; non-Kubernetes workloads get rules they don't need.

## Decision

`lzv-aks-migration` is a child of `lzv-corp` and adds only the Kubernetes pod
security baseline.

## Consequences

- One more management group level.
- A corporate rule change applies to migrated workloads automatically.
