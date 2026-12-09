# ADR-0016: Intermediate root created by a person; lean archetypes from the ALZ library

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The demo runs in a university tenant where the operator has no rights at the
tenant root and the tenant is shared with other users. The full ALZ
archetypes deploy about 150 policy definitions, 120 assignments and many role
assignments for policy identities.

## Decision

- The operator creates the intermediate root management group `lzv` in
  `bootstrap/` and becomes its Owner. The pipeline identities get Owner
  (platform) and Reader (plan, apply) on that group only, so no pipeline needs
  tenant root rights.
- `platform/` uses `avm-ptn-alz` with a custom architecture in which `lzv`
  already exists (`exists: true`), and custom archetypes that reference a lean
  selection of ALZ library assignments plus this project's guardrails.

## Consequences

- No tenant-wide settings are touched; removal is `terraform destroy` in both layers.
- Upgrading to the full ALZ archetypes is a change of archetype names in one file.
- The first management group must be created by a person with the right to
  create management groups.
