#!/usr/bin/env python3
"""Idempotent, small demo seed for the View Agentforce Showcase.

Seeds (or upserts) a tiny grounded set so live first-turn demos return numbers:

- Holding Company Acura (+ optional Acme Motors advertiser alias note)
- CTV / Display delivery pacing rows (FL_ACURA_CTV, FL_ACURA_DISP)
- Q2 RevOps forecast + quota rows for U001 / U002

Writes under data/csv/demo/ and optionally upserts into Supabase view_engine when
SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY (or DATABASE_URL) are set.

Does NOT invent parallel systems: same logical tables as data360/view-ingestion-api.yaml
and supabase/migrations/20261212_view_engine.sql. Respects org storage limits (dozens of
rows, not the full 21k delivery feed).

Example:
  python3 scripts/demo/seed_showcase.py
  python3 scripts/demo/seed_showcase.py --push-supabase
  python3 scripts/demo/seed_showcase.py --print-sf-commands
"""

from __future__ import annotations

import argparse
import csv
import json
import os
import sys
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data" / "csv" / "demo"

ACCOUNT_KEY = "A_ACURA"
ACCOUNT_NAME = "Holding Company Acura"
OPTIONAL_ADVERTISER = "Acme Motors"
CTV_LINE = "FL_ACURA_CTV"
DISP_LINE = "FL_ACURA_DISP"
QUARTER = "2026-Q2"
REPS = [
    ("U001", "Maya Chen", "Hyderabad Metro", 500000, 420000, 500000, 210000),
    ("U002", "Jordan Lee", "Bay Area", 450000, 380000, 450000, 190000),
]


