# Build brief: one View connector for every persona (buyers + internal teams)

Repo: saradhi0003/view-agentic-adsales. Work on branch `build/team-personas` (already created from `build/p2-orchestrator`). Do NOT merge anything. Open a PR into `build/p2-orchestrator` when done.

## Why
Salesforce Hosted MCP (`viewseller`) can't be connected to Claude in org view-af yet (no `mcp_api` scope on manual External Client Apps; the Headless Toolkit agent registration is not released in the org). Until it is, the existing Vercel connector (`buyer-connector/`, live at https://view-buyer-connector.vercel.app/mcp) becomes the single front door for ALL personas. Identity = the email the user signs in with (existing Supabase email-code flow). Persona comes from Supabase. Keep the hosted-MCP path untouched; we switch to it later.

## Current code (read it fully first)
- `buyer-connector/api/index.js` (~557 lines, plain Node ESM, no framework, no build step). Vercel rewrites everything to `/api/index` (`buyer-connector/vercel.json`).
- Sign-in: Supabase email code -> our own JWT (`sign`/`verify`, HMAC with JWT_SECRET). `identify(req,url)` returns `{subject, buyer}` from `sbBuyer(sbUserById(sub))`, which reads `buyer_users -> buyer_orgs -> buyer_accounts` via the service key (`sec()`), falling back to `app_metadata.view_buyer`.
- Agent call: Salesforce Agent API (`https://api.salesforce.com/einstein/ai-agent/v1`), client-credentials token `sfToken()` using SF_DOMAIN / SF_CLIENT_ID / SF_CLIENT_SECRET; `newSession(tok, buyer)` -> `/agents/${SF_AGENT_ID}/sessions` with `bypassUser: true` and variables `BuyerType`, `AllowedAccounts`. SF_AGENT_ID = View_Buyer_Desk (0Xxg5000001uC17CAE).
- One MCP tool `ask_view_seller`. Session handles are HMAC-bound to the subject (`handleFor` / `sidFromHandle`).
- Shared-key TESTER path (VIEW_CONNECTOR_KEY) must keep working exactly as now.

## What to build
1. **Supabase table** (new migration file under `supabase/migrations/`, timestamped, idempotent `create table if not exists`) in schema `public` (same schema as buyer_users):
   ```sql
   team_users(
     email text primary key check (email = lower(email)),
     display_name text not null,
     persona text not null check (persona in ('seller','sales_manager','ops','finance','executive')),
     business_unit text,
     active boolean not null default true,
     created_at timestamptz not null default now()
   )
   ```
   RLS ON, with NO anon/authenticated policies (only the service key reads it). Seed rows in the same migration with `on conflict (email) do nothing`:
   - `saradhi.0003@gmail.com`, 'Raghu (Executive test)', 'executive', 'Leadership'
   - `ramaraju.saradhi@gmail.com`, 'Raghu (Seller test)', 'seller', 'Sales'
   (ramaraju.saradhi@gmail.com is ALSO the Bluepeak buyer in buyer_users. That is intentional for testing: one user may hold a buyer identity and a team identity; see tool rules below.)
   Do not apply the migration yourself; Grok applies it after review.
2. **Identity**: `identify()` returns `{subject, email, buyer, team}` where `team = {persona, name, unit}` from `team_users?select=...&email=eq.<email>&active=eq.true` (read on every call, so deactivating revokes). Allow a sign-in when buyer OR team is present (today it requires buyer). Shared-key path: `team = null` unchanged.
3. **Tools (persona-based tools/list and tools/call)**:
   - buyer present -> `ask_view_seller` (unchanged behaviour, View_Buyer_Desk).
   - team present -> new tool `ask_view_sales_assistant` { message (required), session_id (optional) } -> View_Sales_Assistant, agent id from new env `SF_SALES_AGENT_ID` (value 0Xxg5000001u9fxCAA). Description: internal View business users (sellers, sales managers, ad ops, finance, executives) ask about accounts, pacing, invoices, makegoods, forecasts, deal desk and pricing.
   - Calling a tool the identity doesn't hold -> MCP error -32602 'Not allowed for this sign-in'. A buyer-only user must never see or call the team tool.
   - Separate session handles per tool: bind HMAC to `subject + '|' + toolName` so a buyer session handle can't be replayed on the sales-assistant tool and vice versa.
4. **Persona context to the agent**: For the sales-assistant session, prefix EVERY message with one line: `[View user: <display_name> <email> | persona: <persona> | unit: <business_unit>]` then a newline and the user's message. Do NOT pass session `variables` to View_Sales_Assistant unless you confirm (from `force-app` metadata: the agent/bot definition / GenAiPlannerBundle) that context variables with those exact names exist on it; the Agent API rejects unknown variables. Default: message prefix only, no variables. Do not change any Salesforce metadata, do not republish any agent, do not touch the fixed Apex money actions (get_rate_card, price_lines, ViewBuyerQuote).
5. `initialize` instructions text: list only the tools this identity has. Bump serverInfo version to 0.3.0, name 'view-connector'.
6. Env: add `SF_SALES_AGENT_ID` to the comment block at the top of index.js and to `buyer-connector/README.md`. If it's missing at runtime, the team tool returns a clear isError text ('Sales assistant not configured') instead of crashing.
7. Docs: update `buyer-connector/README.md` (personas, the table, how to add a team user with one SQL insert) and add a short "Persona test" section to `docs/TESTING.md`: sign in as ramaraju.saradhi@gmail.com -> both tools appear; B1 (FL0110 pacing: 70% behind, 16,658/23,810) and B3 (11 overdue invoices, $276,016.90; only A016 at $70,001.24 is over $50k) via ask_view_sales_assistant; A1 (2M CTV at $42 = $84,000) via ask_view_seller.

## Known pitfalls
- The client-credentials External Client App used by SF_CLIENT_ID must be allowed to call View_Sales_Assistant through the Agent API (Agentforce Builder > the agent > Connections/API, same as View_Buyer_Desk). You can't verify that from here; write it as a deploy checklist item in the PR description. Don't try to change it.
- Keep it dependency-free (no new npm packages). Node 18+ global fetch only.
- Never log or print secrets, tokens, codes or emails' sign-in links. Don't echo env values in errors.
- Keep the existing OAuth/discovery endpoints, redirects and the 17-check `e2e_oauth.py` behaviour intact.

## Self-validation (required before committing)
1. `node --check buyer-connector/api/index.js`.
2. Add `buyer-connector/test/personas.test.mjs` using `node:test` that mocks `global.fetch` and covers: buyer-only -> only ask_view_seller listed; team-only -> only ask_view_sales_assistant; both -> both; inactive team row -> no team tool; buyer calling team tool -> -32602; session handle from one tool rejected on the other; sales-assistant message carries the persona prefix line and creates the session on SF_SALES_AGENT_ID with no variables; shared-key path unchanged. Run `node --test buyer-connector/test/` and paste the pass summary in the PR.
3. Validate the SQL with a careful read (no DB access here): idempotent, RLS enabled, no policies.

## Deliver
Commit in small logical commits, push `build/team-personas`, open a PR into `build/p2-orchestrator` titled "Connector: persona-based front door for buyers and internal teams". PR body: what changed, test output, and a deploy checklist: (1) apply migration, (2) set SF_SALES_AGENT_ID on the Vercel project, (3) confirm the Agent API connection for View_Sales_Assistant, (4) redeploy Vercel, (5) run the Persona test. Do not merge. Do not deploy.
