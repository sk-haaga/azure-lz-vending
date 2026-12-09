# ADR-0007: AKS outbound traffic through its load balancer in the demo

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Production AKS landing zones send all outbound traffic through the hub
firewall, so egress is filtered and logged in one place. Azure Firewall costs
about 0.40 EUR an hour even when idle, which the demo subscription can't carry
around the clock.

## Options considered

1. **User-defined routing through the hub firewall** – production design; the firewall must run whenever the cluster runs, and AKS needs a list of required FQDNs allowed.
2. **The cluster's standard load balancer** – free with the cluster; no central egress control.
3. **Managed NAT gateway** – stable outbound IPs; costs per hour and still no filtering.

## Decision

Demo clusters use `outbound_type = loadBalancer`. The firewall path stays in
the code (`enable_firewall` in the connectivity stack, the spoke route table in
the landing-zone module) and is shown separately, not left running.

## Consequences

- The demo does not prove egress control; this is stated as a known limit.
- Moving to the firewall later means `outbound_type = userDefinedRouting`, the
  AKS FQDN tags in the firewall policy and a route table on the node subnet.
  The node subnet then needs the route before the cluster is created.
