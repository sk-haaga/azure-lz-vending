#!/usr/bin/env python3
"""IP address management for landing zones (ADR-0010).

ipam/allocations.yaml is the single source of truth for every address range.
This tool gives each active landing zone request a spoke range from the pool
of its type, and checks that the whole plan is consistent.

    python tools/ipam.py allocate   # give new requests a range (rewrites the file)
    python tools/ipam.py check      # fail if anything overlaps or is missing
    python tools/ipam.py show NAME  # print the range of one landing zone

Two pull requests that allocate at the same time change the same lines of the
file, so Git reports a conflict and the second one is rebased and allocated
again: the merge itself works as the lock.
"""

from __future__ import annotations

import argparse
import datetime as dt
import ipaddress
import sys
from pathlib import Path

from ruamel.yaml.comments import CommentedMap, CommentedSeq

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lzv_common import (  # noqa: E402
    IPAM_FILE,
    POOL_FOR_TYPE,
    REQUESTS_DIR,
    is_active,
    load_requests,
    load_yaml,
    request_name,
    save_yaml,
)

Network = ipaddress.IPv4Network


class IpamError(Exception):
    """The plan cannot satisfy a request."""


def _net(cidr: str) -> Network:
    return ipaddress.ip_network(str(cidr), strict=True)


def fixed_ranges(plan: dict) -> list[tuple[str, Network]]:
    """Ranges that never move: reserved ranges and the hub."""
    ranges = [(f"reserved {r['name']}", _net(r["cidr"])) for r in plan.get("reserved") or []]
    ranges.append(("hub", _net(plan["hub"]["cidr"])))
    return ranges


def allocated_ranges(plan: dict) -> list[tuple[str, Network]]:
    return [(a["name"], _net(a["cidr"])) for a in plan.get("allocations") or []]


def next_free(plan: dict, pool_name: str, prefix_length: int) -> Network:
    """First range of the requested size in the pool that overlaps nothing."""
    pools = plan.get("pools") or {}
    if pool_name not in pools:
        raise IpamError(f"pool '{pool_name}' is not defined in the IP plan")
    pool = _net(pools[pool_name]["cidr"])
    if prefix_length < pool.prefixlen:
        raise IpamError(f"a /{prefix_length} does not fit in pool {pool_name} ({pool})")
    used = [net for _, net in fixed_ranges(plan) + allocated_ranges(plan)]
    for candidate in pool.subnets(new_prefix=prefix_length):
        if not any(candidate.overlaps(net) for net in used):
            return candidate
    raise IpamError(f"pool {pool_name} ({pool}) has no free /{prefix_length} left")


def allocate(plan: dict, requests: list[dict], today: str) -> list[dict]:
    """Give every active request without a range one. Returns the new entries."""
    allocations = plan.get("allocations")
    if not isinstance(allocations, list) or not allocations:
        # Replace the empty flow-style list "[]" with a block-style list.
        allocations = CommentedSeq()
        plan["allocations"] = allocations
    existing = {a["name"] for a in allocations}
    added = []
    for request in sorted(requests, key=lambda r: request_name(r) or ""):
        name = request_name(request)
        if not name or not is_active(request) or name in existing:
            continue
        try:
            spec = request["spec"]
            pool_name = POOL_FOR_TYPE[spec["type"]]
            size = int(spec["network"]["size"])
        except (KeyError, TypeError, ValueError):
            # Not a well-formed request; validate.py reports why. No range for it.
            continue
        cidr = next_free(plan, pool_name, size)
        entry = CommentedMap()
        entry["name"] = name
        entry["type"] = spec["type"]
        entry["pool"] = pool_name
        entry["cidr"] = str(cidr)
        entry["allocatedOn"] = today
        allocations.append(entry)
        existing.add(name)
        added.append(entry)
    return added


def release(plan: dict, name: str) -> dict | None:
    """Remove a landing zone's range from the plan, so the pool can reuse it.
    Returns the released entry, or None if it had none."""
    allocations = plan.get("allocations") or []
    for index, entry in enumerate(allocations):
        if entry.get("name") == name:
            del allocations[index]
            return entry
    return None


