# ADR-0015: Prefix and clean up everything in a shared tenant

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The demo runs in a university Microsoft Entra tenant shared with many other
users. Students may create management groups and security groups there, but
the directory belongs to the university.

## Decision

- Every tenant-level object (management groups, Entra groups) and every
  resource carries the project prefix (default `lzv`), so it is easy to find
  and clearly not part of the university's own setup.
- Management groups are created under the tenant root only with descriptive
  display names, and the whole hierarchy is removed with `terraform destroy`
  after the demo.
- No changes are made to tenant-wide settings.

## Consequences

- Names are slightly longer.
- Clean-up is part of the definition of done for the project.
