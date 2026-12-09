"""Decommissioning, archiving, inventory and requests from issues."""

from __future__ import annotations

import datetime as dt

import archive
import inventory
import ipam
import pytest
import request_from_issue as rfi
import validate
from helpers import GROUP, PLAN, request_yaml
from lzv_common import load_requests, load_yaml


def write_repo(tmp_path, requests):
    req_dir = tmp_path / "requests"
    req_dir.mkdir()
    for file, text in requests.items():
        (req_dir / file).write_text(text, encoding="utf-8")
    plan_file = tmp_path / "allocations.yaml"
    plan_file.write_text(PLAN, encoding="utf-8")
    return req_dir, plan_file


def decommission(text: str) -> str:
    return text.replace("spec:\n", "spec:\n  status: decommission\n", 1)


def test_release_frees_the_range_for_reuse(tmp_path):
    req_dir, plan_file = write_repo(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    plan = load_yaml(plan_file)
    assert ipam.release(plan, "lz-orders-dev")["cidr"] == "10.100.16.0/24"
    assert ipam.release(plan, "lz-orders-dev") is None
    assert str(ipam.next_free(plan, "corp-online", 24)) == "10.100.16.0/24"


def test_release_refuses_an_active_landing_zone(tmp_path):
    req_dir, plan_file = write_repo(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    assert ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "release", "lz-orders-dev"]) == 1
    assert load_yaml(plan_file)["allocations"][0]["name"] == "lz-orders-dev"


def test_decommission_is_valid_only_for_an_existing_landing_zone(tmp_path):
    (tmp_path / "never").mkdir()
    req_dir, plan_file = write_repo(tmp_path / "never", {"lz-orders-dev.yaml": decommission(request_yaml())})
    problems, _ = validate.validate(load_requests(req_dir), load_yaml(plan_file), dt.date.today())
    assert any("nothing to decommission" in e for e in sum(problems.values(), []))

    (tmp_path / "existing").mkdir()
    req_dir, plan_file = write_repo(tmp_path / "existing", {"lz-orders-dev.yaml": request_yaml()})
    ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    (req_dir / "lz-orders-dev.yaml").write_text(decommission(request_yaml()), encoding="utf-8")
    problems, labels = validate.validate(load_requests(req_dir), load_yaml(plan_file), dt.date.today())
    assert sum(problems.values(), []) == []
    assert labels == {"decommission"}


def test_archive_moves_the_request_releases_the_range_and_updates_the_inventory(tmp_path):
    req_dir, plan_file = write_repo(
        tmp_path, {"lz-orders-dev.yaml": request_yaml(), "lz-billing-dev.yaml": request_yaml("lz-billing-dev")}
    )
    ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    (req_dir / "lz-orders-dev.yaml").write_text(decommission(request_yaml()), encoding="utf-8")
    inventory_file = tmp_path / "docs" / "inventory.md"

    target = archive.archive("lz-orders-dev", req_dir, plan_file, inventory_file, "2026-12-10")

    assert not (req_dir / "lz-orders-dev.yaml").exists()
    archived = load_yaml(target)
    assert archived["spec"]["status"] == "decommissioned"
    assert archived["metadata"]["decommissionedOn"] == "2026-12-10"
    assert archived["metadata"]["releasedRange"] == "10.100.17.0/24"
    assert [a["name"] for a in load_yaml(plan_file)["allocations"]] == ["lz-billing-dev"]
    text = inventory_file.read_text(encoding="utf-8")
    assert "| `lz-billing-dev` | corp |" in text
    assert "| `lz-orders-dev` | corp | orders-team | `10.100.17.0/24` | 2026-12-10 |" in text


