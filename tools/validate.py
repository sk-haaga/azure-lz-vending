#!/usr/bin/env python3
"""Validate landing zone requests before anything is planned.

Checks, in order, with one clear message per problem:

1. JSON Schema: required fields, types, allowed values.
2. Naming and uniqueness: lz-<workload>-<env>, equal to the file name.
3. Type rules: network size, region, expiry, AKS settings, sandbox budget.
4. IP plan: the request has a range from the right pool that overlaps nothing.
5. Owner group: an Entra group object ID (looked up only where Graph access exists).
6. Approval routing: which extra reviews the request needs.

    python tools/validate.py                       # all requests
    python tools/validate.py --report report.md --labels labels.txt

Exit code 1 if any request is invalid. In GitHub Actions every problem is also
printed as an annotation on the request file.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import sys
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ipam  # noqa: E402
from lzv_common import (  # noqa: E402
    IPAM_FILE,
    REPO_ROOT,
    REQUESTS_DIR,
    SCHEMA_FILE,
    is_active,
    is_decommission,
    load_requests,
    load_yaml,
    request_name,
)

# Keep in step with allowed_locations in platform/variables.tf: the validator
# rejects what the region policy would deny, before anything is deployed.
ALLOWED_REGIONS = {"polandcentral"}

NETWORK_SIZE = {"corp": 24, "online": 24, "aks-migration": 23, "sandbox": 24}
SANDBOX_MAX_DAYS = 30
SANDBOX_MAX_BUDGET = 100
FINANCE_REVIEW_ABOVE = 500
SECURITY_REVIEW_TYPES = {"online", "aks-migration"}

# AKS capacity: the subscription's regional vCPU limit ("Total Regional
# vCPUs"; the node families allow more), and the vCPUs of each allowed size.
# Upgrades add one node, so (nodes + 1) must fit.
AKS_VCPU_QUOTA = 6
AKS_NODE_VCPUS = {"Standard_B2s_v2": 2, "Standard_D2s_v5": 2}
RESERVED_NAMESPACES = {"default", "cluster-config", "flux-system", "gatekeeper-system", "azure-arc"}
PLACEHOLDER_GROUP = "00000000-0000-0000-0000-000000000000"


def _plain(value):
    """ruamel objects to plain Python, so jsonschema sees ordinary types."""
    return json.loads(json.dumps(value, default=str))


def _rel(path: Path) -> str:
    try:
        return str(path.resolve().relative_to(REPO_ROOT)).replace("\\", "/")
    except ValueError:
        return str(path)


def schema_errors(request: dict, validator: Draft202012Validator) -> list[str]:
    data = _plain({k: v for k, v in request.items() if k != "_file"})
    messages = []
    for error in sorted(validator.iter_errors(data), key=lambda e: list(e.absolute_path)):
        where = ".".join(str(p) for p in error.absolute_path) or "(root)"
        messages.append(f"{where}: {error.message}")
    return messages


def rule_errors(request: dict, today: dt.date) -> list[str]:
    spec = request["spec"]
    name = request_name(request)
    kind = spec["type"]
    errors = []

    stem = Path(request["_file"]).stem
    if stem != name:
        errors.append(f"metadata.name '{name}' must match the file name '{stem}.yaml'")
    if not name.endswith(f"-{spec['environment']}"):
        errors.append(f"metadata.name '{name}' must end with the environment '-{spec['environment']}'")

    if spec["network"]["size"] != NETWORK_SIZE[kind]:
        errors.append(f"network.size must be {NETWORK_SIZE[kind]} for type {kind} (got {spec['network']['size']})")

    if spec["region"] not in ALLOWED_REGIONS:
        errors.append(f"region '{spec['region']}' is not allowed; use one of {sorted(ALLOWED_REGIONS)}")

    expiry = spec.get("expiry")
    if kind == "sandbox":
        if not expiry:
            errors.append("expiry is required for sandbox landing zones")
        else:
            expiry_date = dt.date.fromisoformat(str(expiry))
            if expiry_date < today:
                errors.append(f"expiry {expiry_date} is in the past")
            elif (expiry_date - today).days > SANDBOX_MAX_DAYS:
                errors.append(f"expiry {expiry_date} is more than {SANDBOX_MAX_DAYS} days ahead")
        if spec["budget"]["monthlyEur"] > SANDBOX_MAX_BUDGET:
            errors.append(f"sandbox budgets are capped at {SANDBOX_MAX_BUDGET} a month")
    elif expiry:
        errors.append("expiry is only used for sandbox landing zones; leave it empty")

    if str(spec["owner"]["entraGroupObjectId"]) == PLACEHOLDER_GROUP:
        errors.append("owner.entraGroupObjectId is still the placeholder; use your team's Entra group object ID")

    if kind == "aks-migration" and "aks" not in spec:
        errors.append("aks settings (nodeCount, nodeSize, installations) are required for type aks-migration")
    if kind != "aks-migration" and "aks" in spec:
        errors.append("aks settings are only allowed for type aks-migration")
    if kind == "aks-migration" and "aks" in spec:
        errors.extend(aks_errors(spec["aks"]))
    return errors


def aks_errors(aks: dict) -> list[str]:
    """Capacity and naming rules the schema can't express."""
    errors = []
    vcpus = AKS_NODE_VCPUS.get(aks["nodeSize"])
    if vcpus is not None:
        needed = (int(aks["nodeCount"]) + 1) * vcpus
        if needed > AKS_VCPU_QUOTA:
            errors.append(
                f"aks.nodeCount {aks['nodeCount']} of {aks['nodeSize']} needs {needed} vCPUs including the "
                f"upgrade node; the quota is {AKS_VCPU_QUOTA}"
            )
    for name in aks["installations"]:
        if name in RESERVED_NAMESPACES or name.startswith("kube-"):
            errors.append(f"aks.installations: '{name}' is a system namespace; choose another name")
    return errors


