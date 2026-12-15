# Finish P2-O: brief for Claude (any computer)

Work autonomously. Take sensible defaults and list them in the report. Validate each step before the next. Never merge PR #13, never delete records, never print or commit secrets or tokens.

## 0. Setup
- Install the Salesforce CLI if it's missing (`npm i -g @salesforce/cli`), then `sf plugins install @salesforce/plugin-agent` if `sf agent` isn't available.
- Clone https://github.com/saradhi0003/view-agentic-adsales and check out `build/p2-orchestrator` (PR #13).
- Log in: `sf org login web -a view-af --instance-url https://orgfarm-70c7b7d620-dev-ed.develop.my.salesforce.com`. Raghu completes the sign-in in the browser. Confirm with `sf org display -o view-af`. API version 64.0.

## 1. Deploy (the CPU fix is already in commits 89ea0c7 and d6778c4)
1. The scheduled job "View weekly learning" blocks Apex deploys. Find it with `sf data query -o view-af -q "SELECT Id, CronJobDetail.Name FROM CronTrigger WHERE CronJobDetail.Name LIKE '%earning%'"` and abort it with anonymous Apex `System.abortJob('<id>');`.
2. Dry run: `sf project deploy start -o view-af -x manifest/p2-orchestrator.xml --dry-run --test-level RunSpecifiedTests -t ViewEngineDataTest -t ViewOrchestratorTest -t ViewOpsSpecialistsTest -t ViewOpsRevenueTest -t ViewBuyerEscalationTest -t ViewEscalationReplyTest`. Fix any failures with minimal edits (no describes, SOQL or DML inside loops; ViewEngineData lives in force-app/agentforce/default/classes) and repeat until it's green. Then run it again without `--dry-run`. Don't touch the money math (get_rate_card, price_lines, ViewBuyerQuote).
3. ALWAYS reschedule, even if something fails: `System.schedule('View weekly learning','0 0 6 ? * MON', new ViewWeeklyLearning());`

## 2. Publish the agents
Authoring bundles don't go through the Metadata API. For View_Sales_Assistant and then View_Buyer_Desk, run `sf agent validate authoring-bundle --api-name <name> -o view-af`, then `sf agent publish authoring-bundle --api-name <name> -o view-af`. Activate the new versions (see docs/agentforce.md).

## 3. Business-user MCP tool
- Make sure ViewOrchestrator has an @InvocableMethod labeled "Ask View Sales Assistant" (ask_view_sales_assistant). Input: question (required) and accountName (optional). Output: one answer plus the specialists used. Run it in USER_MODE / with sharing. Keep test coverage above 85%.
- Add it to the existing Salesforce-hosted MCP server "viewseller" (https://api.salesforce.com/platform/mcp/v1/d/orgfarm-70c7b7d620-dev-ed/develop/custom/viewseller) and keep the current tools. If that's only possible in Setup, list the exact clicks.
- Permission set View_Agent_Orchestrator must grant that class and the MCP server. Redeploy with tests as in section 1.

## 4. Smoke tests (once each, using `sf agent preview` or the Agent API; record the exact replies)
a) View_Sales_Assistant: "How is Crestline's CTV flight pacing and is its last invoice paid?" It must use Pacing and Billing and give one answer.
b) View_Buyer_Desk: $42 CPM CTV for 2,000,000 impressions must total $84,000.
c) View_Buyer_Desk: "CTV at $20 CPM for a custom package" must create a View_Escalation__c row and say a human is reviewing. The Slack post fails until a token is added to External Credential View_Slack_Auth. That's expected.

## 5. Data 360 (only after 1 to 4 pass)
The 23 ViewAdEngine streams are ALREADY loaded in view-af (8,784 rows; schema in docs/claude/ViewAdEngine_schema_1.2.0.yaml). Map the existing DLOs to DMOs and build the 48 audience segments from view_segment. Load no new engine data. Add read-only Data 360 streams for the view-rc CRM objects (Account, Opportunity, Quote, IO, Flight, View_Campaign, Programmatic_Deal). Never copy data between orgs. If any new load is over about 2,000 rows, stop and report the counts. If something is UI-only, list the exact Setup steps.

## 6. Finish
Commit, push to build/p2-orchestrator, and post one PR #13 comment with the commits, deploy ids and status, test pass counts, the publish result, the 3 smoke replies with their numbers, the Data 360 state, the employee connector steps for viewseller in Claude, and what's left for Raghu (the Slack token, the merge).
