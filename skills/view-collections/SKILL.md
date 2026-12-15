---
name: view-collections
description: Use when a View internal team member (usually finance or a seller) asks about overdue invoices, AR aging, past-due accounts, collections follow-ups, or asks to draft a collections or payment reminder note. Gets overdue AR from the Salesforce Data 360 MCP server (semantic model View_Ad_Sales_Semantic, metric overdue_ar) and the Confluence collections policy. Drafts only; never sends.
---

# View collections

## Tools
- Salesforce Data 360 MCP server: `execute` with `d360_sdm_get` and `d360_sdm_query` (semantic model `View_Ad_Sales_Semantic`). `d360_query_sql` is the fallback.
- Atlassian connector: Confluence space MFS, under "View Company Knowledge".

## Metric: overdue_ar
Overdue = unpaid AND due date < today: invoice status is not "Paid" and the due date is before today. An invoice due today or later is never overdue, whatever its status field says. The model's `Is_Overdue_clc` applies exactly this rule.
- Model measures:
  - `Overdue_AR_clc` (amount), `Overdue_Invoices_clc` (count), `Oldest_Days_Overdue_clc`
  - buckets: `Overdue_1_30_clc`, `Overdue_31_60_clc`, `Overdue_61_90_clc`, `Overdue_90_plus_clc`
- Dimensions: `Aging_Bucket_clc` (1-30, 31-60, 61-90, 90+) and `Days_Overdue_clc`.
- Account name: `tableField` `Bill_To_Account.BillTo_Account_Name`. Account key: `Invoice.Inv_Bill_To_Account_Key`.
- Filter: `{"binaryPredicate":{"leftExpression":{"semanticField":{"name":"Is_Overdue_clc"}},"binaryOperator":"BINARY_OPERATOR_EQUALS","rightExpression":{"boolExpression":true}}}`.

By aging bucket: group by `Aging_Bucket_clc`, then `Overdue_AR_clc` and `Overdue_Invoices_clc`.
By account: group by `BillTo_Account_Name` (and the key), then the four bucket measures, `Overdue_AR_clc`, `Overdue_Invoices_clc` and `Oldest_Days_Overdue_clc`.

SQL fallback (by account):
`SELECT i.bill_to_account_key__c AS account_key, SUM(i.amount__c) AS overdue_amount, COUNT(*) AS invoices, MAX(CURRENT_DATE - CAST(i.due_date__c AS DATE)) AS oldest_days_overdue FROM "ViewAdEngine_invoice_B990B332__dll" i WHERE CAST(i.due_date__c AS DATE) < CURRENT_DATE AND COALESCE(i.status__c, '') <> 'Paid' GROUP BY 1 ORDER BY 2 DESC LIMIT 500`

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
1. Read the request. Note the account, any minimum amount (for example "over $50k"), the aging bucket and the date range. If an account name is ambiguous, list the matches and ask which one.
2. Query `overdue_ar` by aging bucket, or by account when the user asks by account, adding the filters from step 1.
3. Apply any amount threshold the user gave to the returned rows. Show the threshold used.
4. Read the Confluence page "Collections and Overdue AR Policy". Take the follow-up step, tone and owner for each aging bucket from it.
5. If the user asks for notes, draft one follow-up per account: recipient role, subject, short body, the amount and days overdue from Data 360, and the policy step cited.
6. Mark every note "DRAFT – not sent". Never send email or Slack messages, and never change invoice records.
7. Results follow the signed-in user's Data 360 access. Do not widen it. If a seller asks, keep to the accounts they own. If access is denied, say so.

## Grounding rules
- Amounts, counts and days overdue come only from Data 360 (the semantic query or its SQL fallback).
- Escalation steps and wording rules come only from Confluence, cited by page title.
- Missing data or policy: write "not found" instead of guessing.
- Never offer discounts, credits or write-offs unless the policy page says so, and then only as a proposal for approval.

## Output
Short table:

| Account | Overdue amount | 1–30 | 31–60 | 61–90 | 90+ | Policy step |
|---|---|---|---|---|---|---|

Then 2–3 bullets:
- Largest or oldest exposure.
- Next collections step per the policy, with the page cited.
- Drafts prepared (count), all marked not sent.

Then the drafts, if requested.