def check(plan: dict, requests: list[dict]) -> list[str]:
    """Every problem with the plan, as readable messages. Empty means valid."""
    errors: list[str] = []
    pools = {name: _net(pool["cidr"]) for name, pool in (plan.get("pools") or {}).items()}
    fixed = fixed_ranges(plan)

    hub = _net(plan["hub"]["cidr"])
    subnets = {**(plan["hub"].get("subnets") or {}), **(plan["hub"].get("reserved_subnets") or {})}
    hub_subnets = [(name, _net(cidr)) for name, cidr in subnets.items()]
    for name, net in hub_subnets:
        if not net.subnet_of(hub):
            errors.append(f"hub subnet {name} {net} is outside the hub {hub}")
    for i, (name_a, net_a) in enumerate(hub_subnets):
        for name_b, net_b in hub_subnets[i + 1:]:
            if net_a.overlaps(net_b):
                errors.append(f"hub subnets {name_a} {net_a} and {name_b} {net_b} overlap")

    names_seen: set[str] = set()
    allocated = []
    for entry in plan.get("allocations") or []:
        name = entry.get("name")
        if name in names_seen:
            errors.append(f"{name}: allocated twice")
        names_seen.add(name)
        try:
            net = _net(entry["cidr"])
        except (KeyError, ValueError) as exc:
            errors.append(f"{name}: invalid range ({exc})")
            continue
        pool = pools.get(entry.get("pool"))
        if pool is None:
            errors.append(f"{name}: unknown pool '{entry.get('pool')}'")
        elif not net.subnet_of(pool):
            errors.append(f"{name}: {net} is outside its pool {entry.get('pool')} ({pool})")
        for label, other in fixed:
            if net.overlaps(other):
                errors.append(f"{name}: {net} overlaps {label} ({other})")
        allocated.append((name, net))

    for i, (name_a, net_a) in enumerate(allocated):
        for name_b, net_b in allocated[i + 1:]:
            if net_a.overlaps(net_b):
                errors.append(f"{name_a} ({net_a}) overlaps {name_b} ({net_b})")

    by_name = {a["name"]: a for a in plan.get("allocations") or []}
    request_names = set()
    for request in requests:
        name = request_name(request)
        if not name:
            continue
        request_names.add(name)
        entry = by_name.get(name)
        spec = request.get("spec") or {}
        if not is_active(request):
            continue
        if entry is None:
            errors.append(f"{name}: no IP range allocated yet (run: python tools/ipam.py allocate)")
            continue
        if entry.get("type") != spec.get("type"):
            errors.append(
                f"{name}: the range was allocated for type '{entry.get('type')}', the request now says "
                f"'{spec.get('type')}'. Changing type needs a new landing zone."
            )
        size = (spec.get("network") or {}).get("size")
        if size is not None and _net(entry["cidr"]).prefixlen != int(size):
            errors.append(f"{name}: allocated {entry['cidr']} but the request asks for a /{size}")

    for name in by_name:
        if name not in request_names:
            errors.append(f"{name}: has a range but no request file (release it when the landing zone is destroyed)")
    return errors


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--file", type=Path, default=IPAM_FILE, help="IP plan file")
    parser.add_argument("--requests", type=Path, default=REQUESTS_DIR, help="request directory")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("allocate", help="give new requests a range")
    sub.add_parser("check", help="validate the whole plan")
    show = sub.add_parser("show", help="print the range of one landing zone")
    show.add_argument("name")
    rel = sub.add_parser("release", help="free the range of a destroyed landing zone")
    rel.add_argument("name")
    args = parser.parse_args(argv)

    plan = load_yaml(args.file)
    requests = load_requests(args.requests)

    if args.command == "show":
        for entry in plan.get("allocations") or []:
            if entry["name"] == args.name:
                print(entry["cidr"])
                return 0
        print(f"{args.name}: no range allocated", file=sys.stderr)
        return 1

    if args.command == "release":
        if any(request_name(r) == args.name and is_active(r) for r in requests):
            print(f"error: {args.name} is still active; set status: decommission and destroy it first", file=sys.stderr)
            return 1
        entry = release(plan, args.name)
        if entry is None:
            print(f"{args.name}: no range to release")
            return 0
        save_yaml(plan, args.file)
        print(f"released {entry['cidr']} from {args.name}")
        return 0

    if args.command == "allocate":
        try:
            added = allocate(plan, requests, dt.date.today().isoformat())
        except IpamError as exc:
            print(f"error: {exc}", file=sys.stderr)
            return 1
        if added:
            save_yaml(plan, args.file)
            for entry in added:
                print(f"allocated {entry['cidr']} to {entry['name']} from pool {entry['pool']}")
        else:
            print("nothing to allocate")
        return 0

    errors = check(plan, requests)
    for error in errors:
        print(f"error: {error}", file=sys.stderr)
    if not errors:
        print("IP plan is consistent")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
