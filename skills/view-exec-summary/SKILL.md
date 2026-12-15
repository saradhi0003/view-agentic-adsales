---
name: view-exec-summary
description: Use when a View executive, manager or internal team member asks for a weekly or periodic business summary, leadership update, or overview of booked revenue, pacing, sell-through and overdue AR. Pulls the numbers from the View connector and uses the Confluence Metric Definitions page.
---

# View weekly executive summary

## Tools
- View connector (MCP): `ask_view_metrics` with `booked_revenue`, `pacing_pct`, `sell_through`, `overdue_ar`, and `effective_cpm` if useful.
- Atlassian connector: Confluence "Metric Definitions" under "View Company Knowledge".

## Steps
1. Set the period. Default: the last full week (Monday to Sunday). If the user gives dates, use them. If the period is unclear, ask.
2. Read the Confluence page "Metric Definitions" and use its definitions and thresholds when describing each number.
3. Call `ask_view_metrics` for the period:
   - `booked_revenue` (optionally `group_by: "product"`);
   - `pacing_pct` with `behind_only: true`;
   - `sell_through`;
   - `overdue_ar` with `group_by: "aging_bucket"`.
4. If the user asks for a comparison, call the same metrics for the prior period. Compute change only from the two returned values.
5. If a metric returns "not available", show "not found" for it and move on.
6. Keep it internal. This summary is not for buyers.

## Grounding rules
- All numbers come only from `ask_view_metrics`.
- Definitions and thresholds (for example behind pace means under 90%) come from "Metric Definitions", cited by page title.
- Never estimate or fill gaps. Write "not found".
- Respect the signed-in persona's scope; do not try to widen it.

## Output
Short table:

| Metric | This period | Prior period | Change | Note |
|---|---|---|---|---|

Then 2–3 bullets:
- Most important movement.
- Risks: behind-pace flights or old overdue AR, with counts from the tool.
- Suggested follow-up, citing "Metric Definitions" where a threshold applies.
