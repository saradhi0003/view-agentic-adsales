---
name: view-rate-quote
description: Use when someone asks View for rates, list prices, a price quote, a package price, a discount, or makes or counters an offer (for example CTV impressions or Homepage Takeover days). Shows list rate-card data from Confluence only and never calculates prices; quotes, counters and discounts go through View_Team_Desk in Salesforce.
---

# View rate quote

## Tools
- Atlassian connector: Confluence "Rate Card and List Pricing" under "View Company Knowledge". Internal users may also see "Negotiation and Counter-Offer Rules" and "Custom Packages and Seller Hand-off".
- Salesforce Data 360 MCP server (optional, for context only): delivery and sell-through for a product, through `execute` with `d360_sdm_get` and `d360_sdm_query` on `View_Ad_Sales_Semantic` (for example `Sell_Through_Pct_clc` by `Placement.Plc_Surface`). The Data 360 model has no rate card, so list prices come only from Confluence.

## Steps
1. Find the product the user means (for example CTV Impressions, Display, Homepage Takeover). If it's ambiguous, ask.
2. Read "Rate Card and List Pricing" in Confluence. Show the list rate exactly as the page states it (unit, unit price, minimums), citing the page title.
3. Do not price the request. Don't multiply, total, discount, counter or combine lines, even when the math looks simple.
4. Tell the user: "Quotes, totals, counters and discounts are made by View_Team_Desk in Salesforce. Please ask there (or ask your View seller) for a priced quote."
5. If the user makes or counters an offer, don't answer it. Pass the same message: offers go to View_Team_Desk in Salesforce.
6. Internal users only: if they ask how negotiation works, you may cite the Confluence negotiation policy by page title. Never give numbers that aren't on the list-price page.

## Grounding rules
- List prices come only from the Confluence rate-card page, quoted as written. If the page or product isn't found, say "not found".
- Never compute prices, totals, discounts or counters.
- Never say "floor", "walk-away", "minimum price" or "margin" to a buyer, and never show internal policy pages to a buyer.

## Output
Short table:

| Product | Unit | List price (from Confluence) | Source page |
|---|---|---|---|

Then 1–2 bullets:
- "For a quote, total, counter or discount, use View_Team_Desk in Salesforce."
- Any minimums or notes the rate-card page states, quoted.
