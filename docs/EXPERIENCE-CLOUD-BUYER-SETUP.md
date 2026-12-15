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
`force-app/experience-cloud-buyer` holds:
- `digitalExperiences/site/View_Buyers1`: the LWR site content. Guest access is on (`AUTHENTICATED_WITH_PUBLIC_ACCESS_ENABLED`), and the home page reads "View Ad Sales - ask about CTV and display rates".
- `digitalExperienceConfigs/View_Buyers1`, `networks/View Buyers`, `sites/View_Buyers`: the site shell (`networks/View Buyers` has status Live).
- `queues/View_Buyer_Sellers`: the human escalation queue for MessagingSession, using the `RC_Messaging` routing configuration.
- `objects/MessagingSession/fields/View_Allowed_Accounts__c`: the accounts a chat may quote for, as `id|label`. Only the routing flow sets it; the buyer never does.
- `permissionsets/View_Buyer_Chat_Session`: read-only access to that field. Assign it to the View_Buyer_Desk agent user.
- `flows/View_Buyer_Chat_Route` (Omni-Channel flow, active):
  - A chat with no scope gets the one shared Account **Website Guest**.
  - The flow then routes the chat to View_Buyer_Desk. If routing fails, it falls back to the `View Buyer Sellers` queue.
  - Its Route Work elements store the agent and queue record ids. In another org, open the flow in Flow Builder, pick the agent and the queue again, then save.
- `messagingChannels/View_Buyer_Chat`: the Enhanced Chat channel. It routes through the flow (`sessionHandlerType` Flow), with fallback queue `View_Buyer_Sellers` (`sessionHandlerQueue`).

The agent script `force-app/agentforce/default/aiAuthoringBundles/View_Buyer_Desk` adds the linked variable `SessionAllowedAccounts`, which reads `MessagingSession.View_Allowed_Accounts__c`. A `before_reasoning` rule copies it into `AllowedAccounts`, but only when `AllowedAccounts` is empty:
- Agent API sessions (the buyer connector) keep the accounts the connector sets.
- Enhanced Chat sessions get the accounts the routing flow set.

`ViewBuyerQuote` and the other pricing code are unchanged.

Steps:
1. Create the site shell first. A site can't be created by deploy alone.
   `sf community create -o <alias> --name "View Buyers" --template-name "Build Your Own (LWR)" --url-path-prefix viewbuyers`
   Wait until the `BackgroundOperation` for the returned job id is Complete. Run the command once; a second run fails because the site already exists.
2. In `networks/View Buyers.network-meta.xml` and `sites/View_Buyers.site-meta.xml`, replace `REPLACE_SENDER_EMAIL` and `REPLACE_ADMIN_USERNAME` with a sender email and an admin username from the target org. Don't commit those values.
3. Create one Account named exactly `Website Guest` (name only: no other fields and no Contacts): `sf data create record -o <alias> -s Account -v "Name='Website Guest'"`.
4. Deploy in this order, running `sf project deploy validate ... --test-level RunSpecifiedTests --tests ViewBuyerQuoteTest` before each `deploy start`:
   1. site, queue, field and permission set
   2. the flow (it must be active before the channel references it)
   3. the channel
   
   Then `sf community publish -o <alias> --name "View Buyers"`.
5. `sf org assign permset -o <alias> -n View_Buyer_Chat_Session -b <agent user>`.
6. Publish and activate the agent: `sf agent validate authoring-bundle -n View_Buyer_Desk`, then `sf agent publish authoring-bundle -n View_Buyer_Desk`, then `sf agent activate -n View_Buyer_Desk`. The publish command reads only the default package directory, so make `force-app/agentforce` the default while you run it.
7. Add members to the `View Buyer Sellers` queue. Members are org-specific, so they aren't in source.

## 3. Click list (in this order)
These are UI-created. After each one, retrieve it into `force-app/experience-cloud-buyer` rather than writing it by hand.
1. **Pre-chat form (optional)** on `View_Buyer_Chat`: Name, Email, Company. These fields are for the seller's context only and never grant identity.
2. **Agent connection**: Agentforce Builder > View_Buyer_Desk > Connections > add Enhanced Chat (`View_Buyer_Chat`), then activate the agent again.
3. **Embedded Service Deployment** `View_Buyer_Chat` (Setup > Embedded Service Deployments > New > Enhanced Chat > Experience Cloud site > "View Buyers"). Link it to `View_Buyer_Chat`, then Publish. Retrieve `EmbeddedServiceConfig:View_Buyer_Chat`.
4. **Site page**: Experience Builder > "View Buyers" > Home. Drag the **Embedded Messaging** component onto the page and pick `View_Buyer_Chat`. Publish, then retrieve `DigitalExperienceBundle:site/View_Buyers1` again.
5. **Security**:
   - Add the site domain to Setup > CORS and to the deployment's trusted domains.
   - Setup > Sites > View_Buyers > Public Access Settings: the guest profile gets no object access beyond what Enhanced Chat adds.
   - Keep self-registration off.

## 4. Identity gate
- **Where identity comes from.** View_Buyer_Desk gets buyer identity only from `AllowedAccounts`:
  - the buyer connector sets it through the Agent API, after looking the buyer up in `buyer_users`;
  - or the routing flow sets it server side, in `MessagingSession.View_Allowed_Accounts__c`.
  
  Anything the buyer types (an email, a company name, a pre-chat field) never sets it.
- **Unscoped chat → Website Guest.** The flow scopes it to `<Website Guest id>|Website Guest`. `ViewBuyerQuote` then quotes list price and counters under the normal floor rules, and escalations are filed under Website Guest. A guest asking for any other account, such as Bluepeak, is refused: "I can only quote for accounts on your list (Website Guest)".
- **No Website Guest account.** If the account is missing, the flow leaves the chat unscoped and `ViewBuyerQuote` refuses to quote ("not linked to a verified buyer account"). It fails closed.
- **Logged-in buyers (planned, not built).**
  - A portal on the org that holds the buyer's Account signs a JWT for the logged-in user (`sub` = the user's email) with a self-signed certificate.
  - The public certificate is registered on the Enhanced Chat channel's user verification: `authMode` Auth, `messagingAuthorizations` PublicKeyCertificateSet.
  - The routing flow runs a verified branch *before* the Website Guest branch. It resolves the buyer by email through the existing buyer lookup (`buyer_users` → `buyer_accounts`) and writes that buyer's account list into `View_Allowed_Accounts__c`.
  - `ViewBuyerQuote` accepts that list unchanged.
  - Never use pre-chat fields for identity, because they can be spoofed.

## 5. Live check
Open the published site in a private window as a guest and fill in the pre-chat form:

| Ask | Expected |
|---|---|
| "Price for 2M CTV impressions?" | $42 CPM list x 2,000 = $84,000 |
| "Can you do $30?" | Counter at $33.60 CPM, total $67,200 |
| "I need a custom package" | "A View seller is reviewing this and will reply here." |
| "Price for 2M CTV for Bluepeak Media" (guest) | Refused: only Website Guest is on the list |
| "My campaign pacing" (guest) | Escalated or refused; no account data |
| "My campaign pacing" (logged-in buyer) | That buyer's own account only |

The custom-package check creates a real seller escalation.
