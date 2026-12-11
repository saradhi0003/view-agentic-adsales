# Field notes

Lessons from building Phase 0 and Phase 1. View is fictional. These notes are about the mechanics, not about a live business.

## The floor has to live in code

A prompt that says "never go below the floor" is a wish. `view_mcp/guardrails.py` and `ViewPricingService` both round half-up to the cent, then reject a net unit price below the floor and refuse to mark it bookable. A discount at or above 15 percent of list escalates to a person even when the price is still above the floor. 20 percent off the CTV list price of 42.00 is exactly the floor (33.60), so that line escalates. 21 percent off is 33.18 and is rejected.

Python's built-in `round` is half-even. The dataset generator uses it for a few stored totals. New quotes use half-up, same as Apex. The two can differ on a trailing 5. The pricing service is the authority for a new quote.

## CPQ data and CPQ metadata are different packages

`SBQQ__` fields and lookups live in `force-app/cpq`. `force-app/main` has none. A Revenue Cloud org can take `main` and leave `cpq` undeployed. ProductCode on Product2 is not an external id, and the legacy org already has several `ADS_` products, so the loader finds those by ProductCode and stamps `View_Key__c` instead of inserting a second product.

MDQ month dimensions and Advanced Approvals need clicks. An approval process deploy also needs a real approver, so this repo stores the condition as data and documents the click path. Quote lines in the CSV are a target picture. CPQ should calculate them.

## Delivery does not belong in the CRM row count

2,133 daily rows and 1,500 bids are small for a demo and already too shaped like log data for core. The Agentforce org can hold a Delivery Daily mirror so the pacing action has something to query. The ingestion spec is the path that should carry the volume. Identity for this data is an account key, not a person.

## Hosted MCP and Agentforce metadata move

The custom MCP server in this repo runs on your machine, logs every call, and has a tested floor. What Salesforce hosts under the name MCP, which tools it exposes, and whether a floor can be enforced there outside a prompt are marked to-verify in `docs/mcp-vs-salesforce-hosted-mcp.md`. The GenAi plugin and function files are the deployable shape we know. A planner bundle was left out because a wrong bundle fails the whole agentforce package. `sf agent test` has not been run; the spec is in `evals/agentforce/`.

## Load mapping is where standard objects get opinionated

Default picklists do not contain the sample's stage names, lead statuses, or account types. The mapper writes the original value onto a `View_` field and sends a standard value the org is likely to accept. Closed Won opportunities often trip validation rules. `--open-stages-only` keeps the source stage and loads those rows as Negotiation/Review.

The price book name uses an en dash (`–`), not a hyphen. Copy it from the CSV if you create the price book by hand.

Personas in `users_personas.csv` are not loaded. A Developer Edition will not have a full Salesforce license for each of them.
