# View Buyer connector (remote MCP for Claude)

Stateless MCP server on Vercel with one tool, `ask_view_seller(message, session_id?)`, that relays to the
customer-facing Agentforce agent **View_Buyer_Desk** through the Salesforce Agent API.

- Endpoint: `https://<deployment>/mcp` (or `/api/mcp`).
- Auth (temporary): `Authorization: Bearer <VIEW_CONNECTOR_KEY>` or `?key=<VIEW_CONNECTOR_KEY>` for Claude custom connectors.
  Supabase email sign-in for real buyers comes later.
- Env vars (Vercel, sensitive): `SF_DOMAIN`, `SF_CLIENT_ID`, `SF_CLIENT_SECRET`, `SF_AGENT_ID`, `VIEW_CONNECTOR_KEY`.
- Salesforce side: External Client App `View_Buyer_Gateway` (client credentials, JWT tokens, scopes api, refresh_token,
  chatbot_api, sfap_api) in `salesforce-eca/View_Buyer_Gateway`; run-as user is an API-only minimum-access integration user.
  The agent runs as its own Einstein Agent user with only `View_Buyer_Desk_Access` (ViewBuyerQuote, ViewGetRateCard, ViewPricingService).

Local test: `node test.mjs` (reads env from the shell).

## Per-buyer sign-in (OAuth + Supabase magic link)
- MCP OAuth: \`/.well-known/oauth-protected-resource\`, \`/.well-known/oauth-authorization-server\`, dynamic client registration (\`/register\`), \`/authorize\` (email form), \`/token\` (PKCE S256 + refresh). Tokens are HMAC-signed (stateless); the buyer's scope is re-read from Supabase on every call, so removing a buyer revokes access.
- Identity: Supabase Auth user per buyer with \`app_metadata.view_buyer = {type, org, accounts:[{id,label}]}\` (type advertiser | agency | direct_client; Salesforce Account Ids only). \`supabase/migrations/20261211_buyer_identity.sql\` has the planned tables with RLS.
- Scoping: type and allowed accounts are sent as Agent API session variables (BuyerType, AllowedAccounts) to View_Buyer_Desk; the Apex action ViewBuyerQuote only quotes for those accounts and refuses others.
- Shared key (\`Authorization: Bearer\` or \`?key=\`) still works for testing, scoped to the demo accounts.
- Extra env: PUBLIC_BASE, JWT_SECRET, SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, SUPABASE_SECRET_KEY. Local: \`node dev-server.mjs\`.