def test_archive_refuses_a_live_landing_zone(tmp_path):
    req_dir, plan_file = write_repo(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    with pytest.raises(archive.ArchiveError, match="refusing"):
        archive.archive("lz-orders-dev", req_dir, plan_file, tmp_path / "inventory.md", "2026-12-10")
    assert (req_dir / "lz-orders-dev.yaml").exists()


def test_inventory_lists_ranges_and_notes(tmp_path):
    req_dir, plan_file = write_repo(
        tmp_path,
        {
            "lz-orders-dev.yaml": request_yaml(),
            "lz-legacy-dev.yaml": request_yaml("lz-legacy-dev", "aks-migration"),
            "lz-play-dev.yaml": request_yaml("lz-play-dev", "sandbox"),
        },
    )
    ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    text = inventory.build(req_dir, plan_file)
    assert "| `lz-legacy-dev` | aks-migration | dev | orders-team | CC-1001 | `10.100.32.0/23` |" in text
    assert "AKS 1 × Standard_B2s_v2; installations: customer-a" in text
    assert "| `lz-play-dev` | sandbox |" in text and "expires " in text
    assert "3 landing zone(s), 3 active." in text
    assert "_none yet_" in text


ISSUE_BODY = """### Short name

scratch

### Landing zone type

sandbox

### Environment

dev

### Workload

scratch-test

### Owning team

orders-team

### Team email

team@example.com

### Owner group object ID

{group}

### Cost center

CC-1001

### Data classification

internal

### Monthly budget (EUR)

20

### Expiry (sandbox only)

{expiry}

### Pipeline OIDC subject (optional)

_No response_

### AKS: customer installations

_No response_
"""


def issue_body(**changes) -> str:
    values = {"group": GROUP, "expiry": (dt.date.today() + dt.timedelta(days=7)).isoformat()}
    values.update(changes)
    return ISSUE_BODY.format(**values)


def test_issue_form_becomes_a_valid_request(tmp_path):
    name, text = rfi.build_request(rfi.parse_body(issue_body()), issue=21, author="someone")
    assert name == "lz-scratch-dev"
    assert "# Requested through issue #21 by someone." in text
    req_dir, plan_file = write_repo(tmp_path, {f"{name}.yaml": text})
    ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    problems, _ = validate.validate(load_requests(req_dir), load_yaml(plan_file), dt.date.today())
    assert sum(problems.values(), []) == []
    assert load_yaml(plan_file)["allocations"][0]["cidr"] == "10.200.0.0/24"


def test_issue_form_values_cannot_inject_yaml_or_paths():
    body = issue_body().replace("scratch-test", 'x"\\n  type: corp')
    name, text = rfi.build_request(rfi.parse_body(body), issue=1, author="a")
    assert "  type: sandbox\n" in text and text.count("\n  type:") == 1
    with pytest.raises(rfi.RequestError, match="Short name"):
        rfi.build_request(rfi.parse_body(issue_body().replace("\nscratch\n", "\n../../etc\n")), issue=1, author="a")


def test_issue_form_reports_every_missing_field():
    body = issue_body().replace("\n20\n", "\ntwenty\n").replace("\norders-team\n", "\n_No response_\n")
    with pytest.raises(rfi.RequestError) as caught:
        rfi.build_request(rfi.parse_body(body), issue=1, author="a")
    assert "'Owning team' is required" in caught.value.problems
    assert "'Monthly budget (EUR)' must be a whole number" in caught.value.problems


def test_issue_form_for_aks_needs_installations():
    body = issue_body().replace("\nsandbox\n", "\naks-migration\n")
    with pytest.raises(rfi.RequestError, match="customer installations"):
        rfi.build_request(rfi.parse_body(body), issue=1, author="a")
    body = body.replace("### AKS: customer installations\n\n_No response_", "### AKS: customer installations\n\ncustomer-a, customer-b")
    name, text = rfi.build_request(rfi.parse_body(body), issue=1, author="a")
    assert '      - "customer-a"\n      - "customer-b"\n' in text and "    size: 23" in text


def test_expiry_lists_only_overdue_active_sandboxes(tmp_path):
    import expiry

    soon = (dt.date.today() + dt.timedelta(days=10)).isoformat()
    req_dir, _ = write_repo(
        tmp_path,
        {
            "lz-play-dev.yaml": request_yaml("lz-play-dev", "sandbox"),
            "lz-gone-dev.yaml": decommission(request_yaml("lz-gone-dev", "sandbox")),
            "lz-orders-dev.yaml": request_yaml(),
        },
    )
    later = dt.date.fromisoformat(soon) + dt.timedelta(days=3)
    found = expiry.expired(load_requests(req_dir), later)
    assert [e["name"] for e in found] == ["lz-play-dev"]
    assert found[0]["daysOver"] == 3
    assert expiry.expired(load_requests(req_dir), dt.date.today()) == []


def test_issue_form_never_overwrites_an_existing_request(tmp_path):
    body_file = tmp_path / "issue.md"
    body_file.write_text(issue_body(), encoding="utf-8")
    out = tmp_path / "requests"
    out.mkdir()
    args = ["--body-file", str(body_file), "--issue", "5", "--author", "a", "--out-dir", str(out)]
    assert rfi.main(args) == 0
    (out / "lz-scratch-dev.yaml").write_text("kept", encoding="utf-8")
    assert rfi.main(args) == 1
    assert (out / "lz-scratch-dev.yaml").read_text(encoding="utf-8") == "kept"


def test_labels_only_for_the_changed_landing_zones(tmp_path):
    req_dir, plan_file = write_repo(
        tmp_path,
        {"lz-legacy-dev.yaml": request_yaml("lz-legacy-dev", "aks-migration"), "lz-orders-dev.yaml": request_yaml()},
    )
    ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    requests, plan = load_requests(req_dir), load_yaml(plan_file)
    assert validate.validate(requests, plan, dt.date.today())[1] == {"needs-security"}
    assert validate.validate(requests, plan, dt.date.today(), {"lz-orders-dev"})[1] == set()
    assert validate.validate(requests, plan, dt.date.today(), set())[1] == set()


def test_issue_form_passes_githubs_checks_and_matches_the_parser():
    # GitHub shows a blank issue instead of an invalid form, without an error.
    # Rules from "Common validation errors when creating issue forms".
    import pathlib
    import re

    form_file = pathlib.Path(__file__).parents[2] / ".github/ISSUE_TEMPLATE/landing-zone-request.yml"
    form = load_yaml(form_file)
    fields = [element for element in form["body"] if element["type"] != "markdown"]
    ids = [element["id"] for element in fields]
    labels = [element["attributes"]["label"] for element in fields]
    assert len(set(ids)) == len(ids) and all(re.fullmatch(r"[A-Za-z0-9_-]+", i) for i in ids)
    assert len(set(labels)) == len(labels)
    for element in fields:
        if element["type"] == "dropdown":
            options = element["attributes"]["options"]
            assert all(isinstance(option, str) for option in options), "quote numbers and yes/no"
            assert len(set(options)) == len(options)
            assert "none" not in [option.lower() for option in options], "GitHub reserves None"
    assert set(labels) == set(rfi.FIELDS)
