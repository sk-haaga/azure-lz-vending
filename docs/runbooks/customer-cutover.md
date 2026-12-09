# Runbook: move one customer installation from its VM to AKS

For an installation that already has its landing zone entries (identity, Key
Vault, database) and its folder in `gitops/installations/`, running in
parallel with the old VM. Times in brackets come from a rehearsal.

## Rehearsal results

| Date | Installation | Rows | Match | Load | In the job | End to end | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12-09 | customer-a | 15,000 | yes (SHA-256 equal) | 0.05 s (about 278,000 rows/s) | 0.43 s | 23 s | Synthetic rows of about 60 bytes; most of the end-to-end time is moving the export and starting the job |

Small synthetic rows load far faster than a real customer's data with wider
rows and indexes, so the next rehearsal uses a production-size export before a
window is agreed.

## Before the day

1. **Rehearse** at least twice with an export of production size:
   `scripts/migration-rehearsal.sh <installation> <rows>`. Record
   `totalSeconds` and `loadRowsPerSecond`; the cutover window is the old VM's
   export time + transfer + import (`totalSeconds`) + checks + switch, with a
   margin of 50%.
2. **Agree the window and the rollback deadline** with the customer: the
   latest time at which, if checks still fail, traffic goes back to the VM.
3. **Lower the DNS TTL** of the customer's endpoint to 5 minutes a day ahead.
4. **Check the new installation** is ready: Flux `Ready`, both pods ready,
   `/readyz` answers `ready`.

## Cutover

| Step | Action | Check |
| --- | --- | --- |
| 1 | Put the VM application into maintenance (read-only) | No writes in its log for a minute |
| 2 | Run the export job on the VM | Export file size and row count recorded |
| 3 | Import into the new database (`legacy-app import`, as in the rehearsal) | Report says `"match": true`; rows equal the VM's count |
| 4 | Smoke test through the internal load balancer: `/readyz`, `/orders` | Same order count and total as the VM |
| 5 | Switch the customer's DNS or route to the new load balancer address | Requests arrive in the new pods' logs |
| 6 | Watch for 30 minutes: errors, latency, readiness | No new errors |

## Rollback

Before the rollback deadline: switch DNS back to the VM and end maintenance
on it. Nothing was written to the VM since step 1, so no data is lost; the new
database is reloaded at the next attempt (the import replaces its contents).

After the deadline, the new installation is the system of record: fix
forward, or restore the server to a point in time (backups are kept 7 days).

## After the day

- Hypercare for a week: watch error rates and the customer's tickets.
- Keep the VM stopped, not deleted, until the customer signs off.
- Record actual times next to the rehearsal estimate, to improve the next one.
