# CLAUDE.md: build the View agentic revenue engine

Specs for Claude Code on Raghu's Mac. Design source: the plan Page "View App: agentic revenue engine plan". All data in this repo is fictional example data.

## Read first (already built, reuse, do not rebuild)
- `docs/seller-playbook-and-learning.md`: `Seller_Playbook__c` (view-rc), stricter-only validation rules, `Agent_Run_Log__c`, flow `View_Record_Agent_Run`, weekly `ViewWeeklyLearning`, replay suite `View_Sales_Assistant_Replay`.
- `docs/fsd-semantic-agent.md`: FSD loop (perceive, predict, plan, act, learn), `ViewDataAnswer`, `ViewPredictService`, `ViewPlanService`, `ViewAccessScope`, semantic model contract `data360/view-semantic-model.yaml`.
- Money actions: `ViewGetRateCard` / `ViewRateCardLookup` (`get_rate_card`), `ViewPricingService` (`price_lines`), `ViewBuyerQuote` (on `feat/view-buyer-desk`, PR #9).
- Data: `data/generate.py` (seed 42), loaders in `scripts/load/`, ingestion `scripts/data360/ingest.py` and `data360/view-ingestion-api.yaml`.
- Deploy notes: `docs/agentforce.md`, `DEPLOY.md`.

## Orgs
| Alias | Role |
|---|---|
| `view-rc` | Revenue Cloud, system of record for commercial data |
| `view-af` | orgfarm: Agentforce + Data 360 brain, no copied CRM records |
| `view-cpq` | frozen legacy CPQ. Do not deploy or load anything here |

Data 360 unifies data through the existing connection. Never copy CRM data into another org. External reads go through Data 360; direct calls only for write-backs.

## Lowest-burn design
1. **Two Agentforce agents (Raghu, 2026-12-12).**
   - `View_Sales_Assistant` (existing, Slack): the ONE internal front door and orchestrator. Deal Desk/Proposal, Account Growth, Yield & Inventory, plus specialist subagents for Delivery & Pacing, Ad Ops, Political & Compliance, Audience & Privacy, Partner Revenue, Billing & Reconciliation, RevOps Forecast, Executive Brief. It calls every specialist the context needs and returns one answer.
   - `View_Buyer_Desk` (existing, buyers via the AdSales Vercel connector): separate; escalates to the account's seller/CSM in Slack when needed.
   - No `View_Ops_Agent`; its topics live inside `View_Sales_Assistant`. See `specs/P2-orchestrator-escalation.md`.
2. **Deterministic work stays out of the model.** Pacing and makegood math, reconciliation, rev-share and forecasts run as scheduled Flows, Apex and Data 360 calculated insights. The agent explains results, picks the next step and drafts messages.
3. **Money math only in fixed Apex actions:** `get_rate_card`, `price_lines`, `ViewBuyerQuote`. Three proposed additions are **pending Raghu OK**: makegood/credit (`ViewMakegoodCredit`), billing/commission (`ViewBillingCommission`), rev-share (`ViewRevShare`). Do not build them until he says OK in his own words.
4. **Share once:** one action library, one Data 360 model (extend `data360/view-semantic-model.yaml`), one prompt template (extend the `View_Proposal_Summary` pattern).
5. **Mock data:** one Python script writes the CSVs, one bulk load. See `specs/mock-data.md`.
6. **Lowest-cost model** for agents, prompts and tests.
7. **Apex first** (Raghu, 2026-12-12): actions, routing and escalation in Apex with tests. Data 360 config and agent scripts stay as metadata.
8. **Replay and learn:** `specs/replay-learn.md`. No fine-tuning.

## Session rules
- One phase per session, in order P0 to P6 (`specs/P*.md`). Stop at the end of the phase and open a PR.
- Deploy with the `sf` CLI only, to the alias named in the spec. Dry-run (`--dry-run`) before deploy.
- Run tests once, at the end of the phase: the Apex tests listed plus the replay suite once.
- Open a PR; never push to `main` or to `feat/seller-playbook` directly. Never merge; merging needs Raghu's OK.
- Never print, echo or commit secrets (`.env`, tokens, consumer keys, passwords, codes). Refer to file or env names only.
- Hard guardrails only where money moves. Seller playbooks can only be stricter than company guardrails.
- Do not invent facts or metrics. Label mock numbers as example data.

## Spec index
- Current phase: `specs/P2-orchestrator-escalation.md` (replaces the separate Ops agent in P2-P6).
- Phases: `specs/P0-foundation.md`, `specs/P1-sell.md`, `specs/P2-deliver.md`, `specs/P3-cash-and-grow.md`, `specs/P4-see.md`, `specs/P5-rules.md`, `specs/P6-partners.md`
- `specs/replay-learn.md`, `specs/mock-data.md`
- Agents: `specs/agents/view-sales-assistant.md`, `specs/agents/view-buyer-desk.md`, `specs/agents/view-ops-agent.md` (topics now inside View_Sales_Assistant)
