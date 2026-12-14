# P0 Foundation: runbook

What P0 adds, how to deploy and load it from your Mac, and the Data 360 clicks that the API cannot do. Spec: `specs/P0-foundation.md`. All data is fictional example data.

Built in a cloud session with no org logins, so **nothing here has been deployed or loaded yet**. The offline checks passed (see the end of this page). Run the steps below in order.

## What is in the branch

| Area | Files |
|---|---|
| Mock data | `data/engine.py` (separate `Random(42)`, called at the end of `data/generate.py`), 33 CSVs + `_counts.json` in `data/csv/engine/` (73,083 rows) |
| RC objects (`force-app/rc`) | `View_Campaign__c`, `View_Commitment__c`, `View_Creative__c`, `View_PoliticalRecord__c`, `View_CreditMemo__c`, `View_Makegood__c`, `View_RevShareTerms__c`, `View_RevShareSettlement__c`, `View_AvailHold__c`, `View_Targeting__c`, `View_Quota__c`, `View_Brand__c`; added fields on Account, Opportunity, Quote, Insertion_Order__c, Flight__c, Invoice__c, Payment__c, Programmatic_Deal__c; permission set `View_Engine_RC` |
| Decision log (`force-app/main`) | `Agent_Run_Log__c`: `Playbook_Version__c`, `Decision_Type__c`, `Outcome_Value__c`, `Shadow__c` (granted in `View_Ad_Sales` and `View_Integration`) |
| Replay (`force-app/agentforce`) | Apex `ViewReplayService` + `ViewReplayServiceTest`; scheduled flow `View_Nightly_Replay` (daily 02:00 UTC, no LLM) |
| Loaders | `scripts/load/engine_map.py`, `map_and_load.py` (`--org revenue` adds engine rows; `verify` command); `scripts/data360/ingest.py` (13 new feeds) |
| Data 360 contracts | `data360/view-ingestion-api.yaml` 1.1.0, `data360/view-semantic-model.yaml` 1.1.0 |
| Playbooks | `playbooks/View_Sales_Assistant/deal_desk/v1.yaml`; `scripts/playbooks/check_guardrails.py` |

Not in P0, on purpose: no new agent or agent topics (P0 says "no new agent yet"), and none of the three proposed money actions (`ViewMakegoodCredit`, `ViewBillingCommission`, `ViewRevShare`), which are pending your OK.

## 1. Deploy (dry run first)

```bash
git checkout build/p0
# view-rc: force-app/main (Campaign folders stripped) + force-app/rc
./scripts/deploy.sh revenue view-rc --dry-run
./scripts/deploy.sh revenue view-rc
sf org assign permset --name View_Engine_RC --target-org view-rc

# view-af: force-app/main + force-app/agentforce
./scripts/deploy.sh agentforce view-af --dry-run
./scripts/deploy.sh agentforce view-af
```

`View_Nightly_Replay` is deployed Active. Its first run is 2026-12-14 at 02:00 UTC. Deactivate it in Setup > Flows if you want to wait.

If a deploy fails, fix it and rerun the same command. Likely spots, all unverified against your orgs:
- Picklist values on standard fields (`Industry`, Account `Type`): the loader maps to standard values. Only the load can fail on these, not the deploy.
- `View_Nightly_Replay`: if the org rejects a scheduled flow with an Apex action at API 64.0, deploy it as Draft (`<status>Draft</status>`) and activate it in Flow Builder.

## 2. Load view-rc (seeds unchanged)

```bash
python3 data/generate.py                      # rerun gives identical files
python3 scripts/load/map_and_load.py map  --org revenue --out build/mapped/revenue
python3 scripts/load/map_and_load.py load --org revenue --target-org view-rc
python3 scripts/load/map_and_load.py verify --target-org view-rc
```

