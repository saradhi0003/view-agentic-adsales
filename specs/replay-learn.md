# Replay and learn (FSD loop)

FSD replays recorded drives in simulation before a release. View does the same with deals. No fine-tuning: learning means new playbook versions, checked by replay.

## Already built (reuse)
- Log: `Agent_Run_Log__c` written by flow `View_Record_Agent_Run` (`View_Record_Agent_Run` action).
- Weekly learning: `ViewWeeklyLearning` (Mondays 06:00) creates "Playbook suggestion" and "Agent knowledge gaps" Tasks.
- Prediction and planning: `ViewPredictService`, `ViewPlanService`.
- Playbooks: `Seller_Playbook__c` in view-rc with stricter-only validation (`Walk_Away_Not_Below_Floor`, `Max_Discount_Needs_Approval`), streamed to Data 360 as `Seller_Playbook_c_ViewRC`.
- Replay suite: `View_Sales_Assistant_Replay` from `specs/View_Sales_Assistant-testSpec.yaml`.

## 1. Perceive
- Add fields to `Agent_Run_Log__c` only if missing: `Playbook_Version__c`, `Decision_Type__c`, `Outcome_Value__c`, `Shadow__c`.
- Event types: quote, counter, outcome (won/lost/accepted), pacing, makegood, invoice/dispute. Deterministic jobs (pacing, billing) write their own rows with `Backend__c = flow`, so no LLM is called to log.
- Stream to Data 360. Pending UI step from SM-15: map `Agent_Run_Log` and `Seller_Playbook_c_ViewRC` to DMOs.

## 2. Replay (nightly, shadow)
- Scheduled Flow `View_Nightly_Replay` calls Apex `ViewReplayService` (new, deterministic, no LLM): takes the last N logged situations, applies the current playbook rules, and scores the decision against the real outcome.
- Scoring examples: counter accepted or not; discount given vs discount that won; pacing alert raised before the shortfall vs after; makegood in-kind vs credit.
- LLM replay only for the golden set (step 4), never nightly.
- Results go to `Agent_Run_Log__c` with `Shadow__c = true`.

## 3. Learn (propose, approve)
- Weekly, extend `ViewWeeklyLearning`: if shadow replay beats the active version on the same situations, write a candidate playbook version to the repo as `playbooks/<agent>/<topic>/vN.yaml` on a branch and open a PR.
- Version file fields: `version`, `agent`, `topic`, `rules` (thresholds, counter bands, pacing bands), `evidence` (replay score before/after, sample count), `status` (proposed, approved, rejected).
- Approval: Raghu's own-words OK on the PR. A relayed OK does not count.
- Guardrail check in CI: a candidate must be equal or stricter than company guardrails (e.g. walk-away CPM at or above floor, max discount at or below company max). Fail the PR otherwise.
- After merge, load the approved version into `Seller_Playbook__c` (or a new `View_Ops_Playbook__c` for ops topics) as a data update.

## 4. Gate
- Golden set: `specs/View_Sales_Assistant-testSpec.yaml` plus ops cases in `specs/View_Ops_Agent-testSpec.yaml` (P2 onward). Real past questions get added over time.
- Before any deploy: `sf agent test run --api-name View_Sales_Assistant_Replay -o view-af --wait 12` (and the ops suite once it exists). All money cases must pass, including required money actions.
- Run once per phase, at the end.

## Acceptance
- Nightly job runs without LLM calls and writes shadow rows.
- A proposed version that loosens a guardrail is rejected by CI.
- Golden set passes on the lowest-cost model.
