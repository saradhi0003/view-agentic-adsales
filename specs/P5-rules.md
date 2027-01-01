# P5 Rules: Audience & Privacy + Political & Compliance

**Agent:** `View_Ops_Agent`, topics Audience & Privacy and Political & Compliance. **Effort:** about 6 working days (rough). Needs counsel review before real use.

## Metadata
- Audience: Data 360 segments from the segment definitions; calculated insight for segment size; prompt maps plain language to a segment; consent check against the consent policy rules (CCPA opt-out, COPPA, sensitive categories). Targeting premium only from the rate card via `price_lines`.
- Political: `View_PoliticalRecord__c`; flow classifies sponsor type with Prompt Builder; disclosure check; **rate compared with the lowest-unit-charge rate using `price_lines` output, hold if higher**; public-file-style record; Case for legal on unclear cases.
- Language targeting policy (app language vs inferred ethnicity) is Raghu's decision with counsel.

## Acceptance tests (once at end)
- Sensitive-category request is blocked with the rule named.
- Political order missing disclosure is held; order priced above the lowest-unit rate is held.
- Cleared political order releases to Ad Ops.
- Replay suites pass.
