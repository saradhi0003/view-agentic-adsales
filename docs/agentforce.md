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

The same capabilities are also deployed as classic GenAiPlugins/GenAiFunctions (`View_Proposal`, `View_Negotiation`, `View_CSM_Pacing`, `View_Knowledge`) in `force-app/agentforce`.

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

- Pacing: `View_Get_Pacing` still uses Apex `ViewPacingService`. Once the Calculated Insight **View Flight Pacing** exists, swap the action to a flow that queries it.
- Prompt templates ground on Quote/Account fields and lookups only. Add related lists (quote line items, account opportunities) in Prompt Builder.
- Rate-card flow returns found=false until rate-card data is available through Data 360 (the pricebook was removed from this org).
- Coworker enablement and CRM / Data Cloud sources are enabled by clicks in the org.
