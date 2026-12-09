# ADR-0023: Landing zones are retired by a reviewed status change, not by deleting a file

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

A landing zone is created by adding a request file. The obvious way to remove
one, deleting the file, would leave its Azure resources, state and IP range
behind: no pipeline runs for a file that no longer exists, and nothing records
that the landing zone ever existed.

## Options considered

1. **Delete the request file** – simple to ask for; orphans resources, state and the range.
2. **Run a destroy by hand** – works; outside review, and easy to point at the wrong state file.
3. **Set `spec.status: decommission`** – the change is reviewed like any request; the pull request shows a destroy plan; the same approval gate applies.

## Decision

Option 3. A pull request that deletes a request file fails its checks. A
request marked `decommission` gets the `decommission` label and a destroy
plan in its pull request; after merge and approval the apply pipeline destroys
it, then in one commit to `main` moves the request to `requests/archive/`
(with the date and the released range), releases the range in
`ipam/allocations.yaml` and updates `docs/inventory.md`. The empty state file
is deleted.

## Consequences

- Every landing zone that ever existed stays traceable: its request, who approved it, when it went.
- The destroy guard doesn't block a decommission, because the status change is the explicit intent; it still blocks accidental deletions in any other change.
- Released ranges are reused by the next request in the same pool.
- Entra ID groups are not removed: the pipelines have no Microsoft Graph rights (ADR-0014); the owning team deletes its group.
