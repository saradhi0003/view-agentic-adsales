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
