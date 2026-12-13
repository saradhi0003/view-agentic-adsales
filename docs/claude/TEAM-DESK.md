# Brief: View_Team_Desk (service-agent copy of View_Sales_Assistant)

## Why
The Vercel connector (buyer-connector/) calls the Agent API with the client-credentials External Client App
"View Buyer Gateway" (run-as user "View Buyer Gateway"). View_Buyer_Desk (service agent, Einstein Agent User) works.
View_Sales_Assistant (0Xxg5000001u9fxCAA, v15) returns `412 PRECONDITION_FAILED "No access to Einstein Copilot."`
even after assigning "Agentforce Agent View_Sales_Assistant Permissions" to the run-as user. The cause is most likely
that it is an employee agent (AgentforceEmployeeAgent), which the client-credentials Agent API can't run.

## Goal
Create **View_Team_Desk**, an **AgentforceServiceAgent** in org view-af (00Dg50000049gqXEAQ) that behaves like
View_Sales_Assistant for internal personas, so the connector's `ask_view_sales_assistant` can call it.

## Rules
- First, confirm the cause: retrieve both agents' metadata (Bot / BotVersion / GenAiPlannerBundle or the Agent Script
  bundle, whichever this org uses) and compare `type`/agentType. If View_Sales_Assistant is NOT an employee agent,
  STOP and write findings in the PR comment instead of building.
- Use the API version in sfdx-project.json (sourceApiVersion). Same metadata shapes as View_Buyer_Desk (copy its
  structure, e.g. its Bot type, default agent user, and planner config), with View_Sales_Assistant's topics,
  instructions and actions (copy them; reference the SAME existing Apex actions/classes).
- Do NOT modify View_Sales_Assistant, View_Buyer_Desk, or the money actions get_rate_card, price_lines,
  ViewBuyerQuote (reference only). No new money math.
- Default agent user: reuse the same Einstein Agent User that View_Buyer_Desk runs as. Give it whatever permission
  set the Sales Assistant actions need (mirror the existing agent permission set; create
  "Agentforce Agent View_Team_Desk Permissions" if the platform generates one).
- Persona: messages arrive with a first line `[View user: <name> <email> | persona: <p> | unit: <u>]`. Add one
  instruction: treat that line as the user's identity and persona; tailor answers to the persona; never reveal other
  buyers' data beyond what the actions return. No context variables.
- No record deletes. No data loads.

## Steps
1. Retrieve and compare (above). 
2. Build metadata under force-app/. Validate first: `sf project deploy validate` (or `deploy start --dry-run`)
   against view-af. Fix until clean.
3. Deploy, then activate View_Team_Desk. Record its Bot id (0Xx...).
4. Test: `sf agent preview` (or the Agent API) with
   "[View user: Raghu (Executive test) saradhi.0003@gmail.com | persona: executive | unit: Leadership] Which accounts have overdue invoices over $50k?"
   Expected: A016 at $70,001.24 is the only one over $50k (11 overdue, $276,016.90 total).
   Also test as seller: "Quote 2M CTV impressions for Bluepeak Media at list" -> $42 CPM, $84,000.
5. Commit on branch build/team-personas, push, and comment on PR #14 with: the agent id, the test outputs (short),
   and "Set SF_SALES_AGENT_ID=<id> on Vercel and redeploy". Do NOT change Vercel, do NOT merge.

Never print secrets.
