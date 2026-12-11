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
    collection = json.loads((REPO / "postman" / "View_External_Systems.postman_collection.json").read_text())
    assert "Supabase" in collection["info"]["description"]
    requests = [item for folder in collection["item"] for item in folder["item"]]
    assert len(requests) >= 15
    for item in requests:
        url = item["request"]["url"]
        raw = url["raw"] if isinstance(url, dict) else url
        assert "/rest/v1/" in raw
        assert item["request"]["method"] in {"GET", "POST", "PATCH"}
    supabase_env = json.loads(
        (REPO / "postman" / "view-external-systems.supabase.postman_environment.json").read_text()
    )
    keys = {entry["key"] for entry in supabase_env["values"]}
    assert {"supabase_url", "supabase_publishable_key", "campaignId"}.issubset(keys)


def test_mock_routes():
    sys.path.insert(0, str(REPO))
    from external.mock_server import response_for

    status, body = response_for("POST", "/adserver/v1/orders")
    assert status == 201
    assert body["adServerOrderId"] == "ADSRV-70010"
    status, body = response_for("POST", "/buyer/v1/proposals")
    assert body["decision"] == "reject"
    assert body["bookable"] is False
    status, body = response_for("POST", "/erp/v1/invoices")
    assert status == 201
    assert body["erpInvoiceId"] == "ERP-INV-20002"
    status, body = response_for("GET", "/measurement/v1/campaigns/IO010/lift")
    assert body["liftPct"] == 0.12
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
    assert summary["dry_run"] is True
    slice_run = subprocess.run([sys.executable, "scripts/cpq/apply_slice.py"], cwd=REPO, text=True, capture_output=True)
    assert slice_run.returncode == 0, slice_run.stderr
    assert "ADS_CTV_Impressions" in slice_run.stdout
    revenue = subprocess.run([sys.executable, "scripts/revenue/apply_slice.py"], cwd=REPO, text=True, capture_output=True)
    assert revenue.returncode == 0, revenue.stderr
    assert "ProductRelatedComponent" in revenue.stdout


def test_generator_is_deterministic():
    before = {path.name: path.read_bytes() for path in (REPO / "data" / "csv").glob("*")}
    completed = subprocess.run([sys.executable, "data/generate.py"], cwd=REPO, text=True, capture_output=True)
    assert completed.returncode == 0, completed.stderr
    after = {path.name: path.read_bytes() for path in (REPO / "data" / "csv").glob("*")}
    assert before == after


def test_env_example_has_no_secrets():
    text = (REPO / ".env.example").read_text(encoding="utf-8")
    assert "AdSales Rate Card – Always-On 2026" in text
    for line in text.splitlines():
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        if key in {"SF_PASSWORD", "SF_SECURITY_TOKEN", "SF_ACCESS_TOKEN", "DATA360_ACCESS_TOKEN"}:
            assert value == ""
