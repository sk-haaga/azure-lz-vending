# ADR-0012: Policies start in audit, move to deny after review

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Deny and deploy-if-not-exists policies can break teams' deployments or change
their resources without warning when switched on all at once.

## Decision

Every policy assignment starts with enforcement mode `DoNotEnforce`: Azure
reports compliance but blocks and deploys nothing. Each assignment is
enforced by its own reviewed pull request, after its compliance results have
been checked with the teams it affects.

Two guardrails are enforced from the start because they are cheap to comply
with and expensive to fix later: allowed regions, and owner and cost center
tags on resource groups.

## Consequences

- Non-compliant resources can exist during the review period.
- Moving an assignment to enforcement is a one-line change with a plan to review.
