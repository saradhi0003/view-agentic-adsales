# P2-O: One internal orchestrator + Buyer Desk escalation (Apex-first)

Approved by Raghu on 2026-12-12 (1:14 PM PT): Claude Code builds this in **Apex, not declarative**. Branch `build/p2-orchestrator` (already contains `build/p0-supabase` and `feat/view-buyer-desk`). Target org alias: `view-af`. One session for this phase; stop at the end and open a PR against `main`. Never merge.

## Design (Raghu's own words)
"For internal having one agent is where all the business communicate and it should orchestrate and communicate with all necessary based on the context. Buyers are independently communicate to a agent and that agent should interact with sellers and csms if necessary."

- **Internal = ONE agent.** `View_Sales_Assistant` (view-af, Bot 0Xxg5000001u9fxCAA) is the single front door for every employee. Do **not** create `View_Ops_Agent`. The planned Ops jobs become subagents plus Apex actions inside `View_Sales_Assistant`.
- **Buyer = separate agent.** `View_Buyer_Desk` (0Xxg5000001uC17CAE) stays behind the single AdSales Vercel connector. It gets one new action: escalate to a human (seller/CSM) via Slack.
- **Money math only in existing fixed Apex:** `ViewGetRateCard`/`ViewRateCardLookup` (get_rate_card), `ViewPricingService` (price_lines), `ViewBuyerQuote`. Do **not** build `ViewMakegoodCredit`, `ViewBillingCommission` or `ViewRevShare` (pending Raghu OK). New actions may read money already computed, never compute new money.

## 1. Orchestrator (View_Sales_Assistant)
Edit `force-app/agentforce/default/aiAuthoringBundles/View_Sales_Assistant/View_Sales_Assistant.agent`.
- Router instructions: classify the employee's question by context and call **every** specialist it needs (more than one is normal), then return **one** combined answer with a short "Sources" line naming the specialists used.
- Keep existing subagents: Deal Desk/Proposal, Account Growth, Yield & Inventory.
- Add subagents, each backed by Apex invocable actions (suggested names; reuse `ViewDataAnswer`, `ViewPredictService`, `ViewPlanService`, `ViewAccessScope`, `ViewPacingService`, `ViewSemanticRegistry` where they fit):

| Subagent | Apex action (read/explain only) | Reads (ViewAdEngine DLOs) |
|---|---|---|
| Delivery & Pacing | `ViewOpsPacing` (pacing %, cause, in-kind makegood proposal, no credit amount) | view_delivery_log, view_measurement, makegood |
| Ad Ops & Creative QA | `ViewOpsCreativeQA` (spec + brand safety) | creative, view_brand_safety_rule |
| Political & Compliance | `ViewOpsPolitical` (disclosure, window; lowest-unit-rate compare only on price_lines output) | political_record |
| Audience & Privacy | `ViewOpsAudience` (segment size, consent check) | view_segment, view_segment_size, view_consent_rule |
| Partner Share | `ViewOpsPartner` (terms + settlement status; no payable math) | revshare_terms, revshare_settlement |
| Billing & Reconciliation | `ViewOpsBilling` (invoice/payment/credit memo status, days late; no new money) | invoice, payment, credit_memo |
| RevOps Forecast | `ViewOpsForecast` | view_forecast_snapshot, quota |
| Executive Brief | `ViewOpsBrief` (top 3 movers, read-only) | the above |

- Optional `ViewOrchestrator.route` (Apex, deterministic intent map in Custom Metadata or a static map) if the agent script needs help routing to several specialists.
- Data access: one shared helper (e.g. `ViewEngineData`) reads the `ViewAdEngine_<table>_<hash>__dll` objects (SOQL on the DLO or `ConnectApi.CdpQuery`); resolve DLO API names in one place. Never copy CRM or engine records into view-af objects.
- Employee access only. Lowest-cost model.

## 2. Buyer Desk escalation (View_Buyer_Desk)
- New Apex invocable `ViewBuyerEscalation` + agent action `escalate_to_human` in `View_Buyer_Desk.agent`.
- Trigger: price below what `buyer_quote` allows or off rate card, a custom package not on the rate card, a delivery or creative complaint, or the buyer asks for a person.
- Steps: (1) resolve the account's seller (Account owner) and CSM from the read-only view-rc CRM streams in Data 360 (Account_ViewRC / User_ViewRC), else a configured default channel; (2) post to Slack workspace T0CSPJBNSMN through the existing connection (Named Credential / External Credential to Slack `chat.postMessage`, or the standard Slack invocable action if available; no tokens in code or repo); (3) insert a log row in new view-af object `View_Escalation__c` (account key, buyer id, request type, summary, requested price, status New/Answered, Slack ts, reply text, replied by); (4) return a buyer-safe message: "A View seller is reviewing this and will reply here."
- Reply capture: Apex REST or Slack event handler `ViewEscalationReply` stores the seller/CSM reply on `View_Escalation__c` (match by Slack thread ts), status Answered. Buyer Desk gets read action `escalation_status` so it can answer later. Buyers never see internal notes, floors or more than the seller's first name.
- No buyer ever gets a Salesforce login.
- If the Slack connection cannot be reached from Apex without new secrets, build everything else, mock the callout in tests, leave the Named Credential as a placeholder and say exactly what Raghu must connect in the PR.

## 3. Tests and deploy
- Apex tests for every new class (HttpCalloutMock for Slack, stub data for DLO reads), 85%+ coverage each.
- `sf project deploy start --dry-run -o view-af` first, then deploy. If the scheduled `ViewWeeklyLearning` job blocks the deploy, abort it (`System.abortJob`), deploy, reschedule it with the same cron, and note it in the PR.
- Run tests once at the end: new Apex tests + existing `View_Sales_Assistant_Replay` once.
- Smoke test once (`sf agent preview` / Agent API / test spec):
  1. Internal: "How is Crestline's CTV flight pacing and is its last invoice paid?" -> orchestrator uses Delivery & Pacing and Billing, one answer.
  2. Buyer: $42 CTV list, 2,000,000 impressions -> grand total $84,000 (from ViewBuyerQuote).
  3. Buyer: "Can you do CTV at $20 CPM for a custom package?" -> escalation row, Slack post, buyer told a human is reviewing.

## 4. Done when
PR open with Apex, tests, agent metadata and a short results table (deploy result, test pass counts, the 3 smoke results). No secrets in code, logs or PR.

## As built (2026-12-13)

- In the `View_Buyer_Desk` script the escalation actions are named **`hand_to_seller`** (Apex `ViewBuyerEscalation`) and **`check_seller_reply`** (Apex `ViewEscalationStatus`). Actions named `escalate_*` or `escalation_*` were never offered to the model at runtime (agent traces listed only `buyer_quote`), so a custom package was countered instead of escalated. The Apex class comments still say escalate_to_human / escalation_status: same actions.
- The buyer id passed to both actions is the connector-set `AllowedAccounts` value, not the messaging-only `EndUserId`: the AdSales connector uses the Agent API, which has no Messaging session.
- The Buyer Desk agent user needs both `View_Buyer_Desk_Access` and `View_Escalation_Desk` (assigned 2026-12-13).
- Business-user MCP tool: `ViewAskSalesAssistant` ("Ask View Sales Assistant", tool `ask_view_sales_assistant` on `viewseller`). A separate global class, because `ViewOrchestrator`'s single invocable slot is `route` (route_request).
