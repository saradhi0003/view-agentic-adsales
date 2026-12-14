#!/usr/bin/env python3
"""Validate the Data 360 feed CSVs against the Ingestion API schema, then optionally POST them.

Feeds: delivery_daily and bid_logs (data/csv), plus the P0 engine feeds in
data/csv/engine (placements, avails, segments, delivery log, measurement,
conversions, rules, events, decision log, playbook stats, forecast snapshots).
Engine feeds get a record_id built from their key columns. Feed rows go to
Data 360 only; they are never loaded as CRM records in view-af.

Dry run is the default and does not call Salesforce. Live mode needs
DATA360_INGEST_URL (the source base, no trailing object name) and
DATA360_ACCESS_TOKEN. The URL shape is to-verify against the Ingestion API
quick start for the org's release. This script appends /{object}.

    uv run --project mcp python scripts/data360/ingest.py
    uv run --project mcp python scripts/data360/ingest.py --execute
    uv run --project mcp python scripts/data360/ingest.py --only view_placement view_event --execute
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
SCHEMA_PATH = ROOT / "data360" / "view-ingestion-api.yaml"
CSV_DIR = ROOT / "data" / "csv"
# object -> (CSV path relative to data/csv, key columns joined into record_id; empty for the original two feeds)
OBJECTS = {
    "delivery_daily": ("delivery_daily.csv", []),
    "bid_logs": ("bid_logs.csv", []),
    "view_placement": ("engine/placements.csv", ["PlacementId"]),
    "view_avail_forecast": ("engine/avail_forecast.csv", ["PlacementId", "Daypart", "Date"]),
    "view_segment": ("engine/segments.csv", ["SegmentId"]),
    "view_segment_size": ("engine/segment_sizes.csv", ["SegmentId", "Date"]),
    "view_delivery_log": ("engine/delivery_log.csv", ["LineKey", "Date"]),
    "view_measurement": ("engine/measurement.csv", ["LineKey", "Week", "Vendor"]),
    "view_conversion": ("engine/conversions.csv", ["CampaignKey", "Date", "ConversionType"]),
    "view_consent_rule": ("engine/consent_rules.csv", ["RuleId"]),
    "view_brand_safety_rule": ("engine/brand_safety_rules.csv", ["RuleId"]),
    "view_event": ("engine/events.csv", ["EventId"]),
    "view_decision_log": ("engine/decision_log.csv", ["DecisionId"]),
    "view_playbook_stat": ("engine/playbook_stats.csv", ["Agent", "Segment", "Rule"]),
    "view_forecast_snapshot": ("engine/forecast_snapshots.csv", ["Week", "RepKey"]),
}


def schema() -> dict:
    document = yaml.safe_load(SCHEMA_PATH.read_text(encoding="utf-8"))
    return document["components"]["schemas"]


def coerce(value: str, declaration: dict):
    if value == "":
        return None
    kind = declaration.get("type")
    if kind == "integer":
        return int(value)
    if kind == "number":
        return float(value)
    return value


def rows_for(object_name: str, declarations: dict) -> list[dict]:
    filename, key_columns = OBJECTS[object_name]
    path = CSV_DIR / filename
    required = declarations["required"]
    properties = declarations["properties"]
    parsed = []
    with path.open(newline="", encoding="utf-8") as handle:
        for line_number, row in enumerate(csv.DictReader(handle), start=2):
            item = {}
            if key_columns:
                row = {**row, "record_id": "|".join(row[k] for k in key_columns)}
            for field, declaration in properties.items():
                if field not in row:
                    raise SystemExit(f"{path.name}:{line_number} missing column {field}")
                item[field] = coerce(row[field], declaration)
            missing = [field for field in required if item.get(field) in (None, "")]
            if missing:
                raise SystemExit(f"{path.name}:{line_number} missing {missing}")
            parsed.append(item)
    return parsed


def post_batches(base_url: str, token: str, object_name: str, rows: list[dict], batch_size: int) -> None:
    url = base_url.rstrip("/") + "/" + object_name
    for start in range(0, len(rows), batch_size):
        batch = rows[start : start + batch_size]
        body = json.dumps({"data": batch}).encode("utf-8")
        request = urllib.request.Request(
            url,
            data=body,
            method="POST",
            headers={
                "Authorization": f"Bearer {token}",
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                print(f"{object_name} {start + 1}-{start + len(batch)} -> HTTP {response.status}")
        except urllib.error.HTTPError as exc:
            detail = exc.read().decode("utf-8", errors="replace")[:500]
            raise SystemExit(f"{object_name} batch failed: HTTP {exc.code} {detail}") from exc


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description="Validate or send View Data 360 ingestion batches")
    parser.add_argument("--execute", action="store_true", help="POST batches. Default validates only.")
    parser.add_argument("--batch-size", type=int, default=200)
    parser.add_argument("--only", nargs="*", default=None, help="Object names to validate or send. Default: all.")
    args = parser.parse_args(argv)
    declarations = schema()
    names = args.only or list(OBJECTS)
    unknown = [n for n in names if n not in OBJECTS or n not in declarations]
    if unknown:
        raise SystemExit(f"Unknown objects (not in OBJECTS or the schema): {unknown}")
    summary = {}
    payloads = {}
    for name in names:
        payloads[name] = rows_for(name, declarations[name])
        summary[name] = len(payloads[name])
        keys = {row.get("record_id") or row.get("delivery_id") or row.get("bid_id") for row in payloads[name]}
        if len(keys) != len(payloads[name]):
            raise SystemExit(f"{name}: primary key is not unique")
    print(json.dumps({"dry_run": not args.execute, "rows": summary, "total": sum(summary.values())}, indent=2))
    if not args.execute:
        return
    base_url = os.environ.get("DATA360_INGEST_URL", "")
    token = os.environ.get("DATA360_ACCESS_TOKEN", "")
    if not base_url or not token:
        raise SystemExit("Live ingest needs DATA360_INGEST_URL and DATA360_ACCESS_TOKEN.")
    for name, rows in payloads.items():
        post_batches(base_url, token, name, rows, args.batch_size)


if __name__ == "__main__":
    main()
