# ADR-0001: Build on Azure Verified Modules pattern modules

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The platform needs a management group hierarchy, policy assignments and a
repeatable way to create landing zones. Writing these modules from scratch is
slow and leaves the client with code only this team understands.

## Options considered

1. **Hand-written Terraform modules** – full control; high effort and long-term maintenance.
2. **Legacy `caf-enterprise-scale` module** – familiar; deprecated by Microsoft in favour of AVM.
3. **AVM pattern modules (`avm-ptn-alz`, `avm-ptn-alz-sub-vending`)** – supported by Microsoft, tested, used by the ALZ accelerators.

## Decision

Use the AVM pattern modules, wrapped by thin local modules that map a
landing zone *type* to module settings.

## Consequences

- Less custom code; behaviour matches what Microsoft documents.
- Module and provider versions must be pinned and upgraded deliberately.
- Some internals are not under our control; customisation goes through module inputs.
