# P3 Cash and grow: Billing & Reconciliation + Account Growth

**Agents:** `View_Ops_Agent` (Billing & Reconciliation), `View_Sales_Assistant` (Account Growth). **Effort:** about 6 working days (rough).

## Metadata
- Reconciliation: calculated insight `View_Discrepancy` (first-party vs third-party, billable basis and contract tolerance). Deterministic, no LLM.
- Aging and DSO: calculated insight `View_AR_Aging`; scheduled flow for dunning drafts as Tasks.
- Credit check on new orders: flow sets a credit-hold flag when exposure exceeds the limit.
- **Invoice, credit memo and agency commission math: `ViewBillingCommission`, pending Raghu OK.** Until approved, draft invoices only from existing `Invoice__c` data and state no new computed amounts.
- Account Growth: calculated insight `View_Account_Health` (expansion, contraction, churn risk); flow creates renewal Opportunity 90 days before end; QBR uses existing `View_QBR_Summary`.
- Renewal or upsell prices only through `price_lines` / `ViewBuyerQuote`.

## Acceptance tests (once at end)
- 12% gap with 10% tolerance is flagged and routed to the billable basis in the contract.
- Overdue invoice produces a dunning Task draft; nothing is sent automatically.
- Account with renewal in 90 days gets a renewal Opportunity.
- Replay suites pass.
