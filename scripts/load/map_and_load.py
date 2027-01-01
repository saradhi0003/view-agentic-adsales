#!/usr/bin/env python3
"""Map the fictional View CSVs onto sObjects and bulk-upsert them.

`map` writes Salesforce-ready CSVs and a report. It does not need an org.
`load` upserts those files with `sf data upsert bulk` on View_Key__c.
`reset` deletes rows this loader can recognize, child records first.

Run `map` before `load`. Load is idempotent: a second run updates the same keys.
"""

from __future__ import annotations

import argparse
import csv
import json
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from engine_map import expected_org_counts, map_engine  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
CSV_DIR = ROOT / "data" / "csv"
# En dash, matching the generated price book name.
PRICEBOOK_NAME = "AdSales Rate Card – Always-On 2026"
PRICEBOOK_KEY = "PB-AD-2026"
STANDARD_KEY = "STANDARD"

ACCOUNT_TYPES = {
    "Holding Company": "Other",
    "Agency": "Other",
    "Advertiser": "Customer - Direct",
    "Brand": "Customer - Direct",
    "Programmatic Partner": "Technology Partner",
}
INDUSTRIES = {
    "Retail": "Retail",
    "Telecom": "Telecommunications",
    "Education": "Education",
    "Healthcare": "Healthcare",
    "Technology": "Technology",
    "Financial Services": "Finance",
    "Media & Entertainment": "Media",
    "Travel": "Transportation",
    "Advertising": "Media",
    "Ad Tech": "Technology",
}
STAGES = {
    "Prospecting": "Prospecting",
    "Discovery": "Qualification",
    "Proposal": "Proposal/Price Quote",
    "Negotiation": "Negotiation/Review",
    "Closed Won": "Closed Won",
    "Closed Lost": "Closed Lost",
}
OPEN_STAGES = {**STAGES, "Closed Won": "Negotiation/Review"}
OPP_TYPES = {"New Business": "New Business", "Renewal": "Existing Business", "Upsell/Amendment": "Existing Business"}
LEAD_STATUS = {
    "Open": "Open - Not Contacted",
    "Working": "Working - Contacted",
    "MQL": "Working - Contacted",
    "SQL": "Working - Contacted",
    "Converted": "Working - Contacted",
    "Disqualified": "Closed - Not Converted",
}
LEAD_SOURCE = {
    "Webinar": "Other",
    "Content": "Other",
    "Event": "Other",
    "Paid Social": "Other",
    "Inbound Web": "Web",
}
CAMPAIGN_TYPE = {"Webinar": "Other", "Content": "Other", "Event": "Event", "Email": "Email"}
QUOTE_STATUS = {
    "Draft": "Draft",
    "In Review": "In Review",
    "Approved": "Approved",
    "Accepted": "Accepted",
    "Rejected": "Denied",
}
CASE_TYPE = {"Billing": "Problem", "Ad Ops": "Problem", "Success": "Question"}

SOURCE_FILES = [
    "users_personas.csv",
    "accounts.csv",
    "agency_advertiser_relationships.csv",
    "contacts.csv",
    "products.csv",
    "pricebook_entries.csv",
    "product_options.csv",
    "marketing_campaigns.csv",
    "leads.csv",
    "campaign_members.csv",
    "opportunities.csv",
    "quotes.csv",
    "quote_lines.csv",
    "orders_ios.csv",
    "flights.csv",
    "delivery_daily.csv",
    "programmatic_deals.csv",
    "bid_logs.csv",
    "invoices.csv",
    "payments.csv",
    "cases.csv",
]


def read_csv(name: str) -> list[dict[str, str]]:
    with (CSV_DIR / name).open(newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle))


def write_csv(path: Path, rows: list[dict], fieldnames: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fieldnames, lineterminator="\n", extrasaction="ignore")
        writer.writeheader()
        for row in rows:
            writer.writerow({key: row.get(key, "") for key in fieldnames})


def blank(value: str | None) -> str:
    return "" if value is None else str(value)


class Bundle:
    def __init__(self, org: str, out: Path, open_stages: bool, load_delivery: bool, load_quote_lines: bool):
        self.org = org
        self.out = out
        self.stages = OPEN_STAGES if open_stages else STAGES
        self.load_delivery = load_delivery
        self.load_quote_lines = load_quote_lines
        self.report: list[dict] = []
        self.steps: list[dict] = []

    def add(self, source: str, target: str | None, rows: list[dict] | None, fields: list[str] | None, filename: str | None, load: bool, reason: str) -> None:
        entry = {
            "source": source,
            "rows": len(rows) if rows is not None else len(read_csv(source)),
            "target": target,
            "load": load,
            "reason": reason,
            "output": filename,
        }
        self.report.append(entry)
        if filename and rows is not None and fields is not None:
            write_csv(self.out / filename, rows, fields)
        if load and filename and target:
            self.steps.append({"sobject": target, "file": filename, "external_id": "View_Key__c"})