def write_csv(path: Path, rows: list[dict], fieldnames: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


def delivery_rows(as_of: date) -> list[dict]:
    rows = []
    # Two weeks of straight-line expected vs slightly behind CTV / near-track Display.
    for offset in range(14):
        day = as_of - timedelta(days=13 - offset)
        rows.append(
            {
                "record_id": f"{CTV_LINE}-{day.isoformat()}",
                "LineKey": CTV_LINE,
                "Date": day.isoformat(),
                "Expected": 10000,
                "Delivered": 7200,
                "Completion": 0.72,
                "AvgFrequency": 2.1,
            }
        )
        rows.append(
            {
                "record_id": f"{DISP_LINE}-{day.isoformat()}",
                "LineKey": DISP_LINE,
                "Date": day.isoformat(),
                "Expected": 5000,
                "Delivered": 4800,
                "Completion": 0.96,
                "AvgFrequency": 1.4,
            }
        )
    return rows


def forecast_rows(as_of: date) -> list[dict]:
    week = as_of - timedelta(days=as_of.weekday())
    rows = []
    for rep_key, _name, _terr, _quota, commit, best, actual in REPS:
        rows.append(
            {
                "record_id": f"{rep_key}-{week.isoformat()}",
                "Week": week.isoformat(),
                "RepKey": rep_key,
                "Commit": commit,
                "BestCase": best,
                "Actual": actual,
            }
        )
    return rows


def quota_rows() -> list[dict]:
    rows = []
    for rep_key, name, territory, quota, *_rest in REPS:
        rows.append(
            {
                "record_id": f"QT-{rep_key}-2026Q2",
                "view_key": f"QT-{rep_key}-2026Q2",
                "kind": "Quota",
                "rep_key": rep_key,
                "rep_name": name,
                "quarter": QUARTER,
                "quota": quota,
                "territory": territory,
            }
        )
    return rows


def account_rows() -> list[dict]:
    return [
        {
            "AccountKey": ACCOUNT_KEY,
            "Name": ACCOUNT_NAME,
            "Type": "Holding Company",
            "Industry": "Automotive",
            "OwnerKey": "U001",
            "Terms": "Net 30",
            "IsSeed": "true",
            "Source": "showcase",
        },
        {
            "AccountKey": "A009",
            "Name": OPTIONAL_ADVERTISER,
            "Type": "Advertiser",
            "Industry": "Automotive",
            "OwnerKey": "U001",
            "Terms": "Net 30",
            "IsSeed": "true",
            "Source": "showcase-optional",
        },
    ]


def push_supabase(delivery, forecasts, quotas) -> None:
    url = os.environ.get("SUPABASE_URL", "").rstrip("/")
    key = os.environ.get("SUPABASE_SERVICE_ROLE_KEY", "")
    if not url or not key:
        print("Skip Supabase push: set SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY", file=sys.stderr)
        return
    try:
        import urllib.request
    except ImportError as exc:  # pragma: no cover
        raise SystemExit(exc)

    def upsert(table: str, rows: list[dict], on_conflict: str) -> None:
        endpoint = f"{url}/rest/v1/{table}?on_conflict={on_conflict}"
        # Prefer view_engine schema via Accept-Profile / Content-Profile when exposed.
        body = json.dumps(rows).encode("utf-8")
        req = urllib.request.Request(
            endpoint,
            data=body,
            method="POST",
            headers={
                "apikey": key,
                "Authorization": f"Bearer {key}",
                "Content-Type": "application/json",
                "Prefer": "resolution=merge-duplicates,return=minimal",
                "Content-Profile": "view_engine",
                "Accept-Profile": "view_engine",
            },
        )
        with urllib.request.urlopen(req, timeout=60) as resp:
            print(f"Upserted {len(rows)} rows into view_engine.{table} ({resp.status})")

    upsert("view_delivery_log", delivery, "record_id")
    upsert("view_forecast_snapshot", forecasts, "record_id")
    upsert("quota", quotas, "record_id")


def print_sf_commands() -> None:
    print(
        """
# Optional CRM account upsert in view-rc / connected org (fictional demo account):
sf data upsert bulk -o view-af -s Account -f data/csv/demo/accounts_showcase.csv -i Name --wait 10

# After Supabase upsert, re-run Data 360 ingest for the three small streams:
python3 scripts/data360/ingest.py --streams view_delivery_log,view_forecast_snapshot,quota --demo-dir data/csv/demo

# Or map CSVs through the existing loader:
python3 scripts/load/supabase_engine.py --tables view_delivery_log,view_forecast_snapshot,quota --source data/csv/demo
""".strip()
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--as-of", default=date.today().isoformat(), help="As-of date YYYY-MM-DD")
    parser.add_argument("--push-supabase", action="store_true")
    parser.add_argument("--print-sf-commands", action="store_true")
    args = parser.parse_args()
    as_of = date.fromisoformat(args.as_of)

    delivery = delivery_rows(as_of)
    forecasts = forecast_rows(as_of)
    quotas = quota_rows()
    accounts = account_rows()

    write_csv(
        OUT / "delivery_log_showcase.csv",
        delivery,
        ["record_id", "LineKey", "Date", "Expected", "Delivered", "Completion", "AvgFrequency"],
    )
    write_csv(
        OUT / "forecast_snapshots_showcase.csv",
        forecasts,
        ["record_id", "Week", "RepKey", "Commit", "BestCase", "Actual"],
    )
    write_csv(
        OUT / "quotas_showcase.csv",
        quotas,
        ["record_id", "view_key", "kind", "rep_key", "rep_name", "quarter", "quota", "territory"],
    )
    write_csv(
        OUT / "accounts_showcase.csv",
        accounts,
        ["AccountKey", "Name", "Type", "Industry", "OwnerKey", "Terms", "IsSeed", "Source"],
    )

    manifest = {
        "account": ACCOUNT_NAME,
        "account_key": ACCOUNT_KEY,
        "optional_advertiser": OPTIONAL_ADVERTISER,
        "ctv_line": CTV_LINE,
        "display_line": DISP_LINE,
        "quarter": QUARTER,
        "delivery_rows": len(delivery),
        "forecast_rows": len(forecasts),
        "quota_rows": len(quotas),
        "note": "Fictional example data for the View Agentforce Showcase.",
    }
    (OUT / "showcase_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote demo CSVs under {OUT}")
    print(json.dumps(manifest, indent=2))

    if args.push_supabase:
        push_supabase(delivery, forecasts, quotas)
    if args.print_sf_commands:
        print_sf_commands()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
