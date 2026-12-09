import ipaddress

import ipam
from helpers import request_yaml, write_repo
from lzv_common import load_requests, load_yaml


def allocate_files(tmp_path, requests):
    req_dir, plan_file = write_repo(tmp_path, requests)
    assert ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"]) == 0
    return req_dir, plan_file, load_yaml(plan_file)


def test_first_corp_request_gets_first_slash24_of_its_pool(tmp_path):
    _, _, plan = allocate_files(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    assert [(a["name"], a["cidr"], a["pool"]) for a in plan["allocations"]] == [
        ("lz-orders-dev", "10.100.16.0/24", "corp-online")
    ]


def test_aks_request_gets_a_slash23_from_the_aks_pool(tmp_path):
    _, _, plan = allocate_files(tmp_path, {"lz-cust-a-prod.yaml": request_yaml("lz-cust-a-prod", "aks-migration")})
    assert plan["allocations"][0]["cidr"] == "10.100.32.0/23"


def test_allocation_is_stable_and_skips_used_ranges(tmp_path):
    req_dir, plan_file, _ = allocate_files(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    (req_dir / "lz-billing-dev.yaml").write_text(request_yaml("lz-billing-dev"), encoding="utf-8")
    assert ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"]) == 0
    plan = load_yaml(plan_file)
    assert {a["name"]: a["cidr"] for a in plan["allocations"]} == {
        "lz-orders-dev": "10.100.16.0/24",
        "lz-billing-dev": "10.100.17.0/24",
    }


def test_rewrite_keeps_comments(tmp_path):
    _, plan_file, _ = allocate_files(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    assert "# filled by the tool" in plan_file.read_text(encoding="utf-8")


def test_decommissioned_requests_get_no_range(tmp_path):
    text = request_yaml().replace("spec:\n", "spec:\n  status: decommission\n")
    _, _, plan = allocate_files(tmp_path, {"lz-orders-dev.yaml": text})
    assert len(plan["allocations"]) == 0


def test_full_pool_is_reported(tmp_path):
    req_dir, plan_file = write_repo(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    plan = load_yaml(plan_file)
    plan["pools"]["corp-online"]["cidr"] = "10.100.16.0/24"
    plan["allocations"] = [{"name": "lz-other-dev", "type": "corp", "pool": "corp-online", "cidr": "10.100.16.0/24"}]
    try:
        ipam.allocate(plan, load_requests(req_dir), "2026-12-09")
    except ipam.IpamError as exc:
        assert "no free /24" in str(exc)
    else:
        raise AssertionError("expected IpamError")


def test_check_finds_overlap_with_on_premises(tmp_path):
    req_dir, plan_file = write_repo(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    plan = load_yaml(plan_file)
    plan["allocations"] = [{"name": "lz-orders-dev", "type": "corp", "pool": "corp-online", "cidr": "10.0.1.0/24"}]
    errors = ipam.check(plan, load_requests(req_dir))
    assert any("outside its pool" in e for e in errors)
    assert any("overlaps reserved on-premises" in e for e in errors)


def test_check_reports_missing_allocation_and_type_change(tmp_path):
    req_dir, plan_file = write_repo(
        tmp_path,
        {"lz-orders-dev.yaml": request_yaml(), "lz-web-dev.yaml": request_yaml("lz-web-dev", "online")},
    )
    plan = load_yaml(plan_file)
    plan["allocations"] = [{"name": "lz-web-dev", "type": "corp", "pool": "corp-online", "cidr": "10.100.16.0/24"}]
    errors = ipam.check(plan, load_requests(req_dir))
    assert any(e.startswith("lz-orders-dev: no IP range allocated") for e in errors)
    assert any(e.startswith("lz-web-dev: the range was allocated for type 'corp'") for e in errors)


def test_check_on_the_real_plan_has_no_hub_problems():
    from lzv_common import IPAM_FILE

    plan = load_yaml(IPAM_FILE)
    errors = [e for e in ipam.check(plan, []) if "has a range but no request" not in e]
    assert errors == []
    for name, cidr in plan["hub"]["subnets"].items():
        assert ipaddress.ip_network(cidr).subnet_of(ipaddress.ip_network(plan["hub"]["cidr"])), name


def test_malformed_request_is_skipped_not_crashed(tmp_path):
    broken = "apiVersion: lzvending/v1\nkind: LandingZoneRequest\nmetadata:\n  name: lz-broken-dev\nspec: {}\n"
    _, _, plan = allocate_files(tmp_path, {"lz-broken-dev.yaml": broken, "lz-orders-dev.yaml": request_yaml()})
    assert [a["name"] for a in plan["allocations"]] == ["lz-orders-dev"]