def map_org(org: str, out: Path, open_stages: bool, load_delivery: bool, load_quote_lines: bool, engine: bool = False) -> dict:
    if org not in {"cpq", "revenue", "agentforce"}:
        raise SystemExit(f"Unknown org {org}")
    bundle = Bundle(org, out, open_stages, load_delivery, load_quote_lines)
    accounts = read_csv("accounts.csv")
    orders = {row["OrderKey"]: row for row in read_csv("orders_ios.csv")}

    bundle.add(
        "users_personas.csv",
        None,
        None,
        None,
        None,
        False,
        "Not loaded. Developer Edition has too few full Salesforce licenses to create these personas. Assign View_Ad_Sales by hand.",
    )

    account_rows = []
    parent_rows = []
    for row in accounts:
        account_rows.append(
            {
                "View_Key__c": row["AccountKey"],
                "Name": row["Name"],
                "Type": ACCOUNT_TYPES.get(row["Type"], "Other"),
                "View_Account_Type__c": row["Type"],
                "Industry": INDUSTRIES.get(row["Industry"], ""),
                "View_Industry__c": row["Industry"],
                "View_Region__c": row["Region"],
                "Ad_Server_Advertiser_Id__c": row["AdServerAdvertiserId"],
                "Billing_Customer_Id__c": row["BillingCustomerId"],
                "Owner_Key__c": row["OwnerKey"],
                "CSM_Key__c": row["CSMKey"],
            }
        )
        if row["ParentKey"] or row["AgencyKey"]:
            parent_rows.append(
                {
                    "View_Key__c": row["AccountKey"],
                    "Parent.View_Key__c": row["ParentKey"],
                    "Agency__r.View_Key__c": row["AgencyKey"],
                }
            )
    bundle.add(
        "accounts.csv",
        "Account",
        account_rows,
        list(account_rows[0]),
        "Account.csv",
        True,
        "Pass 1, no parent. Standard Type and Industry are mapped; the original values stay on View_ fields.",
    )
    bundle.report[-1]["source"] = "accounts.csv"
    write_csv(out / "Account_parents.csv", parent_rows, list(parent_rows[0]))
    bundle.steps.append({"sobject": "Account", "file": "Account_parents.csv", "external_id": "View_Key__c"})
    bundle.report.append(
        {
            "source": "accounts.csv",
            "rows": len(parent_rows),
            "target": "Account",
            "load": True,
            "reason": "Pass 2 sets Parent and Agency lookups after every account exists.",
            "output": "Account_parents.csv",
        }
    )

    relationships = []
    for row in read_csv("agency_advertiser_relationships.csv"):
        relationships.append(
            {
                "View_Key__c": row["RelationshipKey"],
                "Agency__r.View_Key__c": row["AgencyKey"],
                "Advertiser__r.View_Key__c": row["AdvertiserKey"],
                "Role__c": row["Role"],
                "Start_Date__c": row["StartDate"],
                "End_Date__c": row["EndDate"],
                "Billing_Party__c": row["BillingParty"],
            }
        )
    bundle.add("agency_advertiser_relationships.csv", "Agency_Relationship__c", relationships, list(relationships[0]), "Agency_Relationship__c.csv", True, "")

    contacts = []
    for row in read_csv("contacts.csv"):
        contacts.append(
            {
                "View_Key__c": row["ContactKey"],
                "Account.View_Key__c": row["AccountKey"],
                "FirstName": row["FirstName"],
                "LastName": row["LastName"],
                "Title": row["Title"],
                "Email": row["Email"],
                "View_Role__c": row["Role"],
            }
        )
    bundle.add("contacts.csv", "Contact", contacts, list(contacts[0]), "Contact.csv", True, "")

    products = []
    for row in read_csv("products.csv"):
        products.append(
            {
                "View_Key__c": row["ProductCode"],
                "Name": row["Name"],
                "ProductCode": row["ProductCode"],
                "IsActive": "true",
                "View_Family__c": row["Family"],
                "View_Charge_Type__c": row["ChargeType"],
                "View_Pricing_Notes__c": row["PricingNotes"],
                "View_Status__c": row["Status"],
                "View_Unit__c": row["Unit"],
            }
        )
    bundle.add(
        "products.csv",
        "Product2",
        products,
        list(products[0]),
        "Product2.csv",
        True,
        "Matched by ProductCode first so an org that already has ADS_ products is updated, not duplicated. Family is not written to the standard picklist.",
    )

    standard_pbe = []
    custom_pbe = []
    for row in read_csv("pricebook_entries.csv"):
        shared = {
            "Product2.View_Key__c": row["ProductCode"],
            "UnitPrice": row["UnitPrice"],
            "Floor_Price__c": row["FloorPrice"],
            "IsActive": "true",
        }
        standard_pbe.append({**shared, "View_Key__c": f"{STANDARD_KEY}|{row['ProductCode']}", "Pricebook2.View_Key__c": STANDARD_KEY})
        custom_pbe.append({**shared, "View_Key__c": f"{PRICEBOOK_KEY}|{row['ProductCode']}", "Pricebook2.View_Key__c": PRICEBOOK_KEY})
    bundle.add(
        "pricebook_entries.csv",
        "PricebookEntry",
        standard_pbe,
        list(standard_pbe[0]),
        "PricebookEntry_standard.csv",
        True,
        "Standard price book entries. The loader stamps View_Key__c STANDARD on the standard price book first.",
    )
    write_csv(out / "PricebookEntry_rate_card.csv", custom_pbe, list(custom_pbe[0]))
    bundle.steps.append({"sobject": "PricebookEntry", "file": "PricebookEntry_rate_card.csv", "external_id": "View_Key__c"})
    bundle.report.append(
        {
            "source": "pricebook_entries.csv",
            "rows": len(custom_pbe),
            "target": "PricebookEntry",
            "load": True,
            "reason": f"Custom price book {PRICEBOOK_NAME}.",
            "output": "PricebookEntry_rate_card.csv",
        }
    )

    bundle.add(
        "product_options.csv",
        "SBQQ__ProductOption__c",
        None,
        None,
        None,
        False,
        "Not bulk loaded. Phase 1 loads only the small nested bundle in cpq/slice via scripts/cpq/apply_slice.py.",
    )

    campaigns = []
    for row in read_csv("marketing_campaigns.csv"):
        campaigns.append(
            {
                "View_Key__c": row["CampaignKey"],
                "Name": row["Name"],
                "Type": CAMPAIGN_TYPE.get(row["Type"], "Other"),
                "StartDate": row["StartDate"],
                "Status": row["Status"],
                "IsActive": "true",
            }
        )
    if org in {"revenue", "agentforce"}:
        bundle.add("marketing_campaigns.csv", "Campaign", campaigns, list(campaigns[0]), "Campaign.csv", False, "Skipped. Campaigns are not available in this org.")
    else:
        bundle.add("marketing_campaigns.csv", "Campaign", campaigns, list(campaigns[0]), "Campaign.csv", True, "Campaign Type is mapped onto the standard picklist.")

    leads = []
    for row in read_csv("leads.csv"):
        leads.append(
            {
                "View_Key__c": row["LeadKey"],
                "Company": row["Company"],
                "FirstName": row["FirstName"],
                "LastName": row["LastName"],
                "Title": row["Title"],
                "Email": row["Email"],
                "Status": LEAD_STATUS.get(row["Status"], "Open - Not Contacted"),
                "LeadSource": LEAD_SOURCE.get(row["LeadSource"], "Other"),
                "View_Status__c": row["Status"],
                "View_Lead_Source__c": row["LeadSource"],
                "View_Score__c": row["Score"],
                "View_Owner_Key__c": row["OwnerKey"],
                "Converted_Account_Key__c": row["ConvertedAccountKey"],
            }
        )
    bundle.add(
        "leads.csv",
        "Lead",
        leads,
        list(leads[0]),
        "Lead.csv",
        True,
        "Converted leads are inserted as open leads. Salesforce will not insert a lead that is already converted. The original status is View_Status__c.",
    )

    members = []
    for row in read_csv("campaign_members.csv"):
        members.append(
            {
                "View_Key__c": f"{row['CampaignKey']}:{row['MemberType']}:{row['MemberKey']}",
                "Campaign.View_Key__c": row["CampaignKey"],
                "Lead.View_Key__c": row["MemberKey"] if row["MemberType"] == "Lead" else "",
                "Contact.View_Key__c": row["MemberKey"] if row["MemberType"] == "Contact" else "",
                "Status": "Sent",
                "View_Response__c": row["Status"],
            }
        )
    bundle.add(
        "campaign_members.csv",
        "CampaignMember",
        members,
        list(members[0]),
        "CampaignMember.csv",
        org not in {"revenue", "agentforce"},
        "Skipped. Campaigns are not available in this org." if org in {"revenue", "agentforce"} else "Status is Sent. The sample response (Sent, Responded, Attended) is stored on View_Response__c because Attended is not a default member status.",
    )

    opportunities = []
    for row in read_csv("opportunities.csv"):
        opportunities.append(
            {
                "View_Key__c": row["OpportunityKey"],
                "Name": row["Name"],
                "Account.View_Key__c": row["AccountKey"],
                "Agency__r.View_Key__c": row["AgencyKey"],
                "StageName": bundle.stages.get(row["StageName"], "Prospecting"),
                "View_Source_Stage__c": row["StageName"],
                "Type": OPP_TYPES.get(row["Type"], "New Business"),
                "View_Type__c": row["Type"],
                "CloseDate": row["CloseDate"],
                "Amount": row["Amount"],
                "Flight_Start__c": row["FlightStart"],
                "Flight_End__c": row["FlightEnd"],
                "View_Lead_Key__c": row["LeadSourceKey"],
                "View_Owner_Key__c": row["OwnerKey"],
                "Pricebook2.View_Key__c": PRICEBOOK_KEY,
            }
        )
    bundle.add(
        "opportunities.csv",
        "Opportunity",
        opportunities,
        list(opportunities[0]),
        "Opportunity.csv",
        True,
        "Stage names are mapped to a default sales process. Closed Won is loaded as Closed Won unless --open-stages-only is set. Owner is the running user; OwnerKey is stored as text.",
    )

    quotes = read_csv("quotes.csv")
    if org == "cpq":
        cpq_quotes = []
        for row in quotes:
            cpq_quotes.append(
                {
                    "View_Key__c": row["QuoteKey"],
                    "SBQQ__Account__r.View_Key__c": row["AccountKey"],
                    "SBQQ__Opportunity2__r.View_Key__c": row["OpportunityKey"],
                    "SBQQ__Primary__c": "true" if row["Primary"] == "true" else "false",
                    "SBQQ__Status__c": QUOTE_STATUS.get(row["Status"], "Draft"),
                    "SBQQ__Type__c": row["QuoteType"] if row["QuoteType"] in {"Quote", "Amendment", "Renewal"} else "Quote",
                    "SBQQ__StartDate__c": row["StartDate"],
                    "SBQQ__EndDate__c": row["EndDate"],
                    "View_Max_Discount_Pct__c": row["MaxLineDiscountPct"],
                    "View_Approval_Required__c": "true" if row["ApprovalRequired"] == "true" else "false",
                    "View_Approval_Level__c": row["ApprovalLevel"],
                    "View_Quote_Type__c": row["QuoteType"],
                    "View_Net_Amount__c": row["NetAmount"],
                    "View_Source_Status__c": row["Status"],
                }
            )
        bundle.add(
            "quotes.csv",
            "SBQQ__Quote__c",
            cpq_quotes,
            list(cpq_quotes[0]),
            "SBQQ__Quote__c.csv",
            True,
            "CPQ quote. The loader fills SBQQ__PricebookId__c with the rate card Id. Net amount is stored on View_Net_Amount__c because SBQQ net amount is calculated.",
        )
    else:
        std_quotes = []
        for row in quotes:
            std_quotes.append(
                {
                    "View_Key__c": row["QuoteKey"],
                    "Name": row["QuoteKey"],
                    "Opportunity.View_Key__c": row["OpportunityKey"],
                    "Pricebook2.View_Key__c": PRICEBOOK_KEY,
                    "Status": QUOTE_STATUS.get(row["Status"], "Draft"),
                    "ExpirationDate": row["EndDate"],
                    "View_Max_Discount_Pct__c": row["MaxLineDiscountPct"],
                    "View_Approval_Required__c": "true" if row["ApprovalRequired"] == "true" else "false",
                    "View_Approval_Level__c": row["ApprovalLevel"],
                    "View_Quote_Type__c": row["QuoteType"],
                    "View_Net_Amount__c": row["NetAmount"],
                    "View_Source_Status__c": row["Status"],
                }
            )
        bundle.add("quotes.csv", "Quote", std_quotes, list(std_quotes[0]), "Quote.csv", True, "Standard quote. CPQ quotes are not loaded in this org.")

    if org == "cpq":
        lines = []
        for row in read_csv("quote_lines.csv"):
            lines.append(
                {
                    "View_Key__c": row["QuoteLineKey"],
                    "SBQQ__Quote__r.View_Key__c": row["QuoteKey"],
                    "SBQQ__Product__r.View_Key__c": row["ProductCode"],
                    "SBQQ__Quantity__c": row["Quantity"],
                    "View_Parent_Line_Key__c": row["ParentLineKey"],
                    "View_Segment_Label__c": row["SegmentLabel"],
                    "View_Segment_Index__c": row["SegmentIndex"],
                    "View_List_Unit_Price__c": row["ListUnitPrice"],
                    "View_Discount_Pct__c": row["AdditionalDiscountPct"],
                    "View_Net_Total__c": row["NetTotal"],
                    "View_Unit__c": row["Unit"],
                }
            )
        bundle.add(
            "quote_lines.csv",
            "SBQQ__QuoteLine__c",
            lines,
            list(lines[0]),
            "SBQQ__QuoteLine__c.csv",
            load_quote_lines,
            "Target state only. Leave this off unless you accept that CPQ will not have calculated the line. Prefer the quote line editor.",
        )
    else:
        bundle.add(
            "quote_lines.csv",
            "SBQQ__QuoteLine__c",
            None,
            None,
            None,
            False,
            "CPQ quote lines are not loaded outside the CPQ package.",
        )

    ios = []
    for row in read_csv("orders_ios.csv"):
        item = {
            "View_Key__c": row["OrderKey"],
            "Account__r.View_Key__c": row["AccountKey"],
            "Bill_To_Account__r.View_Key__c": row["BillToAccountKey"],
            "Opportunity__r.View_Key__c": row["OpportunityKey"],
            "Status__c": row["Status"] if row["Status"] in {"Draft", "Activated", "Completed", "Cancelled"} else "Draft",
            "Effective_Date__c": row["EffectiveDate"],
            "End_Date__c": row["EndDate"],
            "Total_Amount__c": row["TotalAmount"],
            "Ad_Server_Order_Id__c": row["AdServerOrderId"],
            "ERP_Sales_Order_Id__c": row["ERPSalesOrderId"],
            "Contract_Key__c": row["ContractKey"],
        }
        if org == "cpq":
            item["CPQ_Quote__r.View_Key__c"] = row["QuoteKey"]
        else:
            item["Quote__r.View_Key__c"] = row["QuoteKey"]
        ios.append(item)
    bundle.add(
        "orders_ios.csv",
        "Insertion_Order__c",
        ios,
        list(ios[0]),
        "Insertion_Order__c.csv",
        True,
        "Loaded to Insertion Order, not the standard Order, so CPQ can still own Order later.",
    )

    flights = []
    for row in read_csv("flights.csv"):
        order = orders[row["OrderKey"]]
        flights.append(
            {
                "View_Key__c": row["FlightKey"],
                "Insertion_Order__r.View_Key__c": row["OrderKey"],
                "Account__r.View_Key__c": order["AccountKey"],
                "Opportunity__r.View_Key__c": order["OpportunityKey"],
                "Product_Code__c": row["ProductCode"],
                "Start_Date__c": row["StartDate"],
                "End_Date__c": row["EndDate"],
                "Goal_Impressions__c": row["GoalImpressions"],
                "Net_CPM__c": row["NetCPM"],
                "Ad_Server_Line_Item_Id__c": row["AdServerLineItemId"],
                "Quote_Line_Key__c": row["QuoteLineKey"],
            }
        )
    bundle.add("flights.csv", "Flight__c", flights, list(flights[0]), "Flight__c.csv", True, "")

    delivery = []
    for row in read_csv("delivery_daily.csv"):
        delivery.append(
            {
                "View_Key__c": row["delivery_id"],
                "Flight__r.View_Key__c": row["flight_id"],
                "Insertion_Order__r.View_Key__c": row["order_id"],
                "Product_Code__c": row["product_code"],
                "Ad_Server_Line_Item_Id__c": row["ad_server_line_item_id"],
                "Delivery_Date__c": row["delivery_date"].replace("Z", ".000+0000") if row["delivery_date"].endswith("Z") else row["delivery_date"],
                "Impressions__c": row["impressions"],
                "Clicks__c": row["clicks"],
                "Completed_Views__c": row["completed_views"],
                "Viewable_Impressions__c": row["viewable_impressions"],
                "Spend__c": row["spend"],
            }
        )
    bundle.add(
        "delivery_daily.csv",
        "Delivery_Daily__c",
        delivery,
        list(delivery[0]),
        "Delivery_Daily__c.csv",
        load_delivery,
        "CRM mirror. Loaded by default only for the Agentforce org. The Data 360 stream is the intended store; see scripts/data360/ingest.py.",
    )

    deals = []
    for row in read_csv("programmatic_deals.csv"):
        deals.append(
            {
                "View_Key__c": row["DealKey"],
                "Deal_Id__c": row["DealId"],
                "Deal_Type__c": row["DealType"],
                "Buyer_Account__r.View_Key__c": row["BuyerAccountKey"],
                "SSP_Partner__r.View_Key__c": row["SSPPartnerKey"],
                "DSP_Partner__r.View_Key__c": row["DSPPartnerKey"],
                "Floor_CPM__c": row["FloorCPM"],
                "Fixed_CPM__c": row["FixedCPM"],
                "Goal_Impressions__c": row["GoalImpressions"],
                "Start_Date__c": row["StartDate"],
                "End_Date__c": row["EndDate"],
                "Status__c": row["Status"] if row["Status"] in {"Draft", "Active", "Paused", "Ended"} else "Draft",
            }
        )
    bundle.add("programmatic_deals.csv", "Programmatic_Deal__c", deals, list(deals[0]), "Programmatic_Deal__c.csv", True, "")

    bundle.add(
        "bid_logs.csv",
        None,
        None,
        None,
        None,
        False,
        "Not a CRM object. Ingest to Data 360 with scripts/data360/ingest.py. 1,500 rows stay out of core.",
    )

    invoices = []
    for row in read_csv("invoices.csv"):
        invoices.append(
            {
                "View_Key__c": row["InvoiceKey"],
                "Insertion_Order__r.View_Key__c": row["OrderKey"],
                "Bill_To_Account__r.View_Key__c": row["BillToAccountKey"],
                "ERP_Invoice_Id__c": row["ERPInvoiceId"],
                "Invoice_Date__c": row["InvoiceDate"],
                "Due_Date__c": row["DueDate"],
                "Amount__c": row["Amount"],
                "Billing_Basis__c": row["BillingBasis"],
                "Status__c": row["Status"],
                "Rev_Rec_Method__c": row["RevRecMethod"],
            }
        )
    bundle.add("invoices.csv", "Invoice__c", invoices, list(invoices[0]), "Invoice__c.csv", True, "CRM mirror of the ERP mock.")

    payments = []
    for row in read_csv("payments.csv"):
        payments.append(
            {
                "View_Key__c": row["PaymentKey"],
                "Invoice__r.View_Key__c": row["InvoiceKey"],
                "Payment_Date__c": row["PaymentDate"],
                "Amount__c": row["Amount"],
                "Method__c": row["Method"],
            }
        )
    bundle.add("payments.csv", "Payment__c", payments, list(payments[0]), "Payment__c.csv", True, "")

    cases = []
    for row in read_csv("cases.csv"):
        cases.append(
            {
                "View_Key__c": row["CaseKey"],
                "Account.View_Key__c": row["AccountKey"],
                "Insertion_Order__r.View_Key__c": row["OrderKey"],
                "Subject": row["Subject"],
                "Status": row["Status"] if row["Status"] in {"New", "Working", "Escalated", "Closed"} else "New",
                "Priority": row["Priority"] if row["Priority"] in {"Low", "Medium", "High"} else "Medium",
                "Origin": "Web",
                "Type": CASE_TYPE.get(row["Type"], "Question"),
                "View_Type__c": row["Type"],
                "View_Owner_Key__c": row["OwnerKey"],
                "Order_Key__c": row["OrderKey"],
            }
        )
    bundle.add("cases.csv", "Case", cases, list(cases[0]), "Case.csv", True, "Origin is Web. The sample type is stored on View_Type__c.")

    covered = {entry["source"] for entry in bundle.report}
    missing = [name for name in SOURCE_FILES if name not in covered]
    if missing:
        raise SystemExit(f"Unmapped CSVs: {missing}")
    engine_report: list[dict] = []
    if engine and org == "revenue":
        # P0 engine rows (data/csv/engine): added rows and new objects only, after the seeds.
        engine_report, engine_steps = map_engine(out, open_stages)
        bundle.steps.extend(engine_steps)
    plan = {
        "org": org,
        "pricebook": PRICEBOOK_NAME,
        "load_delivery": load_delivery,
        "load_quote_lines": load_quote_lines,
        "files": bundle.report,
        "steps": bundle.steps,
        "engine": engine_report,
    }
    out.mkdir(parents=True, exist_ok=True)
    (out / "plan.json").write_text(json.dumps(plan, indent=2) + "\n", encoding="utf-8")
    return plan


