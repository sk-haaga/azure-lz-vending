"""Turns a landing zone request issue (the issue form in
.github/ISSUE_TEMPLATE/landing-zone-request.yml) into a request file.

The issue body is untrusted text: values are parsed by field, checked for
their shape before they become a file name or YAML, and the file then goes
through the same validation and review as a hand-written request.

    python tools/request_from_issue.py --body-file issue.md --issue 21 --author someone
    prints the landing zone name, writes requests/<name>.yaml
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from lzv_common import REQUESTS_DIR  # noqa: E402
from validate import NETWORK_SIZE  # noqa: E402

# Issue form labels, as GitHub writes them into the body as "### <label>".
FIELDS = {
    "Short name": "short",
    "Landing zone type": "type",
    "Environment": "environment",
    "Workload": "workload",
    "Owning team": "team",
    "Team email": "email",
    "Owner group object ID": "group",
    "Cost center": "cost_center",
    "Data classification": "classification",
    "Monthly budget (EUR)": "budget",
    "Expiry (sandbox only)": "expiry",
    "Pipeline OIDC subject (optional)": "github_subject",
    "AKS: customer installations": "installations",
    "AKS: nodes": "node_count",
    "AKS: node size": "node_size",
    "AKS: database": "database",
}
NO_RESPONSE = "_No response_"
SLUG = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*$")


class RequestError(Exception):
    def __init__(self, problems: list[str]):
        super().__init__("; ".join(problems))
        self.problems = problems


def parse_body(body: str) -> dict[str, str | None]:
    """Field values by key; None for fields left empty."""
    values: dict[str, str | None] = {}
    current = None
    lines: list[str] = []

    def flush():
        if current is not None:
            text = "\n".join(lines).strip()
            values[current] = None if text in ("", NO_RESPONSE) else text

    for line in body.replace("\r\n", "\n").split("\n"):
        heading = re.match(r"^###\s+(.+?)\s*$", line)
        if heading:
            flush()
            current = FIELDS.get(heading.group(1))
            lines = []
        elif current is not None:
            lines.append(line)
    flush()
    return values


def _q(value: str) -> str:
    """A YAML-safe scalar: JSON strings are valid YAML and can't break out."""
    return json.dumps(value, ensure_ascii=False)


def build_request(values: dict[str, str | None], issue: int, author: str) -> tuple[str, str]:
    """Returns (name, YAML text). Raises RequestError with every problem found."""
    problems = []

    def need(key: str, label: str) -> str:
        value = values.get(key)
        if not value:
            problems.append(f"'{label}' is required")
            return ""
        return value

    short = need("short", "Short name")
    kind = need("type", "Landing zone type")
    env = need("environment", "Environment")
    if short and not SLUG.match(short):
        problems.append("'Short name' may contain only lowercase letters, digits and single hyphens")
    if kind and kind not in NETWORK_SIZE:
        problems.append(f"'Landing zone type' must be one of {', '.join(NETWORK_SIZE)}")
    if env and env not in ("dev", "test", "prod"):
        problems.append("'Environment' must be dev, test or prod")

    budget_text = need("budget", "Monthly budget (EUR)")
    budget = None
    if budget_text:
        try:
            budget = int(budget_text)
        except ValueError:
            problems.append("'Monthly budget (EUR)' must be a whole number")

    fields = {
        "workload": need("workload", "Workload"),
        "team": need("team", "Owning team"),
        "email": need("email", "Team email"),
        "group": need("group", "Owner group object ID"),
        "cost_center": need("cost_center", "Cost center"),
        "classification": need("classification", "Data classification"),
    }

    aks_lines = ""
    if kind == "aks-migration":
        installations = [i.strip() for i in (values.get("installations") or "").split(",") if i.strip()]
        if not installations:
            problems.append("'AKS: customer installations' is required for aks-migration")
        bad = [i for i in installations if not SLUG.match(i)]
        if bad:
            problems.append(f"installation names must be lowercase letters, digits and hyphens: {', '.join(bad)}")
        node_count = values.get("node_count") or "2"
        if node_count not in ("1", "2", "3"):
            problems.append("'AKS: nodes' must be 1, 2 or 3")
        aks_lines = (
            "  aks:\n"
            f"    nodeCount: {node_count}\n"
            f"    nodeSize: {_q(values.get('node_size') or 'Standard_B2s_v2')}\n"
            f"    database: {_q(values.get('database') or 'none')}\n"
            "    installations:\n" + "".join(f"      - {_q(i)}\n" for i in installations)
        )

    if problems:
        raise RequestError(problems)

    name = f"lz-{short}-{env}"
    expiry = values.get("expiry")
    subject = values.get("github_subject")
    text = (
        f"# Requested through issue #{issue} by {author}.\n"
        "apiVersion: lzvending/v1\n"
        "kind: LandingZoneRequest\n"
        "metadata:\n"
        f"  name: {name}\n"
        "spec:\n"
        f"  type: {kind}\n"
        f"  environment: {env}\n"
        f"  workload: {_q(fields['workload'])}\n"
        "  owner:\n"
        f"    team: {_q(fields['team'])}\n"
        f"    email: {_q(fields['email'])}\n"
        f"    entraGroupObjectId: {_q(fields['group'])}\n"
        f"  costCenter: {_q(fields['cost_center'])}\n"
        f"  dataClassification: {_q(fields['classification'])}\n"
        "  region: polandcentral\n"
        "  network:\n"
        f"    size: {NETWORK_SIZE[kind]}                     # the range itself is allocated by tools/ipam.py\n"
        "  budget:\n"
        f"    monthlyEur: {budget}\n"
        f"  expiry: {_q(expiry) if expiry else 'null'}\n"
        + (f"  deployment:\n    githubSubject: {_q(subject)}\n" if subject else "")
        + aks_lines
    )
    return name, text


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--body-file", type=Path, required=True)
    parser.add_argument("--issue", type=int, required=True)
    parser.add_argument("--author", required=True)
    parser.add_argument("--out-dir", type=Path, default=REQUESTS_DIR)
    args = parser.parse_args(argv)

    values = parse_body(args.body_file.read_text(encoding="utf-8"))
    try:
        name, text = build_request(values, args.issue, args.author)
    except RequestError as exc:
        for problem in exc.problems:
            print(problem, file=sys.stderr)
        return 1
    target = args.out_dir / f"{name}.yaml"
    if target.exists():
        print(f"{name} already exists; changes to an existing landing zone go through a pull request", file=sys.stderr)
        return 1
    target.write_text(text, encoding="utf-8", newline="\n")
    print(name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
