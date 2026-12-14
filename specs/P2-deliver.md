# P2 Deliver: Delivery & Pacing + Ad Ops

**Agent:** new `View_Ops_Agent` (employee agent), topics Delivery & Pacing and Ad Ops. **Effort:** about 6 working days (rough).

## Metadata
- Agent bundle `force-app/agentforce/default/aiAuthoringBundles/View_Ops_Agent/`; lowest-cost model; employee access only.
- Pacing: calculated insight `View_Pacing_Daily` (delivered / expected to date, projected end-of-flight). Reuse `ViewPacingService` and flow `View_Flight_Pacing_Alert` if they fit.
- Scheduled flow `View_Pacing_Sweep` (daily) flags lines outside band and writes decision-log rows.
- Makegood proposal: in-kind first. **Value math belongs to `ViewMakegoodCredit`, pending Raghu OK.** Until approved, propose remedy and quantity only; no credit amount.
- Ad Ops: flow `View_Creative_QA` checks spec (length, size, VAST tag, language) and brand-safety rules; Case/Task for missing assets; trafficking sheet as a report or Flow output.
- Object `View_Makegood__c`, `View_Creative__c` from P0.
- Replay: `specs/View_Ops_Agent-testSpec.yaml` and suite `View_Ops_Agent_Replay`.

## Acceptance tests (once at end)
- A line at 59.9% pacing is flagged with a cause and a proposed fix.
- Makegood proposal prefers in-kind; no credit amount is stated while the action is pending.
- Telugu creative without VAST tag is returned to the buyer.
- Ops replay suite passes; seller replay still passes.
