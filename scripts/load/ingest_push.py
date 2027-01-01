#!/usr/bin/env python3
"""Push the view_engine tables into Data 360 through the Ingestion API source ViewAdEngine.

PREPARED, NOT RUN. Default is a dry run that only prints row counts per table.
Nothing is sent unless --push is given.

    python3 scripts/load/ingest_push.py                      # dry run, trimmed plan (default)
    python3 scripts/load/ingest_push.py --plan full          # dry run, every row
    python3 scripts/load/ingest_push.py --push [--tables a,b] # send (trimmed plan by default)

Source: build/supabase/<table>.csv (headerless, column order = Supabase view_engine table order,
record_id first). Credentials come from the environment: SF_DOMAIN, SF_CLIENT_ID, SF_CLIENT_SECRET
for External Client App View_Data_Ingest. Optional VIEW_INGEST_ENV points at a local env file.
Secrets are never printed.

Streaming endpoint: POST https://<a360 host>/api/v1/ingest/sources/ViewAdEngine/<object>,
body {"data": [...]}, at most 200 rows per request. Upsert by record_id, so re-sending the
same rows does not create duplicates. Stops at the first failed request (no retries).

The 13 view_* feeds are in the ViewAdEngine 1.1.0 schema. The 10 engine tables moved out of
view-rc (commitment, creative, political_record, credit_memo, makegood, revshare_terms,
revshare_settlement, quota, invoice, payment) are added in schema 1.2.0. Push them only after
their streams exist:

    python3 scripts/load/ingest_push.py --tables engine            # dry run of the 10
    python3 scripts/load/ingest_push.py --tables engine --sample    # plus one sample record each
    python3 scripts/load/ingest_push.py --tables engine --push

Their CSVs are headerless, in the column order of supabase/migrations/20261212_view_engine.sql.
last_modified is not in the CSV; it is set to the current UTC time.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "build" / "supabase"
SOURCE = "ViewAdEngine"
BATCH = 200

# table -> [(schema field, type)] in CSV column order
FEEDS = {
    "view_placement": [("record_id", "s"), ("PlacementId", "s"), ("Surface", "s"), ("Format", "s"), ("Language", "s")],
    "view_avail_forecast": [("record_id", "s"), ("PlacementId", "s"), ("Daypart", "s"), ("Date", "s"), ("ForecastImps", "i"), ("Booked", "i"), ("Held", "i")],
    "view_segment": [("record_id", "s"), ("SegmentId", "s"), ("Definition", "s"), ("ConsentBasis", "s")],
    "view_segment_size": [("record_id", "s"), ("SegmentId", "s"), ("Date", "s"), ("Size", "i")],
    "view_delivery_log": [("record_id", "s"), ("LineKey", "s"), ("Date", "s"), ("Expected", "i"), ("Delivered", "i"), ("Completion", "f"), ("AvgFrequency", "f")],
    "view_measurement": [("record_id", "s"), ("LineKey", "s"), ("Week", "s"), ("Vendor", "s"), ("FirstPartyImps", "i"), ("ThirdPartyImps", "i"), ("GapPct", "f"), ("Viewability", "f")],
    "view_conversion": [("record_id", "s"), ("CampaignKey", "s"), ("Date", "s"), ("ConversionType", "s"), ("Count", "i"), ("AttributedRevenue", "f")],
    "view_consent_rule": [("record_id", "s"), ("RuleId", "s"), ("Regime", "s"), ("Category", "s"), ("Allowed", "s")],
    "view_brand_safety_rule": [("record_id", "s"), ("RuleId", "s"), ("Category", "s"), ("Tier", "i"), ("Action", "s")],
    "view_event": [("record_id", "s"), ("EventId", "s"), ("Date", "s"), ("Name", "s"), ("Type", "s"), ("ExpectedLift", "f")],
    "view_decision_log": [("record_id", "s"), ("DecisionId", "s"), ("Agent", "s"), ("Topic", "s"), ("DecisionType", "s"), ("Context", "s"), ("Action", "s"), ("Outcome", "s"), ("OutcomeValue", "f"), ("PlaybookVersion", "s"), ("Backend", "s"), ("Shadow", "s"), ("Timestamp", "s")],
    "view_playbook_stat": [("record_id", "s"), ("Agent", "s"), ("Segment", "s"), ("Rule", "s"), ("Lift", "f"), ("Samples", "i")],
    "view_forecast_snapshot": [("record_id", "s"), ("Week", "s"), ("RepKey", "s"), ("Commit", "f"), ("BestCase", "f"), ("Actual", "f")],
}
# Engine tables (schema 1.2.0): headerless CSV, column order from the migration. Types from the schema.
ENGINE = {
    "commitment": [("record_id", "s"), ("view_key", "s"), ("account_key", "s"), ("insertion_order_key", "s"), ("commit_amount", "f"), ("period", "s"), ("attainment_pct", "f")],
    "creative": [("record_id", "s"), ("view_key", "s"), ("flight_key", "s"), ("language", "s"), ("length_sec", "i"), ("spec_status", "s"), ("approval_status", "s")],
    "political_record": [("record_id", "s"), ("view_key", "s"), ("insertion_order_key", "s"), ("sponsor_type", "s"), ("window", "s"), ("disclosure", "s"), ("rate_check", "s"), ("status", "s")],
    "credit_memo": [("record_id", "s"), ("view_key", "s"), ("invoice_key", "s"), ("reason", "s"), ("amount", "f")],
    "makegood": [("record_id", "s"), ("view_key", "s"), ("flight_key", "s"), ("shortfall_imps", "i"), ("remedy", "s"), ("status", "s")],
    "revshare_terms": [("record_id", "s"), ("view_key", "s"), ("partner_key", "s"), ("share_pct", "f"), ("basis", "s"), ("settle_day", "i")],
    "revshare_settlement": [("record_id", "s"), ("view_key", "s"), ("partner_key", "s"), ("month", "s"), ("revenue", "f"), ("payable", "f"), ("status", "s")],
    "quota": [("record_id", "s"), ("view_key", "s"), ("kind", "s"), ("rep_key", "s"), ("rep_name", "s"), ("quarter", "s"), ("quota", "f"), ("territory", "s")],
    "invoice": [("record_id", "s"), ("view_key", "s"), ("insertion_order_key", "s"), ("bill_to_account_key", "s"), ("erp_invoice_id", "s"), ("invoice_date", "s"), ("due_date", "s"), ("amount", "f"), ("gross", "f"), ("commission", "f"), ("net_due", "f"), ("disputed", "b"), ("billing_basis", "s"), ("status", "s"), ("rev_rec_method", "s")],
    "payment": [("record_id", "s"), ("view_key", "s"), ("invoice_key", "s"), ("payment_date", "s"), ("amount", "f"), ("method", "s"), ("days_late", "i")],
}
TABLES = {**FEEDS, **ENGINE}
NOW_UTC = dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def d(s: str) -> dt.date:
    return dt.date.fromisoformat(s[:10])


def window(rows, col, days, anchor="max", forward=False):
    if not rows:
        return rows
    dates = [d(r[col]) for r in rows]
    if forward:
        start = min(dates)
        return [r for r in rows if (d(r[col]) - start).days < days]
    end = max(dates)
    return [r for r in rows if (end - d(r[col])).days < days]


def latest_per(rows, key, col):
    best = {}
    for r in rows:
        if r[key] not in best or r[col] > best[r[key]][col]:
            best[r[key]] = r
    return list(best.values())


# Trimmed plan: keep what agents read; sample the big time-series tables.
TRIM = {
    "view_avail_forecast": lambda r: window(r, 3, 14, forward=True),   # next 14 days from first forecast date
    "view_delivery_log": lambda r: latest_per(r, 1, 2),                 # latest day per line
    "view_segment_size": lambda r: window(r, 2, 7),                     # last 7 days
    "view_conversion": lambda r: window(r, 2, 30),                      # last 30 days
    "view_measurement": lambda r: window(r, 2, 56),                     # last 8 weeks
    "view_decision_log": lambda r: window(r, 12, 60),                   # last 60 days
}


def cast(v: str, t: str):
    if v == "":
        return None
    if t == "i":
        return int(float(v))
    if t == "f":
        return float(v)
    if t == "b":
        return v.strip().lower() in ("true", "t", "1", "yes")
    return v


def read_rows(table: str, plan: str) -> tuple[int, list[dict]]:
    with (SRC / f"{table}.csv").open(newline="", encoding="utf-8") as h:
        raw = [r for r in csv.reader(h) if r]
    total = len(raw)
    if plan == "trimmed" and table in TRIM:
        raw = TRIM[table](raw)
    cols = TABLES[table]
    out = []
    for r in raw:
        rec = {name: cast(r[i], t) for i, (name, t) in enumerate(cols) if i < len(r)}
        rec = {k: v for k, v in rec.items() if v is not None}
        if table in ENGINE and "last_modified" not in rec:
            rec["last_modified"] = NOW_UTC
        out.append(rec)
    return total, out


def post(url, data, headers=None, js=False):
    body = json.dumps(data).encode() if js else urllib.parse.urlencode(data).encode()
    h = {"Content-Type": "application/json" if js else "application/x-www-form-urlencoded", **(headers or {})}
    req = urllib.request.Request(url, body, h, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()


def load_credentials() -> dict[str, str]:
    env = {k: os.environ[k] for k in ("SF_DOMAIN", "SF_CLIENT_ID", "SF_CLIENT_SECRET") if os.environ.get(k)}
    path = os.environ.get("VIEW_INGEST_ENV")
    if path:
        for line in Path(path).read_text().splitlines():
            if "=" in line and not line.lstrip().startswith("#"):
                k, v = line.split("=", 1)
                env.setdefault(k.replace("export ", "").strip(), v.strip().strip("\"'"))
    missing = [k for k in ("SF_DOMAIN", "SF_CLIENT_ID", "SF_CLIENT_SECRET") if not env.get(k)]
    if missing:
        sys.exit("missing credentials: " + ", ".join(missing) + " (set them in the environment or VIEW_INGEST_ENV)")
    return env


def token() -> tuple[str, str]:
    env = load_credentials()
    dom = env["SF_DOMAIN"].replace("https://", "").rstrip("/")
    s, b = post(f"https://{dom}/services/oauth2/token", {"grant_type": "client_credentials", "client_id": env["SF_CLIENT_ID"], "client_secret": env["SF_CLIENT_SECRET"]})
    if s != 200:
        sys.exit(f"core token failed: HTTP {s} {b[:200].replace(env['SF_CLIENT_ID'], '<id>')}")
    core = json.loads(b)
    s, b = post(f"{core['instance_url']}/services/a360/token", {"grant_type": "urn:salesforce:grant-type:external:cdp", "subject_token": core["access_token"], "subject_token_type": "urn:ietf:params:oauth:token-type:access_token"})
    d360 = json.loads(b)
    if "access_token" not in d360:
        sys.exit(f"a360 exchange failed: HTTP {s} {d360.get('error')} {d360.get('error_description')}")
    return d360["instance_url"].replace("https://", "").rstrip("/"), d360["access_token"]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--plan", choices=["trimmed", "full"], default="trimmed")
    ap.add_argument("--tables", default="")
    ap.add_argument("--push", action="store_true")
    ap.add_argument("--sample", action="store_true", help="print one payload record per table")
    a = ap.parse_args()
    names = [t.strip() for t in a.tables.split(",") if t.strip()]
    tables = []
    for t in names or list(FEEDS):
        tables += list(ENGINE) if t == "engine" else [t]
    grand = 0
    plan_rows = {}
    for t in tables:
        if t not in TABLES:
            sys.exit(f"unknown table {t}")
        total, rows = read_rows(t, a.plan)
        plan_rows[t] = rows
        grand += len(rows)
        print(f"{t:24} source {total:6}  plan {len(rows):6}  requests {-(-len(rows) // BATCH)}")
        if a.sample and rows:
            print("    sample:", json.dumps(rows[0]))
    print(f"{'TOTAL':24} plan {grand:6}  requests {-(-grand // BATCH)}  ({a.plan})")
    if not a.push:
        print("dry run: nothing sent")
        return
    host, tok = token()
    for t, rows in plan_rows.items():
        sent = 0
        for i in range(0, len(rows), BATCH):
            s, b = post(f"https://{host}/api/v1/ingest/sources/{SOURCE}/{t}", {"data": rows[i:i + BATCH]}, {"Authorization": "Bearer " + tok}, js=True)
            if s not in (200, 202):
                sys.exit(f"{t}: push failed at row {i}: HTTP {s} {b[:300]}")
            sent += len(rows[i:i + BATCH])
        print(f"{t:24} sent {sent}")


if __name__ == "__main__":
    main()
