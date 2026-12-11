#!/usr/bin/env python3
"""Validate delivery and bid CSVs against the Ingestion API schema, then optionally POST them.

Dry run is the default and does not call Salesforce. Live mode needs
DATA360_INGEST_URL (the source base, no trailing object name) and
DATA360_ACCESS_TOKEN. The URL shape is to-verify against the Ingestion API
quick start for the org's release. This script appends /{object}.

    uv run --project mcp python scripts/data360/ingest.py
    uv run --project mcp python scripts/data360/ingest.py --execute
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
OBJECTS = {
    "delivery_daily": "delivery_daily.csv",
    "bid_logs": "bid_logs.csv",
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
    path = CSV_DIR / OBJECTS[object_name]
    required = declarations["required"]
    properties = declarations["properties"]
    parsed = []
    with path.open(newline="", encoding="utf-8") as handle:
        for line_number, row in enumerate(csv.DictReader(handle), start=2):
            item = {}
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
    args = parser.parse_args(argv)
    declarations = schema()
    summary = {}
    payloads = {}
    for name in OBJECTS:
        payloads[name] = rows_for(name, declarations[name])
        summary[name] = len(payloads[name])
    print(json.dumps({"dry_run": not args.execute, "rows": summary}, indent=2))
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
