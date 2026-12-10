# ADR-0008: Managed PostgreSQL, not a database inside the cluster

- **Status:** Accepted
- **Date:** 2026-12-10

## Context

Each customer installation of the legacy application keeps its data in a
database next to the application on its own VM. When the application moves to
AKS, the data needs a new home. Whoever runs it is responsible for backups,
restores, patching, upgrades and failover, and the customer's data must
survive anything that happens to the cluster.

## Options considered

1. **PostgreSQL inside the cluster** (a StatefulSet or an operator such as CloudNativePG) – cheapest and portable; the platform team runs backups, restores, upgrades and failover itself, and the data's life is tied to the cluster's storage.
2. **Azure Database for PostgreSQL Flexible Server** – backups with point-in-time restore, minor version patching in a maintenance window, optional zone-redundant high availability, Entra ID sign-in and a private endpoint; a monthly cost per server.
3. **Keep the database on the old VM for now** – no data move on day one; the application then depends on the network path to the old environment, and the VM stays.

## Decision

Option 2. The cluster holds no data and can be rebuilt from Git at any time.
Each installation gets its own server (ADR-0022), created by the vending
pipeline when the request sets `aks.database: postgresql`.

## Consequences

- A cluster upgrade or rebuild, including a blue-green cluster swap, doesn't touch customer data.
- Restores are per customer and to a point in time, without the platform team running backup tooling.
- Cost: a Burstable B1ms server is about 13 EUR a month, for each installation. The demo stops the server when it isn't needed; Azure starts a stopped server again after seven days.
- A stopped server blocks plans of its landing zone (ADR-0024).
- The data moves with an import job rehearsed before the cutover (`docs/runbooks/customer-cutover.md`). Option 3 stays possible as a short bridge for a customer whose data can't move on the day.
