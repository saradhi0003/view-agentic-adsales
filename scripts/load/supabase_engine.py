#!/usr/bin/env python3
"""Load the P0 engine tables and the 13 Data 360 feeds into Supabase schema view_engine.

view-rc (Developer Edition, 5 MB data) cannot hold these rows, so they live only in the
Supabase View demo project. Data 360 reads them through its PostgreSQL connector.

    python3 scripts/load/map_and_load.py map --org revenue --out build/mapped/revenue   # first
    python3 scripts/load/supabase_engine.py migrate   # apply supabase/migrations/20261212_view_engine.sql
    python3 scripts/load/supabase_engine.py load      # COPY (truncate + reload, idempotent)
    python3 scripts/load/supabase_engine.py verify    # row counts vs expected

Connection: env VIEW_SUPABASE_DB_URL (session pooler URI). It is never printed or logged.
Needs the psql client. Does not touch the public schema or the buyer_* tables.
"""
from __future__ import annotations

import csv
import io
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CSV = ROOT / "data" / "csv"
MAPPED = ROOT / "build" / "mapped" / "revenue"
ENGINE_MAPPED = MAPPED / "engine"
MIGRATION = ROOT / "supabase" / "migrations" / "20261212_view_engine.sql"

# table -> (list of source CSVs, source columns in table order after record_id, record_id builder)
RC_TABLES = {
    "commitment": (["View_Commitment__c.csv"], ["View_Key__c", "View_Key__c", "Account__r.View_Key__c", "Insertion_Order__r.View_Key__c", "Commit_Amount__c", "Period__c", "Attainment_Pct__c"]),
    "creative": (["View_Creative__c.csv"], ["View_Key__c", "View_Key__c", "Flight__r.View_Key__c", "Language__c", "Length_Sec__c", "Spec_Status__c", "Approval_Status__c"]),
    "political_record": (["View_PoliticalRecord__c.csv"], ["View_Key__c", "View_Key__c", "Insertion_Order__r.View_Key__c", "Sponsor_Type__c", "Window__c", "Disclosure__c", "Rate_Check__c", "Status__c"]),
    "credit_memo": (["View_CreditMemo__c.csv"], ["View_Key__c", "View_Key__c", "Invoice__r.View_Key__c", "Reason__c", "Amount__c"]),
    "makegood": (["View_Makegood__c.csv"], ["View_Key__c", "View_Key__c", "Flight__r.View_Key__c", "Shortfall_Imps__c", "Remedy__c", "Status__c"]),
    "revshare_terms": (["View_RevShareTerms__c.csv"], ["View_Key__c", "View_Key__c", "Partner__r.View_Key__c", "Share_Pct__c", "Basis__c", "Settle_Day__c"]),
    "revshare_settlement": (["View_RevShareSettlement__c.csv"], ["View_Key__c", "View_Key__c", "Partner__r.View_Key__c", "Month__c", "Revenue__c", "Payable__c", "Status__c"]),
    "quota": (["View_Quota__c.csv"], ["View_Key__c", "View_Key__c", "Kind__c", "Rep_Key__c", "Rep_Name__c", "Quarter__c", "Quota__c", "Territory__c"]),
}
INVOICE_COLS = ["View_Key__c", "View_Key__c", "Insertion_Order__r.View_Key__c", "Bill_To_Account__r.View_Key__c", "ERP_Invoice_Id__c",
                "Invoice_Date__c", "Due_Date__c", "Amount__c", "Gross__c", "Commission__c", "Net_Due__c", "Disputed__c",
                "Billing_Basis__c", "Status__c", "Rev_Rec_Method__c"]
PAYMENT_COLS = ["View_Key__c", "View_Key__c", "Invoice__r.View_Key__c", "Payment_Date__c", "Amount__c", "Method__c", "Days_Late__c"]

