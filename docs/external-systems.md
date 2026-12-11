# External systems

Postman (or `scripts/supabase/load_delivery.py`) feed JSON into a **stateful Supabase** project that stands in for everything outside Salesforce. Salesforce and Data 360 read the same tables via PostgREST (`/rest/v1/...`).

| Layer | Role |
|---|---|
| **Supabase** (`supabase/migrations/*_external_systems.sql`) | Tables: `adserver_line_items`, `adserver_delivery_daily`, `ssp_deals`, `dsp_deals`, `erp_invoices`, `measurement_results`, `buyer_agent_requests` |
| **Postman** | GET + POST/PATCH “feed” requests in `postman/View_External_Systems.postman_collection.json` |
| **Salesforce** | Named Credentials → `{{supabase_url}}/rest/v1/<table>` with `apikey` header |
| **Data 360** | Ingest `adserver_delivery_daily` as the live ad-server delivery feed (replaces one-time `delivery_daily.csv` upload) |

Seed alignment: IO010, FL0001, LI-80000, ADSRV-70010, VIEW-PR-1001, VIEW-PM-1005, INV0001 / ERP-INV-20002, CTV floor **33.60**.

## Quick start

1. Apply migration + seed on project `qerrbhluxxnvoywrowfa` (owner tooling / Supabase connector).
2. Import `postman/View_External_Systems.postman_collection.json` and `postman/view-external-systems.supabase.postman_environment.json`.
3. Optional full delivery history:

```bash
export SUPABASE_URL=https://qerrbhluxxnvoywrowfa.supabase.co
export SUPABASE_PUBLISHABLE_KEY=your-publishable-key
# optional server-side bulk load:
export SUPABASE_SECRET_KEY=your-service-role-key
python3 scripts/supabase/load_delivery.py
```

Collection Runner: use `postman/data/delivery_feed.json` with **POST feed delivery row** (50 rows from the head of `data/csv/delivery_daily.csv`).

## Named Credential (Salesforce)

One credential per integration pattern is enough for the demo; URL is the table endpoint, authentication **No Authentication**, custom header:

| Header | Value |
|---|---|
| `apikey` | Supabase publishable (anon) key |
| `Authorization` | `Bearer <same key>` |

Example ERP invoice read: `GET https://qerrbhluxxnvoywrowfa.supabase.co/rest/v1/erp_invoices?order_id=eq.IO010&select=*`

Label suggestions: `View_External_Supabase_AdServer`, `View_External_Supabase_ERP`, etc., all pointing at `/rest/v1/<table>`.

## Optional local mock (no Supabase)

```bash
python3 external/build_contracts.py   # JSON schemas / samples only
python3 external/mock_server.py --port 8765
```

Import `postman/view-external-systems.local.postman_environment.json` only if you still point a legacy mock-shaped client at localhost—not required for the Supabase collection.

## Deal chain (unchanged)

Opportunity → Quote → IO010 → flights → ad server line item → daily delivery rows → measurement → ERP invoice (Net 30, `amount_paid`) → buyer agent RFPs in `buyer_agent_requests`.

Webhook *samples* under `external/webhooks/` remain documentation for payloads Salesforce could receive; live state is in Supabase.