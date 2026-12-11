# CPQ slice (Phase 1)

The slice is five things, kept small on purpose. Source data is `cpq/slice/`. `python3 scripts/cpq/apply_slice.py` checks it and writes bulk CSVs. Add `--execute --target-org <alias>` only after `force-app/main` and `force-app/cpq` are deployed and `load_cpq.sh` has run, so `View_Key__c` exists on Product2 and on the CPQ objects.

The legacy org is assumed to have Salesforce CPQ managed package SBQQ v258 and the price book `AdSales Rate Card – Always-On 2026`.

## 1. MDQ CTV flight

Product `ADS_CTV_Impressions`. Subscription pricing Fixed Price, subscription term 1, billing frequency Monthly.

The month dimension is a Price Dimension record (type Month) on the product's related list. Product2 fields do not create that record. After the field update:

1. Open ADS_CTV_Impressions.
2. Related list Price Dimensions → New → Type = Month, name = Month.
3. On a quote, add the product and segment the flight by month.

## 2. One nested bundle

`ADS_Election_Season_Package_NEW` has one required option, `ADS_Data_Insights_Bundle_NEW`. That child bundle has one required option, `ADS_Attribution_Dashboard_License`.

Both parents are configured Allowed / Always, option layout Sections. The full 20-row `product_options.csv` is the later catalog. This slice does not load it.

## 3. Block pricing

`ADS_Homepage_Takeover`, block pricing field Quantity.

| Days | Price |
|---|---|
| 1–2 | 12000 |
| 3–6 | 10000 |
| 7 and above | 8000 |

## 4. Floor price rule

Price rule `PR-FLOOR-CTV`, evaluation event On Calculate, conditions met All.

- Quote line product code equals `ADS_CTV_Impressions`
- Quote line discount greater than 20

Action: set discount to 20. List is 42.00 and the floor is 33.60, which is 20 percent off, so the cap keeps the calculated net on the floor. If the CPQ upsert rejects a field name, create the same rule from the Price Rules tab. The Apex class and the MCP server enforce the floor whether or not this rule is installed.

## 5. Approval condition

`View_Max_Discount_Pct__c >= 15` on the CPQ quote. A person approves it. The repo does not deploy an approval process, because that metadata needs a real user.

If Advanced Approvals (`sbaa`) is installed: Approval Rules → New → entry criteria above → approver is the deal desk. If it is not installed, use a standard approval process or a task with the same entry criteria.

## What the script upserts

With `--execute`, in order: Product2 (slice products and the CPQ field values), Product Feature, Product Option, Block Price, Price Rule, Price Condition, Price Action. External id is `View_Key__c` on each of those objects, deployed from `force-app/cpq`. A failed upsert prints the click path and stops.