def sf(target: str, args: list[str], check: bool = True) -> subprocess.CompletedProcess:
    if shutil.which("sf") is None:
        raise SystemExit("The sf CLI is not on PATH. Install @salesforce/cli, then log in. Mapping still works without it.")
    command = ["sf", *args, "--target-org", target]
    print("+", " ".join(command), flush=True)
    completed = subprocess.run(command, text=True, capture_output=True)
    if completed.stdout:
        print(completed.stdout)
    if completed.returncode != 0:
        print(completed.stderr, file=sys.stderr)
        if check:
            raise SystemExit(completed.returncode)
    return completed


def query_csv(target: str, soql: str) -> list[dict[str, str]]:
    completed = sf(target, ["data", "query", "--query", soql, "--result-format", "csv"])
    lines = [line for line in completed.stdout.splitlines() if line and not line.startswith("Querying") and not line.startswith("Total")]
    # sf sometimes prints a status line before the CSV. Find the header.
    start = 0
    for index, line in enumerate(lines):
        if line.startswith("Id,") or line.startswith('"Id"') or line.split(",")[0] in {"Id", "ProductCode"}:
            start = index
            break
    text = "\n".join(lines[start:])
    if not text.strip():
        return []
    return list(csv.DictReader(text.splitlines()))


def upsert_file(target: str, sobject: str, path: Path) -> None:
    sf(
        target,
        [
            "data",
            "upsert",
            "bulk",
            "--sobject",
            sobject,
            "--file",
            str(path),
            "--external-id",
            "View_Key__c",
            "--wait",
            "30",
            "--line-ending",
            "LF",
        ],
    )


