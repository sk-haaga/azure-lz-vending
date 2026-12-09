# ADR-0009: Azure CNI Overlay with Cilium for AKS

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Every AKS migration landing zone gets a /23 spoke. Pods need addresses, and
installations of different customers on one cluster need network isolation.

## Options considered

1. **Azure CNI with pod IPs from the VNet** – pods are directly routable; uses many VNet addresses, so the /23 would limit the cluster.
2. **Azure CNI Overlay with the Azure data plane** – saves VNet addresses; network policy needs a separate engine.
3. **Azure CNI Overlay with Cilium** – saves VNet addresses; eBPF data plane with network policies built in; Microsoft's recommended default.
4. **kubenet** – being retired in 2028.

## Decision

Azure CNI Overlay with the Cilium data plane and Cilium network policies.
Pods use `192.168.0.0/16` and services `172.16.0.0/16`, both recorded as
reserved in `ipam/allocations.yaml`. They are never routed outside a cluster,
so every cluster reuses them.

## Consequences

- Only nodes and internal load balancers take VNet addresses: a /24 node subnet holds 250 nodes.
- Pods are not directly reachable from the VNet or on-premises; traffic comes in through internal load balancers or ingress.
- Pod traffic leaving the cluster shows the node's IP, so firewall rules match node subnets, not pods.
