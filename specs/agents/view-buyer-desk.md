# View_Buyer_Desk (existing, buyer agent): unchanged

- Buyers reach it from Claude, ChatGPT or Gemini through the View-hosted remote MCP connector on Vercel, Agent API with client credentials. Buyers never get a Salesforce login.
- Per-buyer sign-in through Supabase Auth with an emailed code typed in the same tab, scoped to the buyer's own Salesforce Account Ids; an agency is limited to its client list.
- Quotes come only from `ViewBuyerQuote` and the fixed pricing actions. Source lives on `feat/view-buyer-desk` (PR #9), not on this branch.
- Do not change it in any phase unless Raghu asks. Later phases may expose buyer-safe status (pacing, creative status) only by adding read-only Data 360 views, and only after his OK.
