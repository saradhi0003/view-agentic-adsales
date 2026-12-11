#!/usr/bin/env python3
"""Load data/csv/delivery_daily.csv into Supabase adserver_delivery_daily via REST."""

from __future__ import annotations

import csv
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

BATCH_SIZE = 500
REPO_ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = REPO_ROOT / "data" / "csv" / "delivery_daily.csv"


def env_required(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        print(f"Missing environment variable: {name}", file=sys.stderr)
        sys.exit(1)
    return value


def row_to_record(row: dict[str, str]) -> dict:
    return {
        "delivery_id": row["delivery_id"],
        "flight_id": row["flight_id"],
        "ad_server_line_item_id": row["ad_server_line_item_id"],
        "order_id": row["order_id"],
        "product_code": row["product_code"],
        "delivery_date": row["delivery_date"],
        "impressions": int(row["impressions"]),
        "clicks": int(row["clicks"]),
        "completed_views": int(row["completed_views"]),
        "viewable_impressions": int(row["viewable_impressions"]),
        "spend": float(row["spend"]),
    }


def post_batch(url: str, anon_key: str, batch: list[dict]) -> None:
    req = urllib.request.Request(
        url + "?on_conflict=delivery_id",
        data=json.dumps(batch).encode("utf-8"),
        method="POST",
        headers={
            "Content-Type": "application/json",
            "apikey": anon_key,
            "Authorization": f"Bearer {anon_key}",
            "Prefer": "resolution=merge-duplicates,return=minimal",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            if resp.status not in (200, 201):
                raise RuntimeError(f"Unexpected status {resp.status}")
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"HTTP {e.code}: {body}") from e


def main() -> None:
    base = env_required("SUPABASE_URL").rstrip("/")
    anon_key = env_required("SUPABASE_ANON_KEY")
    endpoint = f"{base}/rest/v1/adserver_delivery_daily"

    if not CSV_PATH.is_file():
        print(f"CSV not found: {CSV_PATH}", file=sys.stderr)
        sys.exit(1)

    records: list[dict] = []
    with CSV_PATH.open(newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            records.append(row_to_record(row))

    total = len(records)
    for start in range(0, total, BATCH_SIZE):
        batch = records[start : start + BATCH_SIZE]
        post_batch(endpoint, anon_key, batch)
        end = min(start + BATCH_SIZE, total)
        print(f"Posted rows {start + 1}–{end} of {total}")

    print("Done.")


if __name__ == "__main__":
    main()