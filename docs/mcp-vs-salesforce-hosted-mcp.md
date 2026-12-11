# Custom MCP server and Salesforce-hosted MCP

This repo runs a Python MCP server you start yourself (`mcp/`, official `mcp` SDK, stdio). Claude Desktop can launch it with `mcp/claude_desktop_config.example.json`. A second process, `view-buyer`, is a simulated outside buyer that negotiates through those tools.

Salesforce has published work on MCP for agents, including ways to connect Agentforce to MCP servers and a Salesforce-hosted MCP surface. What is generally available, the tool list, the auth model, and whether a price floor can be enforced in that host rather than in the prompt are **to-verify** against the release notes for the org you are standing in. This document does not claim a GA date or a feature list.

| | This server | Salesforce-hosted MCP |
|---|---|---|
| Where it runs | Your process (`uv run view-mcp`) | To-verify |
| Works with no org | Yes. `VIEW_BACKEND=local` reads the CSVs | To-verify |
| Floor and 15 percent discount | Enforced in Python on every price and negotiation, and again in Apex for the in-org agent | To-verify. Treat a prompt instruction as insufficient until you have seen a rejected below-floor call in that host |
| Audit | Every call appends `data/logs/agent_runs.jsonl`. The Salesforce backend also inserts `Agent_Run_Log__c` | To-verify |
| Evals | pytest in this repo, pass rate written by CI | Agentforce Testing Center / `sf agent test`. The spec is in the repo and has not been executed |
| Auth | `.env` from `.env.example`. No secrets in git | Org auth. To-verify |

Use the custom server when you need to show the tools, the guardrail, and the buyer demo without logging into an org. Use the Apex actions when the proposal agent runs inside Salesforce. They encode the same price table. They are not a claim that Salesforce's hosted MCP already does this.

## Ad Context Protocol

Ad Context Protocol (AdCP) is an open effort for buyer and seller agents to exchange advertising context: products, availability, and deals. View's tools use those ideas (`get_rate_card`, `check_avails`, `negotiate_deal`). This server is not an AdCP implementation and does not claim conformance. The HTTP samples under `external/` are View's own mock contracts, shaped like the Google Ad Manager order/line/forecast model and a NetSuite-like sales order, for the fictional systems in the Postman collection.
