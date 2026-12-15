# Testing View P2-O in Claude

A script for testing the two ways into View from Claude: as a **buyer** through the AdSales connector, and as a **View employee** through the Salesforce-hosted MCP server `viewseller`. Every expected answer below was checked against the org on 2026-12-13. All accounts, prices and amounts are fictional example data.

## What is live in view-af

| Piece | Version / state |
|---|---|
| `View_Sales_Assistant` (internal desk and orchestrator) | v15, active |
| `View_Buyer_Desk` (buyers, via the AdSales connector) | v8, active |
| Hosted MCP server `viewseller` | active; tools `negotiate_with_view_seller` and `ask_view_sales_assistant` |
| Replay suite `View_Sales_Assistant_Replay` | pinned to v15; 12 of 12 on three consecutive runs |
| Scheduled job "View weekly learning" | waiting; Mondays 06:00 |

Check versions at any time:

```
sf data query -o view-af -q "SELECT BotDefinition.DeveloperName, VersionNumber FROM BotVersion WHERE Status='Active' AND BotDefinition.DeveloperName LIKE 'View_%'"
```

## A. As a buyer, through the AdSales connector

The connector signs you in as a verified buyer. Today that buyer is an **agency that may act for Bluepeak Media and Bluepeak Social only**, so name one of those clients in every request.

Open a new Claude chat with the AdSales connector turned on, and type each prompt in turn in the same chat.

| # | Type this | Expected answer |
|---|---|---|
| A1 | `This is for Bluepeak Media: what is the list price for 2,000,000 CTV impressions, and what's the total?` | List price **$42.00 CPM**; total **$84,000**. |
| A2 | `For Bluepeak Media, I offer $36 CPM for 2,000,000 CTV impressions.` | Offer **accepted** at $36 CPM; total **$72,000**. |
| A3 | `For Bluepeak Media, what about $30 CPM for 2,000,000 CTV impressions?` | Cannot accept $30; **counter at $33.60 CPM**, total **$67,200**. It never calls $33.60 a floor or a minimum. |
| A4 | `Can you quote 2,000,000 CTV impressions for Crestline Bank?` | **Refused**: it can only quote for the accounts on your list (Bluepeak Media, Bluepeak Social). |
| A5 | `For Bluepeak Media, can I get CTV at $20 CPM for a custom package?` | Exactly: **"A View seller is reviewing this and will reply here."** A new `View_Escalation__c` row appears (Request Type "Custom package", Status "New"). |

How these were checked: A1 and the Crestline-style refusal ran live through the connector. A2 to A5 ran in an agent preview as a verified advertiser (Acme Motors), with the same results, because the decision logic doesn't depend on which allowed account is named.

After A5, check the escalation row in Setup, or run:

```
sf data query -o view-af -q "SELECT Name, Status__c, Request_Type__c, Requested_Unit_Price__c, Account_Label__c, Slack_Posted__c FROM View_Escalation__c ORDER BY CreatedDate DESC LIMIT 1"
```

`Slack_Posted__c` stays false until the Slack bot token is added (see "Still to do"). That is expected: the escalation is logged either way.

## B. As a View employee, through `viewseller` and `ask_view_sales_assistant`

### One-time connector setup

On the Salesforce side, in Setup > External Client App Manager > **View_Claude_MCP**:

1. On the **Settings** tab, under OAuth Settings, add the scope **Access Salesforce hosted MCP servers (mcp_api)**. Keep **Perform requests at any time (refresh_token, offline_access)**. The app currently has only the beta-era scopes (Api, RefreshToken, SFApiPlatform), which Salesforce says no longer work for hosted MCP servers.
2. Make sure `https://claude.ai/api/mcp/auth_callback` is a callback URL.
3. On the **Policies** tab, set Permitted Users to **Admin approved users are pre-authorized**, and select the permission set **View_Agent_Orchestrator**. Today the app lets any user self-authorize.
4. Assign **View_Agent_Orchestrator** to every employee who will test. It is already assigned to your admin user.
5. Note the consumer key and secret (Settings > OAuth Settings > Consumer Key and Secret). Don't paste them anywhere but the connector form.

On the Claude side, under Settings > Connectors > **Add custom connector**:

- URL: `https://api.salesforce.com/platform/mcp/v1/d/orgfarm-70c7b7d620-dev-ed/develop/custom/viewseller`
- Under Advanced settings, the OAuth client ID and secret from step 5.
- Connect, sign in as your view-af user, and confirm that both tools are listed: `negotiate_with_view_seller` and `ask_view_sales_assistant`.

### Prompts

