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


def test_placeholder_owner_group_is_rejected(tmp_path):
    problems, _ = run(
        tmp_path, {"lz-orders-dev.yaml": request_yaml(group="00000000-0000-0000-0000-000000000000")}
    )
    assert any("still the placeholder" in e for e in only(problems))


def test_aks_request_within_quota_passes(tmp_path):
    problems, labels = run(tmp_path, {"lz-legacy-dev.yaml": request_yaml("lz-legacy-dev", "aks-migration")})
    assert only(problems) == []
    assert labels == {"needs-security"}


def test_aks_node_count_must_leave_room_for_the_upgrade_node(tmp_path):
    problems, _ = run(
        tmp_path, {"lz-legacy-dev.yaml": request_yaml("lz-legacy-dev", "aks-migration", node_count=3)}
    )
    assert any("needs 8 vCPUs including the upgrade node; the quota is 6" in e for e in only(problems))


def test_aks_two_nodes_fit_the_regional_quota(tmp_path):
    problems, _ = run(
        tmp_path, {"lz-legacy-dev.yaml": request_yaml("lz-legacy-dev", "aks-migration", node_count=2)}
    )
    assert only(problems) == []


def test_aks_installation_cannot_be_a_system_namespace(tmp_path):
    problems, _ = run(
        tmp_path, {"lz-legacy-dev.yaml": request_yaml("lz-legacy-dev", "aks-migration", installation="kube-public")}
    )
    assert any("'kube-public' is a system namespace" in e for e in only(problems))


def test_aks_installation_name_length_is_limited(tmp_path):
    problems, _ = run(
        tmp_path,
        {"lz-legacy-dev.yaml": request_yaml("lz-legacy-dev", "aks-migration", installation="customer-with-long-name")},
        allocate=False,
    )
    assert any(e.startswith("spec.aks.installations.0:") for e in only(problems))


def test_aks_database_option(tmp_path):
    good = request_yaml("lz-legacy-dev", "aks-migration").replace(
        "    installations:\n", "    database: postgresql\n    installations:\n"
    )
    (tmp_path / "good").mkdir()
    problems, _ = run(tmp_path / "good", {"lz-legacy-dev.yaml": good})
    assert only(problems) == []

    bad = good.replace("database: postgresql", "database: mysql")
    (tmp_path / "bad").mkdir()
    problems, _ = run(tmp_path / "bad", {"lz-legacy-dev.yaml": bad}, allocate=False)
    assert any(e.startswith("spec.aks.database:") for e in only(problems))
