# View Buyer Desk on an Experience Cloud site: setup

How to put the Agentforce Service Agent `View_Buyer_Desk` on the public LWR site "View Buyers" with Enhanced Chat, in any org. Names and aliases only. Look up org URLs and record ids in the target org.

All data is fictional example data.

## 1. Prerequisites
| Item | Where to check | Notes |
|---|---|---|
| Digital Experiences enabled | Setup > Digital Experiences > Settings | Needs a domain (My Domain). |
| Messaging / Enhanced Chat enabled | Setup > Messaging Settings | Needed for the channel and the deployment. |
| Omni-Channel enabled | Setup > Omni-Channel Settings | Needs the `sfdc_livemessage` service channel and a messaging routing configuration (this repo uses `RC_Messaging`). |
| Agentforce Service Agent `View_Buyer_Desk` active | Agentforce Builder | Deployed from `force-app/agentforce` and `force-app/main` (see `docs/agentforce.md`). |
| Logged-in buyers only: Customer Community Plus licenses | `sf data query -q "SELECT Name, TotalLicenses, UsedLicenses FROM UserLicense" -o <alias>` | At least one free. |
| Logged-in buyers only: the buyer's Account exists in the org, and its owner has a role | Account record, owner's User record | Customer Community Plus creates a partner role under the owner's role. |
| API version | `sf org display -o <alias>` | Set `sourceApiVersion` in `sfdx-project.json` to the org's maximum (68.0 when this was written). |

## 2. One deploy (metadata)
`force-app/experience-cloud-buyer` holds metadata retrieved from a working org:
- `digitalExperiences/site/View_Buyers1`: the LWR site content. Guest access is on (`AUTHENTICATED_WITH_PUBLIC_ACCESS_ENABLED`), and the home page reads "View Ad Sales - ask about CTV and display rates".
- `digitalExperienceConfigs/View_Buyers1`, `networks/View Buyers`, `sites/View_Buyers`: the site shell (`networks/View Buyers` has status Live).
- `queues/View_Buyer_Sellers`: the human escalation queue for MessagingSession, using the `RC_Messaging` routing configuration.

Steps:
1. Create the site shell first. A site can't be created by deploy alone.
   `sf community create -o <alias> --name "View Buyers" --template-name "Build Your Own (LWR)" --url-path-prefix viewbuyers`
   Wait until the `BackgroundOperation` for the returned job id is Complete. Run the command once; a second run fails because the site already exists.
2. In `networks/View Buyers.network-meta.xml` and `sites/View_Buyers.site-meta.xml`, replace `REPLACE_SENDER_EMAIL` and `REPLACE_ADMIN_USERNAME` with a sender email and an admin username from the target org. Don't commit those values.
3. Validate, then deploy:
   ```
   sf project deploy validate -o <alias> -d force-app/experience-cloud-buyer --test-level RunSpecifiedTests --tests ViewBuyerQuoteTest
   sf project deploy start    -o <alias> -d force-app/experience-cloud-buyer
   sf community publish -o <alias> --name "View Buyers"
   ```
4. Add members to the `View Buyer Sellers` queue. Members are org-specific, so they aren't in source.

## 3. Click list (in this order)
These are UI-created. After each one, retrieve it into `force-app/experience-cloud-buyer` rather than writing it by hand.
1. **Enhanced Chat channel** `View_Buyer_Chat` (Setup > Messaging Settings > New Channel > Enhanced Chat). Pre-chat form: Name, Email, Company, all required.
   Retrieve: `sf project retrieve start -o <alias> -m MessagingChannel:View_Buyer_Chat --output-dir <tmp>`
2. **Routing flow** `View_Buyer_Chat_Route` (Flow Builder > Omni-Channel Flow). Inputs: `recordId` plus the pre-chat fields. Use a *Route Work* element to the agent `View_Buyer_Desk`, with fallback queue `View Buyer Sellers`. Activate it and set it as the channel's routing. Retrieve `Flow:View_Buyer_Chat_Route`.
3. **Agent connection**: Agentforce Builder > View_Buyer_Desk > Connections > add Enhanced Chat (`View_Buyer_Chat`). Activate the agent again.
4. **Embedded Service Deployment** `View_Buyer_Chat` (Setup > Embedded Service Deployments > New > Enhanced Chat > Experience Cloud site > "View Buyers"). Link it to the channel, then Publish. Retrieve `EmbeddedServiceConfig:View_Buyer_Chat`.
5. **Site page**: Experience Builder > "View Buyers" > Home. Drag the **Embedded Messaging** component onto the page and pick `View_Buyer_Chat`. Publish, then retrieve `DigitalExperienceBundle:site/View_Buyers1` again.
6. **Security**:
   - Add the site domain to Setup > CORS and to the deployment's trusted domains.
   - Setup > Sites > View_Buyers > Public Access Settings: the guest profile gets no object access beyond what Enhanced Chat adds.
   - Keep self-registration off.
7. **Logged-in buyers** (optional, Customer Community Plus):
   - Add the buyer profile to the site's Members.
   - Create the Contact under the buyer's Account, then Enable Customer User with the Customer Community Plus license.
   - Tick **Generate new password and notify user immediately**, which sends the Salesforce welcome email. Never type or record a password.
   - Sharing: external OWD Private for Account, Contact and Opportunity; a sharing set or partner role limits buyers to their own Account.

## 4. Identity gate
- `View_Buyer_Desk` gets buyer identity only from the session variables `AllowedAccounts` and `BuyerType`, never from anything the buyer types.
- `ViewBuyerQuote` refuses to quote when `AllowedAccounts` is empty ("not linked to a verified buyer account"). A typed email can't unlock Bluepeak or any other account's pacing, invoices or quotes.
- A guest chat gets no `AllowedAccounts`, so it fails closed: no account data and no quote.
- Showing guests **list prices** and floor/counter answers needs a decision first (see the PR): either a guest-only rate path, or a routing flow that sets a shared "Website guest" account for unverified chats.
- Logged-in chats: the routing flow (or a pre-chat hidden field) maps the running user's Contact → Account → the account's View key into `AllowedAccounts`. That is the `Verified = true` case.

## 5. Live check
Open the published site in a private window as a guest and fill in the pre-chat form:

| Ask | Expected |
|---|---|
| "Price for 2M CTV impressions?" | $42 CPM list x 2,000 = $84,000 |
| "Can you do $30?" | Counter at $33.60 CPM, total $67,200 |
| "I need a custom package" | "A View seller is reviewing this and will reply here." |
| "My campaign pacing" (guest) | Asked to sign in, or escalated; no account data |
| "My campaign pacing" (logged-in buyer) | That buyer's own account only |

The custom-package check creates a real seller escalation.
