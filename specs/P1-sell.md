# P1 Sell: Deal Desk/Proposal + Yield & Inventory

**Agent:** `View_Sales_Assistant`. **Effort:** about 5 working days (rough).
**Why first:** highest revenue impact; reuses the live seller agent and the three money actions.

## Metadata
- Topic **Deal Desk / Proposal**: add RFP intake. Prompt template `View_RFP_Extract` (extends the shared template) pulls flights, budget, KPIs, targeting, language. Flow creates or updates the Opportunity.
- Topic **Yield & Inventory**: Data 360 calculated insights `View_Avails_SellThrough` and `View_eCPM_By_Format`; action to read avails and place a soft hold (`View_AvailHold__c`); draft-only rate card change written for human publish.
- Money: only `get_rate_card`, `price_lines`, `ViewBuyerQuote`. No new money math.
- Shared prompt template used by both topics.

## Acceptance tests (once at end)
- RFP text to Opportunity with extracted fields; first quote uses `get_rate_card` and `price_lines`.
- 2M CTV at $42.00 = $84,000 list; buyer offer $36.00 = $72,000; $20.00 rejected below $33.60 floor (existing replay cases).
- Avails question returns sell-through from the calculated insight, not from model math.
- Rate card change stays draft until a human publishes.
- Replay suite, extended with these cases, passes.
