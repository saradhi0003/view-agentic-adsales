"""Checks that do not need a Salesforce org: mapping, contracts, metadata, ingest."""

from __future__ import annotations

import csv
import importlib.util
import json
import subprocess
import sys
from pathlib import Path

from jsonschema import Draft202012Validator

REPO = Path(__file__).resolve().parents[2]


def _load_mapper():
    spec = importlib.util.spec_from_file_location("view_map_and_load", REPO / "scripts" / "load" / "map_and_load.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def test_every_csv_is_mapped_and_orgs_differ(tmp_path):
    mapper = _load_mapper()
    plans = {}
    for org in ("cpq", "revenue", "agentforce"):
        plans[org] = mapper.map_org(org, tmp_path / org, False, org == "agentforce", False)
        sources = {row["source"] for row in plans[org]["files"]}
        assert sources == set(mapper.SOURCE_FILES)
        assert len(sources) == 21
    cpq_targets = {step["sobject"] for step in plans["cpq"]["steps"]}
    revenue_targets = {step["sobject"] for step in plans["revenue"]["steps"]}
    assert "SBQQ__Quote__c" in cpq_targets
    assert "SBQQ__Quote__c" not in revenue_targets
    assert "Quote" in revenue_targets
    assert plans["agentforce"]["load_delivery"] is True
    assert plans["cpq"]["load_delivery"] is False
    accounts = list(csv.DictReader((tmp_path / "cpq" / "Account.csv").open()))
    assert len(accounts) == 30
    assert len({row["View_Key__c"] for row in accounts}) == 30
    assert accounts[0]["View_Key__c"] == "A001"
    delivery = list(csv.DictReader((tmp_path / "agentforce" / "Delivery_Daily__c.csv").open()))
    assert len(delivery) == 2133
    header = (tmp_path / "cpq" / "Insertion_Order__c.csv").read_text().splitlines()[0]
    assert "CPQ_Quote__r.View_Key__c" in header
    revenue_header = (tmp_path / "revenue" / "Insertion_Order__c.csv").read_text().splitlines()[0]
    assert "Quote__r.View_Key__c" in revenue_header
    assert "CPQ_Quote__r" not in revenue_header


def test_contracts_samples_and_postman():
    samples = REPO / "external" / "samples"
    for sample_path in samples.rglob("*.json"):
        key = sample_path.relative_to(samples).as_posix().removesuffix(".json")
        schema = json.loads((REPO / "external" / "schemas" / f"{key}.schema.json").read_text())
        instance = json.loads(sample_path.read_text())
        errors = list(Draft202012Validator(schema).iter_errors(instance))
        assert errors == [], key
    envelope = json.loads((REPO / "external" / "schemas" / "webhook" / "envelope.schema.json").read_text())
    validator = Draft202012Validator(envelope)
    hooks = list((REPO / "external" / "webhooks").glob("*.json"))
    assert len(hooks) == 5
    for hook in hooks:
        assert list(validator.iter_errors(json.loads(hook.read_text()))) == []
    collection = json.loads((REPO / "external" / "postman" / "view_external_systems.postman_collection.json").read_text())
    requests = [item for folder in collection["item"] for item in folder["item"]]
    assert len(requests) == 19
    for item in requests:
        assert "test" in [event.get("listen") for event in item.get("event", [])]
        assert item["response"][0]["body"]


def test_mock_routes():
    sys.path.insert(0, str(REPO))
    from external.mock_server import response_for

    status, body = response_for("POST", "/adserver/v1/orders")
    assert status == 201
    assert body["adServerOrderId"] == "ADSRV-70010"
    status, body = response_for("POST", "/buyer/v1/proposals")
    assert body["decision"] == "reject"
    assert body["bookable"] is False
    status, body = response_for("POST", "/erp/v1/webhooks/payment-applied")
    assert status == 200
    assert body["received"] is True


def test_metadata_validator():
    completed = subprocess.run([sys.executable, "scripts/validate_metadata.py"], cwd=REPO, text=True, capture_output=True)
    assert completed.returncode == 0, completed.stdout + completed.stderr


def test_ingest_slice_and_revenue_dry_runs():
    ingest = subprocess.run([sys.executable, "scripts/data360/ingest.py"], cwd=REPO, text=True, capture_output=True)
    assert ingest.returncode == 0, ingest.stderr
    summary = json.loads(ingest.stdout)
    assert summary["rows"]["delivery_daily"] == 2133
    assert summary["rows"]["bid_logs"] == 1500
    assert summary["rows"]["view_avail_forecast"] == 25920
    assert summary["rows"]["view_delivery_log"] == 21000
    assert summary["total"] - 2133 - 1500 == 63358 + 5744
    assert summary["dry_run"] is True
    slice_run = subprocess.run([sys.executable, "scripts/cpq/apply_slice.py"], cwd=REPO, text=True, capture_output=True)
    assert slice_run.returncode == 0, slice_run.stderr
    assert "ADS_CTV_Impressions" in slice_run.stdout
    revenue = subprocess.run([sys.executable, "scripts/revenue/apply_slice.py"], cwd=REPO, text=True, capture_output=True)
    assert revenue.returncode == 0, revenue.stderr
    assert "ProductRelatedComponent" in revenue.stdout


def test_generator_is_deterministic():
    files = lambda: {p.relative_to(REPO).as_posix(): p.read_bytes() for p in (REPO / "data" / "csv").rglob("*") if p.is_file()}
    before = files()
    completed = subprocess.run([sys.executable, "data/generate.py"], cwd=REPO, text=True, capture_output=True)
    assert completed.returncode == 0, completed.stderr
    after = files()
    assert before == after
    assert "Engine self-check OK" in completed.stdout


def test_engine_counts_match_spec():
    """P0: 32 tables (33 files, audience split) and 73,083 rows per specs/mock-data.md."""
    counts = json.loads((REPO / "data" / "csv" / "engine" / "_counts.json").read_text())
    assert len(counts["files"]) == 33
    assert counts["groups"] == {"system_of_record": 3981, "operational_feeds": 63358, "learning_loop": 5744}
    assert counts["total"] == 73083
    accounts = {row["Name"]: row["Type"] for row in csv.DictReader((REPO / "data" / "csv" / "engine" / "accounts.csv").open())}
    assert accounts["Bluepeak Media"] == "Agency" and accounts["Bluepeak Social"] == "Agency"
    assert "Brightside Insurance" in accounts and "Capricorn Coffee" in accounts


def test_engine_rc_mapping_keeps_seeds(tmp_path):
    mapper = _load_mapper()
    plan = mapper.map_org("revenue", tmp_path, False, False, False, True)
    by = {(row["source"], row["output"]): row for row in plan["engine"]}
    added = list(csv.DictReader((tmp_path / "engine" / "Account_added.csv").open()))
    assert len(added) == 22
    base = {row["AccountKey"] for row in csv.DictReader((REPO / "data" / "csv" / "accounts.csv").open())}
    assert not base & {row["View_Key__c"] for row in added}
    assert by[("engine/line_items.csv", "engine/Flight__c_added.csv")]["upserted"] == 573
    targets = {step["sobject"] for step in plan["steps"]}
    assert {"View_Campaign__c", "View_Creative__c", "View_Makegood__c", "View_Quota__c"} <= targets
    # cpq and agentforce plans never get engine rows.
    assert mapper.map_org("agentforce", tmp_path / "af", False, True, False, True)["engine"] == []


def test_sample_user_ids_are_placeholders():
    playbooks = (REPO / "data" / "csv" / "seller_playbooks.csv").read_text(encoding="utf-8")
    assert "005PLACEHOLDER0001" in playbooks
    assert "Sample seller playbook (demo)" in playbooks
    assert "Sample CSM playbook (demo)" in playbooks
    assert "005fj" not in playbooks
    assert "Raghu" not in playbooks
    for name in (
        "data360/semantic/View_Ad_Sales_Semantic.before.json",
        "data360/semantic/View_Ad_Sales_Semantic.after.json",
    ):
        text = (REPO / name).read_text(encoding="utf-8")
        assert "005PLACEHOLDER0002" in text
        assert "005g5" not in text


def test_env_example_has_no_secrets():
    text = (REPO / ".env.example").read_text(encoding="utf-8")
    assert "AdSales Rate Card – Always-On 2026" in text
    for line in text.splitlines():
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        if key in {"SF_PASSWORD", "SF_SECURITY_TOKEN", "SF_ACCESS_TOKEN", "DATA360_ACCESS_TOKEN"}:
            assert value == ""


def test_playbook_guardrails(tmp_path):
    """A candidate playbook that loosens a guardrail fails the CI check (specs/replay-learn.md)."""
    script = REPO / "scripts" / "playbooks" / "check_guardrails.py"
    ok = subprocess.run([sys.executable, str(script)], cwd=REPO, text=True, capture_output=True)
    assert ok.returncode == 0, ok.stdout + ok.stderr
    import yaml

    folder = tmp_path / "View_Sales_Assistant" / "deal_desk"
    folder.mkdir(parents=True)
    v1 = (REPO / "playbooks" / "View_Sales_Assistant" / "deal_desk" / "v1.yaml").read_text()
    (folder / "v1.yaml").write_text(v1)
    candidate = yaml.safe_load(v1)
    candidate.update(version="v2", status="proposed")
    candidate["rules"]["styles"]["Closer"]["walk_away_cpm"]["ADS_CTV_Impressions"] = 30.00
    candidate["rules"]["styles"]["Relationship"]["max_discount_pct"] = 18
    (folder / "v2.yaml").write_text(yaml.safe_dump(candidate))
    bad = subprocess.run([sys.executable, str(script), str(folder / "v2.yaml")], cwd=REPO, text=True, capture_output=True)
    assert bad.returncode == 1
    assert "walk_away_cpm" in bad.stdout and "max_discount_pct" in bad.stdout
