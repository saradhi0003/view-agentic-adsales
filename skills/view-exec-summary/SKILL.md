---
name: view-exec-summary
description: Use when a View executive, manager or internal team member asks for a weekly or periodic business summary, leadership update, or overview of booked revenue, pacing, sell-through, overdue AR, pipeline, win rate or billing. Pulls the numbers from the Salesforce Data 360 MCP server (semantic model View_Ad_Sales_Semantic) and uses the Confluence Metric Definitions page.
---

# View weekly executive summary

## Tools
- Salesforce Data 360 MCP server: `execute` with `d360_sdm_get` and `d360_sdm_query` (semantic model `View_Ad_Sales_Semantic`). `d360_query_sql` is the fallback.
- Atlassian connector: Confluence "Metric Definitions" under "View Company Knowledge".

## Metrics (names as defined in the semantic model)
| Metric | Model measures | Filters and notes |
|---|---|---|
| booked_revenue | `Booked_Revenue_clc`, `Booked_Orders_clc` | Activated, non-deleted insertion orders. Period filter on `Insertion_Order_c_devsaradhi.Effective_Date`. By account: `Account.Account_Name`. |
| pacing_pct | `Pacing_Pct_clc`, `Delivered_To_As_Of_clc`, `Expected_Imps_clc` | Parameter `As_Of_Date`. Group by flight `Flight_c_devsaradhi.View_Key_2`. Filter `Deleted_3` = "false". Behind is under 90%. |
| overdue_ar | `Overdue_AR_clc`, `Overdue_Invoices_clc` | Overdue = unpaid AND due date < today. Filter `Is_Overdue_clc` = true. Group by `Aging_Bucket_clc`. |
| sell_through | `Sell_Through_Pct_clc`, plus `SUM` of `Avail_Forecast.Avail_Booked`, `Avail_Held`, `Avail_Forecast_Imps` | Date filter on `Avail_Forecast.Avail_Date`. By product: `Placement.Plc_Surface`. |
| effective_cpm | `Effective_CPM_clc`, plus `SUM` of `AdServer_Delivery_Daily.spend` and `impressions` | Date filter on `Delivery_Day_clc`. |
| pipeline | `Pipeline_Amount_clc`, `Open_Opps_clc` | view-rc opportunities, open and non-deleted. Date filter on `Opp_Close_Day_clc`. By stage: `Opportunity_ViewRC.Opp_Stage`. By account: `RC_Account.RC_Account_Name`. |
| win_rate | `Win_Rate_Pct_clc`, `Won_Opps_clc`, `Closed_Opps_clc`, `Won_Amount_clc` | Closed opportunities. Date filter on `Opp_Close_Day_clc`. |
| billed_vs_booked | `Booked_Revenue_clc`, `Billed_On_Orders_clc` (billed) | Activated orders against the invoiced amount on those same orders. Always filter on `Insertion_Order_c_devsaradhi.Status` = "Activated". Never use `Billed_Amount_clc` on its own: the invoice feed also holds invoices for ad-engine orders that are not in Salesforce, so unfiltered it reports about 10x booked. If billed comes back far above booked, say the data does not line up and leave billing out. |

SQL fallback tables (Data 360):
- `"Insertion_Order_c_devsaradhi__dlm"`: `Total_Amount_c__c`, `Status_c__c`, `IsDeleted__c`
- `"Flight_c_devsaradhi__dlm"` and `"AdServer_Delivery_Daily__dlm"`
- `"ViewAdEngine_invoice_B990B332__dll"`: `amount__c`, `due_date__c`, `status__c`, `insertion_order_key__c` (join to `"Insertion_Order_c_devsaradhi__dlm".View_Key_c__c`; for billed, keep only invoices that match an order)
- `"ViewAdEngine_view_avail_forecas_F4F11EE9__dll"`
- `"Opportunity_ViewRC__dll"`: `Amount__c`, `IsClosed__c`, `IsWon__c`, `IsDeleted__c`

