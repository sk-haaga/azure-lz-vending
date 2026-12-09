# ADR-0018: The pipeline allocates IP ranges inside the pull request

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Teams know what they need (type and size), not which address range is free.
Ranges must never overlap, and the chosen range must be visible in review.

## Options considered

1. **The team picks a range** – error-prone; teams don't see the whole plan.
2. **Terraform computes a range at apply time** – invisible in review; can change between plan and apply.
3. **The validation pipeline allocates and commits the range to the pull request** – the range is reviewed with the request.

## Decision

`lz-validate` runs `tools/ipam.py allocate`, which takes the first free range of
the right size from the pool for the request's type, and commits the change to
`ipam/allocations.yaml` on the pull request branch. The plan in the same run
uses that range.

## Consequences

- Reviewers see the exact range in the diff before anything is built.
- Two pull requests that allocate at the same time edit the same lines; Git
  reports a conflict on the second, which is rebased and allocated again. The
  merge works as the lock.
- The bot commit doesn't start a new pipeline run (GitHub's rule for its own
  token), so the authors pull the branch before pushing again.
