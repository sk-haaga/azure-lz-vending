"""Lists sandbox landing zones whose expiry date has passed and that are
still active, as JSON lines. The nightly lifecycle workflow opens an issue for
each, asking the owner to decommission it (or extend it by pull request).

    python tools/expiry.py
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lzv_common import REQUESTS_DIR, is_active, load_requests, request_name  # noqa: E402


def expired(requests: list[dict], today: dt.date) -> list[dict]:
    found = []
    for request in requests:
        spec = request.get("spec") or {}
        if spec.get("type") != "sandbox" or not is_active(request) or not spec.get("expiry"):
            continue
        expiry = dt.date.fromisoformat(str(spec["expiry"]))
        if expiry < today:
            found.append(
                {
                    "name": request_name(request),
                    "expiry": expiry.isoformat(),
                    "daysOver": (today - expiry).days,
                    "team": (spec.get("owner") or {}).get("team"),
                    "email": (spec.get("owner") or {}).get("email"),
                }
            )
    return sorted(found, key=lambda e: e["name"])


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--requests", type=Path, default=REQUESTS_DIR)
    parser.add_argument("--today", type=dt.date.fromisoformat, default=dt.date.today())
    args = parser.parse_args(argv)
    for entry in expired(load_requests(args.requests), args.today):
        print(json.dumps(entry))
    return 0


if __name__ == "__main__":
    sys.exit(main())
