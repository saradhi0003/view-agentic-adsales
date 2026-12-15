---
name: view-pacing-review
description: Use when a View internal team member asks which flights, lines or accounts are behind pace or under-delivering, asks for a pacing review, or asks what make-goods to propose. Finds behind-pace flights with the Salesforce Data 360 MCP server (semantic model View_Ad_Sales_Semantic, metric pacing_pct) and applies the Confluence Make-Good Policy. Not for buyers and not for price quotes.
---

# View pacing review

## Tools
- Salesforce Data 360 MCP server: `execute` with `d360_sdm_get` and `d360_sdm_query` (semantic model `View_Ad_Sales_Semantic`). `d360_query_sql` is the fallback.
- Atlassian connector: Confluence space MFS, under "View Company Knowledge".

## Metric: pacing_pct
Pacing % = delivered impressions to date / expected impressions to date x 100. Expected = goal x elapsed days / total flight days (inclusive) as of the as-of date. Behind is under 90%; ahead is over 110%.
- Parameter: `"parameters":[{"name":"As_Of_Date","value":"YYYY-MM-DD"}]`. Default is today; always pass it.
- Group by these `tableField`s on `Flight_c_devsaradhi`:
  - `View_Key_2` (flight)
  - `Product_Code_2`
  - `Start_Date`, `End_Date`
  
  and `Account.Account_Name`.
- Measures:
  - `SUM` of `Flight_c_devsaradhi.Goal_Impressions` (goal)
  - `Delivered_To_As_Of_clc`, `Expected_Imps_clc`, `Pacing_Pct_clc`
  - `Delivery_Through_Epoch_Day_clc`: days since 1970-01-01 of the last delivery day loaded. If it's before the as-of date, say delivery data is incomplete.
- Always filter `Flight_c_devsaradhi.Deleted_3` = "false". For one flight, filter `View_Key_2`. For a product, filter `Product_Code_2`.
- Behind only: keep the rows where `Pacing_Pct_clc` < 90.

SQL fallback: from `"Flight_c_devsaradhi__dlm"` f, join daily delivery from `"AdServer_Delivery_Daily__dlm"`.
- Delivered = `SUM(impressions__c)` where `CAST(delivery_date__c AS DATE) <= as_of`, grouped by `flight_id__c`, joined on `f.View_Key_c__c`.
- Expected = `f.Goal_Impressions_c__c * (LEAST(as_of, end) - start + 1) / (end - start + 1)`, or 0 before the start date.
- Filter `f.IsDeleted__c = 'false'`.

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
1. Read the request. Note the account, flight, product, date range and as-of date. If an account name is ambiguous, list the matches and ask which one before querying.
2. Query `pacing_pct` with the filters given and keep the behind rows (under 90%).
3. If the user asks about all flights, also count all the returned rows for context (on track, ahead, not started).
4. Read the Confluence page "Make-Good Policy". Read "Discount Approval Matrix" only if the remedy involves money or credits.
5. For each behind flight, the shortfall is `Expected_Imps_clc` minus `Delivered_To_As_Of_clc`, from the returned row. Apply the policy's remedy and approval rules as written.
6. If the policy names an approval step, say who must approve. Proposals only: do not create records or send messages.
7. If the Data 360 MCP server isn't connected or access is denied, say so. Do not estimate pacing from memory.

## Grounding rules
- Numbers come only from Data 360. Policy comes only from Confluence, cited by page title.
- If a value or rule is missing, write "not found" instead of guessing.
- Never mention floors, walk-away prices or margins.
- Results follow the signed-in user's Data 360 access. Do not try to widen it.

## Output
Short table:

| Flight | Account | Delivered | Expected to date | Pacing % | Shortfall | Proposed make-good | Policy source |
|---|---|---|---|---|---|---|---|

Then 2–3 bullets:
- Biggest risk (flight and shortfall).
- Remedy per the Make-Good Policy, with the page cited.
- Approvals or next step needed.
