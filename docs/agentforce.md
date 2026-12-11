# View Sales Assistant (Agentforce org, alias view-af)

One **employee agent**, `View Sales Assistant`, written in Agent Script and published/activated (v1).
Source: `force-app/agentforce/default/aiAuthoringBundles/View_Sales_Assistant/`.

## Structure

Agent Script -> subagents -> flows / prompt templates (Apex only for pricing and pacing math) -> Data 360 grounding.

| Subagent | Actions | Rules |
|---|---|---|
| Proposal_Pricing | Flow `View_Get_Rate_Card`, Apex `ViewPricingService`, prompt template `View_Proposal_Summary`, flow `View_Record_Agent_Run` | Price only from the rate card |
| Negotiation | `ViewPricingService`, prompt template `View_Counter_Offer_Note`, run log | Discount >= 15% needs human approval; CTV net CPM floor 33.60, refuse below it |
| CSM_Pacing | Apex `ViewPacingService`, prompt template `View_QBR_Summary`, run log | Report the pace label as returned |
| Knowledge | Retriever `View_Seller_CSM_Knowledge_Retriever_1Cx_gqX9677e06c` (Data Library "View Seller and CSM Knowledge") | Answer only from retrieved passages |
| Off_Topic | none | Redirect |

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
