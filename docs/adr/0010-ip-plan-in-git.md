# ADR-0010: IP plan in Git for the demo; AVNM IPAM for production

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Every spoke needs an address range that overlaps nothing: not the hub, not
other spokes, not on-premises. Someone or something must hand out ranges.

## Options considered

1. **A spreadsheet** – familiar; nothing checks it.
2. **`ipam/allocations.yaml` in Git** – free and reviewable; the pipeline checks every change.
3. **Azure Virtual Network Manager IPAM** – Azure enforces non-overlap and allocates ranges; costs money and needs Network Manager.

## Decision

The demo keeps the whole IP plan in `ipam/allocations.yaml`: reserved ranges,
the hub and its subnets, spoke pools and allocations. `connectivity/` builds
the hub from it, and the vending tools allocate the next free spoke range
from the pools and record it in the same pull request as the request.

## Consequences

- One file explains the whole network; every change is reviewed.
- Consistency depends on the pipeline: Azure itself doesn't stop an overlap.
- At scale, the pools move to AVNM IPAM and the file keeps only the pool definitions.
