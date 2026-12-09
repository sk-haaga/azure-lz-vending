import datetime as dt

import validate
from helpers import request_yaml, write_repo
from lzv_common import load_requests, load_yaml

import ipam


def run(tmp_path, requests, allocate=True):
    req_dir, plan_file = write_repo(tmp_path, requests)
    if allocate:
        ipam.main(["--file", str(plan_file), "--requests", str(req_dir), "allocate"])
    problems, labels = validate.validate(load_requests(req_dir), load_yaml(plan_file), dt.date.today())
    return problems, labels


def only(problems):
    return [e for errors in problems.values() for e in errors]


def test_valid_corp_request_passes(tmp_path):
    problems, labels = run(tmp_path, {"lz-orders-dev.yaml": request_yaml()})
    assert only(problems) == []
    assert labels == set()


def test_schema_error_names_the_field(tmp_path):
    problems, _ = run(tmp_path, {"lz-orders-dev.yaml": request_yaml(type="database")}, allocate=False)
    assert any(e.startswith("spec.type:") for e in only(problems))


def test_name_must_match_file(tmp_path):
    problems, _ = run(tmp_path, {"lz-wrong-dev.yaml": request_yaml()})
    assert any("must match the file name" in e for e in only(problems))


def test_wrong_network_size_for_type(tmp_path):
    problems, _ = run(tmp_path, {"lz-cust-a-prod.yaml": request_yaml("lz-cust-a-prod", "aks-migration", size=24)})
    assert any("network.size must be 23" in e for e in only(problems))


def test_region_outside_policy_is_rejected(tmp_path):
    problems, _ = run(tmp_path, {"lz-orders-dev.yaml": request_yaml(region="francecentral")})
    assert any("region 'francecentral' is not allowed" in e for e in only(problems))


def test_sandbox_needs_near_expiry_and_small_budget(tmp_path):
    far = (dt.date.today() + dt.timedelta(days=90)).isoformat()
    problems, _ = run(tmp_path, {"lz-play-dev.yaml": request_yaml("lz-play-dev", "sandbox", expiry=far, budget=150)})
    messages = only(problems)
    assert any("more than 30 days ahead" in e for e in messages)
    assert any("capped at 100" in e for e in messages)


def test_missing_allocation_is_reported_on_the_request(tmp_path):
    problems, _ = run(tmp_path, {"lz-orders-dev.yaml": request_yaml()}, allocate=False)
    [(file, errors)] = [(f, e) for f, e in problems.items() if e]
    assert file.endswith("lz-orders-dev.yaml")
    assert any("no IP range allocated" in e for e in errors)


def test_review_labels(tmp_path):
    problems, labels = run(
        tmp_path,
        {
            "lz-cust-a-prod.yaml": request_yaml("lz-cust-a-prod", "aks-migration", budget=900),
            "lz-hr-prod.yaml": request_yaml("lz-hr-prod", classification="confidential"),
        },
    )
    assert only(problems) == []
    assert labels == {"needs-security", "needs-finance"}


def test_duplicate_names_are_rejected(tmp_path):
    problems, _ = run(
        tmp_path,
        {"lz-orders-dev.yaml": request_yaml(), "lz-orders-dev.yml": request_yaml()},
    )
    assert any("already used by" in e for e in only(problems))
