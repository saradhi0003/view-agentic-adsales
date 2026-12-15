# Brief: bring all view-rc CRM data into Data 360 and the semantic model

Owner OK: Raghu, Dec 14 2026 (t361u). Run AFTER the build/semantic-model PR is open. Start a new branch `build/crm-streams-impl` from `build/semantic-model` (so you build on the fixed model). Open ONE PR to main that says it depends on the semantic-model PR. Do NOT merge. Do NOT delete records. Never print secrets, tokens or passwords.

## Architecture rules (do not break)
- view-rc (Revenue Cloud) is the system of record. view-af holds Data 360 and is the only place data is unified. Do NOT copy records into any org or table; use Data 360 data streams only.
- The CPQ org is frozen: do not connect or stream it.
- Claude reaches data only through the existing View connector (`ask_view_metrics`). Do NOT add Salesforce Hosted MCP or any per-org MCP.
- Do not touch get_rate_card, price_lines, ViewBuyerQuote or any pricing/money code.
- Buyers never see this data; persona rules in buyer-connector stay as they are, except sellers below.

## Goal
1. In view-af Data 360, check which Salesforce CRM connection to view-rc already exists (flights/orders arrive under the `devsaradhi` names) and list current data streams. Add data streams from view-rc for: Account, Contact, Opportunity, OpportunityLineItem, Quote, QuoteLineItem, Order, OrderItem, Contract, and the Revenue Cloud billing objects that exist in view-rc (e.g. Invoice, InvoiceLine, Payment — discover the real API names with `sf sobject list` against view-rc first). Only objects that have records.
2. ROW-COUNT STOP: before activating any stream, count records per object in view-rc. If any single object is over 2,000 rows, do not activate it; list the counts in the PR and continue with the rest.
3. Map them to standard DMOs (Account, Individual/Contact Point, Sales Order, etc.) and set up identity so the flights/orders' account id resolves to the view-rc Account (this fixes "0 of 27 flights match Account_ViewRC"). Use View_Key__c if present; if the join key is missing, report exactly which field is needed and on which object.
4. Add the new objects and relationships to `View_Ad_Sales_Semantic` (the model fixed in build/semantic-model) and add metrics: pipeline (open opportunity amount by stage), win_rate, quote_to_order_conversion, contract_value, billed_vs_booked.
5. Extend `ask_view_metrics` with those metrics (semantic path first, SQL fallback, bind parameters), and turn on seller scope: a seller sees only accounts where they are the view-rc Account owner (match by sign-in email to User.Email). sales_manager/ops scope: leave as-is unless Confluence "Buyer Verification and Data Access" (753665) or "Metric Definitions" (720897) define it — read them at https://saradhiramaraju.atlassian.net/wiki/spaces/MFS/pages/491521/View+Company+Knowledge (updated today).

## How to change Data 360 / semantic model
- Supported, documented ways only: metadata via `sf project retrieve/deploy` (retrieve existing streams/model first to see the real shape — never hand-invent XML; use `sf org list metadata-types`), or the documented Data 360 Connect API. If a step can only be done in Data Cloud Setup UI, STOP that step and list exact UI clicks in the PR.
- `--dry-run` must pass before every real deploy. API version v64.0.

## Validate before committing
- Record counts per streamed object in Data 360 match view-rc counts.
- Flight→Account match rate before/after (target: all 27).
- Seller test: ramaraju.saradhi@gmail.com (seller) gets only their accounts; saradhi.0003@gmail.com (executive) sees all; a buyer/shared key still can't call the tool.
- `cd buyer-connector && npm test`, `make test`, `make validate` pass; add tests for new metrics and seller scope.

## PR body
Streams added (with counts), any objects skipped (and why), join-key result, new metrics with sample values, test counts, remaining gaps, manual UI steps, env var NAMES only. Commit as saradhi0003 <saradhi0003@users.noreply.github.com>.
