#!/usr/bin/env python3
"""Load the Phase 1 CPQ slice.

Default is a dry run: it checks the JSON and prints the records and the click
path. Pass --execute --target-org to upsert with the sf CLI. CPQ field names
are the v258 subscriber fields. If an upsert errors, use the click path in
docs/cpq-slice.md. The MDQ month dimension and the approval rule are click-only.
"""

from __future__ import annotations

import argparse
import csv
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SLICE = ROOT / "cpq" / "slice"


def load(name: str):
    return json.loads((SLICE / name).read_text(encoding="utf-8"))


def write_csv(path: Path, rows: list[dict], fields: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def summary() -> dict:
    mdq = load("mdq_ctv_product.json")
    bundle = load("nested_bundle.json")
    blocks = load("block_prices.json")
    rule = load("floor_price_rule.json")
    approval = load("approval_condition.json")
    return {
        "mdq_product": mdq["productCode"],
        "nested_parent": bundle["parent"]["productCode"],
        "nested_child": bundle["childBundle"]["productCode"],
        "options": len(bundle["options"]),
        "block_product": blocks["productCode"],
        "block_tiers": len(blocks["prices"]),
        "price_rule": rule["viewKey"],
        "approval": approval["entryCriteria"],
    }


def product_rows() -> list[dict]:
    mdq = load("mdq_ctv_product.json")
    bundle = load("nested_bundle.json")
    blocks = load("block_prices.json")
    rows = []
    rows.append({"View_Key__c": mdq["productCode"], "ProductCode": mdq["productCode"], "Name": mdq["name"], "IsActive": "true", **mdq["fields"]})
    rows.append(
        {
            "View_Key__c": bundle["parent"]["productCode"],
            "ProductCode": bundle["parent"]["productCode"],
            "Name": bundle["parent"]["name"],
            "IsActive": "true",
            **bundle["parent"]["fields"],
        }
    )
    rows.append(
        {
            "View_Key__c": bundle["childBundle"]["productCode"],
            "ProductCode": bundle["childBundle"]["productCode"],
            "Name": bundle["childBundle"]["name"],
            "IsActive": "true",
            **bundle["childBundle"]["fields"],
        }
    )
    rows.append(
        {
            "View_Key__c": blocks["productCode"],
            "ProductCode": blocks["productCode"],
            "Name": blocks["name"],
            "IsActive": "true",
            "SBQQ__BlockPricingField__c": blocks["blockPricingField"],
        }
    )
    return rows


def build_csvs(out: Path) -> None:
    bundle = load("nested_bundle.json")
    blocks = load("block_prices.json")
    rule = load("floor_price_rule.json")
    products = product_rows()
    # Field union so each product can carry only the CPQ fields it needs.
    fields = []
    for row in products:
        for key in row:
            if key not in fields:
                fields.append(key)
    write_csv(out / "slice_products.csv", [{key: row.get(key, "") for key in fields} for row in products], fields)
    write_csv(
        out / "slice_features.csv",
        [
            {
                "View_Key__c": feature["viewKey"],
                "Name": feature["name"],
                "SBQQ__ConfiguredSKU__r.View_Key__c": feature["parentProductCode"],
                "SBQQ__Number__c": feature["number"],
            }
            for feature in bundle["features"]
        ],
        ["View_Key__c", "Name", "SBQQ__ConfiguredSKU__r.View_Key__c", "SBQQ__Number__c"],
    )
    write_csv(
        out / "slice_options.csv",
        [
            {
                "View_Key__c": option["viewKey"],
                "SBQQ__ConfiguredSKU__r.View_Key__c": option["parentProductCode"],
                "SBQQ__OptionalSKU__r.View_Key__c": option["optionProductCode"],
                "SBQQ__Feature__r.View_Key__c": option["featureKey"],
                "SBQQ__Number__c": option["number"],
                "SBQQ__Required__c": "true" if option["required"] else "false",
                "SBQQ__Selected__c": "true" if option["selected"] else "false",
                "SBQQ__Type__c": option["type"],
                "SBQQ__Quantity__c": "1",
            }
            for option in bundle["options"]
        ],
        [
            "View_Key__c",
            "SBQQ__ConfiguredSKU__r.View_Key__c",
            "SBQQ__OptionalSKU__r.View_Key__c",
            "SBQQ__Feature__r.View_Key__c",
            "SBQQ__Number__c",
            "SBQQ__Required__c",
            "SBQQ__Selected__c",
            "SBQQ__Type__c",
            "SBQQ__Quantity__c",
        ],
    )
    write_csv(
        out / "slice_block_prices.csv",
        [
            {
                "View_Key__c": tier["viewKey"],
                "SBQQ__Product__r.View_Key__c": blocks["productCode"],
                "SBQQ__LowerBound__c": tier["lowerBound"],
                "SBQQ__UpperBound__c": "" if tier["upperBound"] is None else tier["upperBound"],
                "SBQQ__Price__c": tier["price"],
            }
            for tier in blocks["prices"]
        ],
        ["View_Key__c", "SBQQ__Product__r.View_Key__c", "SBQQ__LowerBound__c", "SBQQ__UpperBound__c", "SBQQ__Price__c"],
    )
    write_csv(
        out / "slice_price_rule.csv",
        [
            {
                "View_Key__c": rule["viewKey"],
                "Name": rule["name"],
                "SBQQ__Active__c": "true" if rule["active"] else "false",
                "SBQQ__EvaluationEvent__c": rule["evaluationEvent"],
                "SBQQ__ConditionsMet__c": rule["conditionsMet"],
                # Calculator scope; blank fails price actions with "does not match Evaluation Scope".
                "SBQQ__TargetObject__c": "Calculator",
            }
        ],
        ["View_Key__c", "Name", "SBQQ__Active__c", "SBQQ__EvaluationEvent__c", "SBQQ__ConditionsMet__c", "SBQQ__TargetObject__c"],
    )
    write_csv(
        out / "slice_price_conditions.csv",
        [
            {
                "View_Key__c": condition["viewKey"],
                "SBQQ__Rule__r.View_Key__c": rule["viewKey"],
                "SBQQ__Object__c": condition["object"],
                "SBQQ__Field__c": condition["field"],
                "SBQQ__Operator__c": condition["operator"],
                "SBQQ__FilterType__c": condition["filterType"],
                "SBQQ__Value__c": condition["value"],
                "SBQQ__Index__c": index,
            }
            for index, condition in enumerate(rule["conditions"], start=1)
        ],
        [
            "View_Key__c",
            "SBQQ__Rule__r.View_Key__c",
            "SBQQ__Object__c",
            "SBQQ__Field__c",
            "SBQQ__Operator__c",
            "SBQQ__FilterType__c",
            "SBQQ__Value__c",
            "SBQQ__Index__c",
        ],
    )
    write_csv(
        out / "slice_price_actions.csv",
        [
            {
                "View_Key__c": action["viewKey"],
                "SBQQ__Rule__r.View_Key__c": rule["viewKey"],
                "SBQQ__TargetObject__c": action["targetObject"],
                "SBQQ__Field__c": action["field"],
                "SBQQ__Value__c": action["value"],
                "SBQQ__Order__c": index,
            }
            for index, action in enumerate(rule["actions"], start=1)
        ],
        ["View_Key__c", "SBQQ__Rule__r.View_Key__c", "SBQQ__TargetObject__c", "SBQQ__Field__c", "SBQQ__Value__c", "SBQQ__Order__c"],
    )


CLICKS = """
Click path after the data load (CPQ org, SBQQ v258):

1. MDQ. Open product ADS_CTV_Impressions. Confirm Subscription Pricing = Fixed Price,
   Subscription Term = 1, Billing Frequency = Monthly. Related list Price Dimensions:
   New, Type = Month, name = Month. On a quote, add the product and segment by month.
2. Nested bundle. Confirm Election Season Package configuration is Allowed / Always,
   and that its only required option is Data and Insights Bundle. That child bundle's
   required option is the attribution dashboard license.
3. Block prices. Open Homepage Takeover. Block Pricing Field = Quantity. Confirm three
   block prices: 1-2 days at 12000, 3-6 at 10000, 7 and above at 8000.
4. Floor rule. CPQ Price Rules: Floor CPM CTV, event On Calculate, conditions all.
   Product code equals ADS_CTV_Impressions AND discount greater than 20. Action sets
   discount to 20. Calculate a quote line above 20 percent and confirm the net CPM
   lands on 33.60.
5. Approval. If Advanced Approvals (sbaa) is installed: Approval Rules, new rule,
   entry View_Max_Discount_Pct__c >= 15, approver = deal desk. If it is not installed,
   use a quote approval process or a task for the same condition. Do not deploy an
   approval process from this repo; it needs a real user.
"""


def execute(target: str, out: Path) -> None:
    build_csvs(out)
    pairs = [
        ("Product2", "slice_products.csv"),
        ("SBQQ__ProductFeature__c", "slice_features.csv"),
        ("SBQQ__ProductOption__c", "slice_options.csv"),
        ("SBQQ__BlockPrice__c", "slice_block_prices.csv"),
        ("SBQQ__PriceRule__c", "slice_price_rule.csv"),
        ("SBQQ__PriceCondition__c", "slice_price_conditions.csv"),
        ("SBQQ__PriceAction__c", "slice_price_actions.csv"),
    ]
    for sobject, filename in pairs:
        command = [
            "sf",
            "data",
            "upsert",
            "bulk",
            "--sobject",
            sobject,
            "--file",
            str(out / filename),
            "--external-id",
            "View_Key__c",
            "--wait",
            "30",
            "--line-ending",
            "LF",
            "--target-org",
            target,
        ]
        print("+", " ".join(command), flush=True)
        completed = subprocess.run(command, text=True)
        if completed.returncode != 0:
            print("Upsert failed. Finish this object from the click path.", file=sys.stderr)
            print(CLICKS)
            raise SystemExit(completed.returncode)
    print(CLICKS)


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description="Apply the Phase 1 CPQ slice")
    parser.add_argument("--execute", action="store_true", help="Upsert into a CPQ org. Default is dry run.")
    parser.add_argument("--target-org", default="")
    parser.add_argument("--out", default="")
    args = parser.parse_args(argv)
    info = summary()
    print(json.dumps(info, indent=2))
    out = Path(args.out) if args.out else ROOT / "build" / "cpq-slice"
    build_csvs(out)
    print(f"Wrote slice CSVs to {out}")
    if not args.execute:
        print("Dry run only. Re-run with --execute --target-org <alias> after the CPQ package is deployed.")
        print(CLICKS)
        return
    if not args.target_org:
        raise SystemExit("--execute needs --target-org")
    execute(args.target_org, out)


if __name__ == "__main__":
    main()
