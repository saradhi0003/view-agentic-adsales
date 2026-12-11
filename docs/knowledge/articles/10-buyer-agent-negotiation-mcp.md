# How does buyer-agent negotiation over MCP work?

> **Fictitious – for demo.** View is a fictional ad-supported streaming, CTV and digital news publisher. Every policy, role and rule here is invented for an Agentforce demo.

**Question:** An outside buyer agent negotiates with View through the MCP server. What happens?

**Answer:**
- The buyer agent can use tools such as `get_rate_card`, `check_avails`, `draft_quote`, `negotiate_deal`, and `get_pacing`.
- `negotiate_deal` applies the guardrails in code and returns a decision:
  - **accept**: discount under 15% and net price at or above the floor; bookable.
  - **escalate**: discount 15% or more but still at or above the floor; a person must approve through **View Discount 15 Plus**.
  - **reject**: net price below the floor; not bookable, with a counter at the floor (for CTV, $33.60).
- Every call is logged to the Agent Run Log with the outcome and guardrail hits.
- Agents never mark an escalated or rejected offer as accepted.
