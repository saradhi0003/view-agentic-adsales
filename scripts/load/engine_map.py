"""Map the P0 engine CSVs (data/csv/engine) onto view-rc sObjects.

Called by map_and_load.py for --org revenue. Rows whose keys already exist in the
original CSVs are left out, so the seed records in RC stay unchanged; only added
rows and the new P0 objects are upserted (on View_Key__c).

Operational feeds and learning-loop tables are not CRM records: they go to Data 360
through scripts/data360/ingest.py. Nothing here is loaded into view-af or view-cpq.
"""

from __future__ import annotations

import csv
import datetime as dt
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BASE_DIR = ROOT / "data" / "csv"
ENGINE_DIR = BASE_DIR / "engine"
TODAY = dt.date(2026, 12, 6)
PRICEBOOK_KEY = "PB-AD-2026"

ACCOUNT_TYPES = {
    "Holding Company": "Other",
    "Agency": "Other",
    "Advertiser": "Customer - Direct",
    "Brand": "Customer - Direct",
    "Programmatic Partner": "Technology Partner",
    "Rev-Share Partner": "Channel Partner / Reseller",
}
INDUSTRIES = {"Retail": "Retail", "Telecom": "Telecommunications", "Education": "Education", "Healthcare": "Healthcare",
              "Technology": "Technology", "Financial Services": "Finance", "Media": "Media", "Travel": "Transportation",
              "Transportation": "Transportation", "Automotive": "Manufacturing", "CPG": "Consumer Products",
              "Real Estate": "Other", "Industrial": "Manufacturing"}
STAGES = {"Prospecting": "Prospecting", "Discovery": "Qualification", "Proposal": "Proposal/Price Quote",
          "Negotiation": "Negotiation/Review", "Closed Won": "Closed Won", "Closed Lost": "Closed Lost"}
QUOTE_STATUS = {"Draft": "Draft", "Accepted": "Accepted", "Rejected": "Denied", "Superseded": "Draft"}

# Engine tables that are CRM records in view-rc (system of record). The rest go to Data 360.
SOR_FILES = ["accounts.csv", "brands.csv", "products.csv", "rate_card.csv", "opportunities.csv", "quotes.csv",
             "orders.csv", "campaigns.csv", "line_items.csv", "deals.csv", "commitments.csv", "creatives.csv",
             "political_records.csv", "invoices.csv", "payments.csv", "credit_memos.csv", "makegoods.csv",
             "revshare_terms.csv", "revshare_settlements.csv", "quotas.csv"]


def read(path: Path) -> list[dict[str, str]]:
    with path.open(newline="", encoding="utf-8") as fh:
        return list(csv.DictReader(fh))


def engine(name: str) -> list[dict[str, str]]:
    return read(ENGINE_DIR / name)


def base_keys(name: str, column: str) -> set[str]:
    return {row[column] for row in read(BASE_DIR / name)}


