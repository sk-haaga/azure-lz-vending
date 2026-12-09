"""Shared helpers for the vending tools: reading request files and the IP plan."""

from __future__ import annotations

from pathlib import Path
from typing import Any

from ruamel.yaml import YAML

REPO_ROOT = Path(__file__).resolve().parent.parent
REQUESTS_DIR = REPO_ROOT / "requests"
ARCHIVE_DIR = REQUESTS_DIR / "archive"
IPAM_FILE = REPO_ROOT / "ipam" / "allocations.yaml"
INVENTORY_FILE = REPO_ROOT / "docs" / "inventory.md"
SCHEMA_FILE = REPO_ROOT / "tools" / "schema" / "request.schema.json"

# Which spoke pool each landing zone type draws its range from.
POOL_FOR_TYPE = {
    "corp": "corp-online",
    "online": "corp-online",
    "aks-migration": "aks-migration",
    "sandbox": "sandbox",
}


def yaml_rt() -> YAML:
    """Round-trip YAML: keeps comments and key order when a file is rewritten."""
    y = YAML(typ="rt")
    y.preserve_quotes = True
    y.indent(mapping=2, sequence=4, offset=2)
    y.width = 120
    return y


def load_yaml(path: Path) -> Any:
    with path.open(encoding="utf-8") as handle:
        return yaml_rt().load(handle)


def save_yaml(data: Any, path: Path) -> None:
    with path.open("w", encoding="utf-8", newline="\n") as handle:
        yaml_rt().dump(data, handle)


def load_requests(directory: Path = REQUESTS_DIR) -> list[dict]:
    """Every request file, with its path attached as '_file'. Not recursive, so
    retired landing zones in requests/archive/ are not included."""
    requests = []
    for path in sorted(directory.glob("*.yaml")) + sorted(directory.glob("*.yml")):
        data = load_yaml(path) or {}
        data["_file"] = path
        requests.append(data)
    return requests


def request_name(request: dict) -> str | None:
    return (request.get("metadata") or {}).get("name")


def status(request: dict) -> str:
    return (request.get("spec") or {}).get("status", "active")


def is_active(request: dict) -> bool:
    return status(request) == "active"


def is_decommission(request: dict) -> bool:
    return status(request) == "decommission"