`load` upserts on `View_Key__c`. The original 30 accounts, 60 opportunities, 60 quotes, 20 orders, 27 flights, 12 deals, 58 invoices and 29 payments are upserted with their original values. The engine rows only add new keys. Capricorn Coffee is matched by name first: if RC already has it without a View key, the loader stamps `A031` on it instead of creating a duplicate.

`verify` prints the expected and actual row count for each object. Expected counts: Account 52, View_Brand__c 70, Opportunity 300, Quote 420, Insertion_Order__c 150, View_Campaign__c 150, Flight__c 600, Programmatic_Deal__c 57, View_Commitment__c 20, View_Creative__c 900, View_PoliticalRecord__c 42, Invoice__c 440, Payment__c 400, View_CreditMemo__c 30, View_Makegood__c 48, View_RevShareTerms__c 6, View_RevShareSettlement__c 60, View_Quota__c 54.

Nothing is loaded into view-af (`load --org agentforce` is a no-op) or into view-cpq.

## 3. Engine tables and Data 360 feeds: Supabase `view_engine`

view-rc (Developer Edition, 5 MB data) ran out of storage during the P0 load. The engine tables that did not fit, plus all invoices and payments, now live only in the Supabase View demo project, schema `view_engine`. The 13 feeds come from the same schema. Data 360 reads them through its **PostgreSQL connector**. Nothing is copied into view-af as records.

Tables in `view_engine` (expected rows):

| Group | Tables |
|---|---|
| RC objects that did not fit | `commitment` 20, `creative` 900, `political_record` 42, `credit_memo` 30, `makegood` 48, `revshare_terms` 6, `revshare_settlement` 60, `quota` 54 |
| Billing (moved out of view-rc) | `invoice` 440, `payment` 400 |
| Feeds | `view_placement` 36, `view_avail_forecast` 25,920, `view_segment` 48, `view_segment_size` 5,760, `view_delivery_log` 21,000, `view_measurement` 2,100, `view_conversion` 8,400, `view_consent_rule` 24, `view_brand_safety_rule` 30, `view_event` 40, `view_decision_log` 5,000, `view_playbook_stat` 120, `view_forecast_snapshot` 624 |

Every table has `record_id` as primary key and a `last_modified timestamptz` column (default `now()`) for incremental pulls. The RC-object tables keep `view_key` and the Salesforce lookup keys (`account_key`, `insertion_order_key`, `flight_key`, `partner_key`, `invoice_key`, `bill_to_account_key`) so Data 360 can join them to the view-rc streams. RLS is on for every table with no policies, so only server-side roles can read them.

```bash
python3 scripts/load/map_and_load.py map --org revenue --out build/mapped/revenue
export VIEW_SUPABASE_DB_URL="..."        # session pooler URI; never commit or print it
python3 scripts/load/supabase_engine.py migrate
python3 scripts/load/supabase_engine.py load
python3 scripts/load/supabase_engine.py verify
```

The `ViewAdEngine` Ingestion API source and its 13 streams, created on 2026-12-12, are no longer needed and can be retired. `scripts/data360/ingest.py` stays in the repo for reference only.

## 4. Manual Data 360 UI steps

The Connect API was rejected for these steps before (see `docs/seller-playbook-and-learning.md`), so they are clicks:

