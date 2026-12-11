# Data 360 checklist

The schema to upload is `data360/view-ingestion-api.yaml`. Objects are `delivery_daily` (primary key `delivery_id`) and `bid_logs` (primary key `bid_id`). `scripts/data360/ingest.py` validates the CSVs against that schema. `--execute` POSTs batches only when `DATA360_INGEST_URL` and `DATA360_ACCESS_TOKEN` are set. The URL path is to-verify against the Ingestion API quick start for the release you are on. This environment did not call Data 360.

1. In Data Cloud Setup, create an Ingestion API connector and upload `data360/view-ingestion-api.yaml`.
2. Create a data stream for `delivery_daily` and one for `bid_logs`. Set the primary keys in the stream UI to `delivery_id` and `bid_id`. The YAML describes the fields. The primary-key control in the current UI is the one that counts.
3. Map each stream to a data model object. A custom DMO per stream is enough for Phase 1. Map impressions, spend, CPM, deal id, and the account or order key you can join back to `View_Key__c`.
4. Identity resolution, kept small: exact match on the advertiser or account key. These logs describe accounts and flights, not people. Do not build a person graph for this slice.
5. Run a stream refresh and confirm the row counts land near 2,133 delivery rows and 1,500 bid rows.
6. RAG / search index, separate from the logs. Export the rate card and a short text summary of past campaigns (opportunity name, product, flight dates). Create a search index or an Agentforce data library over that text. The menu name moves; search Setup for "Search Index" or "Agentforce Data Library" and treat the label as to-verify. Leave the delivery and bid rows out of the index. They are numeric facts, not passages to retrieve.
7. Point the proposal agent at the search index for "what did we charge last time" questions, and at `View_Get_Rate_Card` / `View_Price_Lines` for a price. The index does not override the floor.
