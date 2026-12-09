# ADR-0005: Reference existing Entra groups; never create them

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Every landing zone needs an owning team with access. Creating groups needs
write access to Entra ID, which a vending pipeline should not have.

## Decision

A request names an existing Entra group by object ID. The pipeline assigns it
Contributor on the landing zone; individual users are not accepted. The
pipeline identities have no Microsoft Graph permissions, so the ID is checked
by format only; with Graph access the validator would also look the group up.

## Consequences

- The pipeline needs no write access to Entra ID.
- Creating the group is a separate, earlier step for the identity team.
