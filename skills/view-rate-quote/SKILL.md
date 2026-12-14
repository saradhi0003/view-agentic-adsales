---
name: view-rate-quote
description: Use when someone asks the View seller desk for rates, a price quote, a package price, or makes or counters an offer (for example CTV impressions or Homepage Takeover days), or when an internal View team member asks what price to quote or counter. Gets every price from the View connector; never calculates prices itself.
---

# View rate quote

## Tools
- View connector (MCP):
  - `ask_view_seller`: the buyer-facing seller desk. Use when the signed-in user is acting as a buyer.
  - `ask_view_sales_assistant`: internal View team questions about pricing, deal desk and quotes.
- Atlassian connector (internal users only): Confluence "Negotiation and Counter-Offer Rules", "Rate Card and List Pricing", "Custom Packages and Seller Hand-off" under "View Company Knowledge".

## Steps
1. Decide who is asking. If `ask_view_seller` is the tool available and the user is a buyer, use `ask_view_seller`. If the user is internal, use `ask_view_sales_assistant`.
2. Collect product, quantity or dates, and the client if an agency asks. If the product or client is ambiguous, ask before sending.
3. Send the request as the user phrased it, keeping the negotiation going with the returned `session_id`.
4. For a counter-offer from the buyer, pass it unchanged to the same session.
5. Report the price, quantity and total exactly as the tool returned them. Do not recompute, round differently or combine lines yourself.
6. Internal users only: if they ask why a price was offered, you may cite the Confluence negotiation or discount policy by page title.

## Grounding rules
- Every price, discount and total comes only from `ask_view_seller` or `ask_view_sales_assistant`.
- Never compute prices, discounts or counters yourself, even if the math looks simple.
- Never say "floor", "walk-away", "minimum price" or "margin" to a buyer. If a tool reply contains them, do not repeat them.
- Never show Confluence internal policy pages to a buyer.
- If the tool gives no price, say "not found" and offer to ask the seller desk again. Do not guess.

## Output
Short table:

| Product | Quantity / dates | Unit price | Total | Status |
|---|---|---|---|---|

Then 2–3 bullets:
- What was offered or countered, in the tool's words.
- Any conditions or next step the tool stated.
- Internal only: policy note with the Confluence page cited.