def write(path: Path, rows: list[dict]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fields = list(rows[0]) if rows else ["View_Key__c"]
    with path.open("w", newline="", encoding="utf-8") as fh:
        wr = csv.DictWriter(fh, fieldnames=fields, lineterminator="\n")
        wr.writeheader()
        wr.writerows(rows)


def pct(value: str) -> str:
    return "" if value in ("", None) else str(value)


def map_engine(out: Path, open_stages: bool = False) -> tuple[list[dict], list[dict]]:
    """Return (report, steps) and write one CSV per step under out/engine/."""
    if not ENGINE_DIR.is_dir():
        raise SystemExit("data/csv/engine is missing. Run: python3 data/generate.py")
    stages = dict(STAGES)
    if open_stages:
        stages["Closed Won"] = "Negotiation/Review"
    folder = out / "engine"
    report: list[dict] = []
    steps: list[dict] = []

    def add(source: str, sobject: str | None, rows: list[dict] | None, filename: str | None, reason: str, total: int | None = None) -> None:
        load = sobject is not None and rows is not None
        if load:
            write(folder / filename, rows)
            if rows:
                steps.append({"sobject": sobject, "file": f"engine/{filename}", "external_id": "View_Key__c"})
        report.append({"source": f"engine/{source}", "rows": total if total is not None else (len(rows) if rows is not None else len(engine(source))),
                       "upserted": len(rows) if rows is not None else 0, "target": sobject, "load": load and bool(rows),
                       "reason": reason, "output": f"engine/{filename}" if load else ""})

    # ---- Accounts: only the 22 added rows; parents and agency in a second pass ----
    acc = engine("accounts.csv")
    known = base_keys("accounts.csv", "AccountKey")
    added = [a for a in acc if a["AccountKey"] not in known]
    add("accounts.csv", "Account", [{
        "View_Key__c": a["AccountKey"], "Name": a["Name"], "Type": ACCOUNT_TYPES.get(a["Type"], "Other"),
        "View_Account_Type__c": a["Type"], "Industry": INDUSTRIES.get(a["Industry"], "Other"),
        "View_Industry__c": a["Industry"], "Owner_Key__c": a["OwnerKey"], "Credit_Limit__c": a["CreditLimit"],
        "Payment_Terms__c": a["Terms"]} for a in added], "Account_added.csv",
        f"{len(added)} added accounts (30 seeds unchanged). Capricorn Coffee is matched by name first if it already exists in RC.", total=len(acc))
    add("accounts.csv", "Account", [{"View_Key__c": a["AccountKey"], "Agency__r.View_Key__c": a["AgencyKey"]}
                                    for a in added if a["AgencyKey"]], "Account_added_agency.csv", "Pass 2: agency lookup for added advertisers.")

    add("brands.csv", "View_Brand__c", [{
        "View_Key__c": b["BrandKey"], "Account__r.View_Key__c": b["AccountKey"], "Category__c": b["Category"],
        "Safety_Tier__c": b["SafetyTier"]} for b in engine("brands.csv")], "View_Brand__c.csv", "New object View_Brand__c.")

    products = engine("products.csv")
    add("products.csv", None, None, None,
        "Not loaded. The 14 engine formats map onto existing ADS_ Product2 codes (MapsToProductCode); Flight__c keeps the ADS_ code "
        "in Product_Code__c and the engine code in Engine_Product_Code__c.")
    add("rate_card.csv", None, None, None,
        "Not loaded in P0. The live rate card stays View_Rate_Card__mdt (get_rate_card / price_lines). This file is the generator's "
        "reference for line rates; changing the money actions' rate card needs Raghu's OK.")
    maps_to = {p["ProductCode"]: p["MapsToProductCode"] for p in products}

    # ---- Opportunities and quotes: only added rows ----
    opp_known = base_keys("opportunities.csv", "OpportunityKey")
    acc_name = {a["AccountKey"]: a["Name"] for a in acc}
    opps = engine("opportunities.csv")
    add("opportunities.csv", "Opportunity", [{
        "View_Key__c": o["OppKey"], "Name": f"{acc_name[o['AccountKey']]} - {o['DealType'] or 'Deal'} {o['OppKey']}",
        "Account.View_Key__c": o["AccountKey"], "Agency__r.View_Key__c": o["AgencyKey"],
        "StageName": stages.get(o["Stage"], "Prospecting"), "View_Source_Stage__c": o["Stage"], "CloseDate": o["CloseDate"],
        "Amount": o["Amount"], "View_Deal_Type__c": o["DealType"], "View_Owner_Key__c": o["OwnerKey"],
        "Pricebook2.View_Key__c": PRICEBOOK_KEY} for o in opps if o["OppKey"] not in opp_known],
        "Opportunity_added.csv", "Added opportunities; 60 seeds unchanged.", total=len(opps))
    q_known = base_keys("quotes.csv", "QuoteKey")
    quotes = engine("quotes.csv")
    add("quotes.csv", "Quote", [{
        "View_Key__c": q["QuoteKey"], "Name": q["QuoteKey"], "Opportunity.View_Key__c": q["OppKey"],
        "Pricebook2.View_Key__c": PRICEBOOK_KEY, "Status": QUOTE_STATUS.get(q["Status"], "Draft"),
        "View_Source_Status__c": q["Status"], "View_Net_Amount__c": q["NetTotal"], "View_List_Total__c": q["ListTotal"],
        "View_Discount_Pct__c": pct(q["DiscountPct"]), "View_Max_Discount_Pct__c": q["DiscountPct"]}
        for q in quotes if q["QuoteKey"] not in q_known], "Quote_added.csv", "Added quotes; 60 seeds unchanged.", total=len(quotes))

    # ---- Orders, campaigns, line items ----
    orders = engine("orders.csv")
    order_by = {o["OrderKey"]: o for o in orders}
    o_known = base_keys("orders_ios.csv", "OrderKey")
    add("orders.csv", "Insertion_Order__c", [{
        "View_Key__c": o["OrderKey"], "Account__r.View_Key__c": o["AccountKey"], "Bill_To_Account__r.View_Key__c": o["BillToAccountKey"],
        "Opportunity__r.View_Key__c": o["OppKey"],
        "Status__c": "Completed" if dt.date.fromisoformat(o["FlightEnd"]) < TODAY else "Activated",
        "Effective_Date__c": o["FlightStart"], "End_Date__c": o["FlightEnd"], "Total_Amount__c": o["Amount"],
        "Deal_Type__c": o["DealType"], "Commission_Pct__c": o["CommissionPct"]}
        for o in orders if o["OrderKey"] not in o_known], "Insertion_Order__c_added.csv",
        "Added orders. The 20 seed orders keep their values (deal type for them is in the CSV only).", total=len(orders))
    add("campaigns.csv", "View_Campaign__c", [{
        "View_Key__c": c["CampaignKey"], "Insertion_Order__r.View_Key__c": c["OrderKey"], "Goal__c": c["Goal"],
        "KPI__c": c["KPI"], "Objective__c": c["Objective"]} for c in engine("campaigns.csv")],
        "View_Campaign__c.csv", "New object; the marketing Campaign object is not used.")
    f_known = base_keys("flights.csv", "FlightKey")
    lines = engine("line_items.csv")
    add("line_items.csv", "Flight__c", [{
        "View_Key__c": l["LineKey"], "Insertion_Order__r.View_Key__c": l["OrderKey"],
        "Account__r.View_Key__c": order_by[l["OrderKey"]]["AccountKey"], "Opportunity__r.View_Key__c": order_by[l["OrderKey"]]["OppKey"],
        "Product_Code__c": maps_to[l["ProductCode"]], "Engine_Product_Code__c": l["ProductCode"],
        "Start_Date__c": l["FlightStart"], "End_Date__c": l["FlightEnd"], "Goal_Impressions__c": l["GoalImpressions"],
        "Net_CPM__c": l["Rate"] if l["PricingModel"] == "CPM" else "", "Pricing_Model__c": l["PricingModel"],
        "Rate_Tier__c": l["Tier"], "Language__c": l["Language"], "Goal_Quantity__c": l["GoalQty"], "List_Rate__c": l["ListRate"],
        "Rate__c": l["Rate"], "Discount_Pct__c": pct(l["DiscountPct"]), "Line_Total__c": l["LineTotal"]}
        for l in lines if l["LineKey"] not in f_known], "Flight__c_added.csv", "Added line items on Flight__c; 27 seeds unchanged.", total=len(lines))

    deals = engine("deals.csv")
    d_known = base_keys("programmatic_deals.csv", "DealKey")
    add("deals.csv", "Programmatic_Deal__c", [{
        "View_Key__c": d["DealKey"], "Deal_Id__c": f"VIEW-{d['Type']}-{2000 + int(d['DealKey'][2:])}",
        "Deal_Type__c": "Programmatic Guaranteed" if d["Type"] == "PG" else "PMP",
        "Buyer_Account__r.View_Key__c": order_by[d["OrderKey"]]["AccountKey"] if d["OrderKey"] else "",
        "SSP_Partner__r.View_Key__c": "A029", "Insertion_Order__r.View_Key__c": d["OrderKey"],
        "Floor_CPM__c": d["Floor"] if d["Type"] == "PMP" else "", "Fixed_CPM__c": d["Floor"] if d["Type"] == "PG" else "",
        "Guaranteed__c": d["Guaranteed"], "Status__c": "Active"}
        for d in deals if d["DealKey"] not in d_known], "Programmatic_Deal__c_added.csv", "Added PG/PMP deals; 12 seeds unchanged.", total=len(deals))

    add("commitments.csv", "View_Commitment__c", [{
        "View_Key__c": c["CommitKey"], "Account__r.View_Key__c": c["AccountKey"], "Insertion_Order__r.View_Key__c": c["OrderKey"],
        "Commit_Amount__c": c["CommitAmount"], "Period__c": c["Period"], "Attainment_Pct__c": c["AttainmentPct"]}
        for c in engine("commitments.csv")], "View_Commitment__c.csv", "New object.")
    add("creatives.csv", "View_Creative__c", [{
        "View_Key__c": c["CreativeKey"], "Flight__r.View_Key__c": c["LineKey"], "Language__c": c["Language"],
        "Length_Sec__c": c["LengthSec"], "Spec_Status__c": c["SpecStatus"], "Approval_Status__c": c["ApprovalStatus"]}
        for c in engine("creatives.csv")], "View_Creative__c.csv", "New object.")
    add("political_records.csv", "View_PoliticalRecord__c", [{
        "View_Key__c": p["RecordKey"], "Insertion_Order__r.View_Key__c": p["OrderKey"], "Sponsor_Type__c": p["SponsorType"],
        "Window__c": p["Window"], "Disclosure__c": p["Disclosure"], "Rate_Check__c": p["RateCheck"], "Status__c": p["Status"]}
        for p in engine("political_records.csv")], "View_PoliticalRecord__c.csv", "New object.")

    # ---- Billing ----
    inv = engine("invoices.csv")
    i_known = base_keys("invoices.csv", "InvoiceKey")
    add("invoices.csv", "Invoice__c", [{
        "View_Key__c": i["InvoiceKey"], "Insertion_Order__r.View_Key__c": i["OrderKey"],
        "Bill_To_Account__r.View_Key__c": order_by[i["OrderKey"]]["BillToAccountKey"], "Invoice_Date__c": i["InvoiceDate"],
        "Due_Date__c": i["DueDate"], "Amount__c": i["Gross"], "Gross__c": i["Gross"], "Commission__c": i["Commission"],
        "Net_Due__c": i["NetDue"], "Disputed__c": i["Disputed"], "Billing_Basis__c": "Delivered (broadcast month)",
        "Status__c": i["Status"] if i["Status"] in {"Open", "Paid", "Overdue"} else "Open", "Rev_Rec_Method__c": "Ratably by delivery"}
        for i in inv if i["InvoiceKey"] not in i_known], "Invoice__c_added.csv",
        "Added invoices; 58 seeds unchanged. Disputed invoices load as Status Open with Disputed__c = true.", total=len(inv))
    pay = engine("payments.csv")
    p_known = base_keys("payments.csv", "PaymentKey")
    add("payments.csv", "Payment__c", [{
        "View_Key__c": p["PaymentKey"], "Invoice__r.View_Key__c": p["InvoiceKey"], "Payment_Date__c": p["PaidDate"],
        "Amount__c": p["Amount"], "Method__c": "ACH" if int(p["PaymentKey"][3:]) % 3 else "Wire", "Days_Late__c": p["DaysLate"]}
        for p in pay if p["PaymentKey"] not in p_known], "Payment__c_added.csv", "Added payments; 29 seeds unchanged.", total=len(pay))
    add("credit_memos.csv", "View_CreditMemo__c", [{
        "View_Key__c": m["MemoKey"], "Invoice__r.View_Key__c": m["InvoiceKey"], "Reason__c": m["Reason"], "Amount__c": m["Amount"]}
        for m in engine("credit_memos.csv")], "View_CreditMemo__c.csv", "New object.")
    add("makegoods.csv", "View_Makegood__c", [{
        "View_Key__c": m["MakegoodKey"], "Flight__r.View_Key__c": m["LineKey"], "Shortfall_Imps__c": m["ShortfallImps"],
        "Remedy__c": m["Remedy"], "Status__c": m["Status"]} for m in engine("makegoods.csv")], "View_Makegood__c.csv",
        "New object. Records only; makegood/credit math (ViewMakegoodCredit) is pending Raghu's OK.")
    add("revshare_terms.csv", "View_RevShareTerms__c", [{
        "View_Key__c": f"RST-{t['PartnerKey']}", "Partner__r.View_Key__c": t["PartnerKey"], "Share_Pct__c": t["SharePct"],
        "Basis__c": t["Basis"], "Settle_Day__c": t["SettleDay"]} for t in engine("revshare_terms.csv")],
        "View_RevShareTerms__c.csv", "New object; partners are Account rows of type Rev-Share Partner.")
    add("revshare_settlements.csv", "View_RevShareSettlement__c", [{
        "View_Key__c": s["SettlementKey"], "Partner__r.View_Key__c": s["PartnerKey"], "Month__c": s["Month"],
        "Revenue__c": s["Revenue"], "Payable__c": s["Payable"], "Status__c": s["Status"]} for s in engine("revshare_settlements.csv")],
        "View_RevShareSettlement__c.csv", "New object. Example data; rev-share math (ViewRevShare) is pending Raghu's OK.")
    add("quotas.csv", "View_Quota__c", [{
        "View_Key__c": q["QuotaKey"], "Kind__c": q["Kind"], "Rep_Key__c": q["RepKey"], "Rep_Name__c": q["RepName"],
        "Quarter__c": q["Quarter"], "Quota__c": q["Quota"], "Territory__c": q["Territory"]} for q in engine("quotas.csv")],
        "View_Quota__c.csv", "New object View_Quota__c (Territory2/quota not confirmed in view-rc).")

    covered = {r["source"].removeprefix("engine/") for r in report}
    missing = [n for n in SOR_FILES if n not in covered]
    if missing:
        raise SystemExit(f"Unmapped engine CSVs: {missing}")
    return report, steps


def expected_org_counts() -> dict[str, int]:
    """Rows each View_Key__c object should hold in view-rc after base + engine load (acceptance check)."""
    def n(name: str) -> int:
        return len(engine(name))
    return {
        "Account": n("accounts.csv"), "View_Brand__c": n("brands.csv"), "Opportunity": n("opportunities.csv"),
        "Quote": n("quotes.csv"), "Insertion_Order__c": n("orders.csv"), "View_Campaign__c": n("campaigns.csv"),
        "Flight__c": n("line_items.csv"), "Programmatic_Deal__c": n("deals.csv"), "View_Commitment__c": n("commitments.csv"),
        "View_Creative__c": n("creatives.csv"), "View_PoliticalRecord__c": n("political_records.csv"),
        "Invoice__c": n("invoices.csv"), "Payment__c": n("payments.csv"), "View_CreditMemo__c": n("credit_memos.csv"),
        "View_Makegood__c": n("makegoods.csv"), "View_RevShareTerms__c": n("revshare_terms.csv"),
        "View_RevShareSettlement__c": n("revshare_settlements.csv"), "View_Quota__c": n("quotas.csv"),
    }
