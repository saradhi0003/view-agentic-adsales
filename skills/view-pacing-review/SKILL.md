---
name: view-pacing-review
description: Use when a View internal team member asks which flights, lines or accounts are behind pace or under-delivering, asks for a pacing review, or asks what make-goods to propose. Finds behind-pace flights with the View connector and applies the Confluence Make-Good Policy. Not for buyers and not for price quotes.
---

# View pacing review

## Tools
- View connector (MCP): `ask_view_metrics` with `metric: "pacing_pct"`.
- Atlassian connector: Confluence site saradhiramaraju.atlassian.net, space MFS, under "View Company Knowledge".

## Steps
1. Read the request. Note account, flight, product and date range or as-of date. If an account name is ambiguous, list the matches and ask which one before querying.
2. Call `ask_view_metrics` with `metric: "pacing_pct"`, `behind_only: true`, plus any filters given. For a single flight, pass `flight`.
3. If the user asks about all flights, also call it without `behind_only` to get the on-track count for context.
4. Read the Confluence page "Make-Good Policy" (and "Discount Approval Matrix" only if the remedy involves money or credits).
5. For each behind flight (pacing under 90%), compute the shortfall only from returned numbers: expected to date minus delivered. Apply the policy's remedy and approval rules as written.
6. If the policy names an approval step, say who must approve. Proposals only: do not create records or send messages.
7. If `ask_view_metrics` is not available for this sign-in, say so. Do not estimate pacing from memory.

## Grounding rules
- Numbers come only from `ask_view_metrics`. Policy comes only from Confluence, cited by page title.
- If a value or rule is missing, write "not found" instead of guessing.
- Never mention floors, walk-away prices or margins.
- Respect scope: results already follow the signed-in persona. Do not try to widen them.

## Output
Short table:

| Flight | Account | Delivered | Expected to date | Pacing % | Shortfall | Proposed make-good | Policy source |
|---|---|---|---|---|---|---|---|

Then 2–3 bullets:
- Biggest risk (flight and shortfall).
- Remedy per the Make-Good Policy, with the page cited.
- Approvals or next step needed.
