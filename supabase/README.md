# Supabase external systems (optional)

Stands in for ad server, DSP, SSP, ERP, measurement, and buyer RFP rows referenced by the semantic model (`data360/view-semantic-model.yaml`). Nothing in this folder is required for local MCP pytest or Apex unit tests.

## Tables (suggested)

| Table | Purpose |
|---|---|
| `avails_forecast` | Directional availability by product and date range |
| `buyer_requests` | Historical buyer RFP / negotiation asks (coaching playbacks) |
| `measurement_events` | Brand lift / attribution summaries |
| `erp_payments` | Payment status feeding AR views |

## Wiring

1. Create a Supabase project and apply `schema.sql` (when present) or create tables from the semantic doc.
2. Point Postman mocks or Data 360 batch ingest at these endpoints per `docs/external-systems.md`.
3. Never commit Supabase keys; use environment variables in `.env` locally.

The agent reads Supabase-backed metrics only through Data 360 or guarded Apex (`ViewDataAnswer` avails metric), not direct SQL from Agent Script.