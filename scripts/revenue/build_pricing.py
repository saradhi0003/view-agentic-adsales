#!/usr/bin/env python3
"""Build the native Revenue Cloud pricing layer that mirrors the CPQ Phase 1 slice.

  python3 scripts/revenue/build_pricing.py --target-org view-rc

Idempotent: every record is looked up before it is created. Touches only the org
named by --target-org. Pieces that the API cannot create (pricing procedure
elements, configurator constraint rules, quote ramp segments) are listed at the end.
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

CTV = "ADS_CTV_Impressions"
PACKAGE = "ADS_Election_Season_Package_NEW"
INSIGHTS = "ADS_Data_Insights_Bundle_NEW"
DASHBOARD = "ADS_Attribution_Dashboard_License"
TAKEOVER = "ADS_Homepage_Takeover"
MONTHLY_MODEL = "Term Based - Monthly"
ONE_TIME_MODEL = "One Time"
SCHEDULE = "View Homepage Takeover Block Prices"
APPROVER = os.environ.get("VIEW_APPROVER_EMAIL", "approver@example.test")

manual: list[str] = []


def sf(target: str, args: list[str], check: bool = True) -> dict:
    command = ["sf", *args, "--target-org", target, "--json"]
    done = subprocess.run(command, text=True, capture_output=True)
    try:
        payload = json.loads(done.stdout or "{}")
    except json.JSONDecodeError:
        payload = {"status": 1, "message": done.stdout + done.stderr}
    if done.returncode != 0 and check:
        raise RuntimeError(f"{' '.join(command)}\n{payload.get('message') or done.stderr}")
    return payload


def query(target: str, soql: str) -> list[dict]:
    return sf(target, ["data", "query", "--query", soql])["result"]["records"]


def create(target: str, sobject: str, values: dict) -> str:
    pairs = " ".join(f"{k}='{v}'" if isinstance(v, str) else f"{k}={str(v).lower() if isinstance(v, bool) else v}" for k, v in values.items())
    result = sf(target, ["data", "create", "record", "--sobject", sobject, "--values", pairs])
    return result["result"]["id"]


def update(target: str, sobject: str, record_id: str, values: dict) -> None:
    pairs = " ".join(f"{k}='{v}'" if isinstance(v, str) else f"{k}={str(v).lower() if isinstance(v, bool) else v}" for k, v in values.items())
    sf(target, ["data", "update", "record", "--sobject", sobject, "--record-id", record_id, "--values", pairs])


def q(value: str) -> str:
    return value.replace("'", "\\'")


def products(target: str) -> dict[str, dict]:
    codes = "','".join([CTV, PACKAGE, INSIGHTS, DASHBOARD, TAKEOVER])
    return {r["ProductCode"]: r for r in query(target, f"SELECT Id, ProductCode, Type, ConfigureDuringSale FROM Product2 WHERE ProductCode IN ('{codes}')")}


def selling_models(target: str, prods: dict[str, dict]) -> None:
    models = {r["Name"]: r["Id"] for r in query(target, "SELECT Id, Name FROM ProductSellingModel WHERE Status = 'Active'")}
    wanted = [(CTV, MONTHLY_MODEL)] + [(code, ONE_TIME_MODEL) for code in (PACKAGE, INSIGHTS, DASHBOARD, TAKEOVER)]
    for code, model in wanted:
        if model not in models:
            print(f"SKIP selling model {model}: not in org")
            continue
        existing = query(target, f"SELECT Id FROM ProductSellingModelOption WHERE Product2Id = '{prods[code]['Id']}' AND ProductSellingModelId = '{models[model]}'")
        if existing:
            print(f"OK   {code} already has selling model {model}")
            continue
        create(target, "ProductSellingModelOption", {"Product2Id": prods[code]["Id"], "ProductSellingModelId": models[model], "IsDefault": True})
        print(f"NEW  {code} -> selling model {model}")


def bundles(target: str, prods: dict[str, dict]) -> None:
    for code in (PACKAGE, INSIGHTS):
        if prods[code].get("Type") != "Bundle":
            update(target, "Product2", prods[code]["Id"], {"Type": "Bundle", "ConfigureDuringSale": "Allowed"})
            print(f"SET  {code} Type=Bundle, ConfigureDuringSale=Allowed")
        else:
            print(f"OK   {code} already a bundle")
    rel = query(target, "SELECT Id FROM ProductRelationshipType WHERE MainProductRoleCat = 'Bundle' AND AssociatedProductRoleCat = 'BundleComponent'")
    if not rel:
        raise RuntimeError("No Bundle to Bundle Component relationship type in this org")
    rel_id = rel[0]["Id"]
    links = [(PACKAGE, INSIGHTS, "Package"), (INSIGHTS, DASHBOARD, "Insights")]
    for parent, child, group_name in links:
        groups = query(target, f"SELECT Id FROM ProductComponentGroup WHERE ParentProductId = '{prods[parent]['Id']}' AND Name = '{group_name}'")
        group_id = groups[0]["Id"] if groups else create(target, "ProductComponentGroup", {"Name": group_name, "ParentProductId": prods[parent]["Id"], "Sequence": 10})
        existing = query(target, f"SELECT Id FROM ProductRelatedComponent WHERE ParentProductId = '{prods[parent]['Id']}' AND ChildProductId = '{prods[child]['Id']}'")
        if existing:
            print(f"OK   component {parent} -> {child} exists")
            continue
        create(target, "ProductRelatedComponent", {
            "ParentProductId": prods[parent]["Id"],
            "ChildProductId": prods[child]["Id"],
            "ProductRelationshipTypeId": rel_id,
            "ProductComponentGroupId": group_id,
            "IsComponentRequired": True,
            "IsDefaultComponent": True,
            "Quantity": 1,
        })
        print(f"NEW  component {parent} -> {child} (required, group {group_name})")


def block_prices(target: str, prods: dict[str, dict]) -> None:
    spec = json.loads((ROOT / "cpq/slice/block_prices.json").read_text(encoding="utf-8"))
    books = query(target, "SELECT Id FROM Pricebook2 WHERE View_Key__c = 'PB-AD-2026'") or query(target, "SELECT Id FROM Pricebook2 WHERE IsStandard = true")
    found = query(target, f"SELECT Id, IsActive FROM PriceAdjustmentSchedule WHERE Name = '{SCHEDULE}'")
    if found:
        schedule_id = found[0]["Id"]
        print(f"OK   schedule {SCHEDULE} exists")
    else:
        schedule_id = create(target, "PriceAdjustmentSchedule", {
            "Name": SCHEDULE,
            "Description": "Block prices for Homepage Takeover per day, mirroring CPQ block prices.",
            "ScheduleType": "Volume",
            "AdjustmentMethod": "Range",
            "Pricebook2Id": books[0]["Id"],
            "EffectiveFrom": "2026-01-01T00:00:00.000Z",
        })
        print(f"NEW  schedule {SCHEDULE}")
    tiers = query(target, f"SELECT Id, LowerBound FROM PriceAdjustmentTier WHERE PriceAdjustmentScheduleId = '{schedule_id}'")
    have = {float(t["LowerBound"]) for t in tiers}
    for tier in spec["prices"]:
        if float(tier["lowerBound"]) in have:
            continue
        values = {
            "PriceAdjustmentScheduleId": schedule_id,
            "Product2Id": prods[TAKEOVER]["Id"],
            "LowerBound": tier["lowerBound"],
            "TierType": "OverrideAmount",
            "TierValue": tier["price"],
            "EffectiveFrom": "2026-01-01T00:00:00.000Z",
        }
        if tier["upperBound"] is not None:
            values["UpperBound"] = tier["upperBound"] + 1  # CPQ upper bound is inclusive; check tier semantics in the org
        create(target, "PriceAdjustmentTier", values)
        print(f"NEW  tier {tier['lowerBound']}-{tier['upperBound']} = {tier['price']}")
    update(target, "PriceAdjustmentSchedule", schedule_id, {"IsActive": True})
    print(f"SET  schedule {SCHEDULE} active")


def deploy_metadata(target: str, files: dict[str, str]) -> tuple[bool, str]:
    stage = Path(tempfile.mkdtemp())
    try:
        (stage / "sfdx-project.json").write_text(json.dumps({"packageDirectories": [{"path": "force-app", "default": True}], "sourceApiVersion": "64.0"}))
        for rel, content in files.items():
            path = stage / "force-app/main/default" / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
        done = subprocess.run(["sf", "project", "deploy", "start", "--source-dir", "force-app", "--target-org", target, "--json"], cwd=stage, text=True, capture_output=True)
        payload = json.loads(done.stdout or "{}")
        result = payload.get("result", {})
        if done.returncode == 0 and result.get("success"):
            return True, result.get("id", "")
        failures = result.get("details", {}).get("componentFailures", [])
        if isinstance(failures, dict):
            failures = [failures]
        return False, "; ".join(f"{f.get('fullName')}: {f.get('problem')}" for f in failures) or payload.get("message", done.stderr)
    finally:
        shutil.rmtree(stage, ignore_errors=True)


HEADER = '<?xml version="1.0" encoding="UTF-8"?>\n'

FLOOR_RULE = HEADER + """<CustomObject xmlns="http://soap.sforce.com/2006/04/metadata">
    <validationRules>
        <fullName>View_CTV_Floor_33_60</fullName>
        <active>true</active>
        <description>Mirrors the CPQ Floor CPM CTV price rule: CTV discount is capped at 20 percent, so the net unit price stays at or above the 33.60 floor (list 42.00).</description>
        <errorConditionFormula>AND(Product2.ProductCode = "ADS_CTV_Impressions", OR(Discount &gt; 20, NetUnitPrice &lt; 33.60))</errorConditionFormula>
        <errorMessage>CTV Impressions cannot be sold below the 33.60 floor (maximum discount 20 percent).</errorMessage>
    </validationRules>