FEEDS = {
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
EXPECTED = {
    "commitment": 20, "creative": 900, "political_record": 42, "credit_memo": 30, "makegood": 48,
    "revshare_terms": 6, "revshare_settlement": 60, "quota": 54, "invoice": 440, "payment": 400,
    "view_placement": 36, "view_avail_forecast": 25920, "view_segment": 48, "view_segment_size": 5760,
    "view_delivery_log": 21000, "view_measurement": 2100, "view_conversion": 8400, "view_consent_rule": 24,
    "view_brand_safety_rule": 30, "view_event": 40, "view_decision_log": 5000, "view_playbook_stat": 120,
    "view_forecast_snapshot": 624,
}


def read(path: Path) -> list[dict]:
    with path.open(newline="", encoding="utf-8") as h:
        return list(csv.DictReader(h))


def psql(sql: str | None = None, stdin: str | None = None) -> str:
    url = os.environ.get("VIEW_SUPABASE_DB_URL")
    if not url:
        sys.exit("VIEW_SUPABASE_DB_URL is not set")
    cmd = ["psql", url, "-X", "-q", "-v", "ON_ERROR_STOP=1", "-At"]
    if sql is not None:
        cmd += ["-c", sql]
    env = {**os.environ, "PGSSLMODE": os.environ.get("PGSSLMODE", "require")}
    p = subprocess.run(cmd, input=stdin, capture_output=True, text=True, env=env)
    if p.returncode:
        sys.exit(p.stderr.replace(url, "<VIEW_SUPABASE_DB_URL>").strip())
    return p.stdout


def to_csv(rows: list[list[str]]) -> str:
    buf = io.StringIO()
    csv.writer(buf, lineterminator="\n").writerows(rows)
    return buf.getvalue()


def copy_into(table: str, rows: list[list[str]]) -> None:
    psql(f"truncate view_engine.{table}")
    cols = psql(
        "select string_agg(quote_ident(column_name), ',' order by ordinal_position) "
        f"from information_schema.columns where table_schema='view_engine' and table_name='{table}' "
        "and column_name <> 'last_modified'"
    ).strip()
    psql(f"\\copy view_engine.{table} ({cols}) from stdin with (format csv, null '')", stdin=to_csv(rows))
    print(f"{table:24} loaded {len(rows)}")


def invoices() -> list[list[str]]:
    eng = {r["InvoiceKey"]: r for r in read(CSV / "engine" / "invoices.csv")}
    out = []
    for r in read(MAPPED / "Invoice__c.csv") + read(ENGINE_MAPPED / "Invoice__c_added.csv"):
        e = eng.get(r["View_Key__c"], {})
        r = {**r}
        for col, src in (("Gross__c", "Gross"), ("Commission__c", "Commission"), ("Net_Due__c", "NetDue"), ("Disputed__c", "Disputed")):
            if not r.get(col):
                r[col] = e.get(src, "")
        out.append([r.get(c, "") for c in INVOICE_COLS])
    return out


def payments() -> list[list[str]]:
    eng = {r["PaymentKey"]: r for r in read(CSV / "engine" / "payments.csv")}
    out = []
    for r in read(MAPPED / "Payment__c.csv") + read(ENGINE_MAPPED / "Payment__c_added.csv"):
        r = {**r}
        if not r.get("Days_Late__c"):
            r["Days_Late__c"] = eng.get(r["View_Key__c"], {}).get("DaysLate", "")
        out.append([r.get(c, "") for c in PAYMENT_COLS])
    return out


def load() -> None:
    for table, (files, cols) in RC_TABLES.items():
        rows = [[r.get(c, "") for c in cols] for f in files for r in read(ENGINE_MAPPED / f)]
        copy_into(table, rows)
    copy_into("invoice", invoices())
    copy_into("payment", payments())
    for table, (path, keys) in FEEDS.items():
        rows = [["|".join(r[k] for k in keys)] + list(r.values()) for r in read(CSV / path)]
        copy_into(table, rows)


def verify() -> int:
    sql = " union all ".join(f"select '{t}', count(*) from view_engine.{t}" for t in EXPECTED)
    got = dict(line.split("|") for line in psql(sql).strip().splitlines())
    bad = 0
    for t, exp in EXPECTED.items():
        n = int(got.get(t, -1))
        ok = n == exp
        bad += not ok
        print(f"{t:24} expected {exp:6} actual {n:6} {'ok' if ok else 'MISMATCH'}")
    return 1 if bad else 0


def main() -> None:
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "migrate":
        psql(stdin=MIGRATION.read_text())
        print("migration applied")
    elif cmd == "load":
        load()
    elif cmd == "verify":
        sys.exit(verify())
    elif cmd == "build":  # offline: write the COPY files and print counts, no connection
        out = ROOT / "build" / "supabase"
        out.mkdir(parents=True, exist_ok=True)
        for table, (files, cols) in RC_TABLES.items():
            rows = [[r.get(c, "") for c in cols] for f in files for r in read(ENGINE_MAPPED / f)]
            (out / f"{table}.csv").write_text(to_csv(rows))
        (out / "invoice.csv").write_text(to_csv(invoices()))
        (out / "payment.csv").write_text(to_csv(payments()))
        for table, (path, keys) in FEEDS.items():
            rows = [["|".join(r[k] for k in keys)] + list(r.values()) for r in read(CSV / path)]
            (out / f"{table}.csv").write_text(to_csv(rows))
        for t, exp in EXPECTED.items():
            n = sum(1 for _ in csv.reader((out / f"{t}.csv").open()))
            print(f"{t:24} expected {exp:6} built {n:6} {'ok' if n == exp else 'MISMATCH'}")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