def labels_for(request: dict) -> set[str]:
    spec = request["spec"]
    labels = set()
    if spec["dataClassification"] == "confidential" or spec["type"] in SECURITY_REVIEW_TYPES:
        labels.add("needs-security")
    if spec["budget"]["monthlyEur"] > FINANCE_REVIEW_ABOVE:
        labels.add("needs-finance")
    return labels


def validate(
    requests: list[dict], plan: dict, today: dt.date, label_for: set[str] | None = None
) -> tuple[dict[str, list[str]], set[str]]:
    """Problems per request file, and the review labels the requests need.
    label_for limits the labels to those landing zones (the ones a pull request
    changes); None means all."""
    validator = Draft202012Validator(json.loads(SCHEMA_FILE.read_text(encoding="utf-8")), format_checker=FormatChecker())
    problems: dict[str, list[str]] = {}
    labels: set[str] = set()
    names: dict[str, str] = {}

    for request in requests:
        file = _rel(request["_file"])
        errors = schema_errors(request, validator)
        if not errors:
            errors = rule_errors(request, today)
            name = request_name(request)
            if name in names:
                errors.append(f"metadata.name '{name}' is already used by {names[name]}")
            names.setdefault(name, file)
            if label_for is None or name in label_for:
                if is_active(request):
                    labels |= labels_for(request)
                elif is_decommission(request):
                    labels.add("decommission")
        problems[file] = errors

    # IP plan problems are reported on the request they concern, or on the plan.
    # Requests that already failed are left out, so they get one message at a time.
    valid = [r for r in requests if not problems[_rel(r["_file"])]]
    invalid_names = {request_name(r) for r in requests if r not in valid}
    for message in ipam.check(plan, valid):
        if any(message.startswith(f"{name}:") for name in invalid_names if name):
            continue
        target = next(
            (_rel(r["_file"]) for r in requests if message.startswith(f"{request_name(r)}:")),
            _rel(IPAM_FILE),
        )
        problems.setdefault(target, []).append(message)

    # Decommissioning needs something to destroy: a landing zone that got a range.
    allocated = {a.get("name") for a in plan.get("allocations") or []}
    for request in valid:
        if is_decommission(request) and request_name(request) not in allocated:
            problems[_rel(request["_file"])].append(
                f"{request_name(request)}: nothing to decommission; this landing zone was never created"
            )
    return problems, labels


def report_markdown(problems: dict[str, list[str]], labels: set[str], requests: list[dict]) -> str:
    lines = ["### Landing zone request checks", ""]
    by_file = {_rel(r["_file"]): r for r in requests}
    for file, errors in sorted(problems.items()):
        request = by_file.get(file)
        title = request_name(request) if request else file
        if errors:
            lines.append(f"**{title}**: {len(errors)} problem(s)")
            lines.extend(f"- {error}" for error in errors)
        else:
            spec = request["spec"]
            lines.append(f"**{title}**: passed ({spec['type']}, {spec['environment']}, {spec['region']})")
        lines.append("")
    lines.append(
        "Owner groups are checked by format only: the pipeline identities have no Microsoft Graph access (ADR-0014)."
    )
    if labels:
        lines += ["", "Extra reviews needed: " + ", ".join(f"`{label}`" for label in sorted(labels))]
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--requests", type=Path, default=REQUESTS_DIR)
    parser.add_argument("--ipam", type=Path, default=IPAM_FILE)
    parser.add_argument("--report", type=Path, help="write a Markdown report here")
    parser.add_argument("--labels", type=Path, help="write the needed review labels here, one per line")
    parser.add_argument(
        "--labels-for", default=None, help="comma-separated landing zones to compute labels for (default: all)"
    )
    args = parser.parse_args(argv)

    requests = load_requests(args.requests)
    plan = load_yaml(args.ipam)
    label_for = None if args.labels_for is None else {n for n in args.labels_for.split(",") if n}
    problems, labels = validate(requests, plan, dt.date.today(), label_for)

    in_actions = os.environ.get("GITHUB_ACTIONS") == "true"
    failed = False
    for file, errors in sorted(problems.items()):
        for error in errors:
            failed = True
            print(f"::error file={file}::{error}" if in_actions else f"{file}: {error}")
    if not failed:
        print(f"{len(requests)} request(s) valid")

    if args.report:
        args.report.write_text(report_markdown(problems, labels, requests), encoding="utf-8")
    if args.labels:
        args.labels.write_text("".join(f"{label}\n" for label in sorted(labels)), encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
