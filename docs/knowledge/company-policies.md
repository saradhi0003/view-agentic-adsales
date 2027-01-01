# View Company Policies

> **Fictitious – for demo.** View is a fictional ad-supported streaming, CTV and digital news publisher. Every policy, role and rule here is invented for an Agentforce demo.

## What is the discount and approval matrix?
The highest line discount on a quote is stored as the max discount percent.

| Max discount on quote | Result | Approver |
|---|---|---|
| Under 15% | No approval needed, if every line is at or above its floor | Seller |
| 15% to 20% | Approval required by **View Discount 15 Plus** | Sales Director (deal desk step) |
| Any line below its floor | Not bookable; rejected | Nobody can approve below the floor |

The seed quotes label 22% discounts "Finance + VP", but such lines are below the 80%-of-list floor and cannot be booked.

## What are the pricing floors?
- Each product's floor is 80% of its list price on **AdSales Rate Card – Always-On 2026**.
- **CTV Impressions (CPM)**: list $42.00, floor net CPM **$33.60**, maximum discount 20%.
- In the CPQ org the "Floor CPM CTV" price rule caps a CTV line discount at 20%. In the Revenue Cloud org a validation rule blocks a CTV line with a discount over 20% or a net unit price under $33.60.
- The pricing service and the MCP server reject any line below its floor.

## What is the make-good policy?
- Pacing compares delivered impressions with the straight-line goal: goal impressions × elapsed flight days ÷ total flight days.
- If a flight is **under 90% pacing** and View caused the shortfall (not buyer creative delays or buyer pauses), the CSM or Ad Ops opens a make-good Case.
- Make-good impressions = straight-line goal to date − delivered impressions.
- Make-goods are delivered as added impressions on the same product, within or right after the flight, subject to availability. Cash refunds need Finance approval.
- If the flight ends under-delivered, the final invoice bills delivered impressions only.

## What is the cancellation and flight-change policy?
- A flight change (dates, impressions, or product swap) is requested by Case and confirmed by Ad Ops against availability.
- Changes may not push any line below its floor or raise the max discount to 15% or more without approval.
- Cancelling more than 14 days before the flight start: no charge for undelivered impressions.
- Cancelling within 14 days of start: delivered impressions are billed, and committed sponsorship days already started are billed.
- Shifting dates is preferred over cancelling.

## What are the billing terms?
- Invoices are issued monthly per Insertion Order, billed on delivered spend for the broadcast month.
- Standard terms are **net-30** from the invoice date. (The seed invoices in this repo carry due dates 60 days after the invoice date; the policy term for new deals is net-30.)
- The bill-to party follows the Agency Relationship billing party (Agency or Advertiser), copied to the Insertion Order.

## When is an account put on credit hold?
- When an invoice is more than 30 days past due, Finance may place the account on credit hold.
- On credit hold, no new Insertion Order is activated and no flight changes that add spend are approved until Finance clears the hold.
- Running flights continue unless Finance and the VP Sales decide otherwise.

## What are the political ad rules?
- Political ads are sold through the Election Season Package or as standalone lines, and always need verification before booking.
- Verification confirms the sponsor's identity, the "paid for by" disclosure in the creative, and that the buy is logged for public disclosure.
- Political ads may not use audience segments built from sensitive personal data.
- The Election Season Package requires the Data and Insights Bundle, which includes the Attribution Dashboard License.
- No political IO is activated while verification is open.

## What is the data privacy policy for ad sales?
- Only first-party View audience data is sold, as the First-Party Audience Segment Fee (CPM).
- Audience overlap analysis happens in the clean room; raw user-level data is never shared with buyers.
- Buyer CRM data used for matching is processed only for that campaign and is not reused.
- Agents must not expose personal contact details beyond what the task needs.
