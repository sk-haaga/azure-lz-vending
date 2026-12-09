"""Small builders for test requests and IP plans."""

from __future__ import annotations

import datetime as dt
from pathlib import Path

PLAN = """\
reserved:
  - name: on-premises
    cidr: 10.0.0.0/16
hub:
  cidr: 10.100.0.0/22
  subnets:
    GatewaySubnet: 10.100.0.128/27
pools:
  corp-online:
    cidr: 10.100.16.0/20
    prefix_length: 24
  aks-migration:
    cidr: 10.100.32.0/19
    prefix_length: 23
  sandbox:
    cidr: 10.200.0.0/16
    prefix_length: 24
    peered: false
# filled by the tool
allocations: []
"""

GROUP = "11111111-2222-3333-4444-555555555555"


def request_yaml(name: str = "lz-orders-dev", kind: str = "corp", **overrides) -> str:
    env = name.rsplit("-", 1)[-1]
    size = {"corp": 24, "online": 24, "aks-migration": 23, "sandbox": 24}[kind]
    values = {
        "type": kind,
        "environment": env,
        "region": "polandcentral",
        "size": size,
        "budget": 50,
        "classification": "internal",
        "expiry": "null",
        "extra": "",
    }
    if kind == "sandbox":
        values["expiry"] = (dt.date.today() + dt.timedelta(days=10)).isoformat()
    if kind == "aks-migration":
        values["extra"] = (
            f"  aks:\n    nodeCount: {overrides.pop('node_count', 1)}\n    nodeSize: Standard_B2s_v2\n"
            f"    installations:\n      - {overrides.pop('installation', 'customer-a')}\n"
        )
    group = overrides.pop("group", GROUP)
    values.update(overrides)
    return (
        "apiVersion: lzvending/v1\n"
        "kind: LandingZoneRequest\n"
        f"metadata:\n  name: {name}\n"
        "spec:\n"
        f"  type: {values['type']}\n"
        f"  environment: {values['environment']}\n"
        "  workload: orders\n"
        f"  owner:\n    team: orders-team\n    email: owner@example.com\n    entraGroupObjectId: {group}\n"
        "  costCenter: CC-1001\n"
        f"  dataClassification: {values['classification']}\n"
        f"  region: {values['region']}\n"
        f"  network:\n    size: {values['size']}\n"
        f"  budget:\n    monthlyEur: {values['budget']}\n"
        f"  expiry: {values['expiry']}\n"
        f"{values['extra']}"
    )


def write_repo(tmp_path: Path, requests: dict[str, str], plan: str = PLAN) -> tuple[Path, Path]:
    req_dir = tmp_path / "requests"
    req_dir.mkdir()
    for file_name, text in requests.items():
        (req_dir / file_name).write_text(text, encoding="utf-8")
    plan_file = tmp_path / "allocations.yaml"
    plan_file.write_text(plan, encoding="utf-8")
    return req_dir, plan_file
