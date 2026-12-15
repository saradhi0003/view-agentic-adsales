# P6 Partners: Partner Revenue & Inventory Share

**Agent:** `View_Ops_Agent`, topic Partner Revenue. **Effort:** about 3 working days (rough).

## Metadata
- Calculated insight `View_Partner_Revenue` attributing delivered revenue to partner inventory; shared-inventory oversell check.
- Month-end flow creates `View_RevShareSettlement__c` drafts and a Task for approval.
- **Rev-share payable math: `ViewRevShare`, pending Raghu OK.** Until approved, build attribution and reconciliation only; no payable computed.
- Partners get statements; they never get a Salesforce login.

## Acceptance tests (once at end)
- Partner with disputed settlement appears in the dispute queue.
- Shared inventory sold by both sides is flagged.
- No settlement is released without human approval.
- Replay suites pass.
