# CLAUDE-GROUNDING: ground Claude in Data 360 metrics (read-only `ask_view_metrics`) + four Claude skills

Executor: Claude Code in Salesforce Agentforce Vibes. Repo clone: `/home/codebuilder/view-agentic-adsales`. `sf` CLI is authenticated to `view-af` (Agentforce + Data 360).
Branch: `build/claude-grounding` (created from `main`). Read `CLAUDE.md` session rules first; they apply here.

## 0. Start state (read this before anything else)
- The Vercel connector does **not** exist on `main`. It lives on `origin/build/p2-orchestrator` (PR #13, **open**, base `main`; PR #14 team personas was merged into that branch, tip `e537094`).
- First: `git fetch origin build/p2-orchestrator && git merge --no-edit origin/build/p2-orchestrator`. This merges into `build/claude-grounding` only. If it conflicts, stop and report.
- In the PR body, say that this PR depends on PR #13 and should be merged after it.

## 1. What already exists (reuse, do not rebuild)
| Item | Where |
|---|---|
| Vercel MCP connector, the one front door (deployed at `https://view-buyer-connector.vercel.app/mcp`) | `buyer-connector/api/index.js` (single file, ~646 lines), `buyer-connector/vercel.json`, `buyer-connector/README.md` |
| Tool registry | `TOOLS` array in `buyer-connector/api/index.js`: `ask_view_seller` (buyers) and `ask_view_sales_assistant` (team). `toolsFor(who)` filters by identity |
| Persona resolution | Sign-in email. Team: `sbTeam()` reads Supabase `public.team_users` (`display_name,persona,business_unit`, `active=eq.true`). Buyers: `buyer_users -> buyer_orgs -> buyer_accounts`. Migration: `supabase/migrations/20261213_team_users.sql`. Personas: `seller`, `sales_manager`, `ops`, `finance`, `executive` |
| Salesforce auth | `sfToken()`: client-credentials grant to `SF_DOMAIN + '/services/oauth2/token'` using `SF_CLIENT_ID` / `SF_CLIENT_SECRET` (External Client App `View_Buyer_Gateway`, `salesforce-eca/View_Buyer_Gateway`). Scopes: `Api, RefreshToken, Chatbot, SFApiPlatform`. It then calls the Agent API at `https://api.salesforce.com/einstein/ai-agent/v1` |
| Semantic contract | `data360/view-semantic-model.yaml` (v1.1.0, source of truth). It says semantic models are **not** in this repo's sf deploy path (API 64) and are built in the Tableau Semantics / Data Cloud UI per `docs/fsd-semantic-agent.md` |
| Metric catalog in Apex | `force-app/agentforce/default/classes/ViewSemanticRegistry.cls` (named metrics only, no arbitrary queries) |
| Row-level access in Apex | `force-app/agentforce/default/classes/ViewAccessScope.cls`: seller = accounts whose `OwnerId__c` is the user; user id from `User_ViewRC__dll` by `Email__c` |
| Pacing rule | `force-app/main/default/classes/ViewPacingService.cls` and `ViewOpsPacing.cls`: pacing = delivered impressions / expected impressions to date; **behind < 90%**, ahead > 110% |
| Connector tests | `cd buyer-connector && npm test` (`node --test test/*.test.mjs`, mocked fetch, no network) |
| Other tests | `make test` (`cd mcp && uv run pytest`), `make validate`, `sf agent test run --api-name View_Sales_Assistant_Replay -o view-af` (do not run the replay suite for this change) |

Known DMOs (from `data360/view-semantic-model.yaml`; confirm the real names in the org with `sf data query` or Data 360, because ingested lake names can carry a `ViewAdEngine_<table>_<hash>__dll` form, see `ViewEngineData.cls`):
`Account_ViewRC__dlm` (`Id__c`, `Name__c`, `OwnerId__c`, `CSM_c__c`), `Insertion_Order_c_ViewRC__dlm` (`AccountId__c`, `Status__c`, `Total_Amount_c__c`), `Flight_c_devsaradhi__dlm` (`View_Key__c`, `Goal_Impressions__c`, `Start_Date__c`, `End_Date__c`, `Insertion_Order__c`), `Delivery_Daily_c_devsaradhi__dlm` (`Flight__c`, `Impressions__c`, `Spend__c`, `Delivery_Date__c`), `Invoice_c_ViewRC__dlm` (`Bill_To_Account__c`, `Amount__c`, `Due_Date__c`, `Status__c`, `Invoice_Date__c`), `Flight_c_ViewRC__dlm` and `Payment_c_ViewRC__dlm` (marked "to-create"), `User_ViewRC__dll` (`Id__c`, `Email__c`).
Calculated insight `View_Flight_Pacing__cio` exists (`pacing_pct__c` = delivered / **goal**, a ratio), but is not SOQL-queryable. Do not use it for pacing here, because its formula differs from the code rule.

## 2. Confluence (no code needed)
Claude.ai reaches Confluence through Atlassian's official connector. Do not write any Confluence ingestion, search or MCP code. Knowledge pages: site `saradhiramaraju.atlassian.net`, space `MFS`, parent page "View Company Knowledge" (id 491521), 11 child pages including "Make-Good Policy", "Collections and Overdue AR Policy" and "Metric Definitions".

## 3. Task A: add read-only tool `ask_view_metrics` to the existing connector
Add it to `buyer-connector/api/index.js` as a third entry in `TOOLS`. No new server, no new deployment.

**Who holds it:** `holds: (who) => !!who.team`. Buyers never see it in `tools/list` and a direct call returns the existing `-32602 Not allowed for this sign-in`. The shared `VIEW_CONNECTOR_KEY` path stays buyer-only.

**Input schema** (structured; the LLM never sends SQL):
```json
{ "type": "object",
  "properties": {
    "metric":  { "type": "string", "enum": ["booked_revenue","pacing_pct","overdue_ar","sell_through","effective_cpm"] },
    "account": { "type": "string", "description": "Account key (e.g. A013) or exact account name. Optional." },
    "flight":  { "type": "string", "description": "Flight key, e.g. FL0110. Optional." },
    "product": { "type": "string", "description": "Product code, e.g. CTV. Optional." },
    "date_from": { "type": "string", "description": "YYYY-MM-DD. Optional." },
    "date_to":   { "type": "string", "description": "YYYY-MM-DD. Optional." },
    "as_of":     { "type": "string", "description": "YYYY-MM-DD for pacing. Default today." },
    "behind_only": { "type": "boolean", "description": "pacing_pct only: return flights under 90%." },
    "group_by":  { "type": "string", "enum": ["account","flight","product","aging_bucket"] }
  },
  "required": ["metric"] }
```
Reject any `metric` outside the enum and any unknown property with a clear tool error. Validate `account`, `flight` and `product` against `^[A-Za-z0-9 _.-]{1,80}$` and dates against `^\d{4}-\d{2}-\d{2}$` before they touch a query. If the API accepts bind parameters, use them; otherwise escape single quotes and only interpolate values that passed these checks.

**Metric definitions** (match `data360/view-semantic-model.yaml` and the Confluence "Metric Definitions" page):
- `pacing_pct` = delivered impressions / expected impressions to date × 100, where expected = goal × elapsed days / total days (inclusive), as of `as_of`. Behind < 90%, ahead > 110%. Return delivered, expected, pacing_pct and label per flight.
- `overdue_ar` = SUM(invoice amount) where due date < today and status != Paid, split into aging buckets by days past due: 1–30, 31–60, 61–90, 90+. Bucket edges are **verify**: check the Confluence "Collections and Overdue AR Policy" page and match it.
- `booked_revenue` = sum of booked amounts on insertion orders / lines in the date range. The source field is **verify** (candidates: `Insertion_Order_c_ViewRC__dlm.Total_Amount_c__c`, `Flight_c_ViewRC__dlm.Line_Total_c__c`).
- `sell_through` = `avail_sell_through_pct` = (booked + held) / forecast impressions × 100, from the `view_avail_forecast` feed, which is marked "to-create". If that DMO/DLO is not in view-af, return "sell_through not available yet" and say so in the report. Do not invent a substitute.
- `effective_cpm` = delivered spend / delivered impressions × 1000.

**Query path:**
1. Check whether a semantic model exists in view-af (`sf org list metadata` types for semantic models if supported, or the Data Cloud UI; **verify**). If one exists, query it through the semantic query API (**verify** exact endpoint and version).
2. Otherwise use the Data 360 Query API (SQL): `POST {instance_url}/services/data/v64.0/ssot/query-sql` with body `{"sql": "..."}` (repo `sourceApiVersion` is 64.0; **verify** the version and that POST/GET shape the org supports). Large results: follow pagination (`GET .../ssot/query-sql/{queryId}` with offset/row limit, or `nextBatchId`; **verify**) and handle async/202 responses by polling with a small fixed cap (e.g. 5 tries), never an open loop.
3. Keep one SQL template per metric (and per group_by) in a new file `buyer-connector/lib/metrics.js` (or inline if simpler). Fixed SELECT/JOIN/WHERE shape; only filter values and the persona scope clause vary.

**Data 360 token:** Data 360 query APIs normally need a Data Cloud token obtained by exchanging the core token (`POST {instance_url}/services/a360/token`, `grant_type=urn:salesforce:grant-type:external:cdp`, `subject_token_type=urn:salesforce:token-type:access_token`; **verify**). The gateway app's scopes are `Api, RefreshToken, Chatbot, SFApiPlatform`, with no Data Cloud scope listed, so this may fail. If it does, stop that path and report the exact scope/permission Raghu must add. Do not create apps or change scopes yourself.

**Persona enforcement** (in code, before the query):
- `seller`: restrict to accounts owned by the signed-in user: `Account_ViewRC__dlm.OwnerId__c` = user id looked up from `User_ViewRC__dll` by the sign-in email (same rule as `ViewAccessScope`). If the email maps to no user, return no rows with "no account scope for this sign-in". If `account` names an account outside scope, return "not allowed for this sign-in" without data.
- `sales_manager`, `ops`: **verify** with Raghu. Until then treat like seller (own accounts) and note it in the report.
- `finance`, `executive`: all accounts.
- Buyers: no access (see above).
- Note: the test seller `ramaraju.saradhi@gmail.com` may not exist in `User_ViewRC__dll`; report what you find.

**Output:** compact JSON: `{metric, persona, scope, filters, rows: [...], row_count, truncated, definition}`. Cap rows (e.g. 200) and set `truncated`.

**Pitfalls:**
- Paginated / async results: always collect all pages up to the cap.
- DMO field API names end in `__c` (some custom-field DMOs use the `_c__c` form, e.g. `Total_Amount_c__c`). Quote identifiers if the SQL dialect needs it.
- Respect rate limits (HTTP 429): one retry after the indicated delay, then return an error.
- Never log tokens, secrets or full request headers. Log metric name, persona and row count only.
- Do not change `get_rate_card`, `price_lines`, `ViewBuyerQuote`, `ask_view_seller` or `ask_view_sales_assistant` behavior.

Update `buyer-connector/README.md`: add `ask_view_metrics` to the identity table and list any new env var **names**.

## 4. Task B: semantic model
If no semantic model exists in view-af, do **not** try to create one through metadata. Write `docs/SEMANTIC-MODEL-SETUP.md` with:
- the five metric definitions above (pacing behind < 90% per code), plus aging buckets;
- the logical tables and DMO names from `data360/view-semantic-model.yaml`;
- UI steps for Raghu (Data Cloud / Tableau Semantics: new semantic model, add logical tables, relationships, calculated fields/metrics, access rules mirroring `access_policies`), marked **verify** where a UI label is uncertain.
If a semantic model does exist, skip this file and say so in the report.

## 5. Task C: Claude skills
The four skills are already committed under `skills/`. Leave them as they are unless a tool name is wrong. Produce upload zips, one per skill folder, with the folder as the zip root:
```bash
mkdir -p skills/dist-zips && for s in view-pacing-review view-collections view-rate-quote view-exec-summary; do (cd skills && zip -r dist-zips/$s.zip $s); done
```
Commit the zips.

## 6. Validation (required before committing)
1. New unit tests in `buyer-connector/test/metrics.test.mjs` (mocked fetch): persona filtering (seller sees only own accounts, finance/executive all, buyer cannot list or call the tool), unknown metric rejected, invalid filter values rejected, pagination collects all pages.
2. `cd buyer-connector && npm test` (all pass, existing tests unchanged), `make test`.
3. Typecheck/lint: there is no lint config in `buyer-connector`; run `node --check buyer-connector/api/index.js` (and the new lib file).
4. If any Salesforce metadata changes: `sf project deploy start --dry-run -o view-af --source-dir <changed path>` must pass. Expected: no metadata change.
5. Optional live smoke test against view-af with `sf` only if credentials are available without printing them; otherwise skip and say so.
6. Vercel: do not deploy to production. A preview deploy is OK only if the repo already supports it; otherwise skip.

## 7. Finish
- Commit on `build/claude-grounding`, push, open a PR to `main`. **Do not merge.**
- Final report in the terminal: PR URL; the connector tool list; test results; query path used (semantic model or SQL) and the endpoint/version that worked; DMO names confirmed; manual steps for Raghu (semantic model UI, Vercel env var names only, any Data Cloud scope to add, persona scope for sales_manager/ops).

## Hard rules
- Never print, echo or commit secrets or tokens.
- No merges. No record deletes. No data copied into another org. No deploys to production.
- Do not touch `view-cpq`.
