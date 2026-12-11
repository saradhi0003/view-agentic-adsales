# Deploy

Three orgs. This environment cannot log into them. The commands below are what you run after `sf org login web`. Nothing here has been deployed.

Package directories:

| Org | Directories | Do not deploy |
|---|---|---|
| Legacy CPQ (SBQQ v258) | `force-app/main`, `force-app/cpq` | `force-app/agentforce` unless Agentforce is on |
| Revenue Cloud | `force-app/main` | `force-app/cpq` |
| Agentforce + Data 360 | `force-app/main`, `force-app/agentforce` | `force-app/cpq` |

`sf project deploy start` with no `-d` deploys every directory in `sfdx-project.json`. Use `scripts/deploy.sh` or pass `-d` yourself.

Source API version is 64.0. A scratch org definition is in `config/project-scratch-def.json` for a plain Developer org. It does not install CPQ, Revenue Cloud, or Data 360.

## 1. Legacy CPQ org

```bash
sf org login web --alias view-cpq
./scripts/deploy.sh cpq view-cpq
sf org assign permset --name View_Ad_Sales --target-org view-cpq
sf org assign permset --name View_Integration --target-org view-cpq
sf org assign permset --name View_CPQ_Slice --target-org view-cpq
./scripts/load/load_cpq.sh --target-org view-cpq
python3 scripts/cpq/apply_slice.py --execute --target-org view-cpq
```

Then the click path in `docs/cpq-slice.md`: month price dimension, and the 15 percent approval rule.

If Closed Won opportunities fail a validation rule:

```bash
./scripts/load/load_cpq.sh --target-org view-cpq --open-stages-only
```

Quote lines stay unloaded. Add `--quote-lines` only if you want the CSV target state pushed onto `SBQQ__QuoteLine__c`. CPQ should calculate those lines.

Reset, leaving products in place:

```bash
./scripts/load/reset.sh --org cpq --target-org view-cpq
```

`--include-catalog` also deletes Product2 and PricebookEntry rows that have a `View_Key__c`. Leave that off on the org that already owned the `ADS_` products.

## 2. Revenue Cloud org

```bash
sf org login web --alias view-rc
./scripts/deploy.sh revenue view-rc
sf org assign permset --name View_Ad_Sales --target-org view-rc
sf org assign permset --name View_Integration --target-org view-rc
./scripts/load/load_revenue_cloud.sh --target-org view-rc
python3 scripts/revenue/apply_slice.py
```

The revenue script prints the mapping and makes no Connect call. Create the product relationship, pricing procedure, and constraint rule from `docs/revenue-cloud-mapping.md`.

```bash
./scripts/load/reset.sh --org revenue --target-org view-rc
```

## 3. Agentforce and Data 360 org

```bash
sf org login web --alias view-af
./scripts/deploy.sh agentforce view-af
sf org assign permset --name View_Ad_Sales --target-org view-af
sf org assign permset --name View_Integration --target-org view-af
# No seed data load here. Data 360 unifies data from the CPQ and Revenue Cloud orgs.
```

Apex tests, in the org:

```bash
sf apex run test --target-org view-af --tests ViewPricingServiceTest --tests ViewRateCardLookupTest --tests ViewPacingServiceTest --tests ViewAgentRunLoggerTest --result-format human --wait 10
```

Agentforce Builder: create agent `View_Proposal_Agent`, add the View Proposal topic from `docs/agentforce.md`. If the GenAi metadata deploy fails, create the topic and actions from that doc. The file format is to-verify.

```bash
sf agent generate test-spec --help
sf agent test --target-org view-af --spec evals/agentforce/proposal-agent.spec.yaml
```

The `sf agent test` flags are to-verify against that help text. The spec has not been executed.

Data 360: follow `docs/data360-checklist.md`. Dry run locally first:

```bash
cd mcp && uv run python ../scripts/data360/ingest.py
```

Live ingest, after the connector exists:

```bash
export DATA360_INGEST_URL="https://..."
export DATA360_ACCESS_TOKEN="..."
uv run python ../scripts/data360/ingest.py --execute
```

```bash
./scripts/load/reset.sh --org agentforce --target-org view-af
```

## Salesforce backend for the MCP server

After a load, from `mcp/`:

```bash
cp ../.env.example .env
# fill SF_ACCESS_TOKEN and SF_INSTANCE_URL, or username, password, and security token
VIEW_BACKEND=salesforce uv run view-mcp
```

`.env` is gitignored. The server reads rate card, accounts, pacing, and writes `Agent_Run_Log__c`. Avails stay on the simulated forecast. The ad server mock is the forecast of record when you connect one.

## What is already verified, and what is not

Verified here, with no org:

- `python3 data/generate.py` rewrites the same CSVs
- `uv run pytest` (see `evals/results.md` for the count from that run)
- `uv run view-buyer` completes against the local backend
- Metadata XML parses, field permission references resolve, and `SBQQ__` stays out of `force-app/main`
- JSON Schemas accept the samples; the Postman collection has a test on every request
- Load mapping covers all 21 CSVs; CPQ maps quotes to `SBQQ__Quote__c`; the Agentforce plan includes delivery
- CPQ slice dry run, Revenue Cloud mapping print, Data 360 ingest dry run (2,133 and 1,500 rows)

Not verified, because they need the orgs:

- `sf project deploy start` on each package
- Bulk upsert and reset
- CPQ month dimension, price rule, block prices, and the approval click path
- Revenue Cloud product relationships, pricing procedure, and constraint rule
- Data 360 connector, streams, identity resolution, and the search index
- Apex tests inside an org
- The Flow, the GenAi plugin, and `sf agent test`
- The Salesforce MCP backend against a live org
- Newman against a Postman mock (the Python mock and the schemas were checked)