def update_file(target: str, sobject: str, path: Path) -> None:
    sf(
        target,
        ["data", "update", "bulk", "--sobject", sobject, "--file", str(path), "--wait", "30", "--line-ending", "LF"],
    )


def ensure_pricebooks(target: str) -> str:
    rows = query_csv(target, "SELECT Id, Name, IsStandard, View_Key__c FROM Pricebook2")
    standard = next(row for row in rows if str(row.get("IsStandard", "")).lower() == "true")
    if standard.get("View_Key__c") != STANDARD_KEY:
        sf(
            target,
            ["data", "update", "record", "--sobject", "Pricebook2", "--record-id", standard["Id"], "--values", f"View_Key__c='{STANDARD_KEY}'"],
        )
    custom = [row for row in rows if row.get("Name") == PRICEBOOK_NAME or row.get("View_Key__c") == PRICEBOOK_KEY]
    if not custom:
        sf(
            target,
            [
                "data",
                "create",
                "record",
                "--sobject",
                "Pricebook2",
                "--values",
                f"Name='{PRICEBOOK_NAME}' IsActive=true View_Key__c='{PRICEBOOK_KEY}'",
            ],
        )
        rows = query_csv(target, f"SELECT Id FROM Pricebook2 WHERE View_Key__c = '{PRICEBOOK_KEY}'")
        return rows[0]["Id"]
    if custom[0].get("View_Key__c") != PRICEBOOK_KEY:
        sf(
            target,
            ["data", "update", "record", "--sobject", "Pricebook2", "--record-id", custom[0]["Id"], "--values", f"View_Key__c='{PRICEBOOK_KEY}' IsActive=true"],
        )
    return custom[0]["Id"]


