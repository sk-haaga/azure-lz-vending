# ADR-0022: One PostgreSQL server per installation, signed in without passwords

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Each customer's installation used to keep its data in a database on its own
VM. On the platform, customers share a cluster, so the data layer decides how
well they stay apart: who can read whose data, whose backup restores what, and
whose maintenance affects whom.

## Options considered

1. **One shared server, one database per customer** – cheapest; one noisy customer slows the others, a restore is all or nothing, and one credential mistake exposes everyone.
2. **One server per installation** – isolation of data, backups, performance and maintenance; one more resource per customer (Burstable B1ms is about 13 EUR a month).
3. **Password authentication with the password in Key Vault** – familiar; a secret to create, rotate and leak.
4. **Entra ID authentication with Workload ID** – no password exists; access follows the installation's identity, which trusts one service account on one cluster.

## Decision

Options 2 and 4. The vending pipeline creates a PostgreSQL Flexible Server for
each installation when the request sets `aks.database: postgresql`:
password sign-in off, Entra ID sign-in on, no public endpoint, a private
endpoint in the spoke registered in the central DNS zone. The installation's
managed identity is the server's Entra ID administrator. The app exchanges its
service account token for an Entra ID token and uses it as the password; the
connection verifies the server's certificate and host name.

## Consequences

- Nothing to rotate, and nothing in Key Vault, Git or the pipeline gives access to the data.
- The server's address and the user name reach the manifests through Flux substitution (ADR-0020).
- The app is its database's administrator. Production adds a separate role with only the rights the app needs, created by a migration job, and keeps the administrator for that job.
- Data moves with `legacy-app import`, run as a Job with the same identity (`scripts/migration-rehearsal.sh`); see `docs/runbooks/customer-cutover.md`.
- Demo settings: 7-day backups, no geo-redundant backup, no high availability. Production: zone-redundant high availability and geo-redundant backup or a replica.
