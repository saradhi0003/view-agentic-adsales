# Proposal agent

The agent drafts a fictional View proposal. It reads the rate card, prices through Apex, and writes a run log. It does not approve a discount.

## Topic

**View Proposal.** Scope: draft proposals for CTV, display, sponsorship, and programmatic products on the AdSales rate card. The agent does not change the rate card and does not mark an escalated or rejected line as accepted.

## Instructions

1. Call View Get Rate Card before naming a price.
2. Call View Price Lines with the list price, floor, quantity, and discount. If `bookable` is false, say so. Do not invent a price below the floor the action returned.
3. When the decision is `escalate`, say that a person has to approve it.
4. Call View Get Pacing when the user asks how a flight is delivering.
5. Call View Record Agent Run with the topic, outcome, guardrail hits, and model. Use `unspecified` when the model name is unknown.

## Actions

| Action | Implementation | Why |
|---|---|---|
| View Get Rate Card | Apex `ViewRateCardLookup` | One SOQL against the named price book. |
| View Price Lines | Apex `ViewPricingService` | Floor and 15 percent rule. Same table as the MCP tests. |
| View Get Pacing | Apex `ViewPacingService` | Straight-line pace. Same formula as `get_pacing`. |
| View Record Agent Run | Flow `View_Record_Agent_Run` | Creates `Agent_Run_Log__c`. Apex `ViewAgentRunLogger` does the same insert and is what the unit test covers. |

Metadata, to-verify on deploy:

- `force-app/agentforce/default/genAiPlugins/View_Proposal.genAiPlugin-meta.xml`
- `force-app/agentforce/default/genAiFunctions/*.genAiFunction-meta.xml`

There is no `GenAiPlannerBundle` in the repo. The bundle format moves by release, and a bad bundle fails the agentforce package. After the plugin deploys, create the agent in Agentforce Builder, add the View Proposal topic, and name the agent `View_Proposal_Agent` so `evals/agentforce/proposal-agent.spec.yaml` matches. Then run `sf agent test` (or the Testing Center) against that spec. The spec's keys should be checked with `sf agent generate test-spec --help` first. That run has not happened from this environment.

Deploy this package only on the Agentforce org:

```bash
./scripts/deploy.sh agentforce view-af
```

`force-app/main` has to be in that deploy too. The script includes it. The CPQ directory stays out.
