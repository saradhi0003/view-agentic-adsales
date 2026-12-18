# View Agentforce Showcase

Demo-ready, two-sided live desk for **Buyer → Seller → Ops → RevOps** in one Salesforce split-screen UI.

All numbers are fictional example data. UI copy says **Data 360** (never Data Cloud) and never mentions Claude or MCP.

## What this adds

| Gap | Fix |
|---|---|
| Buyer handoff had no visible reference ID | `hand_to_seller` / `ViewBuyerEscalation` buyerMessage includes `Handoff Reference ID: ESC-…` |
| Seller could not list open handoffs without product/line keys | `list_open_handoffs` (`ViewListOpenHandoffs`) |
| Seller could not approve so Buyer `check_seller_reply` stayed waiting | `reply_to_handoff` (`ViewReplyToHandoff`) → status `Seller Approved` |
| Ops required a line key first | `ViewOpsPacing` defaults to active CTV & Display scope |
| RevOps required a rep key first | `ViewOpsForecast` defaults to team / `2026-Q2` scope |
| No native split-screen desk | Lightning app + LWC `viewAgentforceShowcase` |

## Open the UI

After deploy, in the `view-af` org:

1. App Launcher → **View Agentforce Showcase**
2. Or open the **View Agentforce Showcase** tab

### Persona smoke path (left chat)

1. **Buyer:** `Can I get CTV at $20 CPM for a custom package?` → handoff with Reference ID
2. **Seller:** `List open buyer handoffs` → then `Approve handoff ESC-…`
3. **Buyer:** `What is the handoff status?` → seller reply via `check_seller_reply`
4. **Ad Ops:** `Summarize current CTV and Display flight inventory and pacing`
5. **RevOps:** `What is the Q2 revenue forecast, pipeline summary, and CPM/margin outlook?`

Right panel auto-refreshes handoffs, pacing, and forecast without a page reload.

## Seed demo data

```bash
python3 scripts/demo/seed_showcase.py --print-sf-commands
# optional live push into Supabase view_engine:
python3 scripts/demo/seed_showcase.py --push-supabase
```

Then refresh Data 360 streams `view_delivery_log`, `view_forecast_snapshot`, and `quota` (see printed commands). Showcase CTV/Display keys: `FL_ACURA_CTV`, `FL_ACURA_DISP`. Demo account label: **Holding Company Acura**.

## Deploy

```bash
sf project deploy start --dry-run -o view-af -x manifest/showcase.xml
sf project deploy start -o view-af -x manifest/showcase.xml \
  --test-level RunSpecifiedTests \
  -t ViewBuyerEscalationTest -t ViewSellerHandoffsTest -t ViewOpsSpecialistsTest \
  -t ViewOpsRevenueTest -t ViewOrchestratorTest -t ViewShowcaseControllerTest \
  -t ViewEscalationReplyTest -t ViewEngineDataTest

sf agent validate authoring-bundle --api-name View_Sales_Assistant -o view-af
sf agent publish authoring-bundle --api-name View_Sales_Assistant -o view-af
sf agent activate --api-name View_Sales_Assistant -o view-af

sf agent validate authoring-bundle --api-name View_Buyer_Desk -o view-af
sf agent publish authoring-bundle --api-name View_Buyer_Desk -o view-af
sf agent activate --api-name View_Buyer_Desk -o view-af

# Optional Team Desk mirror
sf agent validate authoring-bundle --api-name View_Team_Desk -o view-af
sf agent publish authoring-bundle --api-name View_Team_Desk -o view-af
sf agent activate --api-name View_Team_Desk -o view-af
```

## Embedded Messaging (org Setup, then retrieve)

Buyer chat already documents `View_Buyer_Chat` in `docs/EXPERIENCE-CLOUD-BUYER-SETUP.md`.

For the internal Seller / Ops / RevOps pane next to this LWC:

1. Setup → Messaging Settings → Enhanced Chat channel `View_Team_Chat`
2. Omni-Channel routing flow → agent `View_Sales_Assistant` or `View_Team_Desk`
3. Embedded Service Deployment `View_Team_Chat` (Experience Cloud or Lightning)
4. Retrieve `MessagingChannel:View_Team_Chat` and `EmbeddedServiceConfig:View_Team_Chat` into the repo

The Showcase LWC works without those click-path artifacts because it calls the same Apex actions the agents use. Wire Embedded Messaging when you want full Agentforce chat chrome beside the state panel.

## Permission sets

Assign **View Agent Orchestrator** (includes Showcase controller) to demo users. Seller reply actions also need write on `View_Escalation__c` (already on the orchestrator / escalation desk sets).
