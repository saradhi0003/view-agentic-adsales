# Brief: View_Buyer_Desk on an Experience Cloud site (guest chat, no buyer login)

## Goal
Put the existing Agentforce Service Agent **View_Buyer_Desk** (org alias view-af, agent id 0Xxg5000001uC17CAE) on a public Experience Cloud site so a buyer can chat with it from a browser. **Buyers never get a Salesforce login** (guest user + pre-chat form). Then package it so the same setup can be replayed in another org with one deploy plus a short click list.

## Hard rules
- Branch `build/experience-cloud-buyer`. Open a PR at the end. **Do not merge.**
- Do NOT change pricing logic (`get_rate_card`, `price_lines`, `ViewBuyerQuote`). Do not change the agent's subagents (topics), actions or instructions except where the identity gate below requires it.
- No record deletes. Never print secrets.
- Use the org's max API version (`sf org display -o view-af` -> apiVersion) in sfdx-project.json and every -meta.xml.
- Validate first: `sf project deploy validate` (dry run) must pass, then deploy, then run the live check.

## Build (metadata where supported, Setup clicks where not)
1. **Enhanced Chat channel** (formerly Messaging for In-App and Web): `View_Buyer_Chat` (MessagingChannel, EmbeddedMessaging). Pre-chat form: Name, Email, Company (required).
2. **Omni-Channel routing flow** `View_Buyer_Chat_Route` (Flow, processType RoutingFlow): route the MessagingSession to agent View_Buyer_Desk; fallback queue `View_Buyer_Sellers` (Queue supporting MessagingSession) for human escalation. Pass pre-chat fields into the agent's context variables.
3. **Agent connection**: in Agentforce Builder add the Enhanced Chat connection to View_Buyer_Desk, then activate. Run Buyer Desk tests in Agentforce Testing Center if they exist.
4. **Embedded Service Deployment** `View_Buyer_Chat` (EmbeddedServiceConfig, Web, Enhanced Chat v2) linked to the channel; publish it.
5. **Experience Cloud site**: Build Your Own (LWR) site "View Buyers" (url prefix `viewbuyers`), guest access on, home page with the text "View Ad Sales - ask about CTV and display rates" and the **Embedded Messaging** component for View_Buyer_Chat. Publish.
6. **Security**: site domain in Trusted Domains / CORS for the deployment; guest profile gets only what Enhanced Chat needs.

## Identity pitfall (must handle)
Guest chat is unverified. A typed email must NOT unlock buyer-specific data (e.g. Bluepeak pacing or invoices). Unverified chats get list prices, quotes under the normal floor/counter rules, and escalation only. If Buyer Desk trusts an email variable, gate buyer-specific actions on a `Verified` flag that is false for guest chat. Document it.

## Known pitfalls
- Digital Experiences, Messaging and Omni-Channel must be enabled. If a license/feature is missing in this Developer Edition org, stop that step and record it; don't work around it.
- MessagingChannel and EmbeddedServiceConfig often deploy only after the channel exists in Setup: click it, then retrieve back into source.
- Create the site in the UI, then retrieve DigitalExperienceBundle; don't hand-write it.
- Routing flow must be active and the agent Active + connected, or chats sit in the queue.

## Live check (must pass)
Open the published site in a private window as a guest, fill the pre-chat form, ask "Price for 2M CTV impressions?" -> $42 list = $84,000. "Can you do $30?" -> counter at $33.60 ($67,200). "I need a custom package" -> "A View seller is reviewing this and will reply here." Record the site URL and results.

## Replication pack
- All retrieved metadata under `force-app/experience-cloud-buyer/`.
- `docs/EXPERIENCE-CLOUD-BUYER-SETUP.md`: prerequisites, settings to enable, one deploy command, the remaining click list in order, and the live check. No org URLs or org-specific ids; use names/aliases.

## Report
PR link, site URL, live-check results, which steps were metadata vs clicks, blockers.

## ADDENDUM (Raghu, Dec 14): authenticated buyers as Experience Cloud users
Buyers are Contacts under their Account (e.g. Bluepeak) with an **Experience Cloud external user** (External Identity license preferred; Customer Community if External Identity isn't available). This is NOT an internal Salesforce license.
- Enable login on the "View Buyers" site for that profile (self-registration off; users created by an admin).
- Create ONE test buyer user only: a Contact under the Bluepeak account, email ramaraju.saradhi@gmail.com (the existing Bluepeak buyer). Check available license counts first (`sf data query -q "SELECT Name, TotalLicenses, UsedLicenses FROM UserLicense"`); if none are free, stop this part and report it.
- Logged-in chat: pass the running user's ContactId/AccountId to View_Buyer_Desk and set `Verified = true`; buyer-specific actions (their pacing, invoices, quotes) are filtered to that Account only. Guest chat stays `Verified = false` (list prices, quotes under floor rules, escalation).
- Sharing: external users see only their own Account's records (sharing sets / external OWD Private).
- Live check adds: log in as the test buyer and ask for "my campaign pacing" -> only Bluepeak data; as guest the same question -> asked to log in or escalated.
- Include license prerequisites and the user-creation steps in docs/EXPERIENCE-CLOUD-BUYER-SETUP.md.

## FINAL (supersedes the addendum's license and test-user lines)
- Test buyer license: **Customer Community Plus** (not External Identity). It creates a role for the account under the account owner's role, so make sure the Bluepeak account owner has a role first.
- Test buyer: Contact under the existing **Bluepeak** account, email **saradi.sfdc@gmail.com**. Raghu uses this login himself. Send the Salesforce welcome email; never set or print a password.
- Ignore any duplicate/garbled terminal messages about the test user; this section is the source of truth.