1. **CRM streams from view-rc** (existing connection): add the new objects that stay in view-rc (for example `View_Campaign__c`, `View_Brand__c`) and the new fields on Flight__c, Insertion_Order__c, Account, Opportunity, Quote and Programmatic_Deal__c to the view-rc streams. Name them `<Object>_ViewRC`, for example `View_Campaign_c_ViewRC`. This brings them over the connection only; no records are copied into view-af. Invoice__c and Payment__c are no longer loaded in view-rc; they come from Supabase (step 2).
2. **Supabase PostgreSQL connector**: in Data 360 > Connectors, add a PostgreSQL connection to the Supabase View demo project through the session pooler (database `postgres`, schema `view_engine`). Create one data stream per `view_engine` table, primary key `record_id`, incremental on `last_modified`. The tables have RLS with no policies, so the connector must use a role that bypasses RLS or owns the tables (the `postgres` role does).
3. **Map to DMOs**: one DMO per stream, using the `dmo:` names in `data360/view-semantic-model.yaml` (the entries marked `to-create`). Join on `View_Key_c__c` and the lookup keys (`account_key`, `insertion_order_key`, `flight_key`, `partner_key`, `invoice_key`), as listed under `relationships:`.
4. **Feeds**: map each `view_engine` feed stream to a DMO named after its `stream:`, with key `record_id`. The `ViewAdEngine` Ingestion API source and its 13 streams can be retired.
5. **Pending from SM-15**: map `Agent_Run_Log` (home org) and `Seller_Playbook_c_ViewRC` to DMOs, then add `Playbook_Version__c`, `Decision_Type__c`, `Outcome_Value__c` and `Shadow__c` to the Agent_Run_Log stream.
6. **Calculated insights**: `View_Playbook_Stat` (Agent, Segment, Rule -> Lift, Samples; weekly), seeded by the `view_playbook_stat` stream. Optional now, required in P2: line pacing from `view_delivery_log` (Delivered / Expected), matching the metric `line_pacing_pct`.
7. **Segments**: create the 48 native segments in view-af from `view_segment` (definitions only; first-party consent basis).
8. Check that no CRM object was copied into view-af as records: the new objects should exist only as `_ViewRC` or Supabase streams and DMOs.

## 5. Acceptance tests (run once at the end)

```bash
python3 data/generate.py && git diff --exit-code -- data/csv        # identical files, self-check OK
python3 scripts/validate_metadata.py
python3 scripts/playbooks/check_guardrails.py
cd mcp && uv sync --extra dev && uv run pytest -q && cd ..
python3 scripts/load/map_and_load.py verify --target-org view-rc
sf apex run test --target-org view-af --tests ViewReplayServiceTest --tests ViewSellerPlaybookTest --tests ViewFsdServicesTest --result-format human --wait 10
sf apex run test --target-org view-rc --tests ViewAgentRunLoggerTest --result-format human --wait 10
sf agent test run --api-name View_Sales_Assistant_Replay -o view-af --wait 12
```

## Notes and differences from the spec

- **Account roles kept.** Bluepeak Media and Bluepeak Social stay agencies under Bluepeak Holdings, and "Brightside Insurance" keeps its name. With the existing 30 accounts kept as they are, the 52 accounts split as 8 agency-side (2 holding companies, 6 agencies), 36 advertisers and brands, 2 programmatic partners and 6 rev-share partners, not the plan's 8/44. The 22 added accounts are 16 advertisers, including Capricorn Coffee, and the 6 rev-share partners.
- **Brands** get a new object, `View_Brand__c`. As Account rows they would have pushed Account past 52.
- **Quota** uses the new object `View_Quota__c` (48 quota rows and 6 territory rows), because Territory2 and quota are not confirmed in view-rc. Switch to them in a later phase if they are licensed.
- **Rate card (168 rows)** is in the CSV only. It feeds the generator's line rates and self-check. The live money actions keep `View_Rate_Card__mdt`; changing that needs your OK. CTV Standard stays at list $42.00, floor $33.60.
- **Products (14)** map onto the existing `ADS_` Product2 codes (`MapsToProductCode`). No Product2 rows are added.
- **Avail holds and targeting** have objects but no mock rows, because the data spec lists no table for them.
- **Decision log (5,000)** goes to Data 360 as the `view_decision_log` feed, not as `Agent_Run_Log__c` records. Live agent decisions keep logging to `Agent_Run_Log__c`.
- **Count note:** 32 tables, written as 33 CSVs because the audience table is split into definitions and daily sizes. Totals: system of record 3,981, feeds 63,358, learning 5,744.
- Disputed invoices load as `Status__c = Open` with `Disputed__c = true`, because the status picklist is restricted to Open, Paid and Overdue.