def load_products(target: str, path: Path) -> None:
    rows = list(csv.DictReader(path.open(newline="", encoding="utf-8")))
    existing = query_csv(target, "SELECT Id, ProductCode, View_Key__c FROM Product2 WHERE ProductCode != null")
    by_code = {row["ProductCode"]: row for row in existing if row.get("ProductCode")}
    updates = []
    inserts = []
    for row in rows:
        current = by_code.get(row["ProductCode"])
        if current:
            updates.append({"Id": current["Id"], **row})
        else:
            inserts.append(row)
    if updates:
        update_path = path.with_name("Product2_update.csv")
        write_csv(update_path, updates, ["Id", *rows[0].keys()])
        update_file(target, "Product2", update_path)
    if inserts:
        insert_path = path.with_name("Product2_insert.csv")
        write_csv(insert_path, inserts, list(rows[0].keys()))
        upsert_file(target, "Product2", insert_path)


def claim_seed_by_name(target: str, name: str, key: str) -> None:
    """If the org already has this seed account without a View key, stamp the key so upsert updates it."""
    rows = query_csv(target, f"SELECT Id FROM Account WHERE Name = '{name}' AND View_Key__c = null LIMIT 1")
    if rows:
        sf(target, ["data", "update", "record", "--sobject", "Account", "--record-id", rows[0]["Id"], "--values", f"View_Key__c='{key}'"])
        print(f"Matched existing account {name} to {key}.")