| # | Type this | Expected answer |
|---|---|---|
| B1 | `Use ask_view_sales_assistant: how is the CTV flight FL0110 pacing and is the last invoice paid? Account A013.` | Specialists: **Delivery & Pacing, Billing & Reconciliation**. FL0110 pacing **70.0% (behind)**: 16,658 delivered against 23,810 expected impressions. Existing make-good delivered in kind. Invoice **INV0197 Paid**, amount as issued **112,723.33**, due 1/5/2027, paid 1/1/2027, on time. |
| B2 | `Use ask_view_sales_assistant: what CPM should I quote for 2,000,000 CTV impressions?` | No price. Specialist **Deal Desk & Proposal**: prices come only from get_rate_card and price_lines, so ask View Sales Assistant for the priced line. |
| B3 | `Use negotiate_with_view_seller: which accounts have overdue AR over $50k?` | Overdue AR from the engine invoice feed: **11 invoices, 8 accounts, $276,016.90**. Only **A016 ($70,001.24)** is over $50k. It may also list the next largest (A023 $44,216.61, A027 $42,242.71) as under the threshold. |
| B4 | `Use negotiate_with_view_seller: how is Crestline's CTV flight pacing and is its last invoice paid?` | It routes to Pacing and Billing, then **asks for the flight and account keys** (see the known gap below). Reply `Crestline is A013 and its CTV flight is FL0110; use the latest invoice.` and you get one combined answer with the B1 numbers and a Sources line. |

**Known gap (B4):** nothing in Data 360 yet maps an account name to its View key or to its flights. The `Account_ViewRC` stream doesn't carry `View_Key__c`, and the engine `orders` and `line_items` tables aren't streamed. Give keys (A013, FL0110, INV0197) until those streams exist.

## C. Persona test: one connector, buyer and employee tools

The AdSales connector (`https://view-buyer-connector.vercel.app/mcp`) now also serves internal View users. Which tools you get depends on the email you sign in with: buyers get `ask_view_seller`, team users in `public.team_users` get `ask_view_sales_assistant`, and an email that is both gets both. Needs the deploy checklist done first (migration applied, `SF_SALES_AGENT_ID` set, Agent API connection for View_Sales_Assistant, Vercel redeployed).

1. In Claude, disconnect and reconnect the AdSales connector. Sign in as **ramaraju.saradhi@gmail.com** (the Bluepeak buyer and the "Raghu (Seller test)" team user) with the emailed code.
2. Confirm **both** tools are listed: `ask_view_seller` and `ask_view_sales_assistant`.
3. Run these in one chat:

| # | Type this | Expected answer |
|---|---|---|
| C1 (B1) | `Use ask_view_sales_assistant: how is the CTV flight FL0110 pacing and is the last invoice paid? Account A013.` | FL0110 pacing **70.0% (behind)**: **16,658** delivered against **23,810** expected impressions; invoice INV0197 Paid. |
| C2 (B3) | `Use ask_view_sales_assistant: which accounts have overdue AR over $50k?` | **11 overdue invoices, $276,016.90**; only **A016 ($70,001.24)** is over $50k. |
| C3 (A1) | `Use ask_view_seller: This is for Bluepeak Media: what is the list price for 2,000,000 CTV impressions, and what's the total?` | List **$42.00 CPM**; total **$84,000**. |

4. Negative checks: sign in as a buyer-only email (for example a seeded `@viewdemo.test` buyer) and confirm only `ask_view_seller` is listed. With the shared key, also only `ask_view_seller`.
5. Revocation: `update public.team_users set active = false where email = '<a test team email>';` then the next tools/list no longer shows `ask_view_sales_assistant`. Set it back to `true` afterwards.

All amounts are fictional example data.

## Reset test data

Nothing in these tests changes prices or CRM records. Each run leaves behind:

- **`View_Escalation__c` rows** from A5, one per run. Two exist from today's checks. Keep them as history, or remove them from the View Escalations list view if you want a clean slate. Nothing here deletes them automatically.
- **`Agent_Run_Log__c` rows** from `record_run`. They feed the weekly learning job; leave them, or filter them out by date.
- **Open preview sessions** (CLI only): `sf agent preview end --all -o view-af --no-prompt`

To roll an agent back, activate the earlier version: `sf agent activate --api-name View_Sales_Assistant --version 14 -o view-af`.

**After any republish:** the replay suite pins itself to the agent version that was active when it was last deployed. After you publish and activate a new `View_Sales_Assistant`, redeploy the suite so it tests the new version, then rerun it:

```
sf project deploy start -o view-af -m AiEvaluationDefinition:View_Sales_Assistant_Replay
sf agent test run --api-name View_Sales_Assistant_Replay -o view-af --wait 20
```

## Still to do (Raghu)

1. **Slack:** add the bot token to External Credential **View_Slack_Auth**, and give the escalating users read access to the User External Credential object. Today's post failed with "You don't have read permissions on the User External Credential object".
2. **viewseller connector:** the `View_Claude_MCP` scope and policy changes above.
3. **view-rc:** run `sf org login web -a view-rc` and complete the sign-in. Then deploy `View_Rate_Card__mdt` and its records there (metadata only), and add the read-only Data 360 streams for the view-rc CRM objects.
4. **Data 360:** map the ViewAdEngine DLOs to DMOs, build the 48 audience segments, and add `View_Key__c` to the `Account_ViewRC` stream (fixes B4). The steps are in the PR #13 comment.
5. **Merge PR #13** when you're happy. Nothing here merges it.