## How to query Data 360 (native Data 360 MCP server only)
The Data 360 MCP server shows three tools: `search`, `payload_examples` and `execute`. Run every query through `execute` with `toolName` and `paramsJson`. `paramsJson` is a JSON **string**.

1. **Find the model id (once per conversation):** `execute` with `toolName: "d360_sdm_get"`, `paramsJson: "{\"modelApiNameOrId\":\"View_Ad_Sales_Semantic\"}"`. Keep the returned `id`.
2. **Semantic query (preferred):** `execute` with `toolName: "d360_sdm_query"`, `paramsJson` = `{"semanticModelId":"<id>","structuredSemanticQuery":"<query JSON as a string>"}`. In the query:
   - Calculated measures and dimensions are `{"semanticField":{"name":"<Name>_clc"}}` with `semanticAggregationMethod: "SEMANTIC_AGGREGATION_METHOD_USER_AGG"`.
   - Table columns are `{"tableField":{"tableName":"<Object>","name":"<Field>"}}`.
   - Group by setting `rowGrouping: true` on a field.
   - Filter with `filter.binaryPredicate` (`BINARY_OPERATOR_EQUALS`, `BINARY_OPERATOR_GREATER_OR_EQUAL`, `BINARY_OPERATOR_LESS_OR_EQUAL`). Combine filters with `logicalBinaryPredicate` (`LOGICAL_BINARY_OPERATOR_AND`).
   - Write dates as `{"dateExpression":{"year":2026,"month":12,"day":1}}`.
   - Always set `"semanticContext":{"timezone":{"id":"UTC"}}` and `"options":{"limitOptions":{"limit":500}}`.
   - Read the rows from `queryResults.queryData.rows[].values`, in the order of `queryResults.queryMetadata.fields`. Text values can come back HTML-escaped (`&amp;` means `&`).
3. **SQL fallback (only if step 2 errors or the model is missing):** `execute` with `toolName: "d360_query_sql"`, `paramsJson: "{\"sql\":\"...\",\"rowLimit\":500}"`. If the reply has a `queryId` and isn't complete, poll `d360_query_sql_status` (`queryId`), then page with `d360_query_sql_rows` (`queryId`, `offset`). Read-only `SELECT` only. Say in the answer that the SQL fallback was used.
4. If `search` is needed to confirm a tool name, search for "semantic model query" or "query sql". Never use any other View tool or connector.

## Steps
1. Set the period. Default: the last full week (Monday to Sunday). If the user gives dates, use them. If the period is unclear, ask.
2. Read the Confluence page "Metric Definitions" and use its definitions and thresholds when describing each number.
3. Query for the period:
   - `booked_revenue`;
   - `pacing_pct` (behind flights, under 90%, as of the period end);
   - `sell_through`;
   - `overdue_ar` by aging bucket;
   - add `pipeline`, `win_rate` and `billed_vs_booked` when the user asks about sales or billing.
4. If the user asks for a comparison, run the same queries for the prior period. Compute the change only from the two returned values.
5. If a query fails or returns nothing, show "not found" for that metric and move on.
6. Keep it internal. This summary is not for buyers.

## Grounding rules
- All numbers come only from Data 360 (the semantic query or its SQL fallback).
- Overdue AR includes invoices for ad-engine orders that have no Salesforce order, so many of them have no named bill-to account. Report the unassigned part as "not yet linked to an account" rather than as an owner gap.
- Definitions and thresholds (for example, behind pace means under 90%) come from "Metric Definitions", cited by page title.
- Never estimate or fill gaps. Write "not found".
- Results follow the signed-in user's Data 360 access. Do not try to widen it.

## Output
Short table:

| Metric | This period | Prior period | Change | Note |
|---|---|---|---|---|

Then 2–3 bullets:
- Most important movement.
- Risks: behind-pace flights or old overdue AR, with counts from Data 360.
- Suggested follow-up, citing "Metric Definitions" where a threshold applies.