</CustomObject>
"""

APPROVAL = HEADER + f"""<ApprovalProcess xmlns="http://soap.sforce.com/2006/04/metadata">
    <active>true</active>
    <allowRecall>true</allowRecall>
    <allowedSubmitters>
        <type>owner</type>
    </allowedSubmitters>
    <allowedSubmitters>
        <type>creator</type>
    </allowedSubmitters>
    <entryCriteria>
        <formula>View_Max_Discount_Pct__c &gt;= 15</formula>
    </entryCriteria>
    <finalApprovalRecordLock>false</finalApprovalRecordLock>
    <finalRejectionRecordLock>false</finalRejectionRecordLock>
    <label>View Discount 15 Plus</label>
    <processOrder>1</processOrder>
    <recordEditability>AdminOnly</recordEditability>
    <showApprovalHistory>true</showApprovalHistory>
    <approvalStep>
        <allowDelegate>false</allowDelegate>
        <assignedApprover>
            <whenMultipleApprovers>FirstResponse</whenMultipleApprovers>
            <approver>
                <name>{APPROVER}</name>
                <type>user</type>
            </approver>
        </assignedApprover>
        <label>Deal desk</label>
        <name>Deal_desk</name>
    </approvalStep>
</ApprovalProcess>
"""


def floor_rule(target: str) -> None:
    ok, info = deploy_metadata(target, {"objects/QuoteLineItem/QuoteLineItem.object-meta.xml": FLOOR_RULE})
    print(("OK   " if ok else "FAIL ") + f"floor validation rule QuoteLineItem.View_CTV_Floor_33_60 {info}")
    if not ok:
        manual.append("CTV floor rule: validation rule deploy failed, see message above")


def approval(target: str) -> None:
    ok, info = deploy_metadata(target, {"approvalProcesses/Quote.View_Discount_15_Plus.approvalProcess-meta.xml": APPROVAL})
    print(("OK   " if ok else "FAIL ") + f"approval process Quote.View_Discount_15_Plus {info}")
    if not ok:
        manual.append("15 percent approval on standard Quote: deploy failed, create it in Setup > Approval Processes")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target-org", required=True)
    target = parser.parse_args().target_org
    prods = products(target)
    missing = [c for c in (CTV, PACKAGE, INSIGHTS, DASHBOARD, TAKEOVER) if c not in prods]
    if missing:
        raise SystemExit(f"Missing products: {missing}")
    for step in (selling_models, bundles, block_prices):
        try:
            step(target, prods)
        except RuntimeError as error:
            print(f"FAIL {step.__name__}: {error}")
            manual.append(f"{step.__name__}: {error}")
    floor_rule(target)
    approval(target)
    manual.extend([
        "Pricing procedure: add a pricing procedure element (or use the adjustment schedule above) in Salesforce Pricing; expression set steps are not created by this script.",
        "Configurator constraint: Election Season Package requires Data and Insights Bundle. ProductConfigurationRule is not API-createable; the component is marked required instead.",
        "Quote ramp segments: one ramp segment per flight month on the CTV quote line, done on the quote.",
    ])
    print("\nManual or skipped:")
    for item in manual:
        print(" -", item)


if __name__ == "__main__":
    main()
