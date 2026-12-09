# ADR-0017: Hub built from resources, with switches for paid services

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

The ALZ connectivity pattern module (`avm-ptn-alz-connectivity-hub-and-spoke-vnet`)
deploys a production hub: firewall, gateways, Bastion, DNS resolver and about
the full set of private link DNS zones, most of them on by default. The demo needs a
small hub that costs almost nothing when idle and can show each service on
demand.

## Decision

- Build the hub from `azurerm` resources: one virtual network whose subnets
  come from the IP plan, four central private DNS zones, and two switches,
  `enable_firewall` (Azure Firewall Basic) and `enable_dns_resolver`, both off.
- With the resolver off, each landing zone links the central zones to its own
  spoke, so private endpoints still resolve the same way everywhere.

## Consequences

- The idle hub costs about 2 EUR a month; a switch is a one-line pull request.
- Production would use the pattern module (Premium firewall, gateways, all
  private link zones) with the same outputs, so landing zones don't change.
- Zone links per spoke are limited to 1,000 per zone; at that scale the
  resolver is on and spokes use it instead.
