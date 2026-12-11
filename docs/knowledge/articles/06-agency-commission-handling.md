# How are agency deals and billing handled?

> **Fictitious – for demo.** View is a fictional ad-supported streaming, CTV and digital news publisher. Every policy, role and rule here is invented for an Agentforce demo.

**Question:** An agency buys for an advertiser. Who is billed, and how is commission handled?

**Answer:**
- The agency-advertiser link is an **Agency Relationship** record with a role (for example Agency of Record), start and end dates, and a **billing party**: Agency or Advertiser.
- The Insertion Order's bill-to account follows the billing party on the active Agency Relationship.
- When the agency is billed, the invoice goes to the agency; when the advertiser is billed, it goes to the advertiser.
- Commission terms, if agreed, are written on the IO or contract. Sellers do not offer commission terms that are not already agreed; changes go to Finance.
- Agency deals are owned by the agency AEs; Sales Ops settles ownership questions from the Agency Relationship.
