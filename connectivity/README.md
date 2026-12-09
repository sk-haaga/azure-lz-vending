# Connectivity (Phase 2)

The hub of the hub-and-spoke network and the central private DNS zones,
deployed by the `connectivity` pipeline. Every range comes from
[`ipam/allocations.yaml`](../ipam/allocations.yaml).

```text
vnet-lzv-hub-plc  10.100.0.0/22                     rg-lzv-connectivity-plc
├── AzureFirewallSubnet            10.100.0.0/26    firewall (switch, off)
├── AzureFirewallManagementSubnet  10.100.0.64/26   firewall management (Basic SKU)
├── GatewaySubnet                  10.100.0.128/27  VPN / ExpressRoute (designed, not deployed)
├── snet-dns-inbound               10.100.0.160/28  DNS Private Resolver inbound (switch, off)
├── snet-dns-outbound              10.100.0.176/28  DNS Private Resolver outbound (reserved)
└── (AzureBastionSubnet            10.100.1.0/26    reserved, not created)

Private DNS zones (linked to the hub):
  privatelink.blob.core.windows.net   privatelink.vaultcore.azure.net
  privatelink.azurecr.io              privatelink.postgres.database.azure.com
```

## Switches

| Variable | Default | When on | Approximate cost |
| --- | --- | --- | --- |
| `enable_firewall` | `false` | Azure Firewall Basic; landing zones route outbound and spoke-to-spoke traffic through it | ~0.40 EUR/hour plus data |
| `enable_dns_resolver` | `false` | DNS Private Resolver; spokes and on-premises use its inbound IP as DNS server | ~0.20 EUR/hour per endpoint |

With both off, the hub costs about 2 EUR a month (0.50 EUR per private DNS zone).
Switch one on for a demo with a one-line pull request, and off again afterwards.

## How landing zones use it

Landing zones read the outputs of this stack's state (read-only):

| Output | Used for |
| --- | --- |
| `hub_virtual_network_id` | Peering each spoke to the hub |
| `private_dns_zone_ids` | Private endpoints register here; with the resolver off, each spoke also gets a link to every zone |
| `dns_servers` | Spoke DNS servers (the resolver's inbound IP, or Azure DNS) |
| `firewall_private_ip` | Next hop for the spoke route table, or `null` |

See [ADR-0017](../docs/adr/0017-hand-built-hub-with-switches.md) for why the hub
is built from resources rather than the ALZ connectivity pattern module.
