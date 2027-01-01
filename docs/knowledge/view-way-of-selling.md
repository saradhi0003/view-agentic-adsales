# The View Way of Selling

> **Fictitious – for demo.** View is a fictional ad-supported streaming, CTV and digital news publisher. Every policy, role and rule here is invented for an Agentforce demo.

The View way of selling is audience-first: start from who the buyer needs to reach, match View audiences and products to that goal, package for outcomes and measurement, and negotiate inside the pricing guardrails.

## Stage 1: Discovery. What questions do sellers ask?
- What business outcome does this campaign need to move?
- Who is the target audience, and where do they watch or read?
- What flight window and budget are planned?
- Is an agency buying, and who is billed?
- How will success be measured?
- Is this a political or issue ad?
- Is this a renewal or an always-on need?

*Agent help:* the agent pulls the unified customer profile from Data 360 (accounts, contacts, past opportunities and quotes across the CPQ and Revenue Cloud orgs) and summarizes past buys and open Cases.

## Stage 2: Audience-first proposal. How is a proposal built?
- Lead with the audience and the expected reach, then the products.
- Prefer CTV Impressions (CPM) for reach on streaming, and add Display, Online Video, Native, or Podcast Audio for frequency.
- Add measurement when the buyer wants proof: Attribution Dashboard License, Brand Lift Study, or Third-Party Measurement Add-on.
- Price every line from the rate card and check it with the pricing service.

*Agent help:* the View Proposal agent calls View Get Rate Card, then View Price Lines, and drafts the proposal. It never invents a price below the floor.

## Stage 3: Packaging. When should sellers use bundles?
- **CTV Always-On Bundle** for year-round CTV buyers who want the dashboard and overage built in.
- **Omnichannel Campaign Bundle (10 options)** for multi-format campaigns; the Brand Safety Add-on is a required option.
- **Election Season Package** for political and issue campaigns; it requires the Data and Insights Bundle.
- **Data and Insights Bundle** for buyers who want dashboard, audience and measurement together.

*Agent help:* the agent suggests a bundle when the brief spans several formats or asks for measurement, and lists required components.

## Stage 4: Negotiation. What are the guardrails?
- Under 15% discount and at or above floor: the seller may agree.
- 15% to 20%: allowed only after **View Discount 15 Plus** approval.
- Below the floor (CTV under $33.60 net CPM): refuse and counter at the floor.
- Trade value instead of price: longer flights, added formats, measurement, or Homepage Takeover block tiers (more days lowers the daily price).

*Agent help:* when an outside buyer agent negotiates over MCP, `negotiate_deal` returns accept, escalate, or reject with a counter at the floor. Escalations go to a person.

## Stage 5: Closing. What happens at close?
- Approved quote is accepted, and the deal becomes an Insertion Order with Flights.
- Hand off to the CSM with the brief, goals, and measurement plan.
- Every agent action is written to the Agent Run Log.

## After the sale
Delivery Daily tracks impressions; pacing issues become Cases; invoices bill delivered spend monthly; renewals start 60 days before the end date (see the CSM playbook).
