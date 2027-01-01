# View Ad Sales: agents that quote within the rules

Buyers and sellers ask in plain language; prices, floors and discount limits are fixed in code, and people handle the exceptions.

Fictional company, built on Salesforce. Learning build.

**Live demo:** [https://view-adsales.apps.grok.bot](https://view-adsales.apps.grok.bot)

Visual one-pager: [one-pager.png](one-pager.png) · [one-pager.html](one-pager.html)

## What it is

A learning build for a fictional ad-sales company. Buyer and seller agents quote and negotiate CTV and display deals, while floor prices, discount escalation and the run log are enforced in code.

## The idea

Ad-sales work needs a quote, a floor, and a human handoff when a discount goes too far. The agent can explain the result. The price itself comes from fixed actions, not from the model.

## How it works

1. **Ask.** A buyer or seller asks from their AI assistant.
2. **Connect.** A connector routes the question to the right agent.
3. **Price.** Apex actions apply list price, floor and discount rules.
4. **Hand off.** Deals outside the rules go to a person.

## Key features

- **Buyer agent.** Answers buyers about their own accounts only.
- **Seller assistant.** Helps internal teams with quotes and pacing.
- **Rules in code.** The AI cannot give away margin.
- **Human handoff.** Custom deals and exceptions go to a person.
- **Run log.** Every conversation step is recorded.
- **Local mode.** Runs on CSV data without an org.

## Tech stack

- Salesforce Agentforce
- Apex
- Experience Cloud
- MCP
- Python
- TypeScript

## Live vs next

**Live today**

- Buyer connector
- Seller and buyer agents
- Local demo mode
- Static public demo at [https://view-adsales.apps.grok.bot](https://view-adsales.apps.grok.bot)

**Next**

- Branded buyer portal
- More team agents
- Makegood credit, billing commission, and rev-share payable math, which stay unbuilt until those money actions are approved

## Demo

Open the [live demo](https://view-adsales.apps.grok.bot) for a no-keys walkthrough of the seller quote, buyer desk, and architecture. All accounts, including Bluepeak Media, are invented.