def load_org(org: str, target: str, out: Path, open_stages: bool, load_delivery: bool, load_quote_lines: bool, engine: bool = False) -> None:
    if org == "agentforce":
        # No seed data in the Agentforce org. Data 360 unifies data from the CPQ and Revenue Cloud orgs.
        print("Skipped: seed data is not loaded into the Agentforce org. Data 360 unifies it from the CPQ and Revenue Cloud orgs.")
        return
    plan = map_org(org, out, open_stages, load_delivery, load_quote_lines, engine)
    pricebook_id = ensure_pricebooks(target)
    if engine and org == "revenue":
        claim_seed_by_name(target, "Capricorn Coffee", "A031")
    if org == "cpq":
        quote_path = out / "SBQQ__Quote__c.csv"
        rows = list(csv.DictReader(quote_path.open(newline="", encoding="utf-8")))
        for row in rows:
            row["SBQQ__PricebookId__c"] = pricebook_id
        fields = list(rows[0].keys())
        if "SBQQ__PricebookId__c" not in fields:
            fields.append("SBQQ__PricebookId__c")
        write_csv(quote_path, rows, fields)
    for step in plan["steps"]:
        path = out / step["file"]
        if step["sobject"] == "Product2" and step["file"] == "Product2.csv":
            load_products(target, path)
            continue
        upsert_file(target, step["sobject"], path)
    print(f"Loaded {org} into {target}.")


