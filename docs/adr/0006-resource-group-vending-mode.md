# ADR-0006: Resource group vending mode for the demo

- **Status:** Accepted
- **Date:** 2026-12-09

## Context

Production vending creates a new subscription per landing zone (subscription
alias, which needs an Enterprise Agreement or Microsoft Customer Agreement
billing role) or assigns one from a pre-created pool. The demo runs on a single
Azure for Students subscription, which cannot create or hold other
subscriptions.

## Options considered

1. **Subscription alias mode** – the production pattern; impossible without a billing role.
2. **Subscription pool mode** – realistic; needs several pre-created subscriptions.
3. **Resource group mode** – each landing zone is a set of resource groups, a spoke network and role assignments inside one subscription.

## Decision

Use resource group mode for the demo. Pool and alias modes stay a design: the
vending module can create or adopt subscriptions, but this repository switches
that off (`subscription_alias_enabled = false`) and has no setting to select a
mode.

Corrected on 2026-12-27: this record used to say that the code already had a
`vending_mode` setting. The decision itself has not changed.

## Consequences

- All landing zones share one subscription, which sits under the Landing zones management group.
- Type-specific policies (Corp, AKS migration) are assigned to each landing zone's resource groups by the vending pipeline instead of being inherited from the Corp or AKS migration management groups.
- Subscription-level limits (quotas, budget) are shared; per-landing-zone budgets are set at resource group scope.
