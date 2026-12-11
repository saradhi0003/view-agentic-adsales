# Seller Playbook and learning loop

## Architecture

- **Revenue Cloud (view-rc), system of record:** `Seller_Playbook__c` holds each seller's or CSM's playbook: style (Closer, Consultative or Relationship), opening discount, max concession per round, max discount, walk-away CPM, tone, preferred bundles and an Active flag. A before-save flow keeps one playbook per user and role (`Unique_Key__c`). Validation rules block a walk-away CPM below the rate-card floor (CTV 33.60) and a max discount over 15% unless it is ticked as approved. `Account.CSM__c` names the CSM, because account teams are not enabled in this org. The seller is the Account Owner.
- **Data 360 (view-af):** stream `Seller_Playbook_c_ViewRC` (REDACTED_EMPLOYER CRM connection, batch refresh) brings playbooks in. `Account_ViewRC` and `User_ViewRC` already bring owners and users. Nothing is copied into the org as records.
- **Agent (View Sales Assistant v5):** Apex `ViewSellerContext` reads the account, owner, CSM and the owner's active playbook from the Data 360 data lake objects, plus the last negotiation rounds from `Agent_Run_Log__c`. Negotiation and CSM_Pacing call it. `ViewPricingService` takes `walkAwayCpm`, which can only raise the floor (effective floor = max(rate-card floor, walk-away)). The 15% Sales Director rule is unchanged. Prompt template `View_Seller_Counter_Note` drafts the buyer message in the seller's style. `ViewSellerRoundNotice` leaves the seller a Task after each round (Slack posting from a flow is not set up).
- **Apex used** (Raghu allowed Apex where it is faster): ViewSellerContext, ViewSellerRoundNotice, ViewWeeklyLearning, plus the walk-away input on ViewPricingService.

## How a seller sets their playbook

In the View Ad Sales app, open **My Selling Playbook** in the utility bar. Pick Seller or CSM and a style. The form is filled in from your current playbook, or from the style template if you don't have one yet. Change anything and save. Company rules still apply: a playbook can only make you stricter.

## Replay and learn

1. Every negotiation round is logged in `Agent_Run_Log__c` (flow `View_Record_Agent_Run`), and the seller gets a Task.
2. Weekly job `ViewWeeklyLearning` (scheduled Mondays at 06:00) creates a "Playbook suggestion" Task with a concrete change, plus an "Agent knowledge gaps" Task listing escalated or unanswered questions for the admin.
3. Replay: the Testing Center suite `View_Sales_Assistant_Replay` (`specs/View_Sales_Assistant-testSpec.yaml`) replays real Slack questions and the 2M CTV buyer rounds at $20.00, $33.60 and $36.12. Rerun it after every change:
   `sf agent test run --api-name View_Sales_Assistant_Replay -o view-af --wait 12`
   Add new real questions to the spec, then run `sf agent test create --spec specs/View_Sales_Assistant-testSpec.yaml --api-name View_Sales_Assistant_Replay -o view-af --force-overwrite`.

**Honest note:** the LLM is not fine-tuned or retrained. "Learning" means data-driven updates to playbooks, knowledge articles and prompts, checked by regression replay.

## Not done yet (clicks)

- Map `Seller_Playbook_c_ViewRC`, `Agent_Run_Log` (Home connection) and `Account_ViewRC`/`User_ViewRC` to data model objects, then create the weekly calculated insights `View_Playbook_Performance` and `View_Agent_Gaps`. The Connect API calls for creating mappings were rejected, so these are Data 360 UI steps.
- Add `CSM__c` to the `Account_ViewRC` stream fields.
- Turn on Agentforce Session Tracing (Setup > Einstein Audit, Analytics, and Monitoring).
