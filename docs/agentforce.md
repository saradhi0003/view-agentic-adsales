# View Sales Assistant (Agentforce org, alias view-af)

One **employee agent**, `View Sales Assistant`, written in Agent Script (v6 FSD). Source: `force-app/agentforce/default/aiAuthoringBundles/View_Sales_Assistant/`. Full architecture: [fsd-semantic-agent.md](fsd-semantic-agent.md).

## Structure

Agent Script -> thin roles -> shared FSD tools -> Data 360 / semantic layer.

| Role | Primary tools | Rules |
|---|---|---|
| Seller Assistant | `ViewDataAnswer`, `ViewPredictService`, `ViewPlanService`, `View_Get_Rate_Card`, `ViewPricingService`, prompts, run log | Money moves only via price_lines; floor 33.60; 15%+ escalates |
| CSM Assistant | `ViewDataAnswer`, `ViewPacingService`, `View_QBR_Summary` | Same scope enforcement (CSM accounts) |
| Buyer Assistant | `ViewDataAnswer` (buyer scope) | No floors, margins, or playbooks |
| Coach Assistant | `ViewCoachStart`, `ViewCoachScore`, `ViewPricingService` | Practice stored in `Practice_Session__c` |
| Off Topic | none | Redirect |

The agentforce org holds no seed data. Data 360 unifies CPQ and Revenue Cloud data; do not copy records into this org.

The four classic GenAiPlugin topics (`View_Proposal`, `View_Negotiation`, `View_CSM_Pacing`, `View_Knowledge`) were removed from the org and repo (destructive deploy 0Afg500000HiKm1CAF). The Agent Script agent keeps its own local topics and actions, so it does not depend on them. The GenAiFunctions, flows and prompt templates are kept.

## Deploy

```
sf project deploy start -d force-app/agentforce -o view-af
# publish needs the bundle under the default package dir (force-app/main):
cp -r force-app/agentforce/default/aiAuthoringBundles force-app/main/default/
sf agent publish authoring-bundle --api-name View_Sales_Assistant -o view-af
rm -rf force-app/main/default/aiAuthoringBundles force-app/main/main   # publish also retrieves a copy into force-app/main/main
sf agent activate --api-name View_Sales_Assistant -o view-af
```

## Unused Apex (left in place)

- `ViewRateCardLookup`: replaced by flow `View_Get_Rate_Card` (Get Records on Pricebook2 / PricebookEntry; Floor_Price__c).
- `ViewAgentRunLogger`: replaced by flow `View_Record_Agent_Run`.

## TODO

- Pacing: `View_Get_Pacing` still uses Apex `ViewPacingService`. The CI **View Flight Pacing** now exists (`View_Flight_Pacing__cio`: `flight_id__c`, `delivered_impressions__c`, `pacing_pct__c` = delivered / goal), but `__cio` objects do not support SOQL (`entity type View_Flight_Pacing__cio does not support query`), so a flow Get Records cannot read it. Options: keep Apex, or build a flow that computes pacing from the DMOs (`Flight_c_devsaradhi__dlm`, `Delivery_Daily_c_devsaradhi__dlm`, which are SOQL-queryable) instead of the CI.
- Prompt templates ground on Quote/Account fields and lookups only. Add related lists (quote line items, account opportunities) in Prompt Builder.
- Rate-card flow returns found=false until rate-card data is available through Data 360 (the pricebook was removed from this org).
- Coworker enablement and CRM / Data Cloud sources are enabled by clicks in the org.

## Pacing alert (Data 360-triggered flow)

`View_Flight_Pacing_Alert` (deployed active, 0Afg500000HiKm1CAF), source `force-app/agentforce/default/flows/`.
- Start: Data Cloud data change on `View_Flight_Pacing__cio`, created or updated, when `pacing_pct__c` < 0.9 (the CI stores a ratio, so 90% = 0.9).
- Creates a Case: Subject "Make-good: flight under-pacing", record type Make-Good Request, priority High, description with flight id, pacing % and delivered impressions.
- Creates a Task for the CSM, related to that Case.
- The task is owned by the default user (no CSM mapping yet). Assign the CSM in Flow Builder if needed.
- It only fires when a CI run produces a changed row. The CI is on manual runs; run it after Delivery Daily has data.

## Rate card (custom metadata, agent v3)

The agentforce org holds no Product2 or PricebookEntry rate card (only the demo GenWatt product), and no Data 360 stream brings Product2 or PricebookEntry in, so the rate-card flow found nothing. `View_Get_Rate_Card` now does a Get Records on custom metadata `View_Rate_Card__mdt` (config, 20 rows, deployed from `force-app/agentforce/default/customMetadata`): list and floor per product, with quantity tiers (Homepage Takeover 12,000 / 10,000 / 8,000 per day for 1-2 / 3-6 / 7+ days, floor 80% of list; CTV 42.00 list, 33.60 floor per 1,000 impressions). It takes `quantity` as input. Swap to a Data 360 Product/PriceBookEntry DMO later if a stream is added.
The agent also has the knowledge retriever in Proposal_Pricing, Negotiation and CSM_Pacing, and the Negotiation rule now says 15% or more needs Sales Director approval.

## View_Team_Desk (service-agent copy for the View connector)

`View_Team_Desk` (ExternalCopilot / EinsteinServiceAgent) is a copy of View_Sales_Assistant v15 for the
connector's `ask_view_sales_assistant` tool: the client-credentials Agent API can't run an employee agent (412 "No access to
Einstein Copilot"). Source: `force-app/agentforce/default/aiAuthoringBundles/View_Team_Desk/`. Same subagents, actions and Apex
classes; differences: runs as the View Buyer Desk Einstein Agent User, standard messaging-linked variables, no Slack
connection (service agents can't use it), `record_run` logs AgentName "View Team Desk", and system instructions add the
persona line rule and an explicit amount-threshold rule. When View_Sales_Assistant changes, re-copy and keep those differences.
Runtime access: permission set `View_Team_Desk_Access` on the agent user (the action classes, the run-log flow, Agent_Run_Log__c create).

Slack workspace id for buyer escalations is read from Custom Metadata `View_Slack_Config.Default` (`Workspace_Id__c`). The repo record uses the demo placeholder `T000VIEWDEMO`. A live org should set that field to its own workspace id after deploy.

```
sf project deploy start -o view-af -m PermissionSet:View_Team_Desk_Access
cp -r force-app/agentforce/default/aiAuthoringBundles force-app/main/default/
sf agent validate authoring-bundle --api-name View_Team_Desk -o view-af
sf agent publish authoring-bundle --api-name View_Team_Desk -o view-af
rm -rf force-app/main/default/aiAuthoringBundles force-app/main/main
sf agent activate --api-name View_Team_Desk --version <n> -o view-af   # pass --version: without it the CLI can wait on a prompt
```
