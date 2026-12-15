# P0 Foundation

**Goal:** shared base for all three agents: mock data, Data 360 model, decision log, replay skeleton. No new agent yet.
**Effort:** about 3 working days (rough).

## Metadata and files to create or extend
- `data/generate.py`: add the 33 CSVs in `specs/mock-data.md` under `data/csv/engine/`. Seed 42; existing CSVs unchanged.
- `scripts/load/map_and_load.py`: RC upsert for new objects and added rows. `scripts/data360/ingest.py`: feeds to the Ingestion API.
- New RC objects (in `force-app/rc`): `View_Campaign__c`, `View_Commitment__c`, `View_Creative__c`, `View_PoliticalRecord__c`, `View_CreditMemo__c`, `View_Makegood__c`, `View_RevShareTerms__c`, `View_RevShareSettlement__c`, `View_AvailHold__c`, `View_Targeting__c`, and `View_Quota__c` only if Territory/quota is not available.
- `Agent_Run_Log__c`: add `Playbook_Version__c`, `Decision_Type__c`, `Outcome_Value__c`, `Shadow__c` if missing.
- `data360/view-semantic-model.yaml`: bump version; add logical tables for the new feeds and objects. Keep "no CRM copy into orgfarm".
- `data360/view-ingestion-api.yaml`: add schemas for placement, avail forecast, segment sizes, measurement, conversions, rules, events, forecast snapshot.
- Replay: skeleton of `ViewReplayService` and scheduled flow `View_Nightly_Replay` (see `specs/replay-learn.md`). No LLM in the nightly job.
- `playbooks/`: folder with the current seller playbook exported as `playbooks/View_Sales_Assistant/deal_desk/v1.yaml`.

## Do not
- Build the three proposed money actions (pending Raghu OK).
- Touch `view-cpq`. Load feed rows as RC records in `view-af`.

## Acceptance tests (run once at end)
- Generator rerun gives identical files; counts match `specs/mock-data.md` (adjusted for the 32-table note).
- RC load: seeds unchanged; row counts per object as spec.
- Data 360: feed streams exist and row counts match; no CRM object copied into `view-af`.
- `python3 scripts/validate_metadata.py` passes; Apex tests for new classes pass.
- Existing `View_Sales_Assistant_Replay` still passes.

## Output
PR from a phase branch into `feat/seller-playbook`. List manual Data 360 UI steps (mappings, calculated insights) for Raghu.