def delete_where(target: str, sobject: str, where: str | None) -> None:
    soql = f"SELECT Id FROM {sobject}"
    if where:
        soql += " WHERE " + where
    completed = sf(target, ["data", "query", "--query", soql, "--result-format", "csv"], check=False)
    if completed.returncode != 0:
        print(f"Skip {sobject}: not available in this org.", file=sys.stderr)
        return
    rows = []
    reader = csv.DictReader([line for line in completed.stdout.splitlines() if "," in line or line == "Id"])
    for row in reader:
        if row.get("Id") and row["Id"] != "Id":
            rows.append({"Id": row["Id"]})
    if not rows:
        print(f"{sobject}: nothing to delete")
        return
    path = Path("/tmp") / f"view-delete-{sobject.replace('__', '_')}.csv"
    write_csv(path, rows, ["Id"])
    sf(target, ["data", "delete", "bulk", "--sobject", sobject, "--file", str(path), "--wait", "30"], check=False)


def verify_org(target: str) -> int:
    """Acceptance: View_Key__c row counts per object in view-rc match the engine CSVs."""
    failures = 0
    for sobject, expected in expected_org_counts().items():
        completed = sf(target, ["data", "query", "--query", f"SELECT COUNT() FROM {sobject} WHERE View_Key__c != null", "--json"], check=False)
        try:
            actual = int(json.loads(completed.stdout)["result"]["totalSize"])
        except (ValueError, KeyError, TypeError):
            actual = -1
        flag = "ok" if actual == expected else "MISMATCH"
        failures += flag != "ok"
        print(f"{sobject:30} expected {expected:6} actual {actual:6} {flag}")
    return failures


