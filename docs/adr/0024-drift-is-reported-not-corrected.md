# ADR-0024: Azure drift is reported every night, not corrected automatically

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

People can still change Azure directly: a portal fix during an incident, a
tag added by hand, a setting tried out. Then Git no longer describes what
runs. Inside AKS clusters Flux already reverts such changes; for Azure
resources nothing did.

## Options considered

1. **Re-apply every night** – Git always wins; an emergency fix made at night is silently undone, possibly reopening the incident.
2. **Plan every night and report** – nothing changes without a person; drift is visible within a day.
3. **Deny all manual changes** (deny assignments, read-only roles for people) – the strongest control; leaves no way to act during an incident without break-glass access.

## Decision

Option 2. The `lz-lifecycle` workflow plans every landing zone and platform
stack each night with the read-only identity. A plan that would change
resources opens an issue `Drift: <name>` listing them, updates it on later
nights, and closes it after the first night without drift. The owner either
re-applies (Git wins) or changes Git in a pull request (the change stays).

## Consequences

- A change made by hand is found within a day, and the decision about it is recorded in an issue.
- Changes merged but never applied also show as drift, which is useful.
- A landing zone whose PostgreSQL server is stopped to save money is skipped and reported as "not checked", because Azure refuses to read a stopped server's databases and Entra administrators. Its pull request plans and applies fail the same way, so changing such a landing zone needs the server running; a stopped AKS cluster doesn't matter. Azure starts a stopped server again by itself after seven days, so a landing zone can't stay unchecked for long.
- Production adds option 3 for people (read-only access by default, PIM for changes) so drift becomes rare, and routes drift issues to the on-call channel.
- Inside clusters, Flux keeps correcting drift continuously (ADR-0013); that is a different trade-off because the cluster's desired state never needs a manual exception.
