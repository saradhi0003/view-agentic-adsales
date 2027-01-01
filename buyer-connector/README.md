# View connector (remote MCP for Claude): one front door for buyers and internal teams

Stateless MCP server on Vercel (`https://view-buyer-connector.vercel.app/mcp`, or `/api/mcp`). Everyone signs in with the
email they registered with View (Supabase email code). What they can do depends on who that email is:

| Identity (from Supabase) | Tool | Agentforce agent |
|---|---|---|
| Buyer: `buyer_users -> buyer_orgs -> buyer_accounts` (falls back to `app_metadata.view_buyer`) | `ask_view_seller(message, session_id?)` | **View_Buyer_Desk** (`SF_AGENT_ID`), with session variables `BuyerType`, `AllowedAccounts` |
| Internal team: `public.team_users` (active row) | `ask_view_sales_assistant(message, session_id?)` | **View_Sales_Assistant** (`SF_SALES_AGENT_ID`), no session variables |
| Internal team: `public.team_users` (active row) | `ask_view_metrics(metric, filters?)` | None: reads Data 360 directly, read-only (see below) |

- One email may hold both identities and then sees all the tools. A buyer-only user never sees or can call the team tools:
  calling a tool the sign-in doesn't hold returns MCP error `-32602 Not allowed for this sign-in`.
- Identity is re-read from Supabase on every call, so removing a buyer or setting a team user `active = false` revokes access.
- Persona context: every message to View_Sales_Assistant starts with one line,
  `[View user: <display_name> <email> | persona: <persona> | unit: <business_unit>]`, then the user's message.
  View_Sales_Assistant declares no context variables, and the Agent API rejects unknown ones, so nothing is sent as variables.
- Session handles (`session_id`) are HMAC-bound to the sign-in **and** the tool, so a handle from one tool can't be used on the other.
- This is temporary: when the Salesforce-hosted MCP server `viewseller` can be connected in view-af, employees move there.
  That path is untouched here.

## Metrics (`ask_view_metrics`)
Read-only numbers from Data 360 in view-af: `booked_revenue`, `pacing_pct`, `overdue_ar`, `sell_through`, `effective_cpm`.
The SQL is fixed in `lib/metrics.js`; callers pick a metric and filters, and filter values are sent as bind parameters.
Endpoint: `POST {SF_DOMAIN}/services/data/v64.0/ssot/query-sql`. No new environment variables.

| Persona | Scope |
|---|---|
| `finance`, `executive` | All accounts |
| `seller`, and for now `sales_manager` and `ops` | Accounts the signed-in user owns: `User_ViewRC__dll` email -> `Account_ViewRC__dll` owner |
| Buyers, shared key | No access |

- **Owner-scoped personas currently get no rows.** Flights and orders come from another org and carry its account ids, and
  invoices and avails have no account id, so ownership can't be proven. The reply says so in `notes`. Accounts are not matched by name.
- Overdue AR buckets are 1-30, 31-60, 61-90 and 90+ days past due.
- Delivery data is a file load. If it stops before the as-of date, pacing is understated and the reply flags it.
- The semantic model `View_Ad_Sales_Semantic` in view-af is not used: it has no relationships, no invoices, and its metrics
  read an empty delivery object.
- The gateway app's run-as user needs Data 360 query access. Without it the tool returns an error naming that cause.

## Personas and the `team_users` table
Migration: `supabase/migrations/20261213_team_users.sql` (schema `public`, RLS on, no policies: only the secret key reads it).

| Column | Notes |
|---|---|
| `email` | primary key, lower case only |
| `display_name` | shown to the agent in the persona line |
| `persona` | `seller`, `sales_manager`, `ops`, `finance` or `executive` |
| `business_unit` | optional, e.g. Sales, Ad Ops, Finance |
| `active` | `false` revokes access on the next call |

Add a team user (one SQL insert in the Supabase SQL editor; they also need a Supabase Auth user with that email):

```sql
insert into public.team_users (email, display_name, persona, business_unit)
values ('new.person@example.com', 'New Person', 'ops', 'Ad Ops')
on conflict (email) do update set display_name = excluded.display_name, persona = excluded.persona,
  business_unit = excluded.business_unit, active = true;
```

Remove access: `update public.team_users set active = false where email = 'new.person@example.com';`

## Sign-in (OAuth 2.1 + Supabase email code)
- MCP OAuth: `/.well-known/oauth-protected-resource`, `/.well-known/oauth-authorization-server`, dynamic client registration
  (`/register`), `/authorize` (email, then code in the same tab), `/token` (PKCE S256 + refresh). Tokens are HMAC-signed (stateless).
- A sign-in, and each refresh, is allowed when the email is an active buyer OR an active team user.
- Shared key (`Authorization: Bearer <VIEW_CONNECTOR_KEY>` or `?key=`) still works for testing: buyer tool only, scoped to the
  demo accounts, never the team tool.

## Env (Vercel, sensitive)
`PUBLIC_BASE`, `JWT_SECRET`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `SF_DOMAIN`, `SF_CLIENT_ID`,
`SF_CLIENT_SECRET`, `SF_AGENT_ID` (View_Buyer_Desk), `SF_SALES_AGENT_ID` (View_Sales_Assistant), `VIEW_CONNECTOR_KEY`,
`VIEW_TESTER_ACCOUNTS` (JSON array of `{id,label}` for the shared-key tester; empty uses the fictional demo Account Ids),
`GMAIL_SMTP_USER`, `GMAIL_APP_PASSWORD`.
If `SF_SALES_AGENT_ID` is missing, `ask_view_sales_assistant` returns the error text "Sales assistant not configured".

## Salesforce side
- External Client App `View_Buyer_Gateway` (client credentials, JWT tokens, scopes api, refresh_token, chatbot_api, sfap_api) in
  `salesforce-eca/View_Buyer_Gateway`; run-as user is an API-only minimum-access integration user.
- That app must be allowed to call **both** agents through the Agent API (Agentforce Builder > the agent > Connections / API).
- View_Buyer_Desk runs as its own Einstein Agent user with only `View_Buyer_Desk_Access` (ViewBuyerQuote, ViewGetRateCard, ViewPricingService).

## Local
- Tests (no network, mocked fetch): `cd buyer-connector && npm test` (same as `node --test test/*.test.mjs`).
- Dev server: `node dev-server.mjs` (reads env from the shell). End-to-end OAuth checks against a deployment: set `VIEW_CONNECTOR_URL`, `VIEW_CONNECTOR_KEY`, `SUPABASE_URL`, and `SUPABASE_SECRET_KEY`, then run `python3 e2e_oauth.py`.
