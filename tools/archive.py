"""Retires a destroyed landing zone: moves its request to requests/archive/
with the date and the released range, frees the range in the IP plan, and
regenerates the inventory. The apply pipeline runs it after a successful
destroy; it refuses a landing zone that isn't marked for decommissioning.

    python tools/archive.py lz-scratch-dev
"""

from __future__ import annotations

import argparse
import datetime as dt
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import inventory  # noqa: E402
import ipam  # noqa: E402
from lzv_common import (  # noqa: E402
    ARCHIVE_DIR,
    INVENTORY_FILE,
    IPAM_FILE,
    REQUESTS_DIR,
    is_decommission,
    load_requests,
    load_yaml,
    request_name,
    save_yaml,
)


class ArchiveError(Exception):
    pass


def archive(name: str, requests_dir: Path, ipam_file: Path, inventory_file: Path, today: str) -> Path:
    request = next((r for r in load_requests(requests_dir) if request_name(r) == name), None)
    if request is None:
        raise ArchiveError(f"{name}: no request file in {requests_dir}")
    if not is_decommission(request):
        raise ArchiveError(f"{name}: status is not 'decommission'; refusing to archive a live landing zone")

    plan = load_yaml(ipam_file)
    released = ipam.release(plan, name)
    save_yaml(plan, ipam_file)

    source = Path(request.pop("_file"))
    request["metadata"]["decommissionedOn"] = today
    request["metadata"]["releasedRange"] = released["cidr"] if released else None
    request["spec"]["status"] = "decommissioned"
    archive_dir = requests_dir / ARCHIVE_DIR.name
    archive_dir.mkdir(exist_ok=True)
    target = archive_dir / source.name
    save_yaml(request, target)
    source.unlink()

    inventory_file.parent.mkdir(parents=True, exist_ok=True)
    inventory_file.write_text(inventory.build(requests_dir, ipam_file), encoding="utf-8", newline="\n")
    return target


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("name")
    parser.add_argument("--requests", type=Path, default=REQUESTS_DIR)
    parser.add_argument("--ipam", type=Path, default=IPAM_FILE)
    parser.add_argument("--inventory", type=Path, default=INVENTORY_FILE)
    args = parser.parse_args(argv)
    try:
        target = archive(args.name, args.requests, args.ipam, args.inventory, dt.date.today().isoformat())
    except ArchiveError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print(f"archived {args.name} to {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