def reset_org(org: str, target: str, include_catalog: bool) -> None:
    order = [
        ("View_Creative__c", None),
        ("View_Makegood__c", None),
        ("View_Targeting__c", None),
        ("View_CreditMemo__c", None),
        ("View_Campaign__c", None),
        ("View_Commitment__c", None),
        ("View_PoliticalRecord__c", None),
        ("View_RevShareSettlement__c", None),
        ("View_RevShareTerms__c", None),
        ("View_AvailHold__c", None),
        ("View_Brand__c", None),
        ("View_Quota__c", None),
        ("Delivery_Daily__c", None),
        ("Payment__c", None),
        ("Flight__c", None),
        ("Invoice__c", None),
        ("Programmatic_Deal__c", None),
        ("Agent_Run_Log__c", None),
        ("Case", "View_Key__c != null"),
        ("CampaignMember", "View_Key__c != null"),
        ("Agency_Relationship__c", None),
    ]
    if org == "cpq":
        order.append(("SBQQ__QuoteLine__c", "View_Key__c != null"))
        order.append(("SBQQ__Quote__c", "View_Key__c != null"))
    order.extend(
        [
            ("Insertion_Order__c", None),
            ("Quote", "View_Key__c != null"),
            ("Opportunity", "View_Key__c != null"),
            ("Lead", "View_Key__c != null"),
            ("Contact", "View_Key__c != null"),
            ("Campaign", "View_Key__c != null"),
            ("Account", "View_Key__c != null"),
        ]
    )
    if include_catalog:
        order.extend(
            [
                ("PricebookEntry", "View_Key__c != null"),
                ("Product2", "View_Key__c != null"),
            ]
        )
    for sobject, where in order:
        delete_where(target, sobject, where)
    print("Reset finished. Products stay unless you passed --include-catalog.")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Map and load View CSVs")
    sub = parser.add_subparsers(dest="command", required=True)

    def add_common(command: argparse.ArgumentParser, need_target: bool) -> None:
        command.add_argument("--org", required=True, choices=["cpq", "revenue", "agentforce"])
        command.add_argument("--include-delivery", action="store_true")
        command.add_argument("--skip-delivery", action="store_true")
        command.add_argument("--quote-lines", action="store_true")
        command.add_argument("--open-stages-only", action="store_true")
        command.add_argument("--skip-engine", action="store_true", help="Revenue only: leave out the P0 engine rows in data/csv/engine.")
        if need_target:
            command.add_argument("--target-org", required=True)

    map_parser = sub.add_parser("map")
    add_common(map_parser, False)
    map_parser.add_argument("--out", required=True)

    load_parser = sub.add_parser("load")
    add_common(load_parser, True)
    load_parser.add_argument("--out", default="")

    reset_parser = sub.add_parser("reset")
    reset_parser.add_argument("--org", required=True, choices=["cpq", "revenue", "agentforce"])
    reset_parser.add_argument("--target-org", required=True)
    reset_parser.add_argument("--include-catalog", action="store_true")

    verify_parser = sub.add_parser("verify", help="Compare View_Key__c row counts in view-rc with the engine CSVs.")
    verify_parser.add_argument("--target-org", required=True)
    return parser


def delivery_flag(args: argparse.Namespace) -> bool:
    if getattr(args, "skip_delivery", False):
        return False
    if getattr(args, "include_delivery", False):
        return True
    return args.org == "agentforce"


def main(argv: list[str] | None = None) -> None:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.command == "map":
        plan = map_org(args.org, Path(args.out), args.open_stages_only, delivery_flag(args), args.quote_lines, not args.skip_engine)
        loaded = [step["file"] for step in plan["steps"]]
        print(f"Mapped {args.org}: {len(plan['files'])} report rows, {len(loaded)} load files -> {args.out}")
        return
    if args.command == "load":
        out = Path(args.out) if args.out else ROOT / "build" / "mapped" / args.org
        load_org(args.org, args.target_org, out, args.open_stages_only, delivery_flag(args), args.quote_lines, not args.skip_engine)
        return
    if args.command == "verify":
        raise SystemExit(1 if verify_org(args.target_org) else 0)
    if args.command == "reset":
        reset_org(args.org, args.target_org, args.include_catalog)
        return
    raise SystemExit(f"Unknown command {args.command}")


if __name__ == "__main__":
    main()
