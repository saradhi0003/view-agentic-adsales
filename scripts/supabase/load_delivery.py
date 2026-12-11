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
FLIGHTS_PATH = REPO_ROOT / "data" / "csv" / "flights.csv"
ORDERS_PATH = REPO_ROOT / "data" / "csv" / "orders_ios.csv"


def env_required(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        print(f"Missing environment variable: {name}", file=sys.stderr)
        sys.exit(1)
    return value


def supabase_api_key() -> str:
    secret = os.environ.get("SUPABASE_SECRET_KEY", "").strip()
    if secret:
        return secret
    return env_required("SUPABASE_PUBLISHABLE_KEY")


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


def line_items_from_csv() -> list[dict]:
    ios = {row["OrderKey"]: row for row in csv.DictReader(ORDERS_PATH.open(newline="", encoding="utf-8"))}
    items: list[dict] = []
    for flight in csv.DictReader(FLIGHTS_PATH.open(newline="", encoding="utf-8")):
        io = ios[flight["OrderKey"]]
        cpm = float(flight["NetCPM"])
        items.append(
            {
                "ad_server_line_item_id": flight["AdServerLineItemId"],
                "ad_server_order_id": io["AdServerOrderId"],
                "flight_id": flight["FlightKey"],
                "order_id": flight["OrderKey"],
                "product_code": flight["ProductCode"],
                "name": f"{flight['FlightKey']} {flight['ProductCode']}",
                "status": "READY",
                "cost_per_unit_micro": int(round(cpm * 1_000_000)),
                "start_date": f"{flight['StartDate']}T00:00:00Z",
                "end_date": f"{flight['EndDate']}T23:59:59Z",
            }
        )
    return items


def post_batch(
    base_url: str,
    table: str,
    api_key: str,
    batch: list[dict],
    *,
    conflict_column: str | None = None,
) -> None:
    url = f"{base_url}/rest/v1/{table}"
    if conflict_column:
        url += f"?on_conflict={conflict_column}"
    prefer = "resolution=merge-duplicates,return=minimal" if conflict_column else "return=minimal"
    req = urllib.request.Request(
        url,
        data=json.dumps(batch).encode("utf-8"),
        method="POST",
        headers={
            "Content-Type": "application/json",
            "apikey": api_key,
            "Authorization": f"Bearer {api_key}",
            "Prefer": prefer,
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
    api_key = supabase_api_key()

    if not CSV_PATH.is_file():
        print(f"CSV not found: {CSV_PATH}", file=sys.stderr)
        sys.exit(1)

    line_items = line_items_from_csv()
    post_batch(base, "adserver_line_items", api_key, line_items, conflict_column="ad_server_line_item_id")
    print(f"Upserted {len(line_items)} adserver_line_items")

    records: list[dict] = []
    with CSV_PATH.open(newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            records.append(row_to_record(row))

    total = len(records)
    for start in range(0, total, BATCH_SIZE):
        batch = records[start : start + BATCH_SIZE]
        post_batch(base, "adserver_delivery_daily", api_key, batch, conflict_column="delivery_id")
        end = min(start + BATCH_SIZE, total)
        print(f"Posted rows {start + 1}–{end} of {total}")

    print("Done.")


if __name__ == "__main__":
    main()