# Brief: make the Data 360 semantic layer real and route ask_view_metrics through it

Owner OK: Raghu, Dec 14 2026. Work on branch `build/semantic-model` (already created from main @ 2e08f01). Open ONE PR to main. Do NOT merge. Do NOT delete records. Never print secrets, tokens or passwords.

## Context (already true — do not redo)
- `ask_view_metrics` (buyer-connector/lib/metrics.js, PR #15) runs FIXED SQL via `POST /services/data/v64.0/ssot/query-sql` because the semantic model is unusable.
- Org: view-af (Agentforce + Data 360). Your `sf` CLI login from the last build still works; use it for read-only checks and dry-run deploys.
- Data 360 objects that HAVE data:
  - Flight_c_devsaradhi__dlm (27), Insertion_Order_c_devsaradhi__dlm (20)
  - AdServer_Delivery_Daily__dlm (2,133, latest 2026-12-06)
  - ViewAdEngine_invoice_B990B332__dll (440)
  - ViewAdEngine_view_avail_forecas_F4F11EE9__dll (3,024)
- `View_Ad_Sales_Semantic` exists but has no relationships, no invoice object, and its metrics read a table with 0 rows. The `..._ViewRC__dlm` objects do not exist.
- Policy lives in Confluence (read it via the Atlassian MCP if you have it, else skip): https://saradhiramaraju.atlassian.net/wiki/spaces/MFS/pages/491521/View+Company+Knowledge — "Metric Definitions" (720897) and "Collections and Overdue AR Policy" (491540) are the sources of truth for metric meaning. It was just updated; re-read it.

## Goal
1. Fix `View_Ad_Sales_Semantic` so its objects point at the populated tables above, with relationships (order→flight→delivery by flight/order key; invoice and avail objects added), and define the 5 metrics exactly as ask_view_metrics does today: booked_revenue, pacing_pct (delivered/goal, "behind" < 90%), overdue_ar (aging buckets 1-30, 31-60, 61-90, 90+), sell_through, effective_cpm.
2. Fix the overdue bug: an invoice is overdue ONLY if unpaid AND due_date < today. Today A016 shows $70,001.24 overdue while its oldest unpaid invoice INV0047 is due 2027-02-26. Apply the fix in both the semantic metric and the SQL fallback. Report the new overdue total and the new top accounts.
3. Change ask_view_metrics to query the semantic model first (supported Semantic Layer query API for API v64.0+), and fall back to the existing fixed SQL if the semantic query errors. Same output shape, same persona rules: buyers and the shared key still can't see or call it; finance/executive see all accounts; seller/sales_manager/ops behaviour unchanged (no rows + reason).

## Rules and pitfalls
- Use ONLY supported, documented ways to change the semantic model (its metadata type via `sf project retrieve/deploy`, or the documented Semantic Layer API). First run `sf org list metadata-types` and retrieve the existing model to see its real shape; do not hand-invent XML. If the model can only be edited in the Semantic Model builder UI, STOP that part and list the exact UI steps in the PR instead of hacking around it.
- Do not copy data into any other org or table. Data 360 already unifies it.
- Do not touch get_rate_card, price_lines or ViewBuyerQuote, or any money/pricing code.
- Keep SQL filter values as bind parameters. Keep the account-name pattern but also accept `&` (escape it properly).
- Read-only against data. The only deploys allowed are the semantic model metadata, and only after a successful `--dry-run`.

## Validate before committing (required)
- `sf project deploy start --dry-run ...` for the model metadata passes, then the real deploy.
- Each of the 5 metrics returns the same numbers through the semantic path as through SQL (except overdue, which changes because of the bug fix — show before/after).
- `cd buyer-connector && npm test`, `make test`, `make validate` all pass; add tests for the semantic path, the fallback, and the due-date rule.

## Report in the PR body
What changed, test counts, before/after overdue numbers, remaining semantic-model gaps, and manual steps (env var NAMES only). Commit as saradhi0003 <saradhi0003@users.noreply.github.com>.
