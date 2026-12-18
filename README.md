# View

<!-- eval-badge:start -->
![MCP evals](https://img.shields.io/badge/mcp_evals-38%2F38_100%25-brightgreen)
<!-- eval-badge:end -->

View is a **fictional** ad-supported news platform. It sells CTV, display, linear, sponsorship, and programmatic inventory to agencies, advertisers, and brand clients. The companies, people, and prices in this repo are invented examples.

This is a public learning repo by Raghu Ramaraju, a Salesforce Solution Architect. Phase 0 and Phase 1 are built so the MCP server and the Salesforce project can be run and deployed, not only described.

View is modeled on Salesforce CPQ, Revenue Cloud, Data 360, and Agentforce. Postman mocks stand in for an ad server, a DSP, an SSP, an ERP, and an outside buyer agent.

## Architecture

```mermaid
flowchart LR
  buyer[Outside buyer agent]
  claude[Claude Desktop]
  mcp[Python MCP server]
  csv[Local CSV backend]
  sf[Salesforce backend]
  cpq[CPQ org]
  rc[Revenue Cloud org]
  af[Agentforce and Data 360 org]
  mocks[Postman mocks]

  buyer -->|MCP stdio| mcp
  claude -->|MCP stdio| mcp
  mcp --> csv
  mcp --> sf
  sf --> cpq
  sf --> rc
  sf --> af
  cpq --> mocks
  af --> mocks
```

The MCP server exposes `get_rate_card`, `check_avails`, `draft_quote`, `get_pacing`, `log_agent_run`, and `negotiate_deal`. Guardrails run in code: a bookable price is never below the floor CPM, a discount at or above 15 percent of list escalates to a person, and every call is logged. `VIEW_BACKEND=local` reads `data/csv` and needs no org. `VIEW_BACKEND=salesforce` uses the variables in `.env.example`.

Ad Context Protocol (AdCP) is an open effort for buyer and seller agents to exchange products, availability, and deals. These tools follow that shape. This server is not an AdCP implementation and does not claim conformance. See [docs/mcp-vs-salesforce-hosted-mcp.md](docs/mcp-vs-salesforce-hosted-mcp.md). Claims there about Salesforce-hosted MCP are marked to-verify.

## Phase plan

| Phase | What | Status |
|---|---|---|
| P0 | Dataset, JSON contracts, Postman mocks, local MCP server, buyer demo, pytest | In this repo |
| P1 | Salesforce objects, permission sets, CPQ package split, load and reset scripts, CPQ slice as data, Revenue Cloud mapping, Data 360 ingestion spec, Apex, Flow, Agentforce design | In this repo, not deployed |
| P2 | Deploy the CPQ org, load data, finish the MDQ dimension and approval in the UI, calculate one quote | Needs the CPQ org |
| P3 | Deploy the Revenue Cloud org and build the same slice as product relationships, a pricing procedure, and a constraint rule | Needs the Revenue Cloud org |
| P4 | Data 360 streams, identity resolution, search index over rate cards and campaign summaries | Needs Data 360 |
| P5 | Proposal agent in the org, `sf agent test` | Needs Agentforce |
| P6 | Postman mock server and named credentials | Needs a mock URL |
| P7 | Buyer agent against the Salesforce backend, run log rows in the org | Needs the org and credentials |

## Layout

| Path | Contents |
|---|---|
| `force-app/main` | Objects, fields, permission sets, Apex, Flow. No `SBQQ__` references. |
| `force-app/cpq` | External ids and lookups that depend on Salesforce CPQ. |
| `force-app/agentforce` | GenAi topic and actions. To-verify on deploy. |
| `data/` | Seeded generator and the 21 CSVs. |
| `scripts/load/` | Map, bulk upsert, and reset. One load script per org. |
| `cpq/slice/` | MDQ CTV product, one nested bundle, block prices, floor rule, approval condition. |
| `external/` | JSON Schemas, samples, webhooks, local mock (`mock_server.py`). |
| `postman/` | Postman collection v2.1 and local/mock environments. |
| `scripts/postman/` | Upload collection and create a Postman Mock Server (`POSTMAN_API_KEY`). |
| `data360/` | Ingestion API YAML. |
| `mcp/` | MCP server, buyer agent, pytest. |
| `evals/` | Pass rate from pytest, and the `sf agent test` spec. |

Objects: `Insertion_Order__c`, `Flight__c`, `Delivery_Daily__c`, `Programmatic_Deal__c`, `Agent_Run_Log__c`, plus `Agency_Relationship__c`, `Invoice__c`, and `Payment__c` so the CSVs have somewhere to go. Insertion orders look up Account, Opportunity, and Quote. The CPQ package adds a lookup to `SBQQ__Quote__c`.

## Quickstart

Python 3.11+ and [uv](https://docs.astral.sh/uv/).

```bash
python3 data/generate.py
cd mcp
uv sync --extra dev
uv run pytest
uv run view-buyer
```

`view-buyer` starts the MCP server over stdio, reads the local rate card, and negotiates CTV: an offer under the floor is rejected, an offer at the floor (20 percent off) escalates, and the seller's counter at 14 percent off is accepted. The draft quote at that price is bookable. Pacing for flight `FL0001` is read from the sample delivery file. The as-of date is 2026-12-06 so the file stays stable.

Claude Desktop: copy `mcp/claude_desktop_config.example.json` and replace the absolute paths.

Salesforce deploy, org by org: [DEPLOY.md](DEPLOY.md).

## Guardrails

CTV list price in the sample card is 42.00 per thousand impressions. Floor is 33.60 (80 percent of list).

| Discount | Net unit | Result |
|---|---|---|
| 10 percent | 37.80 | Bookable |
| 15 percent | 35.70 | Escalate |
| 20 percent | 33.60 | Escalate, on the floor |
| 21 percent | 33.18 | Rejected, not bookable |

The same table is in `mcp/tests/test_guardrails.py` and `ViewPricingServiceTest`.

## Docs

- [DEPLOY.md](DEPLOY.md) — `sf` commands, and what was verified without an org
- [data/README.md](data/README.md) — data dictionary
- [docs/cpq-slice.md](docs/cpq-slice.md) — CPQ slice and click path
- [docs/revenue-cloud-mapping.md](docs/revenue-cloud-mapping.md) — the same slice on Revenue Cloud
- [docs/data360-checklist.md](docs/data360-checklist.md) — ingestion, identity, search index
- [docs/agentforce.md](docs/agentforce.md) — proposal agent
- [docs/SHOWCASE.md](docs/SHOWCASE.md) — live Buyer→Seller→Ops→RevOps split-screen showcase
- [docs/fsd-semantic-agent.md](docs/fsd-semantic-agent.md) — FSD loop, semantic layer, deploy and replay
- [docs/external-systems.md](docs/external-systems.md) — mocks
- [docs/mcp-vs-salesforce-hosted-mcp.md](docs/mcp-vs-salesforce-hosted-mcp.md)
- [docs/field-notes.md](docs/field-notes.md)

The eval badge and [evals/results.md](evals/results.md) are written by `evals/write_results.py` from pytest. CI fails if a run disagrees with the committed numbers.

License: MIT.
