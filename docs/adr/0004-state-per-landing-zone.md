# ADR-0004: One Terraform state per landing zone

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Many landing zones are built from the same code. A single state for all of
them makes every apply touch every landing zone and serialises all changes.

## Decision

`landing-zones/` is one root module, run once per request file with its own
state key, `landing-zones/<name>.tfstate`. It reads the hub's outputs from the
connectivity state with a read-only `terraform_remote_state`.

## Consequences

- A broken apply affects one landing zone; landing zones can be applied in parallel.
- A change to the shared module is planned for every landing zone, one state at a time.
- More state files, and a cross-state read for the hub outputs.
