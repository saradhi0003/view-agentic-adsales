# FSD semantic agent architecture (View Sales Assistant v6)

View moves from static subagents and single-metric actions to a **full self-driving (FSD) loop** over a shared semantic layer. Hard guardrails apply only where money moves.

## FSD loop

| Phase | What happens | Implementation |
|---|---|---|
| **Perceive** | Current state from unified data | `ViewDataAnswer` (semantic metrics), `ViewSellerContext` (playbook + account), optional `ViewConversationIntel` |
| **Predict** | Playbacks from history | `ViewPredictService` (Agent_Run_Log__c + policy) |
| **Plan** | 2–3 strategies with evidence | `ViewPlanService` |
| **Act** | Writes only through guardrails | `ViewPricingService`, `View_Record_Agent_Run`, `ViewSellerRoundNotice`, flows |
| **Learn** | No LLM fine-tuning | `ViewWeeklyLearning`, `Practice_Session__c`, replay suite |

Agent Script roles are thin: `seller_assistant`, `csm_assistant`, `buyer_assistant`, `coach_assistant`. They share the same tool palette; scope differs.

## Semantic layer

**Shipped as a versioned spec** (`data360/view-semantic-model.yaml` v1.0.0), mirrored in Apex (`ViewSemanticRegistry`).

**Why not Metadata API deploy?** Tableau Semantics / Data Cloud semantic data models are created in the Data Cloud UI for this release; this repo’s `sf project deploy` path (API 64) does not include a supported, CI-verified semantic-model metadata type for orgfarm. The YAML is the contract; manual UI steps below materialize it in Data 360.

### Metrics (defined once)

- `pacing_pct`, `delivered_spend`, `ecpm`
- `discount_pct_off_list`, `win_rate`, `rounds_to_close`
- `make_good_exposure`, `ar_overdue`, `avails_impressions`

### Manual Data 360 clicks (after CRM streams exist)

1. Data Cloud **Semantic Model** (or Tableau Semantics): create model `View_Ad_Sales_Semantic`.
2. Map DMOs per YAML: `Account_ViewRC__dlm`, `Flight_c_devsaradhi__dlm`, `Delivery_Daily_c_devsaradhi__dlm`, `Seller_Playbook_c_ViewRC__dlm`, etc.
3. Add calculated metrics using the formulas in the YAML.
4. Run existing weekly CIs (`View_Playbook_Performance`, `View_Agent_Gaps`) when mapped.
5. Optional: unstructured index per `data360/conversation-intel.yaml` (Gong slot).

## Access scopes (code-enforced)

`ViewAccessScope` filters reads:

| Mode | Rule |
|---|---|
| Seller | Accounts owned by running user (`User_ViewRC__dll`) |
| CSM | `CSM_c__c` = running user |
| Manager | Owners in manager’s team |
| Buyer | Buyer-safe metrics only; no floors/playbooks |

`ViewSellerContext` and `ViewDataAnswer` call this layer.

## One free-form data tool

**`View Answer With Data`** (`ViewDataAnswer`): maps questions → registered metrics → guarded queries. No arbitrary SOQL from user text.

Narrow actions slimmed: pacing/policy/AR/win-rate questions should use `answer_with_data`. **Kept guardrailed:** `View_Get_Rate_Card`, `View_Price_Lines`, proposal/QBR prompts, run log, seller notify.

## Gong / conversation intelligence

Optional. `ViewConversationIntel` returns a clear *not configured* message until a Data 360 search index exists. No fabricated transcripts in repo.

## Supabase

`supabase/schema.sql` + `README.md` document external avails and `buyer_requests` for coaching playbacks. Wired through Data 360 or Apex stubs, not Agent Script SQL.

## Deploy order (sf CLI)

1. **main** (shared Apex objects): `sf project deploy start -d force-app/main -o view-af`
2. **agentforce** package: `sf project deploy start -d force-app/agentforce -o view-af`
3. **Apex tests**: `sf apex run test -o view-af --tests ViewFsdServicesTest --tests ViewSellerPlaybookTest --tests ViewPricingServiceTest --tests ViewPacingServiceTest --wait 10`
4. **Publish agent** (see `docs/agentforce.md`):
   - Copy `aiAuthoringBundles` under `force-app/main/default/`
   - `sf agent publish authoring-bundle --api-name View_Sales_Assistant -o view-af`
   - `sf agent activate --api-name View_Sales_Assistant -o view-af`
5. **Replay** (org):
   ```bash
   sf agent test create --spec specs/View_Sales_Assistant-testSpec.yaml --api-name View_Sales_Assistant_Replay -o view-af --force-overwrite
   sf agent test run --api-name View_Sales_Assistant_Replay -o view-af --wait 12
   ```
6. **RC playbook** (unchanged): deploy `force-app/rc` to view-rc for `Seller_Playbook__c`.
7. **Data 360**: semantic model UI + stream mappings per YAML (no CRM copy into orgfarm).

## Coaching & learning

- `ViewCoachStart` / `ViewCoachScore` + `Practice_Session__c`
- Weekly job includes practice averages (`ViewWeeklyLearning`)

## MCP buyer agent

`ask_view` tool (buyer-safe scope) in `mcp/view_mcp/server.py` for free-form questions aligned with the same semantic rules.

## Limits

- Semantic queries fall back to org objects (`Flight__c`, `Invoice__c`, `View_Rate_Card__mdt`) when DLOs are absent (local tests, empty sandbox).
- `avails` metric is simulated until Supabase/Data 360 stream is connected.
- Conversation intel requires customer-owned Gong + index setup.