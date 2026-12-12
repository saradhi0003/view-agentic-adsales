# View_Sales_Assistant (existing, employee agent in Slack)

Extend, do not rebuild. Keep the existing FSD roles and shared actions (`ViewDataAnswer`, `ViewPredictService`, `ViewPlanService`, `ViewSellerContext`, `ViewAccessScope`).

| Topic (plan agent) | Philosophy | Users | Key actions | Reads (Data 360) | Writes (RC) | Phase |
|---|---|---|---|---|---|---|
| Deal Desk / Proposal (A1) | Every price comes from a locked action; find the deal both sides sign. | Sellers, sales ops | RFP extract (Prompt Builder); avails check; **get_rate_card, price_lines (money)**; counter inside guardrails; proposal summary | Account, Opportunity, RateCard, AvailForecast, DealHistory | Opportunity, Quote, Task | P1 |
| Yield & Inventory (A2) | Sell each impression once, at the best price the market bears, never promise what we cannot deliver. | BizOps, yield, sellers | Explain avails and sell-through; soft hold; allocation across upfront, scatter, PG, PMP; **rate card change as draft only, human publishes (money)** | Placement, AvailForecast, DeliveryDaily, RateCard, EventCalendar | `View_AvailHold__c`, draft PricebookEntry | P1 |
| Account Growth (A5) | Grow accounts by solving their next goal, not pushing the next SKU. | Sellers, CSMs | Explain expansion, contraction and churn scores; upsell, cross-sell, down-sell suggestions; QBR draft; **renewal or upsell price via price_lines (money)** | AccountHealth, DeliveryDaily, ConversionDaily, Invoice aging | Opportunity (renewal), Task | P3 |

Deterministic parts: avail and sell-through calculated insights, account health score, renewal-due Flow. The agent explains and drafts.

Handoffs: to `View_Ops_Agent` topics for political flags, targeting checks, pacing and billing; buyer offers arrive through `View_Buyer_Desk`.

Acceptance: existing replay suite still passes; new topic cases added to the same suite.
