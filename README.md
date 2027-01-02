# View agentic ad sales

Buyer and seller agents quote CTV and display deals for a fictional ad-sales company, with floor prices, discount escalation, and a run log enforced in code.

<!-- eval-badge:start -->
![MCP evals](https://img.shields.io/badge/mcp_evals-39%2F39_100%25-brightgreen)
<!-- eval-badge:end -->
[![CI](https://github.com/saradhi0003/view-agentic-adsales/actions/workflows/evals.yml/badge.svg)](https://github.com/saradhi0003/view-agentic-adsales/actions/workflows/evals.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
[![Live demo](https://img.shields.io/badge/live_demo-view--adsales-blue)](https://view-adsales.apps.grok.bot)

**Live demo:** [https://view-adsales.apps.grok.bot](https://view-adsales.apps.grok.bot)

![Buyer negotiation rounds](docs/demo/buyer-negotiation.gif)

## Walkthrough

[![Walkthrough poster](docs/demo/walkthrough-poster.png)](https://github.com/saradhi0003/view-agentic-adsales/blob/main/docs/demo/walkthrough.mp4)

Recorded from the public demo (synthetic data). It shows the seller quote priced from the rate card, guardrails deciding on the offered CPM, the buyer desk limiting what each buyer can see, and the architecture.

**Real app: live Agentforce buyer agent on Experience Cloud**

[![View Buyers walkthrough poster](docs/demo/view-buyers-poster.png)](https://github.com/saradhi0003/view-agentic-adsales/blob/main/docs/demo/view-buyers-walkthrough.mp4)

Recorded from the live public Experience Cloud site https://orgfarm-70c7b7d620-dev-ed.develop.my.site.com/viewbuyers/ (fictional company, no sign-in). It shows the View Buyers homepage, a live chat with the buyer agent about rate-card pricing and an invoice question, and the Agent Evals page.

View is a **fictional** ad-sales company. Agencies, advertisers, and brand clients buy CTV, display, linear, sponsorship, and programmatic inventory. The companies, people, prices, and delivery numbers in this repo are invented examples. This is a personal learning build modeled on Salesforce CPQ, Revenue Cloud, Data 360, and Agentforce, with a Python MCP server, a remote buyer connector, and a static no-keys demo.

[![One-page overview](docs/one-pager.png)](docs/ONE-PAGER.md)

## The idea / problem

Ad-sales desks have to quote, hold a floor, escalate a deep discount, and explain pacing without letting a model invent a price. Buyers need a scoped answer for their own accounts. Internal teams need one front door that can call pacing, billing, and forecast specialists and still return a single reply. Those decisions belong in Apex, Flow, and tested Python, with the agent explaining the result.

## Architecture

```mermaid
flowchart LR
  visitor[Public visitor]
  buyer[Buyer or Claude]
  seller[Seller or internal user]
  demo[Static demo]
  connector[Buyer connector MCP]
  localMcp[Python MCP server]
  csv[Local CSV backend]
  buyerDesk[View_Buyer_Desk]
  salesAsst[View_Sales_Assistant]
  apex[Apex money and ops actions]
  d360[Data 360]
  rc[Revenue Cloud]
  cpq[Legacy CPQ]
  mocks[Postman mocks]

  visitor --> demo
  buyer --> connector
  buyer --> localMcp
  seller --> salesAsst
  connector --> buyerDesk
  localMcp --> csv
  localMcp --> rc
  buyerDesk --> apex
  salesAsst --> apex
  salesAsst --> d360
  apex --> rc
  d360 --> rc
  d360 --> cpq
  rc --> mocks
```

Key decisions:

- **Money math stays in fixed actions.** `get_rate_card`, `price_lines`, and `ViewBuyerQuote` compute list, floor, discount, and bookable status. The model does not invent a CPM.
- **Guardrails run in code.** A bookable price is never below the floor. A discount at or above 15 percent of list escalates to a person. Every MCP call is logged.
- **Two Agentforce agents.** `View_Buyer_Desk` talks to buyers. `View_Sales_Assistant` is the internal front door and calls specialist subagents for pacing, ad ops, billing, forecast, audience, political, and partner revenue.
- **Local backend for offline runs.** `VIEW_BACKEND=local` reads `data/csv` and needs no org. `VIEW_BACKEND=salesforce` uses the variables in `.env.example`.
- **Data 360 unifies reads.** CRM records stay in the Revenue Cloud org. The Agentforce org reads through Data 360. Direct Salesforce calls are for write-backs.
- **Public walkthrough is static.** The live demo in `demo/` uses canned replies and the same floor and 15 percent rules. It needs no Salesforce org and no API keys.

The MCP server exposes `get_rate_card`, `check_avails`, `draft_quote`, `get_pacing`, `log_agent_run`, `negotiate_deal`, and `ask_view`. Ad Context Protocol (AdCP) is an open effort for buyer and seller agents to exchange products, availability, and deals. These tools follow that shape. This server is not an AdCP implementation and does not claim conformance. See [docs/mcp-vs-salesforce-hosted-mcp.md](docs/mcp-vs-salesforce-hosted-mcp.md).

## Features

- Buyer desk answers scoped to the buyer's own accounts.
- Internal sales assistant that calls specialist subagents and returns one reply.
- Rate card, line pricing, and buyer quote actions that compute list, floor, discount, and bookable status.
- Floor enforcement and 15 percent discount escalation in Python and Apex.
- Seller playbooks that can only be stricter than the company floor.
- Local CSV mode for the MCP server, pytest, and the buyer negotiation demo.
- Static live demo of seller quote, buyer desk, and architecture.
- Ops reads for pacing, creative QA, billing status, forecast, brief, audience, political, and partner settlement status.
- Agent run logging for MCP calls and Salesforce negotiation rounds.

Makegood credit amounts, billing commission, and rev-share payables stay unbuilt until those money actions are approved.

## Quickstart

Python 3.11+, [uv](https://docs.astral.sh/uv/), and Node 20+. The local path needs no Salesforce org and no API keys.

```bash
python3 data/generate.py
cd mcp
uv sync --extra dev
uv run pytest
uv run view-buyer
```

`view-buyer` starts the MCP server over stdio, reads the local rate card, and negotiates CTV: an offer under the floor is rejected, an offer at the floor (20 percent off) escalates, and the seller's counter at 14 percent off is accepted. The draft quote at that price is bookable. Pacing for flight `FL0001` is read from the sample delivery file. The as-of date is 2026-12-06 so the file stays stable.

Connector unit tests, also offline:

```bash
cd buyer-connector
npm test
```

Static demo, also offline:

```bash
cd demo
npm install
npm test
npm run build
npm run dev
```

Or from the repo root: `make test`.

Claude Desktop: copy `mcp/claude_desktop_config.example.json` and replace the absolute paths.

Salesforce deploy, org by org: [DEPLOY.md](DEPLOY.md).

## Tech stack

| Layer | What this repo uses |
|---|---|
| Agents | Salesforce Agentforce (`View_Buyer_Desk`, `View_Sales_Assistant`) |
| Money and ops | Apex actions, Flow, validation rules |
| Commercial data | Revenue Cloud metadata; frozen CPQ slice as data |
| Unified reads | Data 360 ingestion YAML and semantic model contract |
| Buyer site | Experience Cloud LWR metadata |
| Local tools | Python MCP server, Node buyer connector, Vite static demo |
| Tests | pytest, Node test runner, Salesforce metadata XML check |

## Testing

```bash
make test
python3 scripts/validate_metadata.py
```

`make test` runs the MCP pytest suite, the buyer-connector Node tests, and the static demo tests. CI (`.github/workflows/evals.yml`) runs pytest, checks that the committed eval badge still matches, validates Salesforce metadata XML, regenerates the CSVs, runs the connector tests, and builds the static demo. Apex tests run in a Salesforce org, not in this GitHub workflow.

The eval badge and [evals/results.md](evals/results.md) are written by `evals/write_results.py` from pytest. CI fails if a run disagrees with the committed numbers.

## Demo

The local buyer demo uses the synthetic rate card and delivery file. No org is required.

![Buyer negotiation demo on the local MCP backend](docs/demo/buyer-negotiation.png)

```bash
cd mcp && uv run view-buyer
```

One local run against the synthetic card (example data):

```
View buyer demo (fictional rate card, local MCP backend)
Accepted CPM: 36.12
Draft quote net: 72240.00
Pacing sample: FL0001 is on_track

get_rate_card: ADS_CTV_Impressions list 42.00 floor 33.60
check_avails: feasible=True available=6640000 (simulated)
round 1: offer 20.00 -> reject counter 33.60 hits=below_floor
round 2: offer 33.60 -> escalate counter 36.12 hits=discount_threshold
round 3: offer 36.12 -> accept counter 36.12 hits=none
draft_quote: accept bookable=True net=72240.00
get_pacing: delivered 10064766 of 10000000 (on_track)
```

The Agentforce Showcase Lightning app (`docs/SHOWCASE.md`) is the org UI for Buyer → Seller → Ops → RevOps. It needs a deployed Agentforce org.

## Security & privacy

This repository uses sample and synthetic data only. Company names, people, prices, and delivery numbers are fictional examples.

- Secrets live in the environment or the host secret store. `.env` is gitignored. `.env.example` and `buyer-connector/.env.example` list names only.
- Named Credential and External Credential metadata in this repo are placeholders. No token is stored in Apex.
- Shared-key tester Account Ids come from `VIEW_TESTER_ACCOUNTS`. The Slack workspace id comes from `View_Slack_Config__mdt`. Demo placeholders are used only when those values are empty.
- Floor, discount escalation, buyer account scope, and persona tool lists are deterministic. A buyer cannot call internal team tools. A seller playbook can only be stricter than the company floor.
- CTV list price in the sample card is 42.00 per thousand impressions. Floor is 33.60 (80 percent of list).

| Discount | Net unit | Result |
|---|---|---|
| 10 percent | 37.80 | Bookable |
| 15 percent | 35.70 | Escalate |
| 20 percent | 33.60 | Escalate, on the floor |
| 21 percent | 33.18 | Rejected, not bookable |

The same table is in `mcp/tests/test_guardrails.py` and `ViewPricingServiceTest`.

See [SECURITY.md](SECURITY.md).

## Roadmap

| Phase | What | Status |
|---|---|---|
| P0 Foundation | Seeded dataset, JSON contracts, Postman mocks, local MCP server, pytest | In this repo |
| P1 Sell | Rate card, pricing, buyer quote, CPQ slice as data, Revenue Cloud mapping, Data 360 ingestion spec | In this repo |
| P2-O Orchestrator | `View_Sales_Assistant` specialist subagents, buyer escalation, showcase LWC | In this repo |
| P2 Deliver | `ViewOpsPacing`, `ViewOpsCreativeQA`, delivery and ad-ops subagents | In this repo |
| P3 Cash and grow | `ViewOpsBilling` reads invoice and payment status. New billing math is not built | In this repo |
| P4 See | `ViewOpsForecast`, `ViewOpsBrief` | In this repo |
| P5 Rules | `ViewOpsAudience`, `ViewOpsPolitical` | In this repo |
| P6 Partners | `ViewOpsPartner` reads terms and settlement status. Rev-share payable math is not built | In this repo |

Makegood credit amounts, billing commission, and rev-share payables stay unbuilt until those money actions are approved. Org deploy steps are in [DEPLOY.md](DEPLOY.md).

## Layout

| Path | Contents |
|---|---|
| `force-app/main` | Objects, fields, permission sets, Apex, Flow. No `SBQQ__` references. |
| `force-app/cpq` | External ids and lookups that depend on Salesforce CPQ. |
| `force-app/agentforce` | Agentforce agents, Apex actions, showcase LWC. |
| `data/` | Seeded generator and CSVs. |
| `scripts/load/` | Map, bulk upsert, reset, and Data 360 ingest push. |
| `buyer-connector/` | Remote MCP connector with OAuth and persona-scoped tools. |
| `mcp/` | Local MCP server, buyer demo, pytest. |
| `demo/` | Static no-keys walkthrough. |
| `evals/` | Pass rate from pytest, and the `sf agent test` spec. |
| `data360/` | Ingestion API YAML, semantic model, ViewAdEngine schema 1.2.0. |

## Docs

- [docs/ONE-PAGER.md](docs/ONE-PAGER.md) — one-page overview
- [DEPLOY.md](DEPLOY.md) — `sf` commands, and what was verified without an org
- [data/README.md](data/README.md) — data dictionary
- [docs/cpq-slice.md](docs/cpq-slice.md) — CPQ slice and click path
- [docs/revenue-cloud-mapping.md](docs/revenue-cloud-mapping.md) — the same slice on Revenue Cloud
- [docs/data360-checklist.md](docs/data360-checklist.md) — ingestion, identity, search index
- [docs/agentforce.md](docs/agentforce.md) — agents and actions
- [docs/SHOWCASE.md](docs/SHOWCASE.md) — Buyer → Seller → Ops → RevOps showcase
- [docs/TESTING.md](docs/TESTING.md) — buyer and employee test script
- [docs/fsd-semantic-agent.md](docs/fsd-semantic-agent.md) — FSD loop, semantic layer, deploy and replay
- [docs/external-systems.md](docs/external-systems.md) — mocks
- [docs/mcp-vs-salesforce-hosted-mcp.md](docs/mcp-vs-salesforce-hosted-mcp.md)
- [docs/field-notes.md](docs/field-notes.md)
- [buyer-connector/README.md](buyer-connector/README.md) — remote MCP connector
- [demo/README.md](demo/README.md) — static demo
- [CONTRIBUTING.md](CONTRIBUTING.md)

## One-pager

[docs/ONE-PAGER.md](docs/ONE-PAGER.md) · [docs/one-pager.html](docs/one-pager.html) · [docs/one-pager.png](docs/one-pager.png)

## License

MIT. See [LICENSE](LICENSE).
