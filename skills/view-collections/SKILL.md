---
name: view-collections
description: Use when a View internal team member (usually finance or a seller) asks about overdue invoices, AR aging, past-due accounts, collections follow-ups, or asks to draft a collections or payment reminder note. Uses the View connector for overdue AR and the Confluence collections policy. Drafts only; never sends.
---

# View collections

## Tools
- View connector (MCP): `ask_view_metrics` with `metric: "overdue_ar"`.
- Atlassian connector: Confluence site saradhiramaraju.atlassian.net, space MFS, under "View Company Knowledge".

## Steps
1. Read the request. Note account, minimum amount (for example "over $50k"), aging bucket and date range. If an account name is ambiguous, list the matches and ask which one.
2. Call `ask_view_metrics` with `metric: "overdue_ar"` and `group_by: "aging_bucket"` (or `"account"` when the user asks by account), plus filters.
3. Apply any amount threshold the user gave to the returned rows. Show the threshold used.
4. Read the Confluence page "Collections and Overdue AR Policy". Take the follow-up step, tone and owner for each aging bucket from it.
5. If the user asks for notes, draft one follow-up per account: recipient role, subject, short body, amount and days overdue from the tool, and the policy step cited.
6. Mark every note "DRAFT – not sent". Never send email or Slack messages, and never change invoice records.
7. If a seller asks, keep to accounts the tool returned. If access is denied, say so.

## Grounding rules
- Amounts, counts and days overdue come only from `ask_view_metrics`.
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
